import SwiftData
import SwiftUI

struct CourseSelectView: View {
    /// Pre-loaded course metadata keyed by resource name, provided by RootView so it
    /// survives across sheet presentations.
    let allCourses: [String: Course]
    let entitlements: EntitlementStore
    let onSelect: (String, PlaybackMode) -> Void
    let onResume: (SavedCourseSession) -> Void

    @State private var path: [CourseSelectDestination] = []
    @State private var titleTapCount = 0
    @State private var showFeatureFlags = false
    @State private var editingRoute: EditingRoute?
    @State private var lockedCourse: LockedCourse?
    @Query private var records: [CourseRecord]
    @Query private var savedSessions: [SavedCourseSession]

    private var recordsByResource: [String: CourseRecord] {
        Dictionary(uniqueKeysWithValues: records.map { ($0.courseResource, $0) })
    }

    private var latestSavedCourseSession:
        (
            entry: CourseEntry, course: Course, savedSession: SavedCourseSession
        )?
    {
        savedSessions
            .sorted { $0.updatedAt > $1.updatedAt }
            .compactMap { savedSession -> (entry: CourseEntry, course: Course, savedSession: SavedCourseSession)? in
                guard
                    let entry = CourseCollection.entry(forResource: savedSession.courseResource),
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
                    let entry = CourseCollection.entry(forResource: record.courseResource),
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
                            Button {
                                if latestSavedCourseSession.entry.isPremium && !entitlements.hasUnlockedEverything {
                                    lockedCourse = LockedCourse(course: latestSavedCourseSession.course)
                                } else {
                                    onResume(latestSavedCourseSession.savedSession)
                                }
                            } label: {
                                continueRow(
                                    course: latestSavedCourseSession.course,
                                    savedSession: latestSavedCourseSession.savedSession
                                )
                            }
                            .buttonStyle(.plain)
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
                        ForEach(CourseCollection.catalogue) { group in
                            Button {
                                path.append(.group(group))
                            } label: {
                                groupRow(group)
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
                case .group(let group):
                    GroupDetailView(group: group)
                case .pack(let pack):
                    PackDetailView(
                        pack: pack,
                        allCourses: allCourses,
                        hasUnlockedEverything: entitlements.hasUnlockedEverything,
                        records: recordsByResource,
                        onSelect: onSelect,
                        onLockedCourse: { course in lockedCourse = LockedCourse(course: course) },
                        onEditRoute: { resource in editingRoute = EditingRoute(id: resource) }
                    )
                }
            }
        }
        .sheet(isPresented: $showFeatureFlags) { FeatureFlagsView() }
        .sheet(item: $editingRoute) { route in
            RouteEditorView(resource: route.id)
        }
        .sheet(item: $lockedCourse) { lockedCourse in
            UnlockEverythingPaywallView(entitlements: entitlements, courseTitle: lockedCourse.title)
                .presentationDetents([.large])
                .presentationBackgroundInteraction(.disabled)
                .presentationDragIndicator(.visible)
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
        Text(title)
            .font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .foregroundStyle(.white.opacity(0.7))
            .padding(.horizontal, 2)
    }

    private func groupRow(_ group: CourseCatalogueGroup) -> some View {
        browseRow(title: group.title, subtitle: group.subtitle, symbol: group.symbol)
    }

    private func continueRow(course: Course, savedSession: SavedCourseSession) -> some View {
        browseRow(
            title: course.title,
            subtitle: "Question \(savedSession.currentNodeIndex + 1) / \(course.nodes.count)",
            symbol: "play.circle.fill",
            reservesSubtitleSpace: false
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
                    onSelect: onSelect,
                    onEditRoute: { resource in editingRoute = EditingRoute(id: resource) }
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
            reservesSubtitleSpace: false,
            showsChevron: false,
            appliesBackground: false
        )
    }

    @ViewBuilder
    private func browseRow(
        title: String,
        subtitle: String,
        symbol: String,
        reservesSubtitleSpace: Bool = true,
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
                    .lineLimit(2, reservesSpace: reservesSubtitleSpace)
            }
            Spacer()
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
}

enum CourseSelectDestination: Hashable {
    case group(CourseCatalogueGroup)
    case pack(CourseCollection)
}

/// Identifies the course whose route is being edited, for `sheet(item:)` presentation.
private struct EditingRoute: Identifiable { let id: String }

/// Captures paywall context without retaining a full `Course` value in sheet state.
private struct LockedCourse: Identifiable {
    let id: String
    let title: String

    init(course: Course) {
        id = course.id
        title = course.title
    }
}
