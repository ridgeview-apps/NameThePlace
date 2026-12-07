import Foundation

enum PlaceKind: String, Codable, Sendable {
    case country
    case capital
    case city
    case lake
    /// Non-interactive context land (e.g. Scotland/Wales around the English
    /// counties): rendered as neutral fill, never questioned, labelled, or used
    /// as a distractor.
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

    /// Returns this box with its longitude range recomputed as the narrowest interval
    /// covering `longitudes`, wrapping across the antimeridian when that is shorter.
    /// Repairs naive min/max boxes such as Alaska's, whose Aleutian Islands straddle 180°
    /// and otherwise produce a box spanning almost the whole globe.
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
    /// Full source resolution — use when zoomed into a single country/state.
    let high: [Polygon]?
    /// Lightly simplified — use for regional views.
    let mid: [Polygon]?
    /// Heavily simplified — use for continental / world overview.
    let low: [Polygon]?

    /// RDP tolerances (degrees) for the coarse tiers. Both are far below one screen
    /// pixel at the zoom levels that select them, so simplification is invisible.
    private static let midTolerance = 0.03
    private static let lowTolerance = 0.12

    /// `zoomScale` breakpoints (see `CameraState.zoomScale`): below `lowMax` the whole
    /// continent/world is on screen, up to `midMax` is a regional view, and above that
    /// a single country/state fills the screen and full detail is worth the cost.
    private static let lowMax = 700.0
    private static let midMax = 5_000.0

    /// Builds the tiers from full-resolution polygons, simplifying once at load.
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
    /// Capital city or point of interest. Used as the pin for capital/city questions.
    let centroid: Coordinate
    let bbox: BoundingBox
    let geometry: TieredGeometry
    /// Visual center of the place for label and trail purposes.
    /// Required for countries (enforced at load time); nil for capitals/cities (pin IS the centroid).
    let labelAnchor: Coordinate?
    /// ISO 3166-1 alpha-2 country code (e.g. "DE"). Present on country and capital places.
    let isoAlpha2: String?
    /// Secondary label shown beneath the name, e.g. parent country name for capitals.
    /// Nil means no subtitle — render name only.
    let subtitle: String?
    /// Which side of the pin the visited label appears on. Defaults to below.
    let labelDirection: LabelDirection

    /// The map pin coordinate: labelAnchor for countries, centroid for capitals/cities.
    var pinCoordinate: Coordinate { labelAnchor ?? centroid }

    /// Label shown on the map after a place is answered. Includes subtitle when present.
    var visitedLabel: String {
        guard let subtitle else { return name }
        return "\(name), \(subtitle)"
    }

    /// True when the place's bounding box is too small for a polygon pulse to be visible
    /// at any useful geographic zoom level (bbox span < 0.05° in both axes).
    var isMicroState: Bool {
        (bbox.maxLatitude - bbox.minLatitude) < 0.05 && (bbox.maxLongitude - bbox.minLongitude) < 0.05
    }

    /// Unicode flag emoji derived from isoAlpha2 (e.g. "DE" → "🇩🇪"), or nil if unavailable.
    var flagEmoji: String? {
        guard let code = isoAlpha2, code.count == 2 else { return nil }
        let scalars = code.uppercased().unicodeScalars.compactMap {
            Unicode.Scalar($0.value + 127397)
        }
        guard scalars.count == 2 else { return nil }
        return scalars.map(String.init).joined()
    }
}
