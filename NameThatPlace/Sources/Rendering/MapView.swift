import SwiftUI

struct MapView: View {
    let places: [Place]
    let visualStates: [String: PlaceVisualState]
    /// Ordered centroids from the first visited node to the current one, used to draw the route trail.
    let trailCentroids: [Coordinate]
    /// World-scale context layer rendered under course countries for geographic orientation.
    let backgroundPlaces: [Place]
    var camera: CameraState

    @State private var lastDragTranslation: CGSize = .zero
    @State private var lastMagnification: CGFloat = 1.0

    private static let oceanColor = Color(red: 0.53, green: 0.73, blue: 0.87)
    private static let backgroundFill = Color(red: 0.76, green: 0.80, blue: 0.74, opacity: 0.5)
    private static let backgroundStroke = Color.white.opacity(0.2)

    var body: some View {
        // Canvas rendering closures execute outside the @Observable tracking window,
        // so we read the camera properties here to register re-render dependencies.
        let _ = camera.center
        let _ = camera.zoomScale
        let _ = camera.trailRevealProgress

        GeometryReader { geo in
            Canvas { context, size in
                drawOcean(context: context, size: size)
                drawBackground(context: context)
                drawPlaces(context: context)
                drawTrail(context: context)
                drawVisitedIcons(context: context)
                drawCurrentMarker(context: context)
            }.gesture(dragGesture).simultaneousGesture(magnifyGesture).onAppear { camera.viewportSize = geo.size }
                .onChange(of: geo.size) { _, size in camera.viewportSize = size }
        }.ignoresSafeArea()
    }

    // MARK: - Drawing

    private func drawOcean(context: GraphicsContext, size: CGSize) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Self.oceanColor))
    }

    private func drawBackground(context: GraphicsContext) {
        for place in backgroundPlaces {
            let polygons = place.geometry.polygons(forZoomScale: camera.zoomScale)
            for polygon in polygons {
                let path = makePath(for: polygon)
                context.fill(path, with: .color(Self.backgroundFill), style: FillStyle(eoFill: true))
                context.stroke(path, with: .color(Self.backgroundStroke), style: StrokeStyle(lineWidth: 0.3))
            }
        }
    }

    private func drawPlaces(context: GraphicsContext) {
        for place in places {
            let state = visualStates[place.id] ?? .neutral
            let polygons = place.geometry.polygons(forZoomScale: camera.zoomScale)
            for polygon in polygons {
                let path = makePath(for: polygon)
                context.fill(path, with: .color(state.fillColor), style: FillStyle(eoFill: true))
                context.stroke(path, with: .color(state.strokeColor), style: StrokeStyle(lineWidth: state.strokeWidth))
            }
        }
    }

    private func makePath(for polygon: Polygon) -> Path {
        var path = Path()
        addRing(polygon.exterior, to: &path)
        for hole in polygon.holes { addRing(hole, to: &path) }
        return path
    }

    private func addRing(_ ring: Ring, to path: inout Path) {
        guard let first = ring.first else { return }
        path.move(to: camera.project(first))
        for coord in ring.dropFirst() { path.addLine(to: camera.project(coord)) }
        path.closeSubpath()
    }

    private func drawTrail(context: GraphicsContext) {
        guard trailCentroids.count >= 2 else { return }
        var path = Path()
        let steps = 20
        let lastSegmentStart = trailCentroids.count - 2

        for i in 0..<(trailCentroids.count - 1) {
            let from = trailCentroids[i]
            let rawTo = trailCentroids[i + 1]
            // Reveal the last segment progressively; all prior segments are fully drawn.
            let progress = i == lastSegmentStart ? camera.trailRevealProgress : 1.0
            guard progress > 0 else { continue }
            let to = Coordinate(
                latitude: from.latitude + (rawTo.latitude - from.latitude) * progress,
                longitude: from.longitude + (rawTo.longitude - from.longitude) * progress)
            if i == 0 { path.move(to: camera.project(from)) }
            for step in 1...steps {
                let t = Double(step) / Double(steps)
                let coord = Coordinate(
                    latitude: from.latitude + (to.latitude - from.latitude) * t,
                    longitude: from.longitude + (to.longitude - from.longitude) * t)
                path.addLine(to: camera.project(coord))
            }
        }
        context.stroke(
            path, with: .color(.white.opacity(0.7)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [5, 7]))
    }

    private func drawVisitedIcons(context: GraphicsContext) {
        for place in places {
            let state = visualStates[place.id] ?? .neutral
            guard let (symbolName, badgeColor) = state.visitedIcon else { continue }
            let point = camera.project(place.centroid)
            let r: CGFloat = 9
            context.fill(
                Path(ellipseIn: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)),
                with: .color(badgeColor))
            context.draw(
                Text(Image(systemName: symbolName)).font(.system(size: 11, weight: .bold)).foregroundStyle(Color.white),
                at: point, anchor: .center)
        }
    }

    private func drawCurrentMarker(context: GraphicsContext) {
        guard let centroid = trailCentroids.last else { return }
        let point = camera.project(centroid)
        let outerR: CGFloat = 8
        let innerR: CGFloat = 5
        context.fill(
            Path(ellipseIn: CGRect(x: point.x - outerR, y: point.y - outerR, width: outerR * 2, height: outerR * 2)),
            with: .color(.white))
        context.fill(
            Path(ellipseIn: CGRect(x: point.x - innerR, y: point.y - innerR, width: innerR * 2, height: innerR * 2)),
            with: .color(.orange))
    }

    // MARK: - Gestures

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0).onChanged { value in
            let delta = CGSize(
                width: value.translation.width - lastDragTranslation.width,
                height: value.translation.height - lastDragTranslation.height)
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
}
