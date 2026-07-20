import SwiftUI

struct RootView: View {
    @State private var camera = CameraState()

    var body: some View {
        MapView(
            places: Self.stubPlaces,
            visualStates: [
                "ISL": .current, "IRL": .visitedCorrect, "GBR": .visitedMissed, "ESP": .neutral, "FRA": .neutral,
                "DEU": .neutral, "NOR": .neutral, "SWE": .neutral, "ITA": .neutral,
            ], camera: camera
        ).onAppear { camera.frame(Self.europeBBox, paddingFraction: 0.05) }
    }

    // Rough bounding-box rectangles standing in for real Natural Earth polygons.
    // Replace with PlaceLoader output once geometry data is bundled.
    private static let stubPlaces: [Place] = [
        "ISL": (lat: 64.90, lon: -18.56, bbox: (-24.55, 63.40, -13.50, 66.55)),
        "IRL": (lat: 53.00, lon: -8.00, bbox: (-10.55, 51.45, -6.00, 55.40)),
        "GBR": (lat: 54.00, lon: -2.00, bbox: (-8.65, 49.90, 1.75, 60.85)),
        "PRT": (lat: 39.50, lon: -8.00, bbox: (-9.55, 36.85, -6.20, 42.20)),
        "ESP": (lat: 40.00, lon: -3.75, bbox: (-9.30, 35.95, 4.30, 43.80)),
        "FRA": (lat: 46.50, lon: 2.35, bbox: (-5.15, 42.35, 8.25, 51.10)),
        "DEU": (lat: 51.00, lon: 10.00, bbox: (5.85, 47.30, 15.05, 55.05)),
        "ITA": (lat: 42.50, lon: 12.60, bbox: (6.65, 36.60, 18.55, 47.10)),
        "NOR": (lat: 64.00, lon: 8.50, bbox: (4.55, 57.95, 31.10, 71.20)),
        "SWE": (lat: 63.00, lon: 18.00, bbox: (11.00, 55.35, 24.15, 69.05)),
        "FIN": (lat: 64.50, lon: 25.00, bbox: (19.10, 59.85, 31.60, 70.10)),
        "POL": (lat: 52.00, lon: 19.50, bbox: (14.10, 49.00, 24.15, 54.90)),
    ].map { id, spec in
        rectPlace(
            id: id, centroid: Coordinate(latitude: spec.lat, longitude: spec.lon),
            bbox: BoundingBox(
                minLatitude: spec.bbox.1, maxLatitude: spec.bbox.3, minLongitude: spec.bbox.0, maxLongitude: spec.bbox.2
            ))
    }

    private static let europeBBox = BoundingBox(
        minLatitude: 34.0, maxLatitude: 72.0, minLongitude: -26.0, maxLongitude: 35.0)

    private static func rectPlace(id: String, centroid: Coordinate, bbox: BoundingBox) -> Place {
        let ring: Ring = [
            Coordinate(latitude: bbox.maxLatitude, longitude: bbox.minLongitude),
            Coordinate(latitude: bbox.maxLatitude, longitude: bbox.maxLongitude),
            Coordinate(latitude: bbox.minLatitude, longitude: bbox.maxLongitude),
            Coordinate(latitude: bbox.minLatitude, longitude: bbox.minLongitude),
        ]
        return Place(
            id: id, name: id, kind: .country, centroid: centroid, bbox: bbox,
            geometry: TieredGeometry(high: [Polygon(exterior: ring)], mid: nil, low: nil))
    }
}

#Preview { RootView() }
