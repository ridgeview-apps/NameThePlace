import Foundation
import SwiftData
import Testing

@testable import NameThePlace

/// Drives the session by hand and calls `handleStateChange` the way `GameScreen`'s
/// `.onChange` does, so no camera flights or feedback pauses run on their own.
@MainActor
struct GameStoreTests {

    private struct LoadError: Error {}

    private let modelContainer = ModelContainer.appContainer(isStoredInMemoryOnly: true)
    private let progress: ProgressStore
    private let featureFlags: FeatureFlagsStore

    init() throws {
        progress = ProgressStore(modelContext: modelContainer.mainContext)
        // A fresh, empty suite per test, so tests never touch the app's real defaults.
        featureFlags = FeatureFlagsStore(
            userDefaults: try #require(UserDefaults(suiteName: "GameStoreTests-\(UUID().uuidString)"))
        )
    }

    // MARK: - Starting

    @Test func startingACourseHidesCourseSelectAndStartsTheSession() async throws {
        let game = try makeGame()

        await game.startCourse("europe", playback: .reverseOrder).value

        let session = try #require(game.session)
        #expect(!game.isCourseSelectPresented)
        #expect(game.selectedCourseResource == "europe")
        #expect(session.state == .framingNode)
        #expect(session.playbackMode == .reverseOrder)
        #expect(game.mapPlaces.count == fivePlaces.count)
    }

    @Test func courseThatFailsToLoadReturnsToCourseSelect() async {
        let game = GameStore(progress: progress, featureFlags: featureFlags) { _ in throw LoadError() }

        await game.startCourse("europe", playback: .inOrder).value

        #expect(game.session == nil)
        #expect(game.selectedCourseResource == nil)
        #expect(game.isCourseSelectPresented)
    }

    // MARK: - Finishing

    @Test func finishingShowsCompletionSavesRecordAndDeletesSave() async throws {
        let game = try makeGame(nodeCount: 2)
        await game.startCourse("europe", playback: .inOrder).value
        let session = try #require(game.session)
        game.handleStateChange(session.state)
        #expect(try savedSessions().count == 1)

        answer(session, correctly: true)
        answer(session, correctly: false)
        game.handleStateChange(session.state)

        let completion = try #require(game.completionData)
        #expect(game.isCompletionSheetPresented)
        #expect(completion.courseTitle == "Test")
        #expect(completion.correctCount == 1)
        #expect(completion.totalCount == 2)
        #expect(completion.missedEntries.map(\.name) == ["Beta"])
        #expect(completion.playbackMode == .inOrder)

        let record = try #require(try records().first)
        #expect(record.courseResource == "europe")
        #expect(record.bestCorrect == 1)
        #expect(record.bestTotal == 2)
        #expect(try savedSessions().isEmpty)
    }

    @Test func playAgainKeepsThePlaybackMode() async throws {
        let game = try makeGame()
        await game.startCourse("europe", playback: .reverseOrder).value
        try finish(game)

        game.replay()

        let session = try #require(game.session)
        #expect(game.completionData == nil)
        #expect(session.state == .framingNode)
        #expect(session.playbackMode == .reverseOrder)
        #expect(session.correctPlaceIds.isEmpty)
    }

    @Test func shuffleStartsARandomSession() async throws {
        let game = try makeGame()
        await game.startCourse("europe", playback: .inOrder).value
        try finish(game)

        await game.shuffle()?.value

        let session = try #require(game.session)
        #expect(game.completionData == nil)
        #expect(session.state == .framingNode)
        #expect(session.playbackMode == .random)
    }

    @Test func chooseCourseClosesTheCourse() async throws {
        let game = try makeGame()
        await game.startCourse("europe", playback: .inOrder).value
        try finish(game)

        game.chooseCourse()

        #expect(game.session == nil)
        #expect(game.selectedCourseResource == nil)
        #expect(game.completionData == nil)
        #expect(game.isCourseSelectPresented)
    }

    // MARK: - Leaving and resuming

    @Test func leavingKeepsProgress() async throws {
        let game = try makeGame()
        await game.startCourse("europe", playback: .inOrder).value
        answer(try #require(game.session), correctly: true)

        game.leaveCourse()

        let saved = try #require(try savedSessions().first)
        #expect(saved.courseResource == "europe")
        #expect(saved.currentNodeIndex == 1)
        #expect(saved.correctPlaceIds == ["A"])
        #expect(game.session == nil)
        #expect(game.isCourseSelectPresented)
    }

    @Test func continueResumesWhereThePlayerLeft() async throws {
        let game = try makeGame()
        await game.startCourse("europe", playback: .reverseOrder).value
        answer(try #require(game.session), correctly: true)
        game.leaveCourse()

        await game.resume(try #require(try savedSessions().first)).value

        let session = try #require(game.session)
        #expect(!game.isCourseSelectPresented)
        #expect(session.state == .framingNode)
        #expect(session.sessionQuestionNumber == 2)
        #expect(session.correctPlaceIds == ["C"])
        #expect(session.playbackMode == .reverseOrder)
    }

    @Test func startingOverDeletesProgress() async throws {
        let game = try makeGame()
        await game.startCourse("europe", playback: .inOrder).value
        answer(try #require(game.session), correctly: true)
        game.leaveCourse()

        await game.startOver(try #require(try savedSessions().first), playback: .random).value

        let session = try #require(game.session)
        #expect(try savedSessions().isEmpty)
        #expect(session.sessionQuestionNumber == 1)
        #expect(session.correctPlaceIds.isEmpty)
        #expect(session.playbackMode == .random)
    }

    @Test func discardingProgressDeletesTheSave() async throws {
        let game = try makeGame()
        await game.startCourse("europe", playback: .inOrder).value
        game.leaveCourse()

        game.discardProgress(try #require(try savedSessions().first))

        #expect(try savedSessions().isEmpty)
    }

    // MARK: - Helpers

    private func makeGame(nodeCount: Int = 3) throws -> GameStore {
        let nodes = ["A", "B", "C", "D", "E"].prefix(nodeCount).map { makeNode(placeId: $0) }
        let course = try makeCourse(nodes: Array(nodes))
        let game = GameStore(progress: progress, featureFlags: featureFlags) { _ in (course, fivePlaces) }
        game.camera.viewportSize = CGSize(width: 390, height: 844)
        return game
    }

    /// Answers the current question and moves on to the next one, or finishes the course.
    private func answer(_ session: CourseSession, correctly: Bool) {
        session.showQuestion()
        let correctId = session.currentPlace?.id
        let wrongId = fivePlaces.keys.sorted().first { $0 != correctId }
        session.submitAnswer((correctly ? correctId : wrongId) ?? "")
        session.continueToNext()
    }

    /// Answers every remaining question correctly and finishes the course.
    private func finish(_ game: GameStore) throws {
        let session = try #require(game.session)
        while session.state != .finished {
            answer(session, correctly: true)
        }
        game.handleStateChange(session.state)
    }

    private func records() throws -> [CourseRecord] {
        try modelContainer.mainContext.fetch(FetchDescriptor<CourseRecord>())
    }

    private func savedSessions() throws -> [SavedCourseSession] {
        try modelContainer.mainContext.fetch(FetchDescriptor<SavedCourseSession>())
    }
}
