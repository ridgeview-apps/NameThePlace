import SwiftUI

/// Controls which pulse effect is shown on the current-question place.
/// - `country`: the polygon breathes (use for "Name the country" questions).
/// - `capital`: the marker ring ripples (use for "Name the capital" questions).
/// - `none`: no pulse (during travel or when no question is active).
enum MapPulseStyle { case country, capital, none }

/// Controls which glyph rides the trail tip during node-to-node travel.
/// Both glyphs are top-down silhouettes, so they stay correct when rotated to the heading.
/// - `airplane`: country-scale courses, where hops cross continents.
/// - `arrow`: subnational courses (states, provinces, counties), where a plane feels oversized.
enum TravelMarkerStyle {
    case airplane, arrow

    var systemName: String {
        switch self {
        case .airplane: "airplane"
        case .arrow: "location.north.fill"
        }
    }

    /// Rotation that makes the glyph point east at a heading of zero, matching `atan2`.
    var headingOffset: Angle {
        switch self {
        case .airplane: .zero
        case .arrow: .degrees(90)
        }
    }

    var pointSize: CGFloat {
        switch self {
        case .airplane: 20
        case .arrow: 16
        }
    }
}

/// A committed answer surfaced to the map for the duration of the feedback window,
/// used to drive the animated tick badge at the answered place.
struct AnswerFeedback: Equatable {
    let placeId: String
    let coordinate: Coordinate
    let isCorrect: Bool
}

/// The just-answered place's label, shown enlarged and shrinking back to normal size as the
/// camera leaves. `GameStore` sets the phase; `MapView` works out the per-frame scale.
struct ArrivalLabel: Equatable {
    enum Phase: Equatable {
        /// Answer feedback is showing: full size.
        case held
        /// Flying to the next place: shrinks with the camera's flight progress.
        case followsFlight
        /// The last answer, which has no flight to the next place: shrinks after this pause,
        /// measured from the answer.
        case shrinksAfter(Duration)
    }

    let placeId: String
    let phase: Phase

    static let maxScale = 2.0

    /// Full size as the flight departs, normal size as it lands.
    static func scale(flightProgress: Double) -> Double {
        let progress = min(1.0, max(0.0, flightProgress))
        return maxScale - (maxScale - 1.0) * progress
    }

    /// Caps `scale` so a label `labelWidth` wide at normal size still fits in `availableWidth`
    /// (e.g. "Washington D.C., United States of America"). Never goes below normal size.
    static func cappedScale(_ scale: Double, labelWidth: CGFloat, availableWidth: CGFloat) -> Double {
        guard labelWidth > 0 else { return scale }
        return max(1.0, min(scale, availableWidth / labelWidth))
    }

    /// Where a label of `size` sits when its pin-side edge is at `anchor`, e.g. a label to the
    /// right of the pin starts at `anchor` and is centred on it vertically.
    static func frame(size: CGSize, direction: LabelDirection, anchor: CGPoint) -> CGRect {
        let origin =
            switch direction {
            case .right: CGPoint(x: anchor.x, y: anchor.y - size.height / 2)
            case .left: CGPoint(x: anchor.x - size.width, y: anchor.y - size.height / 2)
            case .below: CGPoint(x: anchor.x - size.width / 2, y: anchor.y)
            case .above: CGPoint(x: anchor.x - size.width / 2, y: anchor.y - size.height)
            }
        return CGRect(origin: origin, size: size)
    }

    /// How far to move the enlarged label (`frame`) so it stays inside `bounds`, e.g. Dublin's
    /// label near the right edge moves left rather than spilling off screen. It's never moved
    /// further in than the normal-size label (`normalFrame`) already is: that one is drawn by the
    /// Canvas, so the enlarged label then hands back to it without a jump.
    static func inwardShift(for frame: CGRect, normalFrame: CGRect, within bounds: CGRect) -> CGSize {
        let allowed = bounds.union(normalFrame)
        return CGSize(
            width: shift(frame.minX, frame.maxX, into: allowed.minX, allowed.maxX),
            height: shift(frame.minY, frame.maxY, into: allowed.minY, allowed.maxY)
        )
    }

    /// The move along one axis that brings `low...high` inside `minimum...maximum`, keeping the
    /// low edge in when it can't fit.
    private static func shift(_ low: CGFloat, _ high: CGFloat, into minimum: CGFloat, _ maximum: CGFloat) -> CGFloat {
        if low < minimum { return minimum - low }
        if high > maximum { return max(maximum - high, minimum - low) }
        return 0
    }
}

struct MapView: View {
    let places: [Place]
    let visualStates: [String: PlaceVisualState]
    /// Ordered centroids from the first visited node to the current one, used to draw the route trail.
    let trailCoordinates: [Coordinate]
    /// World-scale context layer rendered under course countries for geographic orientation.
    let backgroundPlaces: [Place]
    /// Inland-water polygons drawn over land and course fills so lakes read as water.
    let lakePlaces: [Place]
    /// Optional internal border lines (each an ordered coordinate path), drawn as a
    /// dashed line over the course fills. Empty for courses without a border overlay.
    var borderPaths: [[Coordinate]] = []
    var camera: CameraState
    var pulseStyle: MapPulseStyle
    var travelMarker: TravelMarkerStyle
    var showContextLabels: Bool
    /// The just-committed answer, present only during the `.answered` feedback window.
    /// Drives the animated tick badge and suppresses the static current-place marker.
    var answerFeedback: AnswerFeedback?
    /// The just-answered place's enlarged label. Drawn by an overlay instead of the Canvas.
    var arrivalLabel: ArrivalLabel?
    /// The active colour palette for every map layer.
    var theme: MapTheme

    @State private var lastDragTranslation: CGSize = .zero
    @State private var lastMagnification: CGFloat = 1.0

