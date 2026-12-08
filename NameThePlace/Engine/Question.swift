import Foundation

/// A single MCQ question generated for a course node.
struct Question: Sendable {
    let node: Node
    let correctPlace: Place
    /// Four answer options in shuffled order; the correct place is one of them.
    let options: [Place]

    var prompt: LocalizedStringResource {
        switch node.questionType {
        case .mcqCountryName: .questionPromptCountry
        case .mcqCapitalName, .mcqRegionCapitalName: .questionPromptCapital
        case .mcqStateName: .questionPromptState
        case .mcqStateCapitalName: .questionPromptStateCapital
        case .mcqRegionName: .questionPromptProvince
        case .mcqCountyName: .questionPromptCounty
        case .mcqCouncilAreaName: .questionPromptCouncilArea
        }
    }

    func isCorrect(_ placeId: String) -> Bool { placeId == correctPlace.id }
}
