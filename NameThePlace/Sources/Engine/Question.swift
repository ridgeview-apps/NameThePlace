/// A single MCQ question generated for a course node.
struct Question: Sendable {
    let node: Node
    let correctPlace: Place
    /// Four answer options in shuffled order; the correct place is one of them.
    let options: [Place]

    var prompt: String {
        switch node.questionType {
        case .mcqCountryName: "Name the country"
        case .mcqCapitalName: "Name the capital"
        case .mcqStateName: "Name the state"
        case .mcqStateCapitalName: "Name the state capital"
        case .mcqRegionName: "Name the province or territory"
        case .mcqRegionCapitalName: "Name the capital"
        case .mcqCountyName: "Name the county"
        case .mcqCouncilAreaName: "Name the council area"
        }
    }

    func isCorrect(_ placeId: String) -> Bool { placeId == correctPlace.id }
}