    var body: some View {
        // Canvas rendering closures execute outside the @Observable tracking window,
        // so we read the camera properties here to register re-render dependencies.
        let _ = camera.center
        let _ = camera.zoomScale
        let _ = camera.trailRevealProgress
        let _ = camera.travelPlaneProgress
        let routeProjection = makeRouteProjectionContext()

        GeometryReader { geo in
            Canvas { context, size in
                // Build each visible polygon's projected path once per frame, then share it
                // across the halo, fill, and stroke passes. Rebuilding paths per pass reprojects
                // every vertex (a log/tan each) redundantly and is a per-frame jitter source.
                let viewport = visibleViewport(size: size)
                let canonicalSeam = canonicalSeamOffset(viewport: viewport)
                let backgroundPaths = preparedBackgroundPaths(viewport: viewport, seamOffset: canonicalSeam)
                let coursePaths = preparedCoursePaths(viewport: viewport, routeProjection: routeProjection)
                drawOcean(context: context, size: size)
                drawCoastlineHalo(
                    context: context,
                    backgroundPaths: backgroundPaths,
                    coursePaths: coursePaths
                )
                drawBackground(context: context, paths: backgroundPaths)
                drawPlaces(context: context, prepared: coursePaths)
                drawLakes(context: context, viewport: viewport, seamOffset: canonicalSeam)
                drawBorder(context: context, routeProjection: routeProjection)
                drawTrail(context: context, routeProjection: routeProjection)
                drawVisitedIcons(context: context, routeProjection: routeProjection)
                drawVisitedLabels(context: context, routeProjection: routeProjection)
                if showContextLabels {
                    drawContextLabels(context: context, routeProjection: routeProjection)
                }
            }.gesture(dragGesture).simultaneousGesture(magnifyGesture).simultaneousGesture(doubleTapZoomGesture).onAppear {
                camera.viewportSize = geo.size
            }
            .onChange(of: geo.size) { _, size in camera.viewportSize = size }
            .overlay {
                // Country pulse: separate canvas so the main canvas isn't forced to 60 fps when idle.
                // Keyed by place id so each country gets a fresh glow whose fade-in clock is captured
                // at creation — no reliance on onAppear/onChange, which missed the first cold start.
                if let place = currentPlace, pulseStyle == .country {
                    CountryGlow(
                        paths: countryGlowPaths(for: place, routeProjection: routeProjection),
                        clipPaths: lakeClipPaths(for: place, routeProjection: routeProjection),
                        color: theme.accent
                    )
                    .id(place.id)
                    .allowsHitTesting(false)
                }
            }.overlay {
                // Below the travel marker and the answer badge, so both stay on top of it.
                if let arrivalLabel, let place = places.first(where: { $0.id == arrivalLabel.placeId }) {
                    ArrivalLabelMarker(
                        text: Self.visitedLabelText(for: place),
                        direction: place.labelDirection,
                        point: projectRouteCopy(place.pinCoordinate, routeProjection: routeProjection),
                        phase: arrivalLabel.phase,
                        flightProgress: camera.trailRevealProgress,
                        bounds: CGRect(origin: .zero, size: camera.viewportSize).insetBy(dx: 16, dy: 16),
                        pillColor: theme.labelPill,
                        textColor: theme.labelText
                    )
                    .id(place.id)
                    .allowsHitTesting(false)
                }
            }.overlay {
                TravelPlane(
                    camera: camera,
                    trailCoordinates: trailCoordinates,
                    progress: camera.travelPlaneProgress,
                    routeProjection: routeProjection,
                    marker: travelMarker
                )
                .allowsHitTesting(false)
            }.overlay {
                // Hidden while an answer is being shown so the animated tick badge owns the spot.
                if let centroid = trailCoordinates.last, answerFeedback == nil {
                    CurrentPlaceMarker(
                        camera: camera,
                        centroid: centroid,
                        ringPulses: pulseStyle == .capital,
                        accent: theme.accent,
                        routeProjection: routeProjection
                    ).id(
                        "\(centroid.latitude),\(centroid.longitude)"
                    )
                    .allowsHitTesting(false)
                }
            }.overlay {
                if let feedback = answerFeedback {
                    AnswerFeedbackMarker(
                        camera: camera,
                        feedback: feedback,
                        correctColor: theme.correctBadge,
                        missedColor: theme.missedBadge,
                        routeProjection: routeProjection
                    )
                    .id(feedback.placeId)
                    .allowsHitTesting(false)
                }
            }
        }.ignoresSafeArea()
    }

    // MARK: - Drawing

