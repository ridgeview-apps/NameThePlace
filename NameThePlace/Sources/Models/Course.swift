import Foundation

/// A named entry point into a course route, letting players begin from a geographic sub-region.
struct StartPoint: Codable, Sendable {
    let name: String
    let nodeIndex: Int
}

struct Course: Identifiable, Codable, Sendable {
    let id: String
    let title: String
    let region: String
    /// Bundle resource name (no extension) of the GeoJSON places file for this course.
    let placesResource: String
    let nodes: [Node]
    /// When true, context place name labels are shown on-map during questions (e.g. country name during a capital question).
    let showContextLabels: Bool
    /// Named geographic entry points into the route. When present, exposes a start-point menu on the course row.
    let startPoints: [StartPoint]?
    /// Extra world-land feature IDs to remove from the background when this course is active.
    let backgroundExcludeIds: [String]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        region = try c.decode(String.self, forKey: .region)
        placesResource = try c.decode(String.self, forKey: .placesResource)
        nodes = try c.decode([Node].self, forKey: .nodes)
        showContextLabels = try c.decodeIfPresent(Bool.self, forKey: .showContextLabels) ?? false
        startPoints = try c.decodeIfPresent([StartPoint].self, forKey: .startPoints)
        backgroundExcludeIds =
            try c.decodeIfPresent([String].self, forKey: .backgroundExcludeIds) ?? []
    }
}
