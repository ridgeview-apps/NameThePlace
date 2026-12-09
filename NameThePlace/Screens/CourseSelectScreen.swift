import SwiftData
import SwiftUI

struct CourseSelectScreen: View {
    /// Pre-loaded course metadata keyed by resource name, provided by GameStore so it
    /// survives across sheet presentations.
    let allCourses: [String: Course]
    let onSelect: (String, PlaybackMode) -> Void
    let onResume: (SavedCourseSession) -> Void
    let onStartOver: (SavedCourseSession, PlaybackMode) -> Void
    let onDiscardProgress: (SavedCourseSession) -> Void

    @Environment(PurchaseStore.self) private var purchases
    @State private var path: [CourseSelectDestination] = []
    @State private var showSettings = false
    @State private var lockedCourse: LockedCourse?
    @State private var savedSessionPendingDiscard: SavedCourseSession?
    @Query private var records: [CourseRecord]
    @Query private var savedSessions: [SavedCourseSession]

    private var recordsByResource: [String: CourseRecord] {
        Dictionary(uniqueKeysWithValues: records.map { ($0.courseResource, $0) })
    }

    /// The single unfinished game (see `ProgressStore.saveProgress`); sorting by recency
    /// only guards against a stale extra row.
    private var latestSavedCourseSession:
        (
            entry: CourseEntry, course: Course, savedSession: SavedCourseSession
        )?
    {
        savedSessions
            .sorted { $0.updatedAt > $1.updatedAt }
            .compactMap { savedSession -> (entry: CourseEntry, course: Course, savedSession: SavedCourseSession)? in
                guard
                    let entry = CourseCatalogue.entry(forResource: savedSession.courseResource),
                    let course = allCourses[savedSession.courseResource]
                else { return nil }
                return (entry: entry, course: course, savedSession: savedSession)
            }
            .first
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 0) {
                    CourseSelectHeader(onSettings: { showSettings = true })
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if let latestSavedCourseSession {
                            CourseSectionHeader(title: .courseSelectSectionContinue)
                            continueRow(
                                entry: latestSavedCourseSession.entry,
                                course: latestSavedCourseSession.course,
                                savedSession: latestSavedCourseSession.savedSession
                            )
                        }

                        CourseSectionHeader(title: .courseSelectSectionBrowse)
                            .padding(
                                .top,
                                latestSavedCourseSession == nil ? 0 : 8
                            )
                        ForEach(CourseCatalogue.categories) { category in
                            Button {
                                path.append(.category(category))
                            } label: {
                                categoryRow(category)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .scrollBottomFade()
            .toolbar(.hidden, for: .navigationBar)
            .pickerBackground()
            .navigationDestination(for: CourseSelectDestination.self) { destination in
                switch destination {
                case .category(let category):
                    CategoryDetailView(
                        category: category,
                        allCourses: allCourses,
                        hasFullAccess: purchases.hasFullAccess,
                        records: recordsByResource,
                        onSelect: onSelect,
                        onLockedCourse: { course in lockedCourse = LockedCourse(course: course) }
                    )
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            NavigationStack { SettingsScreen() }
        }
        .sheet(item: $lockedCourse) { lockedCourse in
            NavigationStack { FullVersionPaywallScreen(courseTitle: lockedCourse.title) }
                .presentationDetents([.large])
                .presentationBackgroundInteraction(.disabled)
                .presentationDragIndicator(.visible)
        }
        .alert(
            Text(.courseSelectDiscardAlertTitle),
            isPresented: Binding(
                get: { savedSessionPendingDiscard != nil },
                set: { isPresented in
                    if !isPresented {
                        savedSessionPendingDiscard = nil
                    }
                }
            )
        ) {
            Button(.courseSelectDiscardAlertConfirm, role: .destructive) {
                if let savedSessionPendingDiscard {
                    onDiscardProgress(savedSessionPendingDiscard)
                }
                savedSessionPendingDiscard = nil
            }
            Button(.commonCancel, role: .cancel) {
                savedSessionPendingDiscard = nil
            }
        } message: {
            Text(.courseSelectDiscardAlertMessage)
        }
    }

    /// Category card. Until everything is unlocked, a category with locked courses shows a
    /// lock, and one that mixes free and locked courses names its free courses up front so
    /// the player knows what they can play before tapping in.
    private func categoryRow(_ category: CourseCategory) -> some View {
        let courses = category.courses
        let lockedCount =
            purchases.hasFullAccess ? 0 : courses.filter(\.isPremium).count
        let freeTitles = courses.filter { !$0.isPremium }.map { String(localized: $0.title) }
        let subtitle =
            lockedCount > 0 && !freeTitles.isEmpty
            ? Text(.courseSelectCategoryFreeSummary(freeTitles.formatted(.list(type: .and)), lockedCount))
            : Text(category.subtitle)
        return CourseBrowseRow(
            title: Text(category.title),
            subtitle: subtitle,
            symbol: category.symbol,
            showsLock: lockedCount > 0
        )
    }

    private func continueRow(
        entry: CourseEntry,
        course: Course,
        savedSession: SavedCourseSession
    ) -> some View {
        ContinueRow(
            courseTitle: course.title,
            questionNumber: savedSession.currentNodeIndex + 1,
            questionCount: course.nodes.count,
            playbackMode: savedSession.playbackMode,
            onContinue: {
                openUnlessLocked(entry: entry, course: course) { onResume(savedSession) }
            },
            onStartOver: { playback in
                openUnlessLocked(entry: entry, course: course) { onStartOver(savedSession, playback) }
            },
            onDiscard: { savedSessionPendingDiscard = savedSession }
        )
    }

    /// Runs `open`, or shows the paywall if the course is locked (e.g. the bypass was turned
    /// off after the game was saved).
    private func openUnlessLocked(entry: CourseEntry, course: Course, open: () -> Void) {
        if entry.isPremium && !purchases.hasFullAccess {
            lockedCourse = LockedCourse(course: course)
        } else {
            open()
        }
    }
}

enum CourseSelectDestination: Hashable {
    case category(CourseCategory)
}

/// Captures paywall context without retaining a full `Course` value in sheet state.
private struct LockedCourse: Identifiable {
    let id: String
    let title: String

    init(course: Course) {
        id = course.id
        title = course.title
    }
}
