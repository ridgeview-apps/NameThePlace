import SwiftData
import SwiftUI

struct CourseSelectView: View {
    /// Pre-loaded course metadata keyed by resource name, provided by RootView so it
    /// survives across sheet presentations.
    let allCourses: [String: Course]
    let onSelect: (String, PlaybackMode) -> Void

    @State private var path: [CourseCollection] = []
    @State private var titleTapCount = 0
    @State private var showFeatureFlags = false
    @State private var editingRoute: EditingRoute?
    @Query private var records: [CourseRecord]
    @Namespace private var zoomNamespace

    private var recordsByResource: [String: CourseRecord] {
        Dictionary(uniqueKeysWithValues: records.map { ($0.courseResource, $0) })
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(CourseCollection.catalogue) { pack in
                        Button {
                            path.append(pack)
                        } label: {
                            packRow(pack)
                        }
                        .buttonStyle(.plain)
                        .matchedTransitionSource(id: pack.id, in: zoomNamespace)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .scrollBottomFade()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text("Name The Place")
                            .font(.headline)
                        Text("Learn the world, one place at a time.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        titleTapCount += 1
                        if titleTapCount >= 10 {
                            titleTapCount = 0
                            showFeatureFlags = true
                        }
                    }
                }
            }
            .navigationDestination(for: CourseCollection.self) { pack in
                PackDetailView(
                    pack: pack,
                    allCourses: allCourses,
                    records: recordsByResource,
                    onSelect: onSelect,
                    onEditRoute: { resource in editingRoute = EditingRoute(id: resource) }
                )
                .navigationTransition(.zoom(sourceID: pack.id, in: zoomNamespace))
            }
        }
        .sheet(isPresented: $showFeatureFlags) { FeatureFlagsView() }
        .sheet(item: $editingRoute) { route in
            RouteEditorView(resource: route.id)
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
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }
}

/// Identifies the course whose route is being edited, for `sheet(item:)` presentation.
private struct EditingRoute: Identifiable { let id: String }

// MARK: - Pack detail

private struct PackDetailView: View {
    let pack: CourseCollection
    let allCourses: [String: Course]
    let records: [String: CourseRecord]
    let onSelect: (String, PlaybackMode) -> Void
    let onEditRoute: (String) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(pack.courses, id: \.resource) { entry in
                    if let course = allCourses[entry.resource] {
                        courseRow(
                            entry: entry,
                            course: course,
                            isLocked: entry.isPremium && !CourseCollection.purchased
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
        // Pushed destinations default to an opaque navigation background; clear it so the
        // cover's translucent presentation material (and the map behind) shows through,
        // matching the root list instead of appearing as a solid white card.
        .containerBackground(.clear, for: .navigation)
    }

    @ViewBuilder
    private func courseRow(entry: CourseEntry, course: Course, isLocked: Bool) -> some View {
        let record = records[entry.resource]
        HStack(spacing: 0) {
            Button {
                if !isLocked { onSelect(entry.resource, .inOrder) }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(course.title).font(.headline).foregroundStyle(.primary)
                        Text("\(course.nodes.count) questions")
                            .font(.subheadline).foregroundStyle(.secondary)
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
                }
                .padding(.vertical, 16)
                .padding(.leading, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isLocked)

            if isLocked {
                Image(systemName: "lock.fill")
                    .foregroundStyle(.tertiary)
                    .padding(16)
            } else {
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
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }
}
