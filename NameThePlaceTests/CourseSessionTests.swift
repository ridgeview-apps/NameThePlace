import Testing
@testable import NameThePlace

@MainActor
struct CourseSessionTests {

    private func session(nodeCount: Int = 5, direction: CourseDirection = .forward) throws -> CourseSession {
        let nodes = ["A", "B", "C", "D", "E"].prefix(nodeCount).map { makeNode(placeId: $0) }
        return CourseSession(
            course: try makeCourse(nodes: Array(nodes)),
            places: fivePlaces,
            direction: direction
        )
    }

    @Test func startTransitionsToFramingNode() throws {
        let s = try session()
        s.start()
        #expect(s.state == .framingNode)
    }

    @Test func showQuestionTransitionsToQuestionShown() throws {
        let s = try session()
        s.start()
        s.showQuestion()
        #expect(s.state == .questionShown)
    }

    @Test func correctAnswerTransitionsToAnsweredCorrect() throws {
        let s = try session()
        s.start(); s.showQuestion()
        s.submitAnswer("A")
        #expect(s.state == .answered(isCorrect: true))
    }

    @Test func wrongAnswerTransitionsToAnsweredIncorrect() throws {
        let s = try session()
        s.start(); s.showQuestion()
        s.submitAnswer("B")  // first node is "A"
        #expect(s.state == .answered(isCorrect: false))
    }

    @Test func continueToNextMidCourseGoesToFramingNode() throws {
        let s = try session()
        s.start(); s.showQuestion()
        s.submitAnswer("A")
        s.continueToNext()
        #expect(s.state == .framingNode)
    }

    @Test func continueToNextAtLastNodeGoesToFinished() throws {
        let s = try session(nodeCount: 2)
        s.start()
        s.showQuestion(); s.submitAnswer("A"); s.continueToNext()
        s.showQuestion(); s.submitAnswer("B"); s.continueToNext()
        #expect(s.state == .finished)
    }

    @Test func backwardStartsAtLastNode() throws {
        let s = try session(direction: .backward)
        s.start()
        #expect(s.currentPlace?.id == "E")
    }

    @Test func backwardWalksNodesInReverse() throws {
        let s = try session(direction: .backward)
        s.start()
        var visited: [String] = []
        for _ in 0..<5 {
            visited.append(s.currentPlace?.id ?? "?")
            s.showQuestion()
            s.submitAnswer(s.currentPlace?.id ?? "")
            s.continueToNext()
        }
        #expect(visited == ["E", "D", "C", "B", "A"])
        #expect(s.state == .finished)
    }

    @Test func restartResetsAllState() throws {
        let s = try session()
        s.start()
        s.showQuestion(); s.submitAnswer("A")  // correct for node A
        s.continueToNext()
        s.showQuestion(); s.submitAnswer("A")  // wrong for node B

        s.restart()

        #expect(s.state == .framingNode)
        #expect(s.sessionNodeIndex == 0)
        #expect(s.correctPlaceIds.isEmpty)
        #expect(s.missedPlaceIds.isEmpty)
        #expect(s.contextCorrectPlaceIds.isEmpty)
        #expect(s.contextMissedPlaceIds.isEmpty)
        #expect(s.currentQuestion == nil)
    }
}
