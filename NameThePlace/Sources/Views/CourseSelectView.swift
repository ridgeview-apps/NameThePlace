import SwiftData
import SwiftUI

struct CourseSelectView: View {
    /// Pre-loaded course metadata keyed by resource name, provided by RootView so it
    /// survives across sheet presentations.
    let allCourses: [String: Course]
    let onSelect: (String, CourseDirection) -> Void

    @State private var path: [CourseCollection] = []
    @State private var titleTapCount = 0
    @State private var showFeatureFlags = false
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
                    onSelect: onSelect
                )
                .navigationTransition(.zoom(sourceID: pack.id, in: zoomNamespace))
            }
        }
        .sheet(isPresented: $showFeatureFlags) { FeatureFlagsView() }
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

// MARK: - Pack detail

private struct PackDetailView: View {
    let pack: CourseCollection
    let allCourses: [String: Course]
    let records: [String: CourseRecord]
    let onSelect: (String, CourseDirection) -> Void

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
        }
        .navigationTitle(pack.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func courseRow(entry: CourseEntry, course: Course, isLocked: Bool) -> some View {
        let directionLabels = course.directionLabels
        let record = records[entry.resource]
        HStack(spacing: 0) {
            Button {
                if !isLocked { onSelect(entry.resource, .forward) }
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
            } else if let directionLabels {
                Menu {
                    Section("Travel direction") {
                        Button(directionLabels.forward) { onSelect(entry.resource, .forward) }
                        Button(directionLabels.backward) { onSelect(entry.resource, .backward) }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(.secondary)
                        .padding(16)
                }
            } else {
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
                    .padding(16)
            }
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }
}
