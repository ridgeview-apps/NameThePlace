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

struct CameraFrame: Codable, Sendable {
    let bbox: BoundingBox
    /// Fraction of the bbox's size added on each side.
    let paddingFraction: Double
}

struct Node: Codable, Sendable {
    let placeId: String
    let questionType: QuestionType
    /// Nil frames the place's own bbox.
    let cameraOverride: CameraFrame?
    /// Seconds; only used when a course starts on this node.
    let startAnimationDuration: Double?
    /// Nil uses the nearest-N pool.
    let distractorPoolOverride: [String]?
    /// Removed before the nearest-N pick.
    let distractorExcludeIds: [String]?
    let contextPlaceIds: [String]?
}
