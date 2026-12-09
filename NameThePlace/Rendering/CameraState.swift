import CoreGraphics
import Foundation
import Observation

/// Live camera state for the map renderer.
///
/// Both pinch/pan gestures and scripted node-to-node transitions mutate this object,
/// so they always compose and render through the same code path.
@Observable final class CameraState {
    /// Geographic coordinate at the center of the viewport.
    var center: Coordinate
    /// Screen points spanned by one full Web Mercator world-width unit ([0, 1] range).
    /// Higher values = more zoomed in. At 2 800 on a 390pt-wide phone, western Europe
    /// roughly fills the screen.
    var zoomScale: Double
    /// Full drawable area of the map canvas (typically the full screen).
    var viewportSize: CGSize
    /// Height in points of any UI panel anchored to the bottom of the viewport (e.g. the
    /// question panel). Framing targets the visible area above this panel so the subject
    /// country is never hidden behind it. Set to 0 when no panel is present.
    var panelHeight: CGFloat
    /// Reveal fraction [0, 1] for the most-recently-added trail segment. Set to 0 when
    /// node-to-node travel begins and advances to 1 as the camera arrives, so the segment
    /// draws itself in sync with the camera. Always 1 when idle.
    var trailRevealProgress: Double = 1.0
    /// Position of the animated travel plane along the active route segment.
    /// Nil when no plane should be drawn.
    var travelPlaneProgress: Double?

    init(
        center: Coordinate = Coordinate(latitude: 54.0, longitude: 15.0),
        zoomScale: Double = 2_800.0,
        viewportSize: CGSize = .zero,
        panelHeight: CGFloat = 0
    ) {
        self.center = center
        self.zoomScale = zoomScale
        self.viewportSize = viewportSize
        self.panelHeight = panelHeight
    }

    // MARK: - Animation speed

    var animationScale: Double = 1.0

    // MARK: - Projection

    /// Projects a geographic coordinate to a point in the current viewport's coordinate space.
    func project(_ coordinate: Coordinate) -> CGPoint {
        let world = MapProjection.worldPoint(for: coordinate)
        let centerWorld = MapProjection.worldPoint(for: center)
        return CGPoint(
            x: viewportSize.width / 2.0 + (world.x - centerWorld.x) * zoomScale,
            y: viewportSize.height / 2.0 + (world.y - centerWorld.y) * zoomScale
        )
    }

    /// Projects a point using the nearest wrapped longitude copy to the current camera center.
    /// Use this for point/route overlays that should cross the antimeridian continuously.
    func projectNearestCopy(_ coordinate: Coordinate) -> CGPoint {
        let world = MapProjection.worldPoint(for: coordinate)
        let centerWorld = MapProjection.worldPoint(for: center)
        var dx = world.x - centerWorld.x
        if dx > 0.5 {
            dx -= 1.0
        } else if dx < -0.5 {
            dx += 1.0
        }
        return CGPoint(
            x: viewportSize.width / 2.0 + dx * zoomScale,
            y: viewportSize.height / 2.0 + (world.y - centerWorld.y) * zoomScale
        )
    }

    /// Projects a coordinate whose longitude may intentionally sit outside [-180, 180].
    /// Used when a route has already chosen one continuous world copy for all overlays.
    func projectUnwrapped(_ coordinate: Coordinate) -> CGPoint {
        let x = (coordinate.longitude + 180.0) / 360.0
        let worldY = MapProjection.worldPoint(for: coordinate).y
        let centerWorld = MapProjection.worldPoint(for: center)
        return CGPoint(
            x: viewportSize.width / 2.0 + (x - centerWorld.x) * zoomScale,
            y: viewportSize.height / 2.0 + (worldY - centerWorld.y) * zoomScale
        )
    }

    /// Converts a viewport-space screen point back to a geographic coordinate.
    func unproject(_ screenPoint: CGPoint) -> Coordinate {
        let centerWorld = MapProjection.worldPoint(for: center)
        let worldX = centerWorld.x + (screenPoint.x - viewportSize.width / 2.0) / zoomScale
        let worldY = centerWorld.y + (screenPoint.y - viewportSize.height / 2.0) / zoomScale
        return MapProjection.coordinate(for: CGPoint(x: worldX, y: worldY))
    }

