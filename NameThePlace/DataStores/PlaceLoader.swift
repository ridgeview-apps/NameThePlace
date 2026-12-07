import Foundation

struct PlaceLoader {
    enum LoaderError: Error {
        case resourceNotFound(String)
        case unsupportedGeometryType(String)
        case malformedProperties(String)
    }

    /// Loads and parses a GeoJSON FeatureCollection from the app bundle into a Place dictionary keyed by place ID.
    /// - Parameter strict: When true (default), any feature that fails validation throws and aborts the load.
    ///   Pass false for background/context layers where invalid features should be skipped silently.
    static func places(
        fromResource resource: String,
        withExtension ext: String = "geojson",
        strict: Bool = true
    ) throws -> [String: Place] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: ext) else {
            throw LoaderError.resourceNotFound("\(resource).\(ext)")
        }
        let data = try Data(contentsOf: url)
        let collection = try JSONDecoder().decode(GeoJSONFeatureCollection.self, from: data)
        var result: [String: Place] = [:]
        for feature in collection.features {
            if strict {
                let place = try feature.toPlace(strict: true)
                result[place.id] = place
            } else if let place = try? feature.toPlace(strict: false) {
                result[place.id] = place
            }
        }
        return result
    }

    /// Loads line geometry (LineString / MultiLineString features) from a GeoJSON
    /// FeatureCollection as arrays of coordinates — used for the dashed border overlay.
    /// Polygon features, if any, are ignored.
    static func borderPaths(
        fromResource resource: String,
        withExtension ext: String = "geojson"
    ) throws -> [[Coordinate]] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: ext) else {
            throw LoaderError.resourceNotFound("\(resource).\(ext)")
        }
        let data = try Data(contentsOf: url)
        let collection = try JSONDecoder().decode(GeoJSONLineCollection.self, from: data)
        return collection.features.flatMap { $0.geometry?.lines ?? [] }
    }

    /// Loads and parses a Course JSON file from the app bundle.
    static func course(fromResource resource: String) throws -> Course {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json") else {
            throw LoaderError.resourceNotFound("\(resource).json")
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(Course.self, from: data)
    }
}

// MARK: - GeoJSON decoding (private)

private struct GeoJSONFeatureCollection: Decodable { let features: [GeoJSONFeature] }

private struct GeoJSONFeature: Decodable {
    let properties: PlaceProperties
    let geometry: GeoJSONGeometry?

    func toPlace(strict: Bool = true) throws -> Place {
        guard properties.centroid.count == 2, properties.bbox.count == 4 else {
            throw PlaceLoader.LoaderError.malformedProperties(properties.id)
        }
        let centroid = Coordinate(
            latitude: properties.centroid[1],
            longitude: properties.centroid[0]
        )
        // GeoJSON bbox convention: [minLon, minLat, maxLon, maxLat]
        var bbox = BoundingBox(
            minLatitude: properties.bbox[1],
            maxLatitude: properties.bbox[3],
            minLongitude: properties.bbox[0],
            maxLongitude: properties.bbox[2]
        )
        // A box over 180° wide is almost always a naive min/max of geometry that straddles
        // the antimeridian (e.g. Alaska's Aleutians). Recompute it as a wrapped box so
        // course overviews don't frame the whole world.
        if bbox.longitudeSpan > 180, let polygons = geometry?.polygons {
            bbox = bbox.tightenedLongitudes(covering: polygons.flatMap { $0.exterior.map(\.longitude) })
        }
        let kind = PlaceKind(rawValue: properties.kind) ?? .country
        let tiered = TieredGeometry.tiered(from: geometry?.polygons)
        let labelAnchor: Coordinate?
        if let pair = properties.labelAnchor {
            guard pair.count == 2 else {
                throw PlaceLoader.LoaderError.malformedProperties(properties.id + " labelAnchor")
            }
            labelAnchor = Coordinate(latitude: pair[1], longitude: pair[0])
        } else {
            if kind == .country && strict {
                throw PlaceLoader.LoaderError.malformedProperties(
                    properties.id + " missing required labelAnchor for country"
                )
            }
            labelAnchor = nil
        }
        return Place(
            id: properties.id,
            name: properties.name,
            kind: kind,
            centroid: centroid,
            bbox: bbox,
            geometry: tiered,
            labelAnchor: labelAnchor,
            isoAlpha2: properties.isoAlpha2,
            subtitle: properties.subtitle,
            labelDirection: properties.labelDirection ?? .below
        )
    }

    struct PlaceProperties: Decodable {
        let id: String
        let name: String
        let kind: String
        let centroid: [Double]  // [lon, lat]
        let bbox: [Double]  // [minLon, minLat, maxLon, maxLat]
        let labelAnchor: [Double]?  // [lon, lat] optional override for label placement
        let isoAlpha2: String?
        let subtitle: String?
        let labelDirection: LabelDirection?
    }
}

// MARK: - GeoJSON line decoding (border overlay)

private struct GeoJSONLineCollection: Decodable { let features: [GeoJSONLineFeature] }

private struct GeoJSONLineFeature: Decodable { let geometry: GeoJSONLineGeometry? }

private struct GeoJSONLineGeometry: Decodable {
    /// One entry per line; each is an ordered list of coordinates (not closed).
    let lines: [[Coordinate]]

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        let toCoord = { (pair: [Double]) in Coordinate(latitude: pair[1], longitude: pair[0]) }
        switch type {
        case "LineString":
            let line = try container.decode([[Double]].self, forKey: .coordinates)
            lines = [line.map(toCoord)]
        case "MultiLineString":
            let all = try container.decode([[[Double]]].self, forKey: .coordinates)
            lines = all.map { $0.map(toCoord) }
        default: throw PlaceLoader.LoaderError.unsupportedGeometryType(type)
        }
    }

    enum CodingKeys: String, CodingKey {
        case type
        case coordinates
    }
}

private struct GeoJSONGeometry: Decodable {
    let polygons: [Polygon]

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)

        switch type {
        case "Polygon":
            let rings = try container.decode([[[Double]]].self, forKey: .coordinates)
            polygons = [GeoJSONGeometry.makePolygon(from: rings)]
        case "MultiPolygon":
            let allPolygons = try container.decode([[[[Double]]]].self, forKey: .coordinates)
            polygons = allPolygons.map { GeoJSONGeometry.makePolygon(from: $0) }
        default: throw PlaceLoader.LoaderError.unsupportedGeometryType(type)
        }
    }

    private static func makePolygon(from rings: [[[Double]]]) -> Polygon {
        guard !rings.isEmpty else { return Polygon(exterior: []) }
        let toCoord = { (pair: [Double]) in Coordinate(latitude: pair[1], longitude: pair[0]) }
        let exterior = rings[0].map(toCoord)
        let holes = rings.dropFirst().map { $0.map(toCoord) }
        return Polygon(exterior: exterior, holes: Array(holes))
    }

    enum CodingKeys: String, CodingKey {
        case type
        case coordinates
    }
}