    private func drawOcean(context: GraphicsContext, size: CGSize) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(theme.ocean))
    }

    /// Draws a soft, lighter ring beneath every landmass so coastlines read with a little
    /// cartographic depth against the sea. Rendered before all land fills, so only the half
    /// of each stroke that spills into the ocean survives — interior and shared course
    /// borders are painted over by the fills above, keeping the halo on true coastlines only.
    private func drawCoastlineHalo(
        context: GraphicsContext,
        backgroundPaths: [PreparedPath],
        coursePaths: [PreparedPolygon]
    ) {
        // A single wide, translucent, round-joined stroke rather than a blurred layer: the
        // blur filter composited a full-screen layer every frame and made panning jitter.
        // Drawn under all land fills (world-land context and course countries alike), so only
        // the soft ocean-side edge survives — interior/shared course borders get painted over.
        let stroke = StrokeStyle(lineWidth: theme.haloWidth, lineCap: .round, lineJoin: .round)
        for prepared in backgroundPaths {
            Self.forEachCopy(at: prepared.offsets, in: context) { copy in
                copy.stroke(prepared.path, with: .color(theme.haloColor), style: stroke)
            }
        }
        for prepared in coursePaths {
            Self.forEachCopy(at: prepared.offsets, in: context) { copy in
                copy.stroke(prepared.path, with: .color(theme.haloColor), style: stroke)
            }
        }
    }

    /// A world-land polygon's projected path and the horizontal offsets it is drawn at.
    private struct PreparedPath {
        let path: Path
        let offsets: [CGFloat]
    }

    /// A course polygon's projected path paired with the visual state that colours it,
    /// prepared once per frame so the halo and fill/stroke passes can share the geometry.
    private struct PreparedPolygon {
        let path: Path
        let offsets: [CGFloat]
        let state: PlaceVisualState
    }

    /// Draws a path built once at its own world copy again at each offset, so the copy past
    /// ±180° reuses it: translate (not `Path.offsetBy` or reprojection), which copies nothing.
    private static func forEachCopy(
        at offsets: [CGFloat],
        in context: GraphicsContext,
        draw: (GraphicsContext) -> Void
    ) {
        for offset in offsets {
            var copy = context
            if offset != 0 {
                copy.translateBy(x: offset, y: 0)
            }
            draw(copy)
        }
    }

    /// Projected paths for every on-screen world-land polygon, built once per frame.
    private func preparedBackgroundPaths(viewport: CGRect, seamOffset: CGFloat?) -> [PreparedPath] {
        var paths: [PreparedPath] = []
        for place in backgroundPlaces {
            let offsets = copyOffsets(of: place.bbox, viewport: viewport, seamOffset: seamOffset, project: camera.project)
            guard !offsets.isEmpty else { continue }
            for polygon in place.geometry.polygons(forZoomScale: camera.zoomScale) {
                paths.append(PreparedPath(path: makePath(for: polygon, useNearestCopy: false), offsets: offsets))
            }
        }
        return paths
    }

    /// Projected paths (with their visual state) for every on-screen course polygon,
    /// built once per frame in the route projection used by `drawPlaces`.
    private func preparedCoursePaths(
        viewport: CGRect,
        routeProjection: RouteProjectionContext?
    ) -> [PreparedPolygon] {
        let seamOffset = courseSeamOffset(viewport: viewport, routeProjection: routeProjection)
        var prepared: [PreparedPolygon] = []
        for place in places {
            let offsets = copyOffsets(of: place.bbox, viewport: viewport, seamOffset: seamOffset) {
                projectRouteCopy($0, routeProjection: routeProjection)
            }
            guard !offsets.isEmpty else { continue }
            let state = visualStates[place.id] ?? .neutral
            for polygon in place.geometry.polygons(forZoomScale: camera.zoomScale) {
                let path = makePath(
                    for: polygon,
                    useNearestCopy: true,
                    routeProjection: routeProjection
                )
                prepared.append(PreparedPolygon(path: path, offsets: offsets, state: state))
            }
        }
        return prepared
    }

    private func drawBackground(context: GraphicsContext, paths: [PreparedPath]) {
        for prepared in paths {
            Self.forEachCopy(at: prepared.offsets, in: context) { copy in
                copy.fill(
                    prepared.path,
                    with: .color(theme.backgroundFill),
                    style: FillStyle(eoFill: true)
                )
                copy.stroke(
                    prepared.path,
                    with: .color(theme.backgroundStroke),
                    style: StrokeStyle(lineWidth: 0.3)
                )
            }
        }
    }

    private func drawLakes(context: GraphicsContext, viewport: CGRect, seamOffset: CGFloat?) {
        // Filled in ocean colour on top of land and course fills so lakes punch
        // through as water, including where they straddle course borders.
        //
        // This runs on every frame of the flight animation (the whole Canvas
        // re-renders as the camera moves), so off-screen lakes are culled by
        // their bounding box before any path is built — during a hop only a
        // handful are on screen.
        for lake in lakePlaces {
            let offsets = copyOffsets(of: lake.bbox, viewport: viewport, seamOffset: seamOffset, project: camera.project)
            guard !offsets.isEmpty else { continue }
            for polygon in lake.geometry.polygons(forZoomScale: camera.zoomScale) {
                let path = makePath(for: polygon, useNearestCopy: false)
                Self.forEachCopy(at: offsets, in: context) { copy in
                    copy.fill(path, with: .color(theme.lake), style: FillStyle(eoFill: true))
                }
            }
        }
    }

    /// The extra world copy world-land and lakes need when the viewport passes ±180°.
    private func canonicalSeamOffset(viewport: CGRect) -> CGFloat? {
        WorldCopies.seamOffset(
            copyMinX: camera.projectUnwrapped(Coordinate(latitude: 0, longitude: -180)).x,
            copyMaxX: camera.projectUnwrapped(Coordinate(latitude: 0, longitude: 180)).x,
            viewport: viewport,
            worldWidth: camera.zoomScale
        )
    }

    /// The extra world copy course places need when the viewport passes the edge of the route
    /// copy, half a world from the route's centre. Without a route, course places follow the
    /// camera, so they never need one.
    private func courseSeamOffset(viewport: CGRect, routeProjection: RouteProjectionContext?) -> CGFloat? {
        guard let routeProjection else { return nil }
        let middle = routeProjection.reference + routeProjection.shift
        return WorldCopies.seamOffset(
            copyMinX: camera.projectUnwrapped(Coordinate(latitude: 0, longitude: middle - 180)).x,
            copyMaxX: camera.projectUnwrapped(Coordinate(latitude: 0, longitude: middle + 180)).x,
            viewport: viewport,
            worldWidth: camera.zoomScale
        )
    }

    /// The horizontal offsets to draw a place at, or none when it's off screen, used to cull
    /// polygons before their paths are built each frame. `project` must be the projection
    /// its paths are built with.
    private func copyOffsets(
        of bbox: BoundingBox,
        viewport: CGRect,
        seamOffset: CGFloat?,
        project: (Coordinate) -> CGPoint
    ) -> [CGFloat] {
        // Boxes that span the antimeridian can't be reduced to one screen rect, so
        // never cull them — always draw. Two forms occur: the flagged case
        // (maxLongitude < minLongitude, e.g. Fiji) and the unflagged case where naive
        // min/max longitudes wrap the box almost all the way round the globe (Alaska's
        // Aleutians give a ~359°-wide box that is NOT flagged as crossing). A span over
        // 180° catches both, and any genuine >180° landmass is safe to always draw.
        let spansAntimeridian = bbox.crossesAntimeridian || bbox.longitudeSpan > 180
        return WorldCopies.offsets(
            for: spansAntimeridian ? nil : projectedBounds(of: bbox, project: project),
            viewport: viewport,
            seamOffset: seamOffset
        )
    }

    private func projectedBounds(of bbox: BoundingBox, project: (Coordinate) -> CGPoint) -> CGRect {
        let corners = [
            Coordinate(latitude: bbox.minLatitude, longitude: bbox.minLongitude),
            Coordinate(latitude: bbox.minLatitude, longitude: bbox.maxLongitude),
            Coordinate(latitude: bbox.maxLatitude, longitude: bbox.minLongitude),
            Coordinate(latitude: bbox.maxLatitude, longitude: bbox.maxLongitude)
        ]
        var minX = CGFloat.greatestFiniteMagnitude
        var minY = CGFloat.greatestFiniteMagnitude
        var maxX = -CGFloat.greatestFiniteMagnitude
        var maxY = -CGFloat.greatestFiniteMagnitude
        for corner in corners {
            let point = project(corner)
            minX = min(minX, point.x)
            minY = min(minY, point.y)
            maxX = max(maxX, point.x)
            maxY = max(maxY, point.y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// The visible canvas rect, expanded slightly so polygons straddling the edge
    /// (and their strokes) are never culled a frame early.
    private func visibleViewport(size: CGSize) -> CGRect {
        CGRect(origin: .zero, size: size).insetBy(dx: -40, dy: -40)
    }

    private func drawPlaces(context: GraphicsContext, prepared: [PreparedPolygon]) {
        for polygon in prepared {
            Self.forEachCopy(at: polygon.offsets, in: context) { copy in
                copy.fill(
                    polygon.path,
                    with: .color(theme.fill(for: polygon.state)),
                    style: FillStyle(eoFill: true)
                )
                copy.stroke(
                    polygon.path,
                    with: .color(theme.stroke(for: polygon.state)),
                    style: StrokeStyle(lineWidth: theme.strokeWidth(for: polygon.state))
                )
            }
        }
    }

    private func makePath(
        for polygon: Polygon,
        useNearestCopy: Bool = false,
        routeProjection: RouteProjectionContext? = nil
    ) -> Path {
        var path = Path()
        addRing(
            polygon.exterior,
            to: &path,
            useNearestCopy: useNearestCopy,
            routeProjection: routeProjection
        )
        for hole in polygon.holes {
            addRing(
                hole,
                to: &path,
                useNearestCopy: useNearestCopy,
                routeProjection: routeProjection
            )
        }
        return path
    }

    private func addRing(
        _ ring: Ring,
        to path: inout Path,
        useNearestCopy: Bool,
        routeProjection: RouteProjectionContext?
    ) {
        guard let first = ring.first else { return }
        path.move(to: project(first, useNearestCopy: useNearestCopy, routeProjection: routeProjection))
        var prev = first
        for coord in ring.dropFirst() {
            // A longitude jump > 180° means this edge crosses the antimeridian.
            // Move rather than draw to avoid a diagonal line across the entire projection.
            if !useNearestCopy && abs(coord.longitude - prev.longitude) > 180 {
                path.move(
                    to: project(coord, useNearestCopy: useNearestCopy, routeProjection: routeProjection)
                )
            } else {
                path.addLine(
                    to: project(coord, useNearestCopy: useNearestCopy, routeProjection: routeProjection)
                )
            }
            prev = coord
        }
        path.closeSubpath()
    }

    private func project(
        _ coordinate: Coordinate,
        useNearestCopy: Bool,
        routeProjection: RouteProjectionContext?
    ) -> CGPoint {
        useNearestCopy ? projectRouteCopy(coordinate, routeProjection: routeProjection) : camera.project(coordinate)
    }

    private func projectRouteCopy(
        _ coordinate: Coordinate,
        routeProjection: RouteProjectionContext?
    ) -> CGPoint {
        guard let routeProjection else {
            return camera.projectNearestCopy(coordinate)
        }
        var longitude = coordinate.longitude
        while longitude - routeProjection.reference > 180 {
            longitude -= 360
        }
        while routeProjection.reference - longitude > 180 {
            longitude += 360
        }
        longitude += routeProjection.shift
        return camera.projectUnwrapped(Coordinate(latitude: coordinate.latitude, longitude: longitude))
    }

    private func makeRouteProjectionContext() -> RouteProjectionContext? {
        let longitudes = unwrappedRouteLongitudes()
        guard let minLongitude = longitudes.min(), let maxLongitude = longitudes.max() else {
            return nil
        }
        let reference = (minLongitude + maxLongitude) / 2.0
        let shift = round((camera.center.longitude - reference) / 360.0) * 360.0
        return RouteProjectionContext(reference: reference, shift: shift)
    }

    private func unwrappedRouteLongitudes() -> [Double] {
        guard let first = trailCoordinates.first else { return [] }
        var longitudes = [first.longitude]
        for coordinate in trailCoordinates.dropFirst() {
            var longitude = coordinate.longitude
            let previous = longitudes[longitudes.count - 1]
            while longitude - previous > 180 {
                longitude -= 360
            }
            while previous - longitude > 180 {
                longitude += 360
            }
            longitudes.append(longitude)
        }
        return longitudes
    }

    /// Draws the internal border overlay (e.g. ROI/NI) as a dashed line over the course
    /// fills, projected in the same route context as the counties so it sits on their
    /// shared edge. Static geometry — no LOD tiers or culling (the course keeps it on screen).
    private func drawBorder(context: GraphicsContext, routeProjection: RouteProjectionContext?) {
        guard !borderPaths.isEmpty else { return }
        var path = Path()
        for line in borderPaths {
            guard let first = line.first else { continue }
            path.move(to: projectRouteCopy(first, routeProjection: routeProjection))
            for coord in line.dropFirst() {
                path.addLine(to: projectRouteCopy(coord, routeProjection: routeProjection))
            }
        }
        context.stroke(
            path,
            with: .color(theme.border),
            style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round, dash: [4, 3])
        )
    }

    private func drawTrail(context: GraphicsContext, routeProjection: RouteProjectionContext?) {
        guard trailCoordinates.count >= 2 else { return }
        var path = Path()
        let steps = 20
        let lastSegmentStart = trailCoordinates.count - 2

        for i in 0..<(trailCoordinates.count - 1) {
            let from = trailCoordinates[i]
            let rawTo = trailCoordinates[i + 1]
            // Reveal the last segment progressively; all prior segments are fully drawn.
            let progress = i == lastSegmentStart ? camera.trailRevealProgress : 1.0
            guard progress > 0 else { continue }
            let to = Coordinate(
                latitude: from.latitude + (rawTo.latitude - from.latitude) * progress,
                longitude: camera.interpolateLongitude(
                    from: from.longitude,
                    to: rawTo.longitude,
                    progress: progress
                )
            )
            if i == 0 { path.move(to: projectRouteCopy(from, routeProjection: routeProjection)) }
            for step in 1...steps {
                let t = Double(step) / Double(steps)
                let coord = Coordinate(
                    latitude: from.latitude + (to.latitude - from.latitude) * t,
                    longitude: camera.interpolateLongitude(
                        from: from.longitude,
                        to: to.longitude,
                        progress: t
                    )
                )
                path.addLine(to: projectRouteCopy(coord, routeProjection: routeProjection))
            }
        }
        context.stroke(
            path,
            with: .color(theme.trail),
            style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [5, 7])
        )
    }

    private var currentPlace: Place? { places.first { visualStates[$0.id] == .current } }

    /// Projected screen-space paths for the current country's polygons, stroked as a glow by
    /// `CountryGlow`. Rebuilt each MapView render so the glow follows camera pan/zoom.
    private func countryGlowPaths(
        for place: Place,
        routeProjection: RouteProjectionContext?
    ) -> [Path] {
        place.geometry.polygons(forZoomScale: camera.zoomScale).map { polygon in
            makePath(for: polygon, useNearestCopy: true, routeProjection: routeProjection)
        }
    }

    /// Projected paths for lakes overlapping `place`, used to clip its glow so the outline is
    /// occluded by inland water. Built in the same projection as `countryGlowPaths` so the two
    /// align, and culled to lakes whose bounding box meets the country's — typically none or a
    /// handful (e.g. the Great Lakes around Michigan).
    private func lakeClipPaths(
        for place: Place,
        routeProjection: RouteProjectionContext?
    ) -> [Path] {
        lakePlaces.compactMap { lake in
            guard bboxesIntersect(place.bbox, lake.bbox) else { return nil }
            var path = Path()
            for polygon in lake.geometry.polygons(forZoomScale: camera.zoomScale) {
                path.addPath(makePath(for: polygon, useNearestCopy: true, routeProjection: routeProjection))
            }
            return path.isEmpty ? nil : path
        }
    }

    /// Whether two geographic bounding boxes overlap. Antimeridian-crossing boxes are treated as
    /// always overlapping (a conservative include) since the courses that reach them are rare and
    /// an extra clip path is harmless.
    private func bboxesIntersect(_ a: BoundingBox, _ b: BoundingBox) -> Bool {
        if a.maxLatitude < b.minLatitude || b.maxLatitude < a.minLatitude { return false }
        if a.crossesAntimeridian || b.crossesAntimeridian { return true }
        return a.minLongitude <= b.maxLongitude && b.minLongitude <= a.maxLongitude
    }

    private func drawVisitedIcons(context: GraphicsContext, routeProjection: RouteProjectionContext?) {
        for place in places {
            // The just-answered badge is drawn by the animated overlay instead.
            if place.id == answerFeedback?.placeId { continue }
            let state = visualStates[place.id] ?? .neutral
            guard let symbolName = state.iconSymbol, let badgeColor = theme.badgeColor(for: state)
            else { continue }
            let point = projectRouteCopy(place.pinCoordinate, routeProjection: routeProjection)
            let r: CGFloat = 9
            context.fill(
                Path(
                    ellipseIn: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)
                ),
                with: .color(badgeColor)
            )
            context.draw(
                Text(Image(systemName: symbolName)).font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.white),
                at: point,
                anchor: .center
            )
        }
    }

    /// A visited place's label text, e.g. "🇫🇷 France".
    private static func visitedLabelText(for place: Place) -> String {
        place.flagEmoji.map { "\($0) \(place.visitedLabel)" } ?? place.visitedLabel
    }

    private func drawVisitedLabels(context: GraphicsContext, routeProjection: RouteProjectionContext?) {
        for place in places {
            // The enlarged just-answered label is drawn by its overlay instead.
            if place.id == arrivalLabel?.placeId { continue }
            let state = visualStates[place.id] ?? .neutral
            guard state == .visitedCorrect || state == .visitedMissed else { continue }

            let pinPt = projectRouteCopy(place.pinCoordinate, routeProjection: routeProjection)

            let resolved = context.resolve(
                Text(verbatim: Self.visitedLabelText(for: place))
                    .font(VisitedLabelStyle.font)
                    .foregroundStyle(theme.labelText)
            )
            // Measure with generous max width so long names (e.g. "Washington D.C., United
            // States of America") fit on one line rather than wrapping into a wide pill.
            let textSize = resolved.measure(in: CGSize(width: 280, height: 60))
            let hPad = VisitedLabelStyle.hPad
            let vPad = VisitedLabelStyle.vPad
            let pinR = VisitedLabelStyle.pinRadius
            let gap = VisitedLabelStyle.gap

            let pt: CGPoint
            switch place.labelDirection {
            case .below:
                pt = CGPoint(x: pinPt.x, y: pinPt.y + pinR + gap + textSize.height / 2 + vPad)
            case .above:
                pt = CGPoint(x: pinPt.x, y: pinPt.y - pinR - gap - textSize.height / 2 - vPad)
            case .right:
                pt = CGPoint(x: pinPt.x + pinR + gap + textSize.width / 2 + hPad, y: pinPt.y)
            case .left:
                pt = CGPoint(x: pinPt.x - pinR - gap - textSize.width / 2 - hPad, y: pinPt.y)
            }

            let pillRect = CGRect(
                x: pt.x - textSize.width / 2 - hPad,
                y: pt.y - textSize.height / 2 - vPad,
                width: textSize.width + hPad * 2,
                height: textSize.height + vPad * 2
            )
            context.fill(
                Path(roundedRect: pillRect, cornerRadius: VisitedLabelStyle.cornerRadius),
                with: .color(theme.labelPill)
            )
            // draw(in:) bounds the text to the measured rect, preventing overflow beyond the pill.
            context.draw(
                resolved,
                in: CGRect(
                    x: pt.x - textSize.width / 2,
                    y: pt.y - textSize.height / 2,
                    width: textSize.width,
                    height: textSize.height
                )
            )
        }
    }

    private func drawContextLabels(context: GraphicsContext, routeProjection: RouteProjectionContext?) {
        // The active question pin (capital marker) that context labels must not sit under.
        let pinPt = currentPlace.map {
            projectRouteCopy($0.pinCoordinate, routeProjection: routeProjection)
        }
        for place in places {
            guard visualStates[place.id] == .context else { continue }
            let resolved = context.resolve(
                Text(place.name)
                    .font(ContextLabelStyle.font)
                    .foregroundStyle(theme.labelText)
            )
            let textSize = resolved.measure(in: ContextLabelStyle.maxTextSize)
            let half = CGSize(
                width: textSize.width / 2 + ContextLabelStyle.hPad,
                height: textSize.height / 2 + ContextLabelStyle.vPad
            )
            // A context label is anchored on its place's visual center (labelAnchor). Where
            // that lands on the pulsing question pin (e.g. a capital near the country's
            // centre), nudge it vertically clear — so labelAnchor can stay the true centre
            // for every course rather than being hand-offset per place to dodge the pin.
            let pt = Self.clearingPin(
                projectRouteCopy(place.pinCoordinate, routeProjection: routeProjection),
                half: half,
                pin: pinPt
            )
            let pillRect = CGRect(
                x: pt.x - half.width,
                y: pt.y - half.height,
                width: half.width * 2,
                height: half.height * 2
            )
            context.fill(
                Path(roundedRect: pillRect, cornerRadius: ContextLabelStyle.cornerRadius),
                with: .color(theme.labelPill)
            )
            context.draw(resolved, at: pt, anchor: .center)
        }
    }

    /// Shifts a label centre vertically so its pill clears the question pin when they overlap.
    /// Returns `center` unchanged when the pill is already clear (or there is no pin), so
    /// labels that already sit away from the pin are untouched. `pinClearance` covers the
    /// marker dot plus a small gap (not the faint pulse ring, which may overlap harmlessly).
    static func clearingPin(
        _ center: CGPoint,
        half: CGSize,
        pin: CGPoint?,
        pinClearance: CGFloat = 11
    ) -> CGPoint {
        guard let pin else { return center }
        // Closest point on the pill rect to the pin centre.
        let nearestX = min(max(pin.x, center.x - half.width), center.x + half.width)
        let nearestY = min(max(pin.y, center.y - half.height), center.y + half.height)
        let dx = pin.x - nearestX
        let dy = pin.y - nearestY
        guard dx * dx + dy * dy < pinClearance * pinClearance else { return center }
        // Overlapping: push the pill fully above or below the pin, whichever it already leans.
        let newY =
            center.y >= pin.y
            ? pin.y + pinClearance + half.height
            : pin.y - pinClearance - half.height
        return CGPoint(x: center.x, y: newY)
    }

    // MARK: - Gestures

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0).onChanged { value in
            let delta = CGSize(
                width: value.translation.width - lastDragTranslation.width,
                height: value.translation.height - lastDragTranslation.height
            )
            lastDragTranslation = value.translation
            camera.applyPan(delta: delta)
        }.onEnded { _ in lastDragTranslation = .zero }
    }

    private var magnifyGesture: some Gesture {
        MagnifyGesture().onChanged { value in
            let delta = value.magnification / lastMagnification
            lastMagnification = value.magnification
            camera.applyZoom(scale: Double(delta), anchor: value.startLocation)
        }.onEnded { _ in lastMagnification = 1.0 }
    }

    /// Double-tap zooms in around the tapped point, matching Maps and Photos.
    private var doubleTapZoomGesture: some Gesture {
        SpatialTapGesture(count: 2).onEnded { value in
            Task { await camera.zoomIn(at: value.location) }
        }
    }
}