    // MARK: - Framing

    /// The most points a framed place's longest side may span on screen. Fitting a place to
    /// the viewport makes it as big as the screen allows, so on an iPad Iceland fills the
    /// screen; this cap shows more of the land around it instead. Set above what any iPhone
    /// framing reaches in normal play (about 310pt wide, 500pt tall in portrait), so iPhone
    /// framing is unchanged.
    static let maxFramedPlaceSize: CGFloat = 540

    /// Computes the center coordinate and zoom scale that would frame `bbox` within
    /// the current viewport, with symmetric padding on all sides. `maxPlaceSize`, when set,
    /// also caps the zoom so the bbox's longest side spans at most that many points.
    ///
    /// Returns the current values unchanged when the viewport or bbox has zero area,
    /// so it is safe to call before `viewportSize` is known.
    func frameParameters(
        for bbox: BoundingBox,
        paddingFraction: Double = 0.15,
        maxPlaceSize: CGFloat? = nil
    ) -> (
        center: Coordinate, zoomScale: Double
    ) {
        let worldRect = MapProjection.worldRect(for: bbox)
        guard worldRect.width > 0, worldRect.height > 0, viewportSize.width > 0,
            viewportSize.height > 0
        else {
            return (center, zoomScale)
        }

        // Frame within the visible area above the panel, not the full viewport.
        let visibleHeight = viewportSize.height - panelHeight
        let available = CGSize(
            width: viewportSize.width * (1.0 - 2.0 * paddingFraction),
            height: visibleHeight * (1.0 - 2.0 * paddingFraction)
        )
        var fitScale = min(available.width / worldRect.width, available.height / worldRect.height)
        if let maxPlaceSize {
            fitScale = min(fitScale, maxPlaceSize / max(worldRect.width, worldRect.height))
        }
        let frameScale = max(worldWidthFloor, fitScale)

        // Shift the camera center south so the bbox center projects to the middle of the
        // visible area (not the full viewport). yOffset is in world units: positive = south.
        let yOffset = panelHeight / 2.0 / frameScale
        let frameCenter = MapProjection.coordinate(
            for: CGPoint(x: worldRect.midX, y: worldRect.midY + yOffset)
        )
        return (frameCenter, frameScale)
    }

    /// Applies framing immediately with no animation.
    func frame(_ bbox: BoundingBox, paddingFraction: Double = 0.15) {
        let (newCenter, newScale) = frameParameters(for: bbox, paddingFraction: paddingFraction)
        center = newCenter
        zoomScale = newScale
        _frameZoom = newScale
    }

    /// Animates the camera from a departing place to an arriving place, revealing the
    /// new trail segment in sync by driving `trailRevealProgress` from 0 → 1.
    ///
    /// Uses a parabolic arc in log-zoom space for distant hops (ISL→IRL, GBR→PRT, etc.)
    /// and a direct pan/zoom for adjacent ones. The arc threshold is e^0.85 ≈ 2.34×
    /// (union zoom must be at least 2.34× wider than both individual frames).
    func travelTo(
        _ arriving: BoundingBox,
        from departing: BoundingBox? = nil,
        arrivingPaddingFraction: Double = 0.15,
        courseStartDuration: Double? = nil
    ) async {
        scriptedMoveCount += 1
        defer { scriptedMoveCount -= 1 }
        trailRevealProgress = 0.0
        travelPlaneProgress = nil

        let (endCenter, endZoom) = frameParameters(
            for: arriving,
            paddingFraction: arrivingPaddingFraction,
            maxPlaceSize: Self.maxFramedPlaceSize
        )

        guard let departing else {
            // First node — keep the course overview zoom for the early pan, then
            // ease into the target. This preserves geographic context for starts
            // far from the overview center, such as Hawaii in the US States course.
            await animateCourseStart(
                to: arriving,
                paddingFraction: arrivingPaddingFraction,
                duration: (courseStartDuration ?? 1.8) * animationScale
            )
            trailRevealProgress = 1.0
            return
        }

        let union = departing.union(arriving)
        let (_, unionZoom) = frameParameters(for: union, paddingFraction: 0.2)

        let startLat = center.latitude
        let startLon = center.longitude
        let logStart = log(zoomScale)
        let logEnd = log(endZoom)
        let logUnion = log(unionZoom)

        if min(logStart, logEnd) - logUnion <= 0.85 {
            await animateDirectHop(
                startCenter: Coordinate(latitude: startLat, longitude: startLon),
                endCenter: endCenter,
                logStart: logStart,
                logEnd: logEnd
            )
        } else {
            await animateDistantHop(
                startCenter: Coordinate(latitude: startLat, longitude: startLon),
                endCenter: endCenter,
                logStart: logStart,
                logUnion: logUnion,
                logEnd: logEnd
            )
        }

        center = endCenter
        zoomScale = endZoom
        trailRevealProgress = 1.0
        travelPlaneProgress = 1.0
        try? await Task.sleep(nanoseconds: UInt64(120_000_000 * animationScale))
        travelPlaneProgress = nil
        _frameZoom = endZoom
    }

