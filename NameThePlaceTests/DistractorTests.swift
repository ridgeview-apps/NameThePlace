import Testing
@testable import NameThePlace

@MainActor
struct DistractorTests {

    private func question(node: Node) throws -> Question {
        let other = makeNode(placeId: node.placeId == "A" ? "B" : "A")
        let s = CourseSession(course: try makeCourse(nodes: [node, other]), places: fivePlaces)
        s.start(); s.showQuestion()
        return try #require(s.currentQuestion)
    }

    @Test func correctPlaceAppearsExactlyOnce() throws {
        let q = try question(node: makeNode(placeId: "A"))
        #expect(q.options.filter { $0.id == q.correctPlace.id }.count == 1)
    }

    @Test func allOptionsSameKindAsCorrectPlace() throws {
        let q = try question(node: makeNode(placeId: "A"))
        #expect(q.options.allSatisfy { $0.kind == q.correctPlace.kind })
    }

    @Test func distractorPoolOverrideIsUsed() throws {
        let node = makeNode(placeId: "A", distractorPoolOverride: ["C", "D", "E"])
        let q = try question(node: node)
        let distractorIds = Set(q.options.map(\.id)).subtracting(["A"])
        #expect(distractorIds == ["C", "D", "E"])
    }

    @Test func excludedPlacesAreAbsentFromDistractors() throws {
        let node = makeNode(placeId: "A", distractorExcludeIds: ["B", "C"])
        let q = try question(node: node)
        let distractorIds = q.options.map(\.id).filter { $0 != "A" }
        #expect(!distractorIds.contains("B"))
        #expect(!distractorIds.contains("C"))
    }

    @Test func nextNodeIsAbsentFromDistractors() throws {
        let q = try question(node: makeNode(placeId: "A"))
        let distractorIds = q.options.map(\.id).filter { $0 != "A" }
        #expect(!distractorIds.contains("B"))
    }

    @Test func nextNodeOverrideDistractorIsBackfilled() throws {
        let node = makeNode(placeId: "A", distractorPoolOverride: ["B", "C", "D"])
        let q = try question(node: node)
        let distractorIds = Set(q.options.map(\.id)).subtracting(["A"])
        #expect(distractorIds == ["C", "D", "E"])
    }
}
