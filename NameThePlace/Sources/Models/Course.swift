import Foundation

struct Course: Identifiable, Codable, Sendable {
    let id: String
    let title: String
    let region: String
    /// Bundle resource name (no extension) of the GeoJSON places file for this course.
    let placesResource: String
    let nodes: [Node]
    /// When true, context place name labels are shown on-map during questions (e.g. country name during a capital question).
    let showContextLabels: Bool
    /// Extra world-land feature IDs to remove from the background when this course is active.
    let backgroundExcludeIds: [String]
    /// Optional GeoJSON resource of line geometry drawn as a dashed internal border
    /// over the course fills (e.g. the Republic of Ireland / Northern Ireland border).
    let borderOverlayResource: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        region = try c.decode(String.self, forKey: .region)
        placesResource = try c.decode(String.self, forKey: .placesResource)
        nodes = try c.decode([Node].self, forKey: .nodes)
        showContextLabels = try c.decodeIfPresent(Bool.self, forKey: .showContextLabels) ?? false
        backgroundExcludeIds =
            try c.decodeIfPresent([String].self, forKey: .backgroundExcludeIds) ?? []
        borderOverlayResource = try c.decodeIfPresent(
            String.self,
            forKey: .borderOverlayResource
        )
    }
}
