import SwiftData
import SwiftUI

struct CourseSelectView: View {
    /// Pre-loaded course metadata keyed by resource name, provided by RootView so it
    /// survives across sheet presentations.
    let allCourses: [String: Course]
    let entitlements: EntitlementStore
    let onSelect: (String, PlaybackMode) -> Void

    @State private var path: [CourseCollection] = []
    @State private var titleTapCount = 0
    @State private var showFeatureFlags = false
    @State private var editingRoute: EditingRoute?
    @State private var lockedCourse: LockedCourse?
    @Query private var records: [CourseRecord]

    private var recordsByResource: [String: CourseRecord] {
        Dictionary(uniqueKeysWithValues: records.map { ($0.courseResource, $0) })
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 0) {
                    heroHeader
                    LazyVStack(spacing: 10) {
                        ForEach(CourseCollection.catalogue) { pack in
                            Button {
                                path.append(pack)
                            } label: {
                                packRow(pack)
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
            .navigationDestination(for: CourseCollection.self) { pack in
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

    private func packRow(_ pack: CourseCollection) -> some View {
        HStack(spacing: 14) {
            Image(systemName: pack.symbol).font(.title2).frame(width: 28)
                .foregroundStyle(.correctGreen)
            VStack(alignment: .leading, spacing: 2) {
                Text(pack.title).font(.headline).foregroundStyle(.primary)
                Text(pack.subtitle).font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2, reservesSpace: true)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .padding(16)
        .courseCardBackground()
    }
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

// MARK: - Pack detail

private struct PackDetailView: View {
    let pack: CourseCollection
    let allCourses: [String: Course]
    let hasUnlockedEverything: Bool
    let records: [String: CourseRecord]
    let onSelect: (String, PlaybackMode) -> Void
    let onLockedCourse: (Course) -> Void
    let onEditRoute: (String) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(pack.courses, id: \.resource) { entry in
                    if let course = allCourses[entry.resource] {
                        courseRow(
                            entry: entry,
                            course: course,
                            isLocked: entry.isPremium && !hasUnlockedEverything
                        )
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(pack.title)
        .navigationBarTitleDisplayMode(.inline)
        // Let the gradient flow behind a transparent bar, with light bar content over it.
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .pickerBackground()
    }

    @ViewBuilder
    private func courseRow(entry: CourseEntry, course: Course, isLocked: Bool) -> some View {
        let record = records[entry.resource]
        if isLocked {
            lockedRow(course: course, record: record)
        } else {
            unlockedRow(entry: entry, course: course, record: record)
        }
    }

    private func lockedRow(course: Course, record: CourseRecord?) -> some View {
        Button {
            onLockedCourse(course)
        } label: {
            courseRowContent(course: course, record: record, isLocked: true)
        }
        .buttonStyle(.plain)
        .courseCardBackground()
    }

    private func unlockedRow(entry: CourseEntry, course: Course, record: CourseRecord?) -> some View {
        HStack(spacing: 0) {
            Button {
                onSelect(entry.resource, .inOrder)
            } label: {
                courseRowContent(course: course, record: record, isLocked: false)
            }
            .buttonStyle(.plain)

            Menu {
                Button {
                    onSelect(entry.resource, .inOrder)
                } label: {
                    Label("Play in order", systemImage: "play.fill")
                }
                Button {
                    onSelect(entry.resource, .random)
                } label: {
                    Label("Shuffle", systemImage: "shuffle")
                }
                Divider()
                Button {
                    onEditRoute(entry.resource)
                } label: {
                    Label("Edit route…", systemImage: "arrow.up.arrow.down")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .foregroundStyle(.secondary)
                    .padding(16)
            }
        }
        .courseCardBackground()
    }

    private func courseRowContent(
        course: Course,
        record: CourseRecord?,
        isLocked: Bool
    ) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(course.title).font(.headline).foregroundStyle(.primary)
                Text("\(course.nodes.count) questions")
                    .font(.subheadline).foregroundStyle(.secondary)
                if isLocked {
                    Text("Included in Unlock Everything")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let record {
                    Text("Best: \(record.bestCorrect) / \(record.bestTotal)")
                        .font(.caption)
                        .foregroundStyle(
                            record.bestCorrect == record.bestTotal
                                ? Color.correctGreen : .secondary
                        )
                }
            }
            Spacer()
            if isLocked {
                Image(systemName: "lock.fill")
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// MARK: - Shared styling

extension View {
    /// The shared atmospheric backdrop for the course picker: a fixed ocean-to-teal gradient,
    /// applied to both the pack list and the pack detail so they match. The gradient is a
    /// branded, appearance-independent surface, so it looks the same in Light and Dark mode.
    fileprivate func pickerBackground() -> some View {
        modifier(PickerBackground())
    }

    /// Frosted, elevated card used for pack and course rows over the gradient backdrop.
    /// Uses `.thickMaterial` (rather than `.regularMaterial`) so the light frosted surface is
    /// near-opaque: the dark gradient barely bleeds through, keeping secondary text and the
    /// chevron legible instead of washed out by vibrancy over a translucent base.
    fileprivate func courseCardBackground() -> some View {
        self
            .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.25), radius: 10, x: 0, y: 4)
    }
}

private struct PickerBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            // Force the light scheme so `.regularMaterial` cards render as bright frosted glass
            // that pops against the dark gradient, with dark `.primary`/`.secondary` text legible
            // on them. The hero and nav-bar text are set to white explicitly, so they stay light.
            .environment(\.colorScheme, .light)
            .background {
                LinearGradient(
                    colors: [
                        Color(red: 0.04, green: 0.12, blue: 0.28),
                        Color(red: 0.06, green: 0.30, blue: 0.42),
                        Color(red: 0.10, green: 0.44, blue: 0.45)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            }
    }
}
