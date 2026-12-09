import Foundation

/// Decides when to ask for an App Store review: after a few finished courses, on a good score,
/// and at most once per app version. Saves what it needs in `UserDefaults`.
@MainActor
final class ReviewPromptStore {
    static let finishedCourseCountKey = "reviewPrompt.finishedCourseCount"
    static let lastRequestedAppVersionKey = "reviewPrompt.lastRequestedAppVersion"
    static let requiredFinishedCourseCount = 3

    private let userDefaults: UserDefaults
    private let appVersion: String

    init(userDefaults: UserDefaults, appVersion: String) {
        self.userDefaults = userDefaults
        self.appVersion = appVersion
    }

    /// Finished courses since the last review request (or ever, before the first).
    var finishedCourseCount: Int {
        userDefaults.integer(forKey: Self.finishedCourseCountKey)
    }

    var lastRequestedAppVersion: String? {
        userDefaults.string(forKey: Self.lastRequestedAppVersionKey)
    }

    /// Counts a finished course and returns whether to ask for a review on its completion sheet.
    func recordFinishedCourse(correctCount: Int, totalCount: Int) -> Bool {
        userDefaults.set(finishedCourseCount + 1, forKey: Self.finishedCourseCountKey)
        return Self.shouldRequestReview(
            finishedCourseCount: finishedCourseCount,
            correctCount: correctCount,
            totalCount: totalCount,
            appVersion: appVersion,
            lastRequestedAppVersion: lastRequestedAppVersion
        )
    }

    /// Restarting the count means each later request needs more finished courses, on top of
    /// a new app version.
    func recordReviewRequested() {
        userDefaults.set(appVersion, forKey: Self.lastRequestedAppVersionKey)
        userDefaults.set(0, forKey: Self.finishedCourseCountKey)
    }

    static func shouldRequestReview(
        finishedCourseCount: Int,
        correctCount: Int,
        totalCount: Int,
        appVersion: String,
        lastRequestedAppVersion: String?
    ) -> Bool {
        // Integer maths, so exactly 70% passes without floating-point rounding.
        let hasGoodScore = totalCount > 0 && correctCount * 10 >= totalCount * 7
        return finishedCourseCount >= requiredFinishedCourseCount
            && hasGoodScore
            && appVersion != lastRequestedAppVersion
    }
}
