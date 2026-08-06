import Foundation

enum QuestionType: String, Codable, Sendable {
    case mcqCountryName
    case mcqCapitalName
    case mcqStateName
    case mcqStateCapitalName
    case mcqRegionName
    case mcqRegionCapitalName
    case mcqCountyName
    case mcqCouncilAreaName
}

/// Explicit camera framing for a node, overriding the default bbox-derived frame.
struct CameraFrame: Codable, Sendable {
    let bbox: BoundingBox
    /// Symmetric padding applied to all four sides as a fraction of the bbox dimensions.
    let paddingFraction: Double
}

struct Node: Codable, Sendable {
    let placeId: String
    let questionType: QuestionType
    /// When set, overrides the automatic bbox framing derived from the place's geometry.
    let cameraOverride: CameraFrame?
    /// Optional first-node camera animation duration in seconds, used only when a course starts on this node.
    let startAnimationDuration: Double?
    /// When set, restricts distractor selection to this explicit pool instead of the default nearest-N algorithm.
    let distractorPoolOverride: [String]?
    /// Place IDs to exclude from the distractor pool, applied before the nearest-N algorithm.
    /// Use for geographically misleading neighbours (e.g. exclude Vatican from Italy's pool and vice versa).
    let distractorExcludeIds: [String]?
    /// Place IDs whose polygons should be highlighted as geographic context during this question (e.g. the parent country for a capital question).
    let contextPlaceIds: [String]?

    /// Identity shared with the matching node in a paired course, used to align a
    /// country course with its capital course when reordering a route. A country/state
    /// node keys on its own `placeId`; a capital node keys on its parent country id
    /// (its first `contextPlaceIds` entry), so both resolve to the same country.
    var groupKey: String { contextPlaceIds?.first ?? placeId }
}
