import Foundation

enum PlaceKind: String, Codable, Sendable {
    case country
    case capital
    case city
    case lake
    /// Context land only: never questioned, labelled or used as a distractor.
    case backdrop
}

enum LabelDirection: String, Codable, Sendable {
    case above, below, left, right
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

    var crossesAntimeridian: Bool { maxLongitude < minLongitude }

    var longitudeSpan: Double {
        if crossesAntimeridian {
            maxLongitude + 360.0 - minLongitude
        } else {
            maxLongitude - minLongitude
        }
    }

    func union(_ other: BoundingBox) -> BoundingBox {
        let lhs = unwrappedLongitudeInterval
        let rhs = other.unwrappedLongitudeInterval
        let rhsCandidates = [-360.0, 0.0, 360.0].map { shift in
            (start: rhs.start + shift, end: rhs.end + shift)
        }
        let best =
            rhsCandidates.min { a, b in
                let aSpan = max(lhs.end, a.end) - min(lhs.start, a.start)
                let bSpan = max(lhs.end, b.end) - min(lhs.start, b.start)
                return aSpan < bSpan
            } ?? rhs

        let minLon = min(lhs.start, best.start)
        let maxLon = max(lhs.end, best.end)
        let span = maxLon - minLon

        if span >= 360.0 {
            return BoundingBox(
                minLatitude: min(minLatitude, other.minLatitude),
                maxLatitude: max(maxLatitude, other.maxLatitude),
                minLongitude: -180.0,
                maxLongitude: 180.0
            )
        }

        return BoundingBox(
            minLatitude: min(minLatitude, other.minLatitude),
            maxLatitude: max(maxLatitude, other.maxLatitude),
            minLongitude: Self.normalizeLongitude(minLon),
            maxLongitude: Self.normalizeLongitude(maxLon)
        )
    }

    /// Narrowest longitude range covering `longitudes`, crossing the antimeridian when that's
    /// shorter. Naive min/max boxes such as Alaska's (the Aleutians straddle 180°) span almost
    /// the whole globe.
    func tightenedLongitudes(covering longitudes: [Double]) -> BoundingBox {
        let sorted = longitudes.sorted()
        guard let first = sorted.first, let last = sorted.last else { return self }
        // The narrowest covering interval is the complement of the largest gap between
        // neighbouring longitudes, counting the gap that wraps from `last` round to `first`.
        var gapStart = last
        var gapEnd = first + 360.0
        for (west, east) in zip(sorted, sorted.dropFirst()) where east - west > gapEnd - gapStart {
            gapStart = west
            gapEnd = east
        }
        // The covering interval runs east from the gap's end to its start. If the largest
        // gap is the wrap-around one, this is the plain (non-crossing) min/max box.
        return BoundingBox(
            minLatitude: minLatitude,
            maxLatitude: maxLatitude,
            minLongitude: gapEnd > 180.0 ? gapEnd - 360.0 : gapEnd,
            maxLongitude: gapStart
        )
    }

    private var unwrappedLongitudeInterval: (start: Double, end: Double) {
        let start = Self.normalizeLongitude360(minLongitude)
        let end = Self.normalizeLongitude360(maxLongitude)
        return (start, end < start ? end + 360.0 : end)
    }

    private static func normalizeLongitude360(_ longitude: Double) -> Double {
        let wrapped = longitude.truncatingRemainder(dividingBy: 360.0)
        return wrapped >= 0 ? wrapped : wrapped + 360.0
    }

    private static func normalizeLongitude(_ longitude: Double) -> Double {
        let normalized = normalizeLongitude360(longitude + 180.0) - 180.0
        return normalized == -180.0 && longitude > 0 ? 180.0 : normalized
    }
}

typealias Ring = [Coordinate]

struct Polygon: Sendable {
    let exterior: Ring
    let holes: [Ring]

    init(exterior: Ring, holes: [Ring] = []) {
        self.exterior = exterior
        self.holes = holes
    }
}

struct TieredGeometry: Sendable {
    let high: [Polygon]?
    let mid: [Polygon]?
    let low: [Polygon]?

    /// Degrees.
    private static let midTolerance = 0.03
    private static let lowTolerance = 0.12

    private static let lowMax = 700.0
    private static let midMax = 5_000.0

    static func tiered(from polygons: [Polygon]?) -> TieredGeometry {
        guard let polygons else { return TieredGeometry(high: nil, mid: nil, low: nil) }
        return TieredGeometry(
            high: polygons,
            mid: GeometrySimplifier.simplify(polygons, tolerance: midTolerance),
            low: GeometrySimplifier.simplify(polygons, tolerance: lowTolerance)
        )
    }

    func polygons(forZoomScale scale: Double) -> [Polygon] {
        switch scale {
        case ..<Self.lowMax: return low ?? mid ?? high ?? []
        case Self.lowMax..<Self.midMax: return mid ?? high ?? low ?? []
        default: return high ?? mid ?? low ?? []
        }
    }
}

struct Place: Identifiable, Sendable {
    let id: String
    let name: String
    let kind: PlaceKind
    /// For countries, the capital's coordinates.
    let location: Coordinate
    let bbox: BoundingBox
    let geometry: TieredGeometry
    /// Required for countries (checked at load); nil for capitals and cities, which pin at `location`.
    let labelAnchor: Coordinate?
    /// Set on countries and capitals only.
    let isoAlpha2: String?
    let subtitle: String?
    let labelDirection: LabelDirection

    var pinCoordinate: Coordinate { labelAnchor ?? location }

    var visitedLabel: String {
        guard let subtitle else { return name }
        return "\(name), \(subtitle)"
    }

    var isMicroState: Bool {
        (bbox.maxLatitude - bbox.minLatitude) < 0.05 && (bbox.maxLongitude - bbox.minLongitude) < 0.05
    }

    var flagEmoji: String? {
        guard let code = isoAlpha2, code.count == 2 else { return nil }
        let scalars = code.uppercased().unicodeScalars.compactMap {
            Unicode.Scalar($0.value + 127397)
        }
        guard scalars.count == 2 else { return nil }
        return scalars.map(String.init).joined()
    }
}
