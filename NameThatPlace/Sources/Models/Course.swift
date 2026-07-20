import Foundation

struct Course: Identifiable, Codable, Sendable {
    let id: String
    let title: String
    let region: String
    let nodes: [Node]
}
