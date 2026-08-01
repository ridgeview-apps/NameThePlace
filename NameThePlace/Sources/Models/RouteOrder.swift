import Foundation
import SwiftData

/// A player-customised route order for a group of paired courses.
///
/// The order is stored as canonical group keys (see `Node.groupKey`) rather than per-course
/// place IDs, so a single record drives both courses in a pair — reordering "Name the country"
/// reorders "Name the capital" in lockstep. Absent record means the authored order is used.
@Model final class RouteOrder {
    /// The shared route group these keys apply to (see `CourseEntry.routeGroupId`).
    @Attribute(.unique) var groupId: String
    /// Canonical group keys in the player's chosen order.
    var orderedKeys: [String]

    init(groupId: String, orderedKeys: [String]) {
        self.groupId = groupId
        self.orderedKeys = orderedKeys
    }
}
