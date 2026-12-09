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

    // MARK: - Place size cap

    private let iceland = BoundingBox(minLatitude: 63.3, maxLatitude: 66.6, minLongitude: -24.5, maxLongitude: -13.5)
    private let chile = BoundingBox(minLatitude: -56, maxLatitude: -17.5, minLongitude: -76, maxLongitude: -66.4)
    private let luxembourg = BoundingBox(minLatitude: 49.4, maxLatitude: 50.2, minLongitude: 5.7, maxLongitude: 6.5)

    /// The longest side `bbox` spans on screen at `zoomScale`.
    private func longestSide(of bbox: BoundingBox, at zoomScale: Double) -> Double {
        let rect = MapProjection.worldRect(for: bbox)
        return max(rect.width, rect.height) * zoomScale
    }

    private func zooms(for bbox: BoundingBox, on camera: CameraState) -> (fitted: Double, capped: Double) {
        let fitted = camera.frameParameters(for: bbox).zoomScale
        let capped = camera.frameParameters(for: bbox, maxPlaceSize: CameraState.maxFramedPlaceSize).zoomScale
        return (fitted, capped)
    }

    @Test func iPadFramesALargePlaceNoBiggerThanTheCap() {
        // A 13-inch iPad in landscape, with the question panel showing (Europe Countries' Iceland).
        let camera = CameraState(viewportSize: CGSize(width: 1376, height: 1032), panelHeight: 224)

        let (fitted, capped) = zooms(for: iceland, on: camera)

        #expect(longestSide(of: iceland, at: fitted) > CameraState.maxFramedPlaceSize)
        #expect(abs(longestSide(of: iceland, at: capped) - CameraState.maxFramedPlaceSize) < 0.5)
    }

    @Test(arguments: [
        CGSize(width: 393, height: 852),  // iPhone 17
        CGSize(width: 440, height: 956)  // iPhone 17 Pro Max
    ])
    func iPhoneFramingIsUnchanged(viewport: CGSize) {
        let camera = CameraState(viewportSize: viewport, panelHeight: 240)

        for place in [iceland, chile, luxembourg] {
            let (fitted, capped) = zooms(for: place, on: camera)
            #expect(capped == fitted)
        }
    }

    @Test func cappedPlaceStaysCentredAboveThePanel() {
        let camera = CameraState(viewportSize: CGSize(width: 1376, height: 1032), panelHeight: 224)
        let (center, zoom) = camera.frameParameters(for: iceland, maxPlaceSize: CameraState.maxFramedPlaceSize)
        camera.center = center
        camera.zoomScale = zoom

        let rect = MapProjection.worldRect(for: iceland)
        let middle = camera.project(MapProjection.coordinate(for: CGPoint(x: rect.midX, y: rect.midY)))

        #expect(abs(middle.x - 1376 / 2) < 0.5)
        #expect(abs(middle.y - (1032 - 224) / 2) < 0.5)
    }
}
