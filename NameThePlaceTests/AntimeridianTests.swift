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

    @Test func distantHopPlaneStaysNearDestinationDuringFinalZoom() {
        let progress = CameraState.distantHopTrailProgress(
            elapsedFraction: 0.7,
            pullBackEnd: 0.3,
            widePanEnd: 0.7
        )

        #expect(progress == 0.92)
    }

    @Test func distantHopTrailStartsWithPlaneDuringPullback() {
        let duringPullback = CameraState.distantHopTrailProgress(
            elapsedFraction: 0.2,
            pullBackEnd: 0.3,
            widePanEnd: 0.7
        )
        let afterWidePan = CameraState.distantHopTrailProgress(
            elapsedFraction: 0.7,
            pullBackEnd: 0.3,
            widePanEnd: 0.7
        )
        let duringFinalZoom = CameraState.distantHopTrailProgress(
            elapsedFraction: 0.85,
            pullBackEnd: 0.3,
            widePanEnd: 0.7
        )

        #expect(duringPullback > 0)
        #expect(duringPullback < 0.08)
        #expect(afterWidePan == 0.92)
        #expect(duringFinalZoom > 0.92)
        #expect(duringFinalZoom < 1.0)
    }

}