/// Travel icon (airplane or arrow, per `TravelMarkerStyle`) that rides the tip of the trail
/// segment as it reveals during node-to-node travel.
/// Fades and scales in after departure, then shrinks as it reaches the destination marker.
private struct TravelPlane: View {
    let camera: CameraState
    let trailCoordinates: [Coordinate]
    let progress: Double?
    let routeProjection: RouteProjectionContext?
    let marker: TravelMarkerStyle

    var body: some View {
        if let progress, trailCoordinates.count >= 2, progress >= 0, progress <= 1.0 {
            let from = trailCoordinates[trailCoordinates.count - 2]
            let to = trailCoordinates[trailCoordinates.count - 1]
            let planeCoord = interpolatedCoordinate(from: from, to: to, progress: progress)
            let planePoint = projectRouteCopy(planeCoord)
            let angle = travelAngle(from: from, to: to, progress: progress)
            let opacity = Self.planeOpacity(progress: progress)
            let scale = Self.planeScale(progress: progress)
            Image(systemName: marker.systemName)
                .font(.system(size: marker.pointSize, weight: .medium))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 1)
                .rotationEffect(angle + marker.headingOffset)
                .scaleEffect(scale)
                .opacity(opacity)
                .position(planePoint)
        }
    }

    private static func planeOpacity(progress: Double) -> Double {
        let fadeIn = min(1.0, progress / 0.08)
        return max(0.0, fadeIn)
    }

    private static func planeScale(progress: Double) -> Double {
        let takeoffScale = 0.65 + 0.35 * min(1.0, progress / 0.16)
        guard progress > 0.92 else { return takeoffScale }
        let landingT = min(1.0, (progress - 0.92) / 0.08)
        return takeoffScale + (0.58 - takeoffScale) * landingT
    }

    private func travelAngle(from: Coordinate, to: Coordinate, progress: Double) -> Angle {
        let before = interpolatedCoordinate(from: from, to: to, progress: max(0, progress - 0.01))
        let after = interpolatedCoordinate(from: from, to: to, progress: min(1, progress + 0.01))
        let beforePt = projectRouteCopy(before)
        let afterPt = projectRouteCopy(after)
        return Angle(radians: atan2(afterPt.y - beforePt.y, afterPt.x - beforePt.x))
    }

    private func interpolatedCoordinate(from: Coordinate, to: Coordinate, progress: Double)
        -> Coordinate
    {
        Coordinate(
            latitude: from.latitude + (to.latitude - from.latitude) * progress,
            longitude: camera.interpolateLongitude(
                from: from.longitude,
                to: to.longitude,
                progress: progress
            )
        )
    }

    private func projectRouteCopy(_ coordinate: Coordinate) -> CGPoint {
        guard let routeProjection else {
            return camera.projectNearestCopy(coordinate)
        }
        var longitude = coordinate.longitude
        while longitude - routeProjection.reference > 180 {
            longitude -= 360
        }
        while routeProjection.reference - longitude > 180 {
            longitude += 360
        }
        longitude += routeProjection.shift
        return camera.projectUnwrapped(Coordinate(latitude: coordinate.latitude, longitude: longitude))
    }
}