    /// Smoothly animates the camera to frame `bbox` over `duration` seconds. Pass
    /// `maxPlaceSize` when `bbox` is a place rather than a whole course (see
    /// `frameParameters`).
    ///
    /// Canvas does not participate in SwiftUI's animation system, so this drives the
    /// transition manually: it interpolates `center` and `zoomScale` at ~60 fps using
    /// a wall-clock easeInOut curve, triggering a re-render on each frame.
    func animateTo(
        _ bbox: BoundingBox,
        paddingFraction: Double = 0.15,
        maxPlaceSize: CGFloat? = nil,
        duration: Double = 1.0
    ) async {
        scriptedMoveCount += 1
        defer { scriptedMoveCount -= 1 }
        let (targetCenter, targetZoom) = frameParameters(
            for: bbox,
            paddingFraction: paddingFraction,
            maxPlaceSize: maxPlaceSize
        )
        let startLat = center.latitude
        let startLon = center.longitude
        // Interpolate zoom in log space so halving and doubling feel equal in speed.
        let startLogZoom = log(zoomScale)
        let targetLogZoom = log(targetZoom)
        let scaledDuration = duration * animationScale
        let startDate = Date()

        while true {
            let elapsed = Date().timeIntervalSince(startDate)
            guard elapsed < scaledDuration else { break }
            let t = Self.easeInOut(elapsed / scaledDuration)
            center = Coordinate(
                latitude: startLat + (targetCenter.latitude - startLat) * t,
                longitude: interpolateLongitude(from: startLon, to: targetCenter.longitude, progress: t)
            )
            zoomScale = exp(startLogZoom + (targetLogZoom - startLogZoom) * t)
            try? await Task.sleep(nanoseconds: 16_000_000)  // ~60 fps
        }
        center = targetCenter
        zoomScale = targetZoom
        _frameZoom = targetZoom
    }

    /// Animates nearby node-to-node travel without the pull-back arc used for distant hops.
    ///
    /// When arriving at a much tighter frame, the pan leads the zoom slightly. That keeps the
    /// destination near the center before the camera reaches detail scale, avoiding a zoom-in
    /// through unrelated terrain between a large place and a tiny neighbor.
    private func animateDirectHop(
        startCenter: Coordinate,
        endCenter: Coordinate,
        logStart: Double,
        logEnd: Double
    ) async {
        let duration = 1.4 * animationScale
        let startDate = Date()
        let isLargeZoomIn = logEnd - logStart > 1.1

        while true {
            let elapsed = Date().timeIntervalSince(startDate)
            guard elapsed < duration else { break }

            let rawT = elapsed / duration
            let routeT = Self.easeInOut(rawT)
            let centerT =
                isLargeZoomIn
                ? Self.easeInOut(min(1.0, rawT / 0.58))
                : routeT
            let zoomT =
                isLargeZoomIn
                ? Self.easeInOut(max(0.0, (rawT - 0.18) / 0.82))
                : routeT

            center = interpolate(from: startCenter, to: endCenter, progress: centerT)
            zoomScale = exp(logStart + (logEnd - logStart) * zoomT)
            trailRevealProgress = routeT
            travelPlaneProgress = routeT
            try? await Task.sleep(nanoseconds: 16_000_000)
        }
    }

