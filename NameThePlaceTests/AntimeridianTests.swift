import CoreGraphics
import Testing
@testable import NameThePlace

struct AntimeridianTests {

    @Test func wrappedBoundingBoxHasShortLongitudeSpan() {
        let fiji = BoundingBox(
            minLatitude: -21.7,
            maxLatitude: -12.5,
            minLongitude: 177.2,
            maxLongitude: -178.9
        )

        #expect(fiji.crossesAntimeridian)
        #expect(fiji.longitudeSpan < 4.0)
    }

    @Test func unionChoosesShortRouteAcrossAntimeridian() {
        let vanuatu = BoundingBox(
            minLatitude: -20.3,
            maxLatitude: -13.7,
            minLongitude: 166.5,
            maxLongitude: 169.9
        )
        let fiji = BoundingBox(
            minLatitude: -21.7,
            maxLatitude: -12.5,
            minLongitude: 177.2,
            maxLongitude: -178.9
        )

        let union = vanuatu.union(fiji)

        #expect(union.crossesAntimeridian)
        #expect(union.longitudeSpan < 16.0)
    }

    @Test func unionChoosesShortRouteFromSamoaToTuvalu() {
        let samoa = BoundingBox(
            minLatitude: -14.05,
            maxLatitude: -13.46,
            minLongitude: -172.78,
            maxLongitude: -171.45
        )
        let tuvalu = BoundingBox(
            minLatitude: -8.54,
            maxLatitude: -8.46,
            minLongitude: 179.19,
            maxLongitude: 179.22
        )

        let union = samoa.union(tuvalu)

        #expect(union.crossesAntimeridian)
        #expect(union.longitudeSpan < 10.0)
    }

    @Test func worldRectFramesWrappedBoundingBoxNarrowly() {
        let fiji = BoundingBox(
            minLatitude: -21.7,
            maxLatitude: -12.5,
            minLongitude: 177.2,
            maxLongitude: -178.9
        )

        let rect = MapProjection.worldRect(for: fiji)

        #expect(rect.width < 0.02)
        #expect(rect.width > 0)
    }

    @Test func cameraProjectionDoesNotWrapAllCoordinates() {
        let camera = CameraState(
            center: Coordinate(latitude: -17.0, longitude: 179.0),
            zoomScale: 1_000,
            viewportSize: CGSize(width: 400, height: 400)
        )

        let point = camera.project(Coordinate(latitude: -17.0, longitude: -179.0))

        #expect(point.x < -750)
    }

    @Test func routeOverlayProjectionUsesNearestLongitudeCopy() {
        let camera = CameraState(
            center: Coordinate(latitude: -17.0, longitude: 179.0),
            zoomScale: 1_000,
            viewportSize: CGSize(width: 400, height: 400)
        )

        let point = camera.projectNearestCopy(Coordinate(latitude: -17.0, longitude: -179.0))

        #expect(point.x > 190)
        #expect(point.x < 220)
    }

    @Test func visitedMarkerProjectionKeepsPacificNeighborsTogether() {
        let camera = CameraState(
            center: Coordinate(latitude: -21.0, longitude: -175.0),
            zoomScale: 2_000,
            viewportSize: CGSize(width: 400, height: 400)
        )

        let fijiPoint = camera.projectNearestCopy(Coordinate(latitude: -18.14, longitude: 178.45))
        let tongaPoint = camera.projectNearestCopy(Coordinate(latitude: -21.14, longitude: -175.2))

        #expect(abs(fijiPoint.x - tongaPoint.x) < 60)
    }

    @Test func longitudeInterpolationUsesShortAntimeridianPath() {
        let camera = CameraState()

        let longitude = camera.interpolateLongitude(from: 178.45, to: -175.2, progress: 0.5)

        #expect(longitude > -179.0)
        #expect(longitude < -178.0)
    }

    @Test func tightenedLongitudesWrapAleutianStyleBox() {
        // Naive min/max of Alaska: the Aleutians reach past 180° to 172.5°E.
        let naive = BoundingBox(
            minLatitude: 51.2,
            maxLatitude: 71.4,
            minLongitude: -179.1,
            maxLongitude: 179.8
        )

        let tightened = naive.tightenedLongitudes(covering: [172.5, 179.8, -179.1, -165.0, -130.0])

        #expect(tightened.crossesAntimeridian)
        #expect(tightened.minLongitude == 172.5)
        #expect(tightened.maxLongitude == -130.0)
        #expect(tightened.longitudeSpan < 60)
        #expect(tightened.minLatitude == naive.minLatitude)
        #expect(tightened.maxLatitude == naive.maxLatitude)
    }

    @Test func tightenedLongitudesKeepPlainBoxWhenNarrowest() {
        let box = BoundingBox(minLatitude: 0, maxLatitude: 10, minLongitude: -60, maxLongitude: 80)

        let tightened = box.tightenedLongitudes(covering: [-60, -10, 30, 80])

        #expect(!tightened.crossesAntimeridian)
        #expect(tightened.minLongitude == -60)
        #expect(tightened.maxLongitude == 80)
    }

    private let viewport = CGRect(x: 0, y: 0, width: 400, height: 800)

    @Test(arguments: [
        (copyMinX: CGFloat(-200), copyMaxX: CGFloat(300), expected: CGFloat?(500)),
        (copyMinX: CGFloat(100), copyMaxX: CGFloat(600), expected: CGFloat?(-500)),
        (copyMinX: CGFloat(-50), copyMaxX: CGFloat(450), expected: CGFloat?.none)
    ])
    func seamOffsetAddsTheCopyPastTheEdgeOnScreen(copyMinX: CGFloat, copyMaxX: CGFloat, expected: CGFloat?) {
        let offset = WorldCopies.seamOffset(
            copyMinX: copyMinX,
            copyMaxX: copyMaxX,
            viewport: viewport,
            worldWidth: 500
        )

        #expect(offset == expected)
    }

    @Test func placeIsDrawnOnlyAtTheCopiesOnScreen() {
        let nearRightEdge = CGRect(x: 350, y: 100, width: 100, height: 100)
        let pastLeftEdge = CGRect(x: -450, y: 100, width: 100, height: 100)
        let offScreen = CGRect(x: 1_000, y: 100, width: 100, height: 100)

        #expect(WorldCopies.offsets(for: nearRightEdge, viewport: viewport, seamOffset: 500) == [0])
        #expect(WorldCopies.offsets(for: pastLeftEdge, viewport: viewport, seamOffset: 500) == [500])
        #expect(WorldCopies.offsets(for: pastLeftEdge, viewport: viewport, seamOffset: nil).isEmpty)
        #expect(WorldCopies.offsets(for: offScreen, viewport: viewport, seamOffset: -500).isEmpty)
    }

    @Test func antimeridianPlaceIsNeverCulled() {
        #expect(WorldCopies.offsets(for: nil, viewport: viewport, seamOffset: nil) == [0])
        #expect(WorldCopies.offsets(for: nil, viewport: viewport, seamOffset: -500) == [0, -500])
    }

}