/// A soft accent glow that breathes around the current country's coastline. Replaces an earlier
/// full-polygon opacity throb, which read as an alarm flash — a blurred outline that lingers near
/// rest reads as "spotlit" instead.
///
/// The fade-in clock (`start`) is captured in @State at creation, so with an `.id(place.id)` on the
/// call site each country gets a fresh glow that always begins at rest and eases on — with no
/// reliance on onAppear/onChange firing, which is what missed the first country of a cold start.
private struct CountryGlow: View {
    /// Projected polygon paths for the current country, restroked each animation frame.
    let paths: [Path]
    /// Projected paths of inland water overlapping the country. The glow is clipped to the
    /// inverse of these so its coastline outline is occluded by lakes — matching how the main
    /// canvas draws water over the country fill — rather than flashing over the water.
    let clipPaths: [Path]
    let color: Color
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, _ in
                let elapsed = max(0, timeline.date.timeIntervalSince(start))
                let period = 2.4
                // Breathe begins at rest (cos(0) = 1 → 0), raised to a power so it dwells low.
                let breathe = pow(0.5 - 0.5 * cos((elapsed / period) * 2 * .pi), 1.3)
                // Ease the whole glow on over the first half-second so it never snaps in.
                let fadeIn = min(1.0, elapsed / 0.5)
                // Visible even at rest so the question's place always stands out. Kept narrow:
                // a wide blur fills in crinkly coastlines (e.g. Iceland's fjords) into a blob.
                let glowWidth = 5.0 + breathe * 4.0
                let glowOpacity = (0.32 + breathe * 0.38) * fadeIn