    /// Animates distant node-to-node travel as one continuous motion.
    ///
    /// A single eased progress `p` drives the whole hop, so it accelerates once on
    /// departure and decelerates once on arrival — never stopping in between. The camera
    /// pans continuously from start to end the entire time, while its zoom follows one
    /// parabolic arc: pulling back to the union framing at the midpoint (when both places
    /// are on screen and the pan is fastest), then zooming into the arrival. This replaces
    /// the earlier pull-back / pan / zoom-in phases, whose per-phase easing made the camera
    /// visibly halt at each boundary.
    private func animateDistantHop(
        startCenter: Coordinate,
        endCenter: Coordinate,
        logStart: Double,
        logUnion: Double,
        logEnd: Double
    ) async {
        let duration = 2.8 * animationScale
        // Depth of the zoom-out arc in log space: how far below the straight-line zoom path
        // the camera dips at the midpoint so the union of both places is framed mid-flight.
        let arcDip = (logStart + logEnd) / 2.0 - logUnion
        let startDate = Date()

        while true {
            let elapsed = Date().timeIntervalSince(startDate)
            guard elapsed < duration else { break }

            let p = Self.easeInOut(elapsed / duration)
            center = interpolate(from: startCenter, to: endCenter, progress: p)
            // 4·p·(1−p) peaks at 1 when p = 0.5, so the zoom reaches logUnion at the
            // midpoint and returns to logStart / logEnd at the ends.
            zoomScale = exp(logStart + (logEnd - logStart) * p - arcDip * 4.0 * p * (1.0 - p))
            // Trail and plane track the pan directly, so the plane flies in step with the camera.
            trailRevealProgress = p
            travelPlaneProgress = p
            try? await Task.sleep(nanoseconds: 16_000_000)
        }
    }

    /// Animates the first course framing from overview to the first node.
    ///
    /// Unlike regular node-to-node travel, there is no route segment yet to provide
    /// context. Pan to the target at overview zoom first, then zoom in once the
    /// target is already centered so distant starts do not zoom into empty ocean.
    private func animateCourseStart(
        to bbox: BoundingBox,
        paddingFraction: Double,
        duration: Double
    ) async {
        let (targetCenter, targetZoom) = frameParameters(
            for: bbox,
            paddingFraction: paddingFraction,
            maxPlaceSize: Self.maxFramedPlaceSize
        )
        let startLat = center.latitude
        let startLon = center.longitude
        let startLogZoom = log(zoomScale)
        let targetLogZoom = log(targetZoom)
        let startDate = Date()
        let panFraction = 0.55

        while true {
            let elapsed = Date().timeIntervalSince(startDate)
            guard elapsed < duration else { break }

            let rawT = elapsed / duration
            let centerT = Self.easeInOut(min(1, rawT / panFraction))
            let zoomT = Self.easeInOut(max(0, (rawT - panFraction) / (1 - panFraction)))

            center = Coordinate(
                latitude: startLat + (targetCenter.latitude - startLat) * centerT,
                longitude: interpolateLongitude(
                    from: startLon,
                    to: targetCenter.longitude,
                    progress: centerT
                )
            )
            zoomScale = exp(startLogZoom + (targetLogZoom - startLogZoom) * zoomT)
            try? await Task.sleep(nanoseconds: 16_000_000)  // ~60 fps
        }

        center = targetCenter
        zoomScale = targetZoom
        _frameZoom = targetZoom
    }

    private static func easeInOut(_ t: Double) -> Double {
        let t = min(1, max(0, t))
        return t * t * t * (t * (t * 6 - 15) + 10)
    }

    private func interpolate(from start: Coordinate, to end: Coordinate, progress: Double) -> Coordinate {
        Coordinate(
            latitude: start.latitude + (end.latitude - start.latitude) * progress,
            longitude: interpolateLongitude(from: start.longitude, to: end.longitude, progress: progress)
        )
    }

    func interpolateLongitude(from start: Double, to end: Double, progress: Double) -> Double {
        var delta = end - start
        if delta > 180.0 {
            delta -= 360.0
        } else if delta < -180.0 {
            delta += 360.0
        }
        return normalizeLongitude(start + delta * progress)
    }

    private func normalizeLongitude(_ longitude: Double) -> Double {
        let shifted = (longitude + 180.0).truncatingRemainder(dividingBy: 360.0)
        let positive = shifted >= 0 ? shifted : shifted + 360.0
        let normalized = positive - 180.0
        return normalized == -180.0 && longitude > 0 ? 180.0 : normalized
    }

