import Foundation

enum GeometrySimplifier {
    /// Drops rings that collapse below 4 points; nil only if nothing survives.
    static func simplify(_ polygons: [Polygon], tolerance: Double) -> [Polygon]? {
        let simplified = polygons.compactMap { polygon -> Polygon? in
            let exterior = simplifyRing(polygon.exterior, tolerance: tolerance)
            guard exterior.count >= 4 else { return nil }
            let holes = polygon.holes.compactMap { hole -> Ring? in
                let ring = simplifyRing(hole, tolerance: tolerance)
                return ring.count >= 4 ? ring : nil
            }
            return Polygon(exterior: exterior, holes: holes)
        }
        return simplified.isEmpty ? nil : simplified
    }

    /// RDP needs fixed endpoints, so the closed ring is split at the vertex farthest from its start
    /// and each arc is simplified separately.
    private static func simplifyRing(_ ring: Ring, tolerance: Double) -> Ring {
        var points = ring
        if points.count > 1, points.first == points.last { points.removeLast() }
        guard points.count > 4 else { return ring }

        var farthest = 0
        var maxDistance = -1.0
        for index in 1..<points.count {
            let distance = squaredDistance(points[0], points[index])
            if distance > maxDistance {
                maxDistance = distance
                farthest = index
            }
        }

        let firstArc = Array(points[0...farthest])
        let secondArc = Array(points[farthest...]) + [points[0]]
        var result = douglasPeucker(firstArc, tolerance: tolerance)
        result.removeLast()  // drop the shared split vertex before appending the second arc
        result.append(contentsOf: douglasPeucker(secondArc, tolerance: tolerance))

        return result.count >= 4 ? result : ring
    }

    private static func douglasPeucker(_ points: [Coordinate], tolerance: Double) -> [Coordinate] {
        guard points.count > 2 else { return points }
        let toleranceSquared = tolerance * tolerance
        var keep = [Bool](repeating: false, count: points.count)
        keep[0] = true
        keep[points.count - 1] = true

        var stack = [(0, points.count - 1)]
        while let (start, end) = stack.popLast() {
            var maxDistance = 0.0
            var index = -1
            if end > start + 1 {
                for i in (start + 1)..<end {
                    let distance = perpendicularSquaredDistance(points[i], points[start], points[end])
                    if distance > maxDistance {
                        maxDistance = distance
                        index = i
                    }
                }
            }
            if index != -1, maxDistance > toleranceSquared {
                keep[index] = true
                stack.append((start, index))
                stack.append((index, end))
            }
        }

        return zip(points, keep).compactMap { $1 ? $0 : nil }
    }

    private static func squaredDistance(_ a: Coordinate, _ b: Coordinate) -> Double {
        let dx = a.longitude - b.longitude
        let dy = a.latitude - b.latitude
        return dx * dx + dy * dy
    }

    /// Treats lon/lat as planar, which is fine at these tolerances.
    private static func perpendicularSquaredDistance(
        _ point: Coordinate,
        _ a: Coordinate,
        _ b: Coordinate
    ) -> Double {
        var dx = b.longitude - a.longitude
        var dy = b.latitude - a.latitude
        if dx != 0 || dy != 0 {
            let t =
                ((point.longitude - a.longitude) * dx + (point.latitude - a.latitude) * dy)
                / (dx * dx + dy * dy)
            if t > 1 {
                dx = point.longitude - b.longitude
                dy = point.latitude - b.latitude
            } else if t > 0 {
                dx = point.longitude - (a.longitude + dx * t)
                dy = point.latitude - (a.latitude + dy * t)
            } else {
                dx = point.longitude - a.longitude
                dy = point.latitude - a.latitude
            }
        } else {
            dx = point.longitude - a.longitude
            dy = point.latitude - a.latitude
        }
        return dx * dx + dy * dy
    }
}