                context.drawLayer { layer in
                    layer.addFilter(.blur(radius: 3))
                    // Cut the water out of the glow layer before stroking (eoFill honours lake
                    // islands as land). Repeated inverse clips intersect, so the glow avoids
                    // every lake — the complement of their union.
                    for clip in clipPaths {
                        layer.clip(to: clip, style: FillStyle(eoFill: true), options: .inverse)
                    }
                    for path in paths {
                        layer.stroke(
                            path,
                            with: .color(color.opacity(glowOpacity)),
                            style: StrokeStyle(lineWidth: glowWidth, lineJoin: .round)
                        )
                    }
                }
            }
        }
    }
}

/// Animated marker for the current-question place: a static white/orange dot with a
/// looping pulse ring. Rendered as a SwiftUI overlay so it can use withAnimation.
private struct CurrentPlaceMarker: View {
    let camera: CameraState
    let centroid: Coordinate
    let ringPulses: Bool
    let accent: Color
    let routeProjection: RouteProjectionContext?
    @State private var isPulsing = false

    var body: some View {
        let point = projectRouteCopy(centroid)
        ZStack {
            if ringPulses {
                Circle().stroke(accent.opacity(0.8), lineWidth: 2).frame(width: 16, height: 16)
                    .scaleEffect(
                        isPulsing ? 2.8 : 1.0
                    ).opacity(isPulsing ? 0 : 1)
            }
            Circle().fill(.white).frame(width: 16, height: 16)
            Circle().fill(accent).frame(width: 10, height: 10)
        }.position(point).onAppear {
            guard ringPulses else { return }
            withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) {
                isPulsing = true
            }
        }.onChange(of: ringPulses) { _, newValue in
            // The marker is already on screen while framing (ringPulses false), so onAppear has
            // fired by the time the question turns the ring on.
            guard newValue else { return }
            withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) {
                isPulsing = true
            }
        }
    }

    private func projectRouteCopy(_ coordinate: Coordinate) -> CGPoint {
        guard let routeProjection else {
            return camera.projectNearestCopy(coordinate)
        }
        var longitude = coordinate.longitude
        while longitude - routeProjection.reference > 180 {
            longitude -= 360
        }
        while routeProjection.reference - longitude > 180 {
            longitude += 360
        }
        longitude += routeProjection.shift
        return camera.projectUnwrapped(Coordinate(latitude: coordinate.latitude, longitude: longitude))
    }
}