    // MARK: - Gesture support

    /// Translates the camera by a screen-space delta (e.g. from a `DragGesture` onChange).
    func applyPan(delta: CGSize) {
        var world = MapProjection.worldPoint(for: center)
        world.x -= delta.width / zoomScale
        world.y -= delta.height / zoomScale
        center = MapProjection.coordinate(for: world)
    }

    /// Zooms by `scale` factor while keeping the given viewport-space anchor point
    /// fixed at the same geographic coordinate (standard pinch-to-zoom behavior).
    func applyZoom(scale: Double, anchor: CGPoint) {
        let anchorWorld = MapProjection.worldPoint(for: unproject(anchor))
        zoomScale = min(maxZoomScale, max(minZoomScale, zoomScale * scale))
        let viewportCenter = CGPoint(x: viewportSize.width / 2.0, y: viewportSize.height / 2.0)
        let newCenterWorld = CGPoint(
            x: anchorWorld.x - (anchor.x - viewportCenter.x) / zoomScale,
            y: anchorWorld.y - (anchor.y - viewportCenter.y) / zoomScale
        )
        center = MapProjection.coordinate(for: newCenterWorld)
    }

    /// Animates a zoom-in by `factor` that keeps `anchor` fixed on screen (double-tap).
    /// Each frame applies an incremental `applyZoom`, so it composes with a simultaneous
    /// pan and respects the same zoom bounds. Ignored while a scripted move is running
    /// (and abandoned if one starts) so two animation loops never fight over the camera.
    func zoomIn(at anchor: CGPoint, factor: Double = 2.0, duration: Double = 0.3) async {
        guard scriptedMoveCount == 0, !isTapZooming else { return }
        isTapZooming = true
        defer { isTapZooming = false }

        let startLogZoom = log(zoomScale)
        let targetLogZoom = log(zoomScale * factor)
        var appliedZoom = zoomScale
        let startDate = Date()

        while scriptedMoveCount == 0 {
            let elapsed = Date().timeIntervalSince(startDate)
            let t = Self.easeInOut(min(elapsed / duration, 1.0))
            let stepZoom = exp(startLogZoom + (targetLogZoom - startLogZoom) * t)
            applyZoom(scale: stepZoom / appliedZoom, anchor: anchor)
            appliedZoom = stepZoom
            guard elapsed < duration else { break }
            try? await Task.sleep(nanoseconds: 16_000_000)  // ~60 fps
        }
    }

    /// Number of scripted camera moves (`travelTo` / `animateTo`) currently running.
    @ObservationIgnored private var scriptedMoveCount = 0
    @ObservationIgnored private var isTapZooming = false

    // MARK: - Zoom bounds

    /// Keeps one world width wider than the viewport. Course overlays draw at the longitude
    /// copy nearest the camera center, and that copy switches when the center passes 180°
    /// from a place; with the world wider than the screen, the switch always happens
    /// off screen instead of making a country jump across the map.
    private var worldWidthFloor: Double { viewportSize.width > 0 ? viewportSize.width * 1.25 : 500.0 }

    /// Course-derived manual zoom-out floor, set at course load to a little below the
    /// course overview so players can't pinch out into empty ocean. Applies to gestures
    /// only, so a previous course's floor never clamps the next course's opening frame.
    var minContentZoom: Double = 0

    private var minZoomScale: Double { max(worldWidthFloor, minContentZoom) }

    // Tracks the zoom scale from the last programmatic framing so gesture zoom-in
    // can reach back to wherever the camera was scripted to go (e.g. Vatican at ~350 000).
    // Resets each time travelTo/animateTo/frame completes.
    private var _frameZoom: Double = 20_000.0

    /// Course-derived manual zoom-in ceiling, independent of the last scripted frame.
    /// Set at course load to the tightest framing the course uses (see
    /// `GameStore.contentZoomCeiling`) so a player can still zoom in to inspect a dense
    /// course after completion, when `_frameZoom` has relaxed to the wide overview.
    var maxContentZoom: Double = 20_000.0

    private var maxZoomScale: Double { max(maxContentZoom, _frameZoom * 1.5) }
}
