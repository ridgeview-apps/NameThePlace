import Foundation
import SwiftData

@MainActor
final class ProgressStore {
    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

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

    /// Deletes the save instead when there's nothing left to resume (e.g. after the last answer).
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
