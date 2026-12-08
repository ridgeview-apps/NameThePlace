import Foundation
import Testing
@testable import NameThePlace

@MainActor
struct QuestionTests {

    private func questionAtFirstNode() throws -> (CourseSession, Question) {
        let nodes = ["A", "B", "C", "D", "E"].map { makeNode(placeId: $0) }
        let s = CourseSession(course: try makeCourse(nodes: nodes), places: fivePlaces)
        s.start(); s.showQuestion()
        return (s, try #require(s.currentQuestion))
    }

    @Test func correctPlaceMatchesNodePlaceId() throws {
        let (s, q) = try questionAtFirstNode()
        #expect(q.correctPlace.id == s.currentNode?.placeId)
    }

    @Test func optionCountIsFour() throws {
        let (_, q) = try questionAtFirstNode()
        #expect(q.options.count == 4)
    }

    @Test func optionsContainCorrectPlace() throws {
        let (_, q) = try questionAtFirstNode()
        #expect(q.options.contains { $0.id == q.correctPlace.id })
    }

    @Test func optionsHaveNoDuplicates() throws {
        let (_, q) = try questionAtFirstNode()
        let ids = q.options.map(\.id)
        #expect(ids.count == Set(ids).count)
    }

    @Test func regionQuestionPromptsUseGenericSubnationalWording() {
        let regionNode = makeNode(placeId: "BC", questionType: .mcqRegionName)
        let capitalNode = makeNode(placeId: "BC-CAP", questionType: .mcqRegionCapitalName)

        let regionQuestion = Question(
            node: regionNode,
            correctPlace: makePlace(id: "BC", name: "British Columbia"),
            options: []
        )
        let capitalQuestion = Question(
            node: capitalNode,
            correctPlace: makePlace(id: "BC-CAP", name: "Victoria", kind: .capital),
            options: []
        )

        #expect(String(localized: regionQuestion.prompt) == "Name the province or territory")
        #expect(String(localized: capitalQuestion.prompt) == "Name the capital")
    }
}
