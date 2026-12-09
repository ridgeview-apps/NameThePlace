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
    private let reviewPrompt: ReviewPromptStore

    init() throws {
        progress = ProgressStore(modelContext: modelContainer.mainContext)
        // A fresh, empty suite per test, so tests never touch the app's real defaults.
        let userDefaults = try #require(UserDefaults(suiteName: "GameStoreTests-\(UUID().uuidString)"))
        featureFlags = FeatureFlagsStore(userDefaults: userDefaults)
        reviewPrompt = ReviewPromptStore(userDefaults: userDefaults, appVersion: "1.0")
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
        let game = GameStore(progress: progress, featureFlags: featureFlags, reviewPrompt: reviewPrompt) { _ in
            throw LoadError()
        }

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
        answer(session, correctly: true)
        game.handleStateChange(session.state)
        #expect(try savedSessions().count == 1)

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

    // MARK: - Review prompt

    @Test func thirdGoodFinishRequestsAReviewAndPlayAgainCounts() async throws {
        let game = try makeGame()
        await game.startCourse("europe", playback: .inOrder).value
        var requests: [Bool] = []

        for _ in 0..<3 {
            try finish(game)
            requests.append(try #require(game.completionData).requestsReview)
            game.replay()
        }

        #expect(requests == [false, false, true])
    }

    @Test func lowScoreDoesNotRequestAReview() async throws {
        let game = try makeGame(nodeCount: 2)
        await game.startCourse("europe", playback: .inOrder).value
        try finish(game)
        game.replay()
        try finish(game)
        game.replay()

        let session = try #require(game.session)
        answer(session, correctly: true)
        answer(session, correctly: false)
        game.handleStateChange(session.state)

        #expect(try #require(game.completionData).requestsReview == false)
    }

    @Test func leavingDoesNotCountAsFinishing() async throws {
        let game = try makeGame()
        await game.startCourse("europe", playback: .inOrder).value
        answer(try #require(game.session), correctly: true)

        game.leaveCourse()

        #expect(reviewPrompt.finishedCourseCount == 0)
    }

    @Test func requestingAReviewSavesTheAppVersion() throws {
        let game = try makeGame()

        game.reviewRequested()

        #expect(reviewPrompt.lastRequestedAppVersion == "1.0")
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

    @Test func restartingACourseStartsItAgainInTheSameMode() async throws {
        featureFlags.flags.isFastPlayEnabled = true
        let game = try makeGame()
        await game.startCourse("europe", playback: .reverseOrder).value
        let oldSession = try #require(game.session)
        answer(oldSession, correctly: true)
        game.handleStateChange(oldSession.state)

        await game.restartCourse()?.value

        let session = try #require(game.session)
        #expect(session !== oldSession)
        #expect(session.state == .framingNode)
        #expect(session.sessionQuestionNumber == 1)
        #expect(session.correctPlaceIds.isEmpty)
        #expect(session.playbackMode == .reverseOrder)
        #expect(!game.isCourseSelectPresented)
        #expect(try savedSessions().isEmpty)
    }

    @Test func restartingDuringTheFeedbackPauseDoesNotSkipTheFirstPlace() async throws {
        featureFlags.flags.isFastPlayEnabled = true
        let game = try makeGame()
        await game.startCourse("europe", playback: .inOrder).value
        let session = try #require(game.session)
        session.showQuestion()
        session.submitAnswer("A")
        game.handleStateChange(session.state)

        await game.restartCourse()?.value

        let newSession = try #require(game.session)
        #expect(newSession.state == .framingNode)
        #expect(newSession.sessionQuestionNumber == 1)
        #expect(newSession.currentPlace?.id == "A")
    }

    @Test func leavingWithoutAnsweringKeepsTheOtherCoursesSave() async throws {
        let game = try makeGame()
        await game.startCourse("europe", playback: .inOrder).value
        answer(try #require(game.session), correctly: true)
        game.leaveCourse()

        await game.startCourse("asia", playback: .inOrder).value
        game.handleStateChange(try #require(game.session).state)
        game.leaveCourse()

        let saved = try #require(try savedSessions().first)
        #expect(try savedSessions().count == 1)
        #expect(saved.courseResource == "europe")
        #expect(saved.currentNodeIndex == 1)
    }

    @Test func leavingAResumedGameWithoutAnsweringKeepsItsSave() async throws {
        let game = try makeGame()
        await game.startCourse("europe", playback: .inOrder).value
        answer(try #require(game.session), correctly: true)
        game.leaveCourse()
        let saved = try #require(try savedSessions().first)
        let savedAt = saved.updatedAt

        await game.resume(saved).value
        game.handleStateChange(try #require(game.session).state)
        game.leaveCourse()

        #expect(try savedSessions().count == 1)
        #expect(saved.currentNodeIndex == 1)
        #expect(saved.updatedAt == savedAt)
    }

    @Test func answeringAfterResumingSavesTheNewProgress() async throws {
        let game = try makeGame()
        await game.startCourse("europe", playback: .inOrder).value
        answer(try #require(game.session), correctly: true)
        game.leaveCourse()

        await game.resume(try #require(try savedSessions().first)).value
        answer(try #require(game.session), correctly: false)
        game.leaveCourse()

        let saved = try #require(try savedSessions().first)
        #expect(saved.currentNodeIndex == 2)
        #expect(saved.correctPlaceIds == ["A"])
        #expect(saved.missedPlaceIds == ["B"])
    }

    @Test func discardingProgressDeletesTheSave() async throws {
        let game = try makeGame()
        await game.startCourse("europe", playback: .inOrder).value
        answer(try #require(game.session), correctly: true)
        game.leaveCourse()

        game.discardProgress(try #require(try savedSessions().first))

        #expect(try savedSessions().isEmpty)
    }

    // MARK: - Arrival label

    @Test func arrivalLabelFollowsTheAnsweredPlaceUntilTheNextFlightLands() async throws {
        featureFlags.flags.isFastPlayEnabled = true
        let game = try makeGame()
        await game.startCourse("europe", playback: .inOrder).value
        let session = try #require(game.session)
        session.showQuestion()

        session.submitAnswer("A")
        let feedbackPause = game.handleStateChange(session.state)
        #expect(game.arrivalLabel == ArrivalLabel(placeId: "A", phase: .held))

        await feedbackPause?.value
        #expect(session.state == .framingNode)
        #expect(game.arrivalLabel == ArrivalLabel(placeId: "A", phase: .followsFlight))

        await game.handleStateChange(session.state)?.value
        #expect(session.state == .questionShown)
        #expect(game.arrivalLabel == nil)
    }

    @Test func lastAnswerLabelShrinksAfterAPauseThatCarriesIntoCompletion() async throws {
        featureFlags.flags.isFastPlayEnabled = true
        let game = try makeGame(nodeCount: 2)
        await game.startCourse("europe", playback: .inOrder).value
        let session = try #require(game.session)
        answer(session, correctly: true)
        session.showQuestion()
        let expected = ArrivalLabel(placeId: "B", phase: .shrinksAfter(.milliseconds(400)))

        session.submitAnswer("B")
        let feedbackPause = game.handleStateChange(session.state)
        #expect(game.arrivalLabel == expected)

        await feedbackPause?.value
        game.handleStateChange(session.state)
        #expect(session.state == .finished)
        #expect(game.arrivalLabel == expected)
    }

    @Test(arguments: [(false, Duration.seconds(2.5)), (true, .milliseconds(400))])
    func lastAnswerHoldIsShorterWithFastPlay(isFastPlayEnabled: Bool, expected: Duration) throws {
        featureFlags.flags.isFastPlayEnabled = isFastPlayEnabled
        let game = try makeGame()
        #expect(game.lastAnswerLabelHold == expected)
    }

    @Test func playAgainClearsTheArrivalLabel() async throws {
        let game = try await makeFinishedGameWithArrivalLabel()

        game.replay()

        #expect(game.arrivalPlaceId == nil)
        #expect(game.arrivalLabel == nil)
    }

    @Test func choosingACourseClearsTheArrivalLabel() async throws {
        let game = try await makeFinishedGameWithArrivalLabel()

        game.chooseCourse()

        #expect(game.arrivalPlaceId == nil)
    }

    // MARK: - Helpers

    private func makeGame(nodeCount: Int = 3) throws -> GameStore {
        let nodes = ["A", "B", "C", "D", "E"].prefix(nodeCount).map { makeNode(placeId: $0) }
        let course = try makeCourse(nodes: Array(nodes))
        let game = GameStore(progress: progress, featureFlags: featureFlags, reviewPrompt: reviewPrompt) { _ in
            (course, fivePlaces)
        }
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

    /// Answers the last question the way `GameScreen` does, through `handleStateChange`, and
    /// waits for the feedback pause so the session has finished.
    private func answerLastQuestion(_ game: GameStore) async throws {
        let session = try #require(game.session)
        session.showQuestion()
        session.submitAnswer(session.currentPlace?.id ?? "")
        await game.handleStateChange(session.state)?.value
    }

    /// A finished two-question course whose last answer left an arrival label behind.
    private func makeFinishedGameWithArrivalLabel() async throws -> GameStore {
        featureFlags.flags.isFastPlayEnabled = true
        let game = try makeGame(nodeCount: 2)
        await game.startCourse("europe", playback: .inOrder).value
        answer(try #require(game.session), correctly: true)
        try await answerLastQuestion(game)
        game.handleStateChange(.finished)
        #expect(game.arrivalPlaceId != nil)
        return game
    }

    private func records() throws -> [CourseRecord] {
        try modelContainer.mainContext.fetch(FetchDescriptor<CourseRecord>())
    }

    private func savedSessions() throws -> [SavedCourseSession] {
        try modelContainer.mainContext.fetch(FetchDescriptor<SavedCourseSession>())
    }
}
