import Testing
@testable import NameThePlace

@MainActor
struct CourseSessionTests {

    private func session(
        nodeCount: Int = 5,
        orderedNodes: [Node]? = nil,
        playback: PlaybackMode = .inOrder
    ) throws -> CourseSession {
        let nodes = ["A", "B", "C", "D", "E"].prefix(nodeCount).map { makeNode(placeId: $0) }
        return CourseSession(
            course: try makeCourse(nodes: Array(nodes)),
            places: fivePlaces,
            orderedNodes: orderedNodes ?? Array(nodes),
            playback: playback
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

    @Test func customOrderStartsAtFirstProvidedNode() throws {
        let reversed = ["E", "D", "C", "B", "A"].map { makeNode(placeId: $0) }
        let s = try session(orderedNodes: reversed)
        s.start()
        #expect(s.currentPlace?.id == "E")
    }

    @Test func walksNodesInProvidedOrder() throws {
        let custom = ["C", "A", "E", "B", "D"].map { makeNode(placeId: $0) }
        let s = try session(orderedNodes: custom)
        s.start()
        var visited: [String] = []
        for _ in 0..<5 {
            visited.append(s.currentPlace?.id ?? "?")
            s.showQuestion()
            s.submitAnswer(s.currentPlace?.id ?? "")
            s.continueToNext()
        }
        #expect(visited == ["C", "A", "E", "B", "D"])
        #expect(s.state == .finished)
    }

    @Test func randomPlaybackVisitsEveryNodeOnce() throws {
        let s = try session(playback: .random)
        s.start()
        var visited: [String] = []
        for _ in 0..<5 {
            visited.append(s.currentPlace?.id ?? "?")
            s.showQuestion()
            s.submitAnswer(s.currentPlace?.id ?? "")
            s.continueToNext()
        }
        #expect(visited.sorted() == ["A", "B", "C", "D", "E"])
        #expect(s.state == .finished)
    }

    @Test func reversePlaybackWalksNodesBackward() throws {
        let s = try session(playback: .reverseOrder)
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

    @Test func restoredSessionStartsAtSavedNodeAndKeepsProgress() throws {
        let orderedNodes = ["C", "A", "E", "B", "D"].map { makeNode(placeId: $0) }
        let s = CourseSession(
            course: try makeCourse(nodes: orderedNodes),
            places: fivePlaces,
            orderedNodes: orderedNodes,
            savedPlayOrderPlaceIds: ["C", "A", "E", "B", "D"],
            currentNodeIndex: 2,
            correctPlaceIds: ["C"],
            missedPlaceIds: ["A"],
            playback: .inOrder
        )

        #expect(s.state == .framingNode)
        #expect(s.currentPlace?.id == "E")
        #expect(s.sessionNodeIndex == 2)
        #expect(s.correctPlaceIds == ["C"])
        #expect(s.missedPlaceIds == ["A"])
        #expect(s.playOrderPlaceIds == ["C", "A", "E", "B", "D"])
    }
}
