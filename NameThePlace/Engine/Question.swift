import Foundation

struct Question: Sendable {
    let node: Node
    let correctPlace: Place
    /// Up to four, shuffled, always including `correctPlace`.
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