/// The animated badge stamped onto the map at the moment an answer is committed.
/// Correct answers spring in with an overshoot and emit one expanding ring; wrong
/// answers settle more firmly and give a short horizontal shake. Its resting size and
/// glyph match the static Canvas badge (`drawVisitedIcons`) so the hand-off is seamless
/// once the feedback window ends and the overlay is removed.
private struct AnswerFeedbackMarker: View {
    let camera: CameraState
    let feedback: AnswerFeedback
    let correctColor: Color
    let missedColor: Color
    let routeProjection: RouteProjectionContext?

    @State private var appeared = false
    @State private var ringExpanded = false
    @State private var shake = false

    var body: some View {
        let point = projectRouteCopy(feedback.coordinate)
        let icon = resolvedIcon
        ZStack {
            if feedback.isCorrect {
                Circle()
                    .stroke(icon.color.opacity(0.7), lineWidth: 2.5)
                    .frame(width: 18, height: 18)
                    .scaleEffect(ringExpanded ? 3.0 : 0.7)
                    .opacity(ringExpanded ? 0 : 0.9)
            }
            Circle().fill(icon.color).frame(width: 18, height: 18)
            Image(systemName: icon.systemName)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.white)
        }
        .scaleEffect(appeared ? 1.0 : 0.2)
        .position(point)
        .keyframeAnimator(initialValue: CGFloat(0), trigger: shake) { view, x in
            view.offset(x: x)
        } keyframes: { _ in
            LinearKeyframe(5, duration: 0.06)
            LinearKeyframe(-5, duration: 0.06)
            LinearKeyframe(4, duration: 0.06)
            LinearKeyframe(-4, duration: 0.06)
            LinearKeyframe(0, duration: 0.06)
        }
        .onAppear { animateIn() }
    }

    /// Matches the static Canvas badge exactly: same glyph and themed colour as `drawVisitedIcons`.
    private var resolvedIcon: (systemName: String, color: Color) {
        feedback.isCorrect ? ("checkmark", correctColor) : ("xmark", missedColor)
    }

    private func animateIn() {
        withAnimation(.spring(response: 0.34, dampingFraction: feedback.isCorrect ? 0.48 : 0.62)) {
            appeared = true
        }
        if feedback.isCorrect {
            withAnimation(.easeOut(duration: 0.65)) { ringExpanded = true }
        } else {
            shake.toggle()
        }
    }

    private func projectRouteCopy(_ coordinate: Coordinate) -> CGPoint {
        guard let routeProjection else {
            return camera.projectNearestCopy(coordinate)
        }
        var longitude = coordinate.longitude
        while longitude - routeProjection.reference > 180 {
            longitude -= 360
        }
        while routeProjection.reference - longitude > 180 {
            longitude += 360
        }
        longitude += routeProjection.shift
        return camera.projectUnwrapped(Coordinate(latitude: coordinate.latitude, longitude: longitude))
    }
}

/// Shared by the Canvas visited labels and `ArrivalLabelMarker`, so the enlarged label
/// matches the Canvas one exactly when it hands back at normal size.
private enum VisitedLabelStyle {
    static let font = Font.system(size: 10, weight: .semibold, design: .rounded)
    static let hPad: CGFloat = 5
    static let vPad: CGFloat = 2.5
    static let cornerRadius: CGFloat = 4
    /// Distance from the pin centre to the near edge of the pill is `pinRadius + gap`.
    static let pinRadius: CGFloat = 8
    static let gap: CGFloat = 2
}

/// The country or region label in capital games (e.g. "Ireland" while Dublin is asked). Larger
/// than the 10pt visited labels because the prompt doesn't name the place: this label is the
/// only place it appears. Wide enough to keep "Democratic Republic of the Congo" on one line.
enum ContextLabelStyle {
    static let font = Font.system(size: 14, weight: .medium, design: .rounded)
    static let maxTextSize = CGSize(width: 300, height: 50)
    static let hPad: CGFloat = 7
    static let vPad: CGFloat = 3.5
    static let cornerRadius: CGFloat = 5.5
}

/// The just-answered place's label, drawn enlarged beside its pin and shrinking back to the
/// Canvas label's size. It scales from the edge nearest the pin, so it grows away from the
/// answer badge rather than over it.
///
/// An overlay rather than part of the Canvas: the last answer's timed shrink is a SwiftUI
/// animation, which redraws only this view, not the whole map.
private struct ArrivalLabelMarker: View {
    let text: String
    let direction: LabelDirection
    let point: CGPoint
    let phase: ArrivalLabel.Phase
    /// The camera's flight progress, used while `phase` is `.followsFlight`.
    let flightProgress: Double
    /// The area to keep the enlarged label inside, in the map's coordinates.
    let bounds: CGRect
    let pillColor: Color
    let textColor: Color

