import Foundation
import SwiftData

/// Saves each course's best score and the unfinished game shown as the Continue row.
/// Views read both with `@Query`.
@MainActor
final class ProgressStore {
    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    /// Records a finished course, keeping its best score.
    func saveRecord(courseResource: String, correctCount: Int, totalCount: Int) {
        let descriptor = FetchDescriptor<CourseRecord>(
            predicate: #Predicate<CourseRecord> { $0.courseResource == courseResource }
        )
        if let existing = try? modelContext.fetch(descriptor).first {
            if correctCount > existing.bestCorrect {
                existing.bestCorrect = correctCount
                existing.bestTotal = totalCount
            }
            existing.lastPlayedDate = .now
        } else {
            modelContext.insert(
                CourseRecord(
                    courseResource: courseResource,
                    bestCorrect: correctCount,
                    bestTotal: totalCount,
                    lastPlayedDate: .now
                )
            )
        }
    }

    /// Saves where the player is in a course, or deletes the save once there's nothing
    /// left to resume (e.g. after the last answer).
    func saveProgress(courseResource: String, session: CourseSession) {
        guard let currentNodeIndex = session.savedProgressNodeIndex else {
            deleteSavedSession(for: courseResource)
            return
        }

        let correctIds = Array(session.correctPlaceIds).sorted()
        let missedIds = Array(session.missedPlaceIds).sorted()
        let descriptor = FetchDescriptor<SavedCourseSession>(
            predicate: #Predicate<SavedCourseSession> { $0.courseResource == courseResource }
        )
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.playbackModeRawValue = session.playbackMode.rawValue
            existing.playOrderPlaceIds = session.playOrderPlaceIds
            existing.currentNodeIndex = currentNodeIndex
            existing.correctPlaceIds = correctIds
            existing.missedPlaceIds = missedIds
            existing.updatedAt = .now
        } else {
            modelContext.insert(
                SavedCourseSession(
                    courseResource: courseResource,
                    playbackMode: session.playbackMode,
                    playOrderPlaceIds: session.playOrderPlaceIds,
                    currentNodeIndex: currentNodeIndex,
                    correctPlaceIds: correctIds,
                    missedPlaceIds: missedIds,
                    updatedAt: .now
                )
            )
        }
        deleteSavedSessions(except: courseResource)
    }

    func deleteSavedSession(for courseResource: String) {
        let descriptor = FetchDescriptor<SavedCourseSession>(
            predicate: #Predicate<SavedCourseSession> { $0.courseResource == courseResource }
        )
        if let savedSession = try? modelContext.fetch(descriptor).first {
            modelContext.delete(savedSession)
        }
    }

    /// Only one unfinished game is kept: saving progress in one course drops any other
    /// course's saved session, so discarding the Continue row never surfaces an older game.
    private func deleteSavedSessions(except courseResource: String) {
        let descriptor = FetchDescriptor<SavedCourseSession>(
            predicate: #Predicate<SavedCourseSession> { $0.courseResource != courseResource }
        )
        for savedSession in (try? modelContext.fetch(descriptor)) ?? [] {
            modelContext.delete(savedSession)
        }
    }
}

extension ModelContainer {
    /// The app's SwiftData store. Tests and previews keep it in memory.
    static func appContainer(isStoredInMemoryOnly: Bool = false) -> ModelContainer {
        do {
            return try ModelContainer(
                for: CourseRecord.self,
                SavedCourseSession.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: isStoredInMemoryOnly)
            )
        } catch {
            fatalError("Couldn't create the SwiftData store: \(error)")
        }
    }
}
