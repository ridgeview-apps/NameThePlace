import CoreGraphics
import Foundation

/// Pure Web Mercator (EPSG:3857) projection utilities.
///
/// World space is the normalized unit square [0, 1] × [0, 1]:
/// x increases eastward, y increases southward, with the origin at the northwest corner.
/// This matches the standard slippy-map tile convention.
enum MapProjection {

    /// Converts a geographic coordinate to a Web Mercator world point in [0, 1] × [0, 1].
    /// Latitude is clamped to ±85.0511° — the standard Web Mercator limit — so the formula
    /// never receives ±90°, which would produce ±infinity and corrupt path rendering.
    static func worldPoint(for coordinate: Coordinate) -> CGPoint {
        let x = (normalizeLongitude(coordinate.longitude) + 180.0) / 360.0
        let clampedLat = max(-85.05112877980659, min(85.05112877980659, coordinate.latitude))
        let latRad = clampedLat * .pi / 180.0
        let y = (1.0 - log(tan(.pi / 4.0 + latRad / 2.0)) / .pi) / 2.0
        return CGPoint(x: x, y: y)
    }

    /// Converts a Web Mercator world point in [0, 1] × [0, 1] back to a geographic coordinate.
    static func coordinate(for worldPoint: CGPoint) -> Coordinate {
        let longitude = normalizeLongitude(worldPoint.x * 360.0 - 180.0)
        let latitude = (atan(exp((1.0 - 2.0 * worldPoint.y) * .pi)) * 2.0 - .pi / 2.0) * 180.0 / .pi
        return Coordinate(latitude: latitude, longitude: longitude)
    }

    /// The world-space rectangle corresponding to a geographic bounding box.
    /// Note: higher latitudes project to smaller y values (north is up on screen).
    static func worldRect(for bbox: BoundingBox) -> CGRect {
        let nw = worldPoint(
            for: Coordinate(latitude: bbox.maxLatitude, longitude: bbox.minLongitude)
        )
        let se = worldPoint(
            for: Coordinate(latitude: bbox.minLatitude, longitude: bbox.maxLongitude)
        )
        let eastX = bbox.crossesAntimeridian ? se.x + 1.0 : se.x
        return CGRect(x: nw.x, y: nw.y, width: eastX - nw.x, height: se.y - nw.y)
    }

    private static func normalizeLongitude(_ longitude: Double) -> Double {
        let shifted = (longitude + 180.0).truncatingRemainder(dividingBy: 360.0)
        let positive = shifted >= 0 ? shifted : shifted + 360.0
        let normalized = positive - 180.0
        return normalized == -180.0 && longitude > 0 ? 180.0 : normalized
    }
}