    /// The label's size at normal scale.
    @State private var labelSize: CGSize = .zero
    @State private var hasAppeared = false
    @State private var hasShrunk = false

    /// Extra clearance per unit of scale above 1×, so the enlarged pill stays clear of the
    /// answer badge (and its spring overshoot) but sits exactly where the Canvas label does at 1×.
    private static let extraGapPerScale: CGFloat = 5

    var body: some View {
        // Fades in at normal size, then springs up to full size just after the badge lands.
        let displayedScale =
            hasAppeared
            ? ArrivalLabel.cappedScale(scale, labelWidth: labelSize.width, availableWidth: bounds.width)
            : 1.0
        Text(verbatim: text)
            .font(VisitedLabelStyle.font)
            .foregroundStyle(textColor)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, VisitedLabelStyle.hPad)
            .padding(.vertical, VisitedLabelStyle.vPad)
            .background(pillColor, in: .rect(cornerRadius: VisitedLabelStyle.cornerRadius))
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: {
                labelSize = $0
            }
            .scaleEffect(displayedScale, anchor: pinSideAnchor)
            .opacity(hasAppeared ? 1 : 0)
            // A zero-size frame at the pin, aligned so the pill's pin-side edge sits on it,
            // then pushed out by the Canvas clearance plus the scale-dependent extra gap, and
            // moved in from the screen edge if the enlarged pill would spill over it.
            .frame(width: 0, height: 0, alignment: pinSide)
            .offset(offset(scale: displayedScale))
            .position(point)
            .onAppear {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.6).delay(0.08)) {
                    hasAppeared = true
                }
            }
            .task(id: phase) {
                guard case .shrinksAfter(let pause) = phase else { return }
                try? await Task.sleep(for: pause)
                withAnimation(.easeInOut(duration: 0.5)) { hasShrunk = true }
            }
    }

    private var scale: Double {
        switch phase {
        case .held: ArrivalLabel.maxScale
        case .followsFlight: ArrivalLabel.scale(flightProgress: flightProgress)
        case .shrinksAfter: hasShrunk ? 1.0 : ArrivalLabel.maxScale
        }
    }

    /// The pill edge nearest the pin.
    private var pinSide: Alignment {
        switch direction {
        case .below: .top
        case .above: .bottom
        case .right: .leading
        case .left: .trailing
        }
    }

    private var pinSideAnchor: UnitPoint {
        switch direction {
        case .below: .top
        case .above: .bottom
        case .right: .leading
        case .left: .trailing
        }
    }

    private func offset(scale: Double) -> CGSize {
        let clearance = pinClearance(scale: scale)
        let normalClearance = pinClearance(scale: 1.0)
        let frame = ArrivalLabel.frame(
            size: CGSize(width: labelSize.width * scale, height: labelSize.height * scale),
            direction: direction,
            anchor: CGPoint(x: point.x + clearance.width, y: point.y + clearance.height)
        )
        let normalFrame = ArrivalLabel.frame(
            size: labelSize,
            direction: direction,
            anchor: CGPoint(x: point.x + normalClearance.width, y: point.y + normalClearance.height)
        )
        let shift = ArrivalLabel.inwardShift(for: frame, normalFrame: normalFrame, within: bounds)
        return CGSize(width: clearance.width + shift.width, height: clearance.height + shift.height)
    }

    private func pinClearance(scale: Double) -> CGSize {
        let distance =
            VisitedLabelStyle.pinRadius + VisitedLabelStyle.gap
            + max(0, scale - 1.0) * Self.extraGapPerScale
        switch direction {
        case .below: return CGSize(width: 0, height: distance)
        case .above: return CGSize(width: 0, height: -distance)
        case .right: return CGSize(width: distance, height: 0)
        case .left: return CGSize(width: -distance, height: 0)
        }
    }
}

/// Departing (2×), mid-flight (1.5×) and landed (1×), a long name capped to the width, and a
/// label near the right edge moved in to stay on screen.
#Preview("Arrival label") {
    let theme = MapTheme.atlas
    let labels: [(text: String, direction: LabelDirection, progress: Double, point: CGPoint)] = [
        ("🇫🇷 France", .right, 0.0, CGPoint(x: 60, y: 120)),
        ("🇫🇷 France", .right, 0.5, CGPoint(x: 60, y: 220)),
        ("🇫🇷 France", .right, 1.0, CGPoint(x: 60, y: 320)),
        ("🇺🇸 Washington D.C., United States of America", .below, 0.0, CGPoint(x: 195, y: 420)),
        ("🇮🇪 Dublin, Ireland", .right, 0.0, CGPoint(x: 260, y: 520))
    ]
    ZStack {
        theme.ocean
        ForEach(labels, id: \.point.y) { label in
            Circle().fill(.white).frame(width: 16, height: 16).position(label.point)
            ArrivalLabelMarker(
                text: label.text,
                direction: label.direction,
                point: label.point,
                phase: .followsFlight,
                flightProgress: label.progress,
                bounds: CGRect(x: 16, y: 16, width: 358, height: 812),
                pillColor: theme.labelPill,
                textColor: theme.labelText
            )
        }
    }
    .ignoresSafeArea()
}

private struct RouteProjectionContext {
    let reference: Double
    let shift: Double
}

/// Chooses which copies of the world to draw. A layer's paths are built in one copy, and the
/// viewport is always narrower than a world, so at most one more copy is ever on screen.
enum WorldCopies {
    /// The offset of the extra copy the viewport needs past the edge of a layer's copy
    /// (`copyMinX...copyMaxX` on screen), or nil when the viewport stays inside it.
    static func seamOffset(copyMinX: CGFloat, copyMaxX: CGFloat, viewport: CGRect, worldWidth: CGFloat) -> CGFloat? {
        if viewport.minX < copyMinX { return -worldWidth }
        if viewport.maxX > copyMaxX { return worldWidth }
        return nil
    }

    /// The offsets at which a place with screen bounds `rect` is on screen. A nil `rect` (a
    /// place spanning the antimeridian) is never culled.
    static func offsets(for rect: CGRect?, viewport: CGRect, seamOffset: CGFloat?) -> [CGFloat] {
        let candidates: [CGFloat] = seamOffset.map { [0, $0] } ?? [0]
        guard let rect else { return candidates }
        return candidates.filter { rect.offsetBy(dx: $0, dy: 0).intersects(viewport) }
    }
}
