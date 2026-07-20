import SwiftUI

struct MapView: View {
    let places: [Place]
    let visualStates: [String: PlaceVisualState]
    var camera: CameraState

    @State private var lastDragTranslation: CGSize = .zero
    @State private var lastMagnification: CGFloat = 1.0

    // Ocean fill — a calm physical-map blue.
    private static let oceanColor = Color(red: 0.53, green: 0.73, blue: 0.87)

    var body: some View {
        // Canvas rendering closures execute outside the @Observable tracking window,
        // so we read the camera properties here to register re-render dependencies.
        let _ = camera.center
        let _ = camera.zoomScale

        GeometryReader { geo in
            Canvas { context, size in
                drawOcean(context: context, size: size)
                drawPlaces(context: context)
            }.gesture(dragGesture).simultaneousGesture(magnifyGesture).onAppear { camera.viewportSize = geo.size }
                .onChange(of: geo.size) { _, size in camera.viewportSize = size }
        }.ignoresSafeArea()
    }

    // MARK: - Drawing

    private func drawOcean(context: GraphicsContext, size: CGSize) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Self.oceanColor))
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
