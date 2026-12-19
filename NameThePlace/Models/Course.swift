import Foundation

struct Course: Identifiable, Codable, Sendable {
    let id: String
    let title: String
    let region: String
    /// Bundle resource name, without extension.
    let placesResource: String
    let nodes: [Node]
    let showContextLabels: Bool
    /// IDs of `world-land` features, not course places.
    let backgroundExcludeIds: [String]
    /// Bundle resource name of a line-geometry GeoJSON, without extension.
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
