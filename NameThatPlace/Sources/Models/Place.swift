import Foundation

enum PlaceKind: String, Codable, Sendable {
    case country
    case capital
    case city
}

struct Coordinate: Hashable, Codable, Sendable {
    let latitude: Double
    let longitude: Double
}

struct BoundingBox: Hashable, Codable, Sendable {
    let minLatitude: Double
    let maxLatitude: Double
    let minLongitude: Double
    let maxLongitude: Double
}

/// A closed ring of coordinates forming a polygon boundary or hole.
typealias Ring = [Coordinate]

/// One polygon: an exterior ring plus zero or more interior holes.
struct Polygon: Sendable {
    let exterior: Ring
    let holes: [Ring]

    init(exterior: Ring, holes: [Ring] = []) {
        self.exterior = exterior
        self.holes = holes
    }
}

/// Place geometry at multiple resolution tiers for zoom-level-aware rendering.
/// Nil tiers fall back to the next available resolution at render time.
struct TieredGeometry: Sendable {
    /// ~1:10m — use when zoomed into a single country.
    let high: [Polygon]?
    /// ~1:50m — use for regional views.
    let mid: [Polygon]?
    /// ~1:110m — use for continental / world overview.
    let low: [Polygon]?

    func polygons(forZoomScale scale: Double) -> [Polygon] {
        switch scale {
        case ..<0.3: return low ?? mid ?? high ?? []
        case 0.3..<1.5: return mid ?? high ?? low ?? []
        default: return high ?? mid ?? low ?? []
        }
    }
}

struct Place: Identifiable, Sendable {
    let id: String
    let name: String
    let kind: PlaceKind
    /// Capital city or point of interest. Used as the pin for capital/city questions.
    let centroid: Coordinate
    let bbox: BoundingBox
    let geometry: TieredGeometry
    /// Visual center of the place for label and trail purposes.
    /// Required for countries (enforced at load time); nil for capitals/cities (pin IS the centroid).
    let labelAnchor: Coordinate?

    /// The map pin coordinate: labelAnchor for countries, centroid for capitals/cities.
    var pinCoordinate: Coordinate { labelAnchor ?? centroid }
}
