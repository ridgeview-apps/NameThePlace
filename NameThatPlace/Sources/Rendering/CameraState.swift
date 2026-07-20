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
    /// Drawable area available to the map renderer, excluding any overlaid UI panels.
    /// The owning view should update this whenever the safe-area or panel layout changes.
    var viewportSize: CGSize

    init(
        center: Coordinate = Coordinate(latitude: 54.0, longitude: 15.0), zoomScale: Double = 2_800.0,
        viewportSize: CGSize = .zero
    ) {
        self.center = center
        self.zoomScale = zoomScale
        self.viewportSize = viewportSize
    }

    // MARK: - Projection

    /// Projects a geographic coordinate to a point in the current viewport's coordinate space.
    func project(_ coordinate: Coordinate) -> CGPoint {
        let world = MapProjection.worldPoint(for: coordinate)
        let centerWorld = MapProjection.worldPoint(for: center)
        return CGPoint(
            x: viewportSize.width / 2.0 + (world.x - centerWorld.x) * zoomScale,
            y: viewportSize.height / 2.0 + (world.y - centerWorld.y) * zoomScale)
    }

    /// Converts a viewport-space screen point back to a geographic coordinate.
    func unproject(_ screenPoint: CGPoint) -> Coordinate {
        let centerWorld = MapProjection.worldPoint(for: center)
        let worldX = centerWorld.x + (screenPoint.x - viewportSize.width / 2.0) / zoomScale
        let worldY = centerWorld.y + (screenPoint.y - viewportSize.height / 2.0) / zoomScale
        return MapProjection.coordinate(for: CGPoint(x: worldX, y: worldY))
    }

    // MARK: - Framing

    /// Computes the center coordinate and zoom scale that would frame `bbox` within
    /// the current viewport, with symmetric padding on all sides.
    ///
    /// Returns the current values unchanged when the viewport or bbox has zero area,
    /// so it is safe to call before `viewportSize` is known.
    func frameParameters(for bbox: BoundingBox, paddingFraction: Double = 0.15) -> (
        center: Coordinate, zoomScale: Double
    ) {
        let worldRect = MapProjection.worldRect(for: bbox)
        guard worldRect.width > 0, worldRect.height > 0, viewportSize.width > 0, viewportSize.height > 0 else {
            return (center, zoomScale)
        }

        let frameCenter = MapProjection.coordinate(for: CGPoint(x: worldRect.midX, y: worldRect.midY))
        let available = CGSize(
            width: viewportSize.width * (1.0 - 2.0 * paddingFraction),
            height: viewportSize.height * (1.0 - 2.0 * paddingFraction))
        let frameScale = min(available.width / worldRect.width, available.height / worldRect.height)
        return (frameCenter, max(minZoomScale, frameScale))
    }

    /// Applies framing immediately with no animation.
    func frame(_ bbox: BoundingBox, paddingFraction: Double = 0.15) {
        let (newCenter, newScale) = frameParameters(for: bbox, paddingFraction: paddingFraction)
        center = newCenter
        zoomScale = newScale
    }

    /// Smoothly animates the camera to frame `bbox` over `duration` seconds.
    ///
    /// Canvas does not participate in SwiftUI's animation system, so this drives the
    /// transition manually: it interpolates `center` and `zoomScale` at ~60 fps using
    /// a wall-clock easeInOut curve, triggering a re-render on each frame.
    func animateTo(_ bbox: BoundingBox, paddingFraction: Double = 0.15, duration: Double = 1.0) async {
        let (targetCenter, targetZoom) = frameParameters(for: bbox, paddingFraction: paddingFraction)
        let startLat = center.latitude
        let startLon = center.longitude
        // Interpolate zoom in log space so halving and doubling feel equal in speed.
        let startLogZoom = log(zoomScale)
        let targetLogZoom = log(targetZoom)
        let startDate = Date()

        while true {
            let elapsed = Date().timeIntervalSince(startDate)
            guard elapsed < duration else { break }
            let t = easeInOut(elapsed / duration)
            center = Coordinate(
                latitude: startLat + (targetCenter.latitude - startLat) * t,
                longitude: startLon + (targetCenter.longitude - startLon) * t)
            zoomScale = exp(startLogZoom + (targetLogZoom - startLogZoom) * t)
            try? await Task.sleep(nanoseconds: 16_000_000)  // ~60 fps
        }
        center = targetCenter
        zoomScale = targetZoom
    }

    private func easeInOut(_ t: Double) -> Double { t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2 }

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
            y: anchorWorld.y - (anchor.y - viewportCenter.y) / zoomScale)
        center = MapProjection.coordinate(for: newCenterWorld)
    }

    // MARK: - Zoom bounds

    // At minZoomScale the world is half the viewport width — a loose continental overview.
    private var minZoomScale: Double { viewportSize.width > 0 ? viewportSize.width * 0.5 : 200.0 }
    private var maxZoomScale: Double { 20_000.0 }
}
