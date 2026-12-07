import CoreGraphics
import Testing

@testable import NameThePlace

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

}
