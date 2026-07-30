import Foundation

/// Custom, per-course labels for the two directions a route can be played in.
/// `forward` follows the authored node order; `backward` reverses it.
struct DirectionLabels: Codable, Sendable, Equatable {
    let forward: String
    let backward: String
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
    /// Custom labels for the forward/backward runs. When present, exposes a "Travel direction"
    /// picker on the course row; absent means the course is forward-only.
    let directionLabels: DirectionLabels?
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
        directionLabels = try c.decodeIfPresent(DirectionLabels.self, forKey: .directionLabels)
        backgroundExcludeIds =
            try c.decodeIfPresent([String].self, forKey: .backgroundExcludeIds) ?? []
    }
}
