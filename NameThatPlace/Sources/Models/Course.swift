import Foundation

struct Course: Identifiable, Codable, Sendable {
    let id: String
    let title: String
    let region: String
    /// Bundle resource name (no extension) of the GeoJSON places file for this course.
    let placesResource: String
    let nodes: [Node]
}
