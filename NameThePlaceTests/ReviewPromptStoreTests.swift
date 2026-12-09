import Foundation
import Testing

@testable import NameThePlace

@MainActor
struct ReviewPromptStoreTests {

    /// A fresh, empty suite per test, so tests never touch the app's real defaults.
    private let userDefaults: UserDefaults

    init() throws {
        userDefaults = try #require(UserDefaults(suiteName: "ReviewPromptStoreTests-\(UUID().uuidString)"))
    }

    // MARK: - Decision

    @Test func asksAfterEnoughFinishedCoursesWithAGoodScore() {
        #expect(shouldRequestReview(finishedCourseCount: 3, correctCount: 8, totalCount: 10))
    }

    @Test func waitsForEnoughFinishedCourses() {
        #expect(!shouldRequestReview(finishedCourseCount: 2, correctCount: 10, totalCount: 10))
    }

    @Test(arguments: [(7, 10, true), (69, 100, false), (0, 10, false)])
    func needsAtLeastSeventyPercent(correctCount: Int, totalCount: Int, expected: Bool) {
        #expect(
            shouldRequestReview(finishedCourseCount: 3, correctCount: correctCount, totalCount: totalCount)
                == expected
        )
    }

    @Test func neverAsksForAnEmptyCourse() {
        #expect(!shouldRequestReview(finishedCourseCount: 3, correctCount: 0, totalCount: 0))
    }

    @Test func asksOncePerAppVersion() {
        #expect(!shouldRequestReview(finishedCourseCount: 3, lastRequestedAppVersion: "1.0"))
        #expect(shouldRequestReview(finishedCourseCount: 3, lastRequestedAppVersion: "0.9"))
    }

    // MARK: - Store

    @Test func startsWithNothingSaved() {
        let store = makeStore()

        #expect(store.finishedCourseCount == 0)
        #expect(store.lastRequestedAppVersion == nil)
    }

    @Test func asksOnTheThirdGoodFinish() {
        let store = makeStore()

        #expect(!store.recordFinishedCourse(correctCount: 10, totalCount: 10))
        #expect(!store.recordFinishedCourse(correctCount: 10, totalCount: 10))
        #expect(store.recordFinishedCourse(correctCount: 10, totalCount: 10))
    }

    @Test func aRequestSavesTheVersionAndRestartsTheCount() {
        let store = makeStore()
        for _ in 0..<3 { _ = store.recordFinishedCourse(correctCount: 10, totalCount: 10) }

        store.recordReviewRequested()

        #expect(store.finishedCourseCount == 0)
        #expect(store.lastRequestedAppVersion == "1.0")
        for _ in 0..<3 { #expect(!store.recordFinishedCourse(correctCount: 10, totalCount: 10)) }
    }

    @Test func theNextVersionNeedsThreeMoreFinishes() {
        makeStore().recordReviewRequested()

        let nextVersion = makeStore(appVersion: "1.1")
        #expect(!nextVersion.recordFinishedCourse(correctCount: 10, totalCount: 10))
        #expect(!nextVersion.recordFinishedCourse(correctCount: 10, totalCount: 10))
        #expect(nextVersion.recordFinishedCourse(correctCount: 10, totalCount: 10))
    }

    @Test func savesForTheNextLaunch() {
        let store = makeStore()
        _ = store.recordFinishedCourse(correctCount: 5, totalCount: 10)
        _ = store.recordFinishedCourse(correctCount: 5, totalCount: 10)

        #expect(makeStore().finishedCourseCount == 2)
    }

    // MARK: - Helpers

    private func makeStore(appVersion: String = "1.0") -> ReviewPromptStore {
        ReviewPromptStore(userDefaults: userDefaults, appVersion: appVersion)
    }

    private func shouldRequestReview(
        finishedCourseCount: Int,
        correctCount: Int = 10,
        totalCount: Int = 10,
        lastRequestedAppVersion: String? = nil
    ) -> Bool {
        ReviewPromptStore.shouldRequestReview(
            finishedCourseCount: finishedCourseCount,
            correctCount: correctCount,
            totalCount: totalCount,
            appVersion: "1.0",
            lastRequestedAppVersion: lastRequestedAppVersion
        )
    }
}
