import Foundation

/// Applies a saved route order (a list of `Node.groupKey`s) to a course's nodes.
enum RouteResolver {
    /// Returns `nodes` stably reordered to match `savedKeys`.
    ///
    /// Nodes whose `groupKey` isn't present in `savedKeys` (e.g. Vatican, which has a country
    /// node but no capital node, so it's absent from a capital-course-authored order) are kept
    /// in their authored relative order at the end. An empty `savedKeys` returns `nodes` unchanged.
    static func ordered(_ nodes: [Node], by savedKeys: [String]) -> [Node] {
        guard !savedKeys.isEmpty else { return nodes }
        var rank: [String: Int] = [:]
        for (index, key) in savedKeys.enumerated() where rank[key] == nil {
            rank[key] = index
        }
        let fallbackBase = savedKeys.count
        return
            nodes
            .enumerated()
            .sorted { lhs, rhs in
                let lRank = rank[lhs.element.groupKey] ?? (fallbackBase + lhs.offset)
                let rRank = rank[rhs.element.groupKey] ?? (fallbackBase + rhs.offset)
                return lRank < rRank
            }
            .map(\.element)
    }
}
