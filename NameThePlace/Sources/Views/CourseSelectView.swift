import SwiftData
import SwiftUI

struct CourseSelectView: View {
    /// Pre-loaded course metadata keyed by resource name, provided by RootView so it
    /// survives across sheet presentations.
    let allCourses: [String: Course]
    let entitlements: EntitlementStore
    let onSelect: (String, PlaybackMode) -> Void
    let onResume: (SavedCourseSession) -> Void
    let onStartOver: (SavedCourseSession, PlaybackMode) -> Void
    let onDiscardProgress: (SavedCourseSession) -> Void

    @State private var path: [CourseSelectDestination] = []
    @State private var titleTapCount = 0
    @State private var showFeatureFlags = false
    @State private var lockedCourse: LockedCourse?
    @State private var savedSessionPendingDiscard: SavedCourseSession?
    @Query private var records: [CourseRecord]
    @Query private var savedSessions: [SavedCourseSession]

    private var recordsByResource: [String: CourseRecord] {
        Dictionary(uniqueKeysWithValues: records.map { ($0.courseResource, $0) })
    }

    /// The single unfinished game (see `RootView.saveSessionProgress`); sorting by recency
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

    private var latestCourseRecord: (entry: CourseEntry, course: Course, record: CourseRecord)? {
        records
            .sorted { $0.lastPlayedDate > $1.lastPlayedDate }
            .compactMap { record -> (entry: CourseEntry, course: Course, record: CourseRecord)? in
                guard
                    let entry = CourseCatalogue.entry(forResource: record.courseResource),
                    let course = allCourses[record.courseResource]
                else { return nil }
                return (entry: entry, course: course, record: record)
            }
            .first
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 0) {
                    heroHeader
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if let latestSavedCourseSession {
                            sectionHeader("Continue")
                            continueRow(
                                entry: latestSavedCourseSession.entry,
                                course: latestSavedCourseSession.course,
                                savedSession: latestSavedCourseSession.savedSession
                            )
                        }

                        if let latestCourseRecord {
                            sectionHeader("Play Again")
                                .padding(.top, latestSavedCourseSession == nil ? 0 : 8)
                            playAgainRow(
                                entry: latestCourseRecord.entry,
                                course: latestCourseRecord.course,
                                record: latestCourseRecord.record
                            )
                        }

                        sectionHeader("Browse")
                            .padding(
                                .top,
                                latestSavedCourseSession == nil && latestCourseRecord == nil ? 0 : 8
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
                        hasUnlockedEverything: entitlements.hasUnlockedEverything,
                        records: recordsByResource,
                        onSelect: onSelect,
                        onLockedCourse: { course in lockedCourse = LockedCourse(course: course) }
                    )
                }
            }
        }
        .sheet(isPresented: $showFeatureFlags) { FeatureFlagsView() }
        .sheet(item: $lockedCourse) { lockedCourse in
            UnlockEverythingPaywallView(entitlements: entitlements, courseTitle: lockedCourse.title)
                .presentationDetents([.large])
                .presentationBackgroundInteraction(.disabled)
                .presentationDragIndicator(.visible)
        }
        .alert(
            "Discard progress?",
            isPresented: Binding(
                get: { savedSessionPendingDiscard != nil },
                set: { isPresented in
                    if !isPresented {
                        savedSessionPendingDiscard = nil
                    }
                }
            )
        ) {
            Button("Discard", role: .destructive) {
                if let savedSessionPendingDiscard {
                    onDiscardProgress(savedSessionPendingDiscard)
                }
                savedSessionPendingDiscard = nil
            }
            Button("Cancel", role: .cancel) {
                savedSessionPendingDiscard = nil
            }
        } message: {
            Text("This saved course cannot be resumed.")
        }
    }

    private var heroHeader: some View {
        VStack(spacing: 10) {
            Image(systemName: "globe.europe.africa.fill")
                .font(.system(size: 66))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
            Text("Name The Place")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.white)
            Text("Learn the world, one place at a time.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 32)
        .padding(.bottom, 24)
        .contentShape(Rectangle())
        // Hidden entry point to the feature-flags screen: ten taps on the header.
        .onTapGesture {
            titleTapCount += 1
            if titleTapCount >= 10 {
                titleTapCount = 0
                showFeatureFlags = true
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        CourseSectionHeader(title: title)
    }

    /// Category card. Until everything is unlocked, a category with locked courses shows a
    /// lock, and one that mixes free and locked courses names its free courses up front so
    /// the player knows what they can play before tapping in.
    private func categoryRow(_ category: CourseCategory) -> some View {
        let courses = category.courses
        let lockedCount =
            entitlements.hasUnlockedEverything ? 0 : courses.filter(\.isPremium).count
        let freeTitles = courses.filter { !$0.isPremium }.map(\.title)
        let subtitle =
            lockedCount > 0 && !freeTitles.isEmpty
            ? "\(freeTitles.formatted(.list(type: .and))) free · \(lockedCount) more"
            : category.subtitle
        return browseRow(
            title: category.title,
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
        HStack(spacing: 0) {
            Button {
                resumeSavedSession(entry: entry, course: course, savedSession: savedSession)
            } label: {
                continueRowContent(course: course, savedSession: savedSession)
            }
            .buttonStyle(.plain)

            Menu {
                Button {
                    resumeSavedSession(entry: entry, course: course, savedSession: savedSession)
                } label: {
                    Label("Continue", systemImage: "play.fill")
                }
                Section("Start over") {
                    Button {
                        startOverSavedSession(
                            entry: entry,
                            course: course,
                            savedSession: savedSession,
                            playback: .inOrder
                        )
                    } label: {
                        Label("Play in order", systemImage: "play.fill")
                    }
                    Button {
                        startOverSavedSession(
                            entry: entry,
                            course: course,
                            savedSession: savedSession,
                            playback: .reverseOrder
                        )
                    } label: {
                        Label("Play in reverse", systemImage: "backward.fill")
                    }
                    Button {
                        startOverSavedSession(
                            entry: entry,
                            course: course,
                            savedSession: savedSession,
                            playback: .random
                        )
                    } label: {
                        Label("Shuffle", systemImage: "shuffle")
                    }
                }
                Divider()
                Button(role: .destructive) {
                    savedSessionPendingDiscard = savedSession
                } label: {
                    Label("Discard progress", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .foregroundStyle(.secondary)
                    .padding(16)
            }
        }
        .courseCardBackground()
    }

    private func continueRowContent(course: Course, savedSession: SavedCourseSession) -> some View {
        browseRow(
            title: course.title,
            subtitle:
                "Question \(savedSession.currentNodeIndex + 1) / \(course.nodes.count) • \(playbackModeLabel(savedSession.playbackMode))",
            symbol: "play.circle.fill",
            showsChevron: false,
            appliesBackground: false
        )
    }

    @ViewBuilder
    private func playAgainRow(entry: CourseEntry, course: Course, record: CourseRecord) -> some View {
        if entry.isPremium && !entitlements.hasUnlockedEverything {
            Button {
                lockedCourse = LockedCourse(course: course)
            } label: {
                playAgainRowContent(course: course, record: record)
            }
            .buttonStyle(.plain)
            .courseCardBackground()
        } else {
            HStack(spacing: 0) {
                Button {
                    onSelect(entry.resource, record.lastPlaybackMode)
                } label: {
                    playAgainRowContent(course: course, record: record)
                }
                .buttonStyle(.plain)

                CoursePlaybackMenu(
                    resource: entry.resource,
                    onSelect: onSelect
                )
            }
            .courseCardBackground()
        }
    }

    private func playAgainRowContent(course: Course, record: CourseRecord) -> some View {
        browseRow(
            title: course.title,
            subtitle:
                "Last: \(playbackModeLabel(record.lastPlaybackMode)) • Best: \(record.bestCorrect) / \(record.bestTotal)",
            symbol: "play.circle.fill",
            showsChevron: false,
            appliesBackground: false
        )
    }

    @ViewBuilder
    private func browseRow(
        title: String,
        subtitle: String,
        symbol: String,
        showsLock: Bool = false,
        showsChevron: Bool = true,
        appliesBackground: Bool = true
    ) -> some View {
        let row = HStack(spacing: 14) {
            Image(systemName: symbol).font(.title2).frame(width: 28)
                .foregroundStyle(.correctGreen)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(.primary)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
            }
            Spacer()
            if showsLock {
                Image(systemName: "lock.fill").foregroundStyle(.tertiary)
            }
            if showsChevron {
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())

        if appliesBackground {
            row.courseCardBackground()
        } else {
            row
        }
    }

    private func playbackModeLabel(_ playbackMode: PlaybackMode) -> String {
        switch playbackMode {
        case .inOrder: "In Order"
        case .reverseOrder: "Reverse"
        case .random: "Shuffle"
        }
    }

    private func resumeSavedSession(
        entry: CourseEntry,
        course: Course,
        savedSession: SavedCourseSession
    ) {
        if entry.isPremium && !entitlements.hasUnlockedEverything {
            lockedCourse = LockedCourse(course: course)
        } else {
            onResume(savedSession)
        }
    }

    private func startOverSavedSession(
        entry: CourseEntry,
        course: Course,
        savedSession: SavedCourseSession,
        playback: PlaybackMode
    ) {
        if entry.isPremium && !entitlements.hasUnlockedEverything {
            lockedCourse = LockedCourse(course: course)
        } else {
            onStartOver(savedSession, playback)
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
