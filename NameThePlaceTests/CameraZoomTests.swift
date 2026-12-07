import CoreGraphics
import Testing

@testable import NameThePlace

@MainActor
struct CameraZoomTests {

    private let viewport = CGSize(width: 400, height: 800)

    @Test func pinchOutStopsWithWorldWiderThanViewport() {
        let camera = CameraState(zoomScale: 2_000, viewportSize: viewport)

        camera.applyZoom(scale: 0.01, anchor: CGPoint(x: 200, y: 400))

        #expect(abs(camera.zoomScale - viewport.width * 1.25) < 0.001)
    }

    @Test func pinchOutStopsAtCourseFloorWhenHigher() {
        let camera = CameraState(zoomScale: 4_000, viewportSize: viewport)
        camera.minContentZoom = 1_500

        camera.applyZoom(scale: 0.01, anchor: CGPoint(x: 200, y: 400))

        #expect(camera.zoomScale == 1_500)
    }

    @Test func courseFloorDoesNotClampFraming() {
        // A tight floor left over from a small course must not crop the next course's overview.
        let camera = CameraState(viewportSize: viewport)
        camera.minContentZoom = 50_000
        let asia = BoundingBox(minLatitude: -11, maxLatitude: 56, minLongitude: 26, maxLongitude: 146)

        let zoom = camera.frameParameters(for: asia, paddingFraction: 0.05).zoomScale

        #expect(zoom < 50_000)
        #expect(zoom >= viewport.width * 1.25)
    }

    @Test func doubleTapZoomDoublesAndKeepsTappedPointFixed() async {
        let camera = CameraState(
            center: Coordinate(latitude: 50, longitude: 10),
            zoomScale: 2_000,
            viewportSize: viewport
        )
        let tap = CGPoint(x: 300, y: 250)
        let tapped = camera.unproject(tap)

        await camera.zoomIn(at: tap, duration: 0.05)

        #expect(abs(camera.zoomScale - 4_000) < 0.5)
        let after = camera.project(tapped)
        #expect(abs(after.x - tap.x) < 0.5)
        #expect(abs(after.y - tap.y) < 0.5)
    }

    @Test func doubleTapZoomStopsAtZoomCeiling() async {
        // With no framing yet, the ceiling is 1.5 × the initial 20 000 frame zoom.
        let camera = CameraState(zoomScale: 20_000, viewportSize: viewport)

        await camera.zoomIn(at: CGPoint(x: 200, y: 400), duration: 0.05)

        #expect(abs(camera.zoomScale - 30_000) < 0.5)
    }

}
