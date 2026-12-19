import CoreGraphics
import Foundation
import Observation

@Observable final class CameraState {
    var center: Coordinate
    /// Screen points per world width (the [0, 1] Web Mercator range). About 2,800 fits western
    /// Europe on a 390pt-wide phone.
    var zoomScale: Double
    var viewportSize: CGSize
    /// Points taken by a panel at the bottom of the viewport, which framing keeps clear; 0 when
    /// there's none.
    var panelHeight: CGFloat
    /// 0...1 reveal of the newest trail segment during a flight; 1 when idle.
    var trailRevealProgress: Double = 1.0
    /// Nil hides the plane.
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

    func project(_ coordinate: Coordinate) -> CGPoint {
        let world = MapProjection.worldPoint(for: coordinate)
        let centerWorld = MapProjection.worldPoint(for: center)
        return CGPoint(
            x: viewportSize.width / 2.0 + (world.x - centerWorld.x) * zoomScale,
            y: viewportSize.height / 2.0 + (world.y - centerWorld.y) * zoomScale
        )
    }

    /// Uses the longitude copy nearest the camera centre, so overlays cross the antimeridian
    /// continuously.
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

    /// For longitudes deliberately outside -180...180, e.g. a route already unwrapped to one copy.
    func projectUnwrapped(_ coordinate: Coordinate) -> CGPoint {
        let x = (coordinate.longitude + 180.0) / 360.0
        let worldY = MapProjection.worldPoint(for: coordinate).y
        let centerWorld = MapProjection.worldPoint(for: center)
        return CGPoint(
            x: viewportSize.width / 2.0 + (x - centerWorld.x) * zoomScale,
            y: viewportSize.height / 2.0 + (worldY - centerWorld.y) * zoomScale
        )
    }

    func unproject(_ screenPoint: CGPoint) -> Coordinate {
        let centerWorld = MapProjection.worldPoint(for: center)
        let worldX = centerWorld.x + (screenPoint.x - viewportSize.width / 2.0) / zoomScale
        let worldY = centerWorld.y + (screenPoint.y - viewportSize.height / 2.0) / zoomScale
        return MapProjection.coordinate(for: CGPoint(x: worldX, y: worldY))
    }

    // MARK: - Framing

    /// Points. Keep it above what any iPhone framing reaches in normal play (about 310pt wide,
    /// 500pt tall in portrait), or iPhone framing changes too.
    static let maxFramedPlaceSize: CGFloat = 540

    /// `maxPlaceSize` caps the zoom so the bbox's longest side spans at most that many points.
    /// Returns the current values when the viewport or bbox has zero area, so it's safe to call
    /// before layout.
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

    func frame(_ bbox: BoundingBox, paddingFraction: Double = 0.15) {
        let (newCenter, newScale) = frameParameters(for: bbox, paddingFraction: paddingFraction)
        center = newCenter
        zoomScale = newScale
        _frameZoom = newScale
    }

    /// Drives `trailRevealProgress` from 0 to 1 in step with the flight.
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

    /// `duration` is in seconds. Canvas doesn't take part in SwiftUI animations, so this steps
    /// `center` and `zoomScale` itself at about 60 fps.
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
            try? await Task.sleep(nanoseconds: 16_000_000)
        }
        center = targetCenter
        zoomScale = targetZoom
        _frameZoom = targetZoom
    }

    /// When arriving at a much tighter frame, the pan leads the zoom, so the camera doesn't zoom in
    /// through unrelated terrain between a large place and a tiny neighbour.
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

    /// One eased progress drives the whole hop: the camera pans throughout while the zoom follows
    /// a single arc out to the union framing at the midpoint. Separate pull-back, pan and zoom-in
    /// phases (replaced) visibly halted at each boundary.
    private func animateDistantHop(
        startCenter: Coordinate,
        endCenter: Coordinate,
        logStart: Double,
        logUnion: Double,
        logEnd: Double
    ) async {
        let duration = 2.8 * animationScale
        // How far below the straight-line zoom path the camera dips, so mid-flight frames the union.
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
            trailRevealProgress = p
            travelPlaneProgress = p
            try? await Task.sleep(nanoseconds: 16_000_000)
        }
    }

    /// Pans at overview zoom first, then zooms in once the target is centred, so distant starts
    /// (e.g. Hawaii in US States) don't zoom into empty ocean.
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
            try? await Task.sleep(nanoseconds: 16_000_000)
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

    func applyPan(delta: CGSize) {
        var world = MapProjection.worldPoint(for: center)
        world.x -= delta.width / zoomScale
        world.y -= delta.height / zoomScale
        center = MapProjection.coordinate(for: world)
    }

    /// Keeps `anchor` over the same coordinate.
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

    /// Ignored while a scripted move is running, and abandoned if one starts, so two animation
    /// loops never fight over the camera.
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
            try? await Task.sleep(nanoseconds: 16_000_000)
        }
    }

    /// Number of scripted camera moves (`travelTo` / `animateTo`) currently running.
    @ObservationIgnored private var scriptedMoveCount = 0
    @ObservationIgnored private var isTapZooming = false

    // MARK: - Zoom bounds

    /// Keeps the world wider than the viewport. Course overlays draw at the longitude copy nearest
    /// the camera centre, and that copy switches when the centre passes 180° from a place; with
    /// the world wider than the screen, the switch happens off screen instead of a country
    /// jumping across the map.
    private var worldWidthFloor: Double { viewportSize.width > 0 ? viewportSize.width * 1.25 : 500.0 }

    /// Gestures only, so one course's floor never clamps the next course's opening frame.
    var minContentZoom: Double = 0

    private var minZoomScale: Double { max(worldWidthFloor, minContentZoom) }

    // The last scripted framing's zoom, so gesture zoom can reach back to it (e.g. Vatican at
    // ~350,000). Reset by each scripted move.
    private var _frameZoom: Double = 20_000.0

    /// Independent of `_frameZoom`, so players can still zoom into a dense course after it
    /// finishes, when `_frameZoom` has relaxed to the wide overview.
    var maxContentZoom: Double = 20_000.0

    private var maxZoomScale: Double { max(maxContentZoom, _frameZoom * 1.5) }
}
