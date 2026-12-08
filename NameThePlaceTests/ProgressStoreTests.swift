import Foundation
import SwiftData
import Testing

@testable import NameThePlace

@MainActor
struct ProgressStoreTests {

    private let modelContainer = ModelContainer.appContainer(isStoredInMemoryOnly: true)
    private let store: ProgressStore

    init() {
        store = ProgressStore(modelContext: modelContainer.mainContext)
    }

    // MARK: - Records

    @Test func firstFinishCreatesRecord() throws {
        store.saveRecord(courseResource: "europe", correctCount: 3, totalCount: 5)

        let record = try #require(try records().first)
        #expect(try records().count == 1)
        #expect(record.courseResource == "europe")
        #expect(record.bestCorrect == 3)
        #expect(record.bestTotal == 5)
    }

    @Test func betterScoreReplacesBest() throws {
        store.saveRecord(courseResource: "europe", correctCount: 3, totalCount: 5)
        store.saveRecord(courseResource: "europe", correctCount: 4, totalCount: 5)

        let record = try #require(try records().first)
        #expect(try records().count == 1)
        #expect(record.bestCorrect == 4)
    }

    @Test func worseScoreKeepsBestButUpdatesLastPlayed() throws {
        store.saveRecord(courseResource: "europe", correctCount: 4, totalCount: 5)
        let record = try #require(try records().first)
        record.lastPlayedDate = .distantPast

        store.saveRecord(courseResource: "europe", correctCount: 2, totalCount: 5)

        #expect(record.bestCorrect == 4)
        #expect(record.lastPlayedDate > .distantPast)
    }

    // MARK: - Saved game

    @Test func saveProgressStoresWhereThePlayerIs() throws {
        let session = try startedSession()
        try answerCorrectly(session)

        store.saveProgress(courseResource: "europe", session: session)

        let saved = try #require(try savedSessions().first)
        #expect(saved.courseResource == "europe")
        #expect(saved.currentNodeIndex == 1)
        #expect(saved.correctPlaceIds == ["A"])
        #expect(saved.missedPlaceIds.isEmpty)
        #expect(saved.playOrderPlaceIds == ["A", "B", "C"])
        #expect(saved.playbackMode == .inOrder)
    }

    @Test func saveProgressUpdatesTheExistingSave() throws {
        let session = try startedSession()
        store.saveProgress(courseResource: "europe", session: session)
        try answerCorrectly(session)

        store.saveProgress(courseResource: "europe", session: session)

        let saved = try #require(try savedSessions().first)
        #expect(try savedSessions().count == 1)
        #expect(saved.currentNodeIndex == 1)
    }

    @Test func savingAnotherCourseDropsTheOlderSave() throws {
        store.saveProgress(courseResource: "europe", session: try startedSession())
        store.saveProgress(courseResource: "africa", session: try startedSession())

        #expect(try savedSessions().map(\.courseResource) == ["africa"])
    }

    @Test func answeringTheLastQuestionDeletesTheSave() throws {
        let session = try startedSession(nodeCount: 1)
        store.saveProgress(courseResource: "europe", session: session)
        try answerCorrectly(session)

        store.saveProgress(courseResource: "europe", session: session)

        #expect(try savedSessions().isEmpty)
    }

    @Test func deleteSavedSessionRemovesTheSave() throws {
        store.saveProgress(courseResource: "europe", session: try startedSession())

        store.deleteSavedSession(for: "europe")

        #expect(try savedSessions().isEmpty)
    }

    // MARK: - Helpers

    private func startedSession(nodeCount: Int = 3) throws -> CourseSession {
        let nodes = ["A", "B", "C", "D", "E"].prefix(nodeCount).map { makeNode(placeId: $0) }
        let session = CourseSession(course: try makeCourse(nodes: Array(nodes)), places: fivePlaces)
        session.start()
        return session
    }

    private func answerCorrectly(_ session: CourseSession) throws {
        session.showQuestion()
        session.submitAnswer(try #require(session.currentPlace?.id))
    }

    private func records() throws -> [CourseRecord] {
        try modelContainer.mainContext.fetch(FetchDescriptor<CourseRecord>())
    }

    private func savedSessions() throws -> [SavedCourseSession] {
        try modelContainer.mainContext.fetch(FetchDescriptor<SavedCourseSession>())
    }
}
