import SwiftData
import SwiftUI

struct CourseSelectView: View {
    /// Called with the chosen course resource name and the node index to start from.
    let onSelect: (String, Int) -> Void

    @State private var selectedPack: CourseCollection? = nil
    @State private var loadedCourses: [String: Course] = [:]
    @State private var titleTapCount = 0
    @State private var showFeatureFlags = false
    @Query private var records: [CourseRecord]

    private var recordsByResource: [String: CourseRecord] {
        Dictionary(uniqueKeysWithValues: records.map { ($0.courseResource, $0) })
    }

    var body: some View {
        Group {
            if let pack = selectedPack {
                packDetailView(pack)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                packListView
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .padding(28)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.2), radius: 24, y: 8)
        .padding(.horizontal, 32)
        .frame(maxWidth: 500)
        .animation(.spring(duration: 0.35), value: selectedPack?.id)
        .sheet(isPresented: $showFeatureFlags) { FeatureFlagsView() }
        .task { loadAllCourses() }
    }

    // MARK: - Level 1: Pack list

    private var packListView: some View {
        VStack(spacing: 28) {
            VStack(spacing: 6) {
                Text("Name The Place").font(.largeTitle.bold())
                    .onTapGesture {
                        titleTapCount += 1
                        if titleTapCount >= 10 {
                            titleTapCount = 0
                            showFeatureFlags = true
                        }
                    }
                Text("Choose a course").font(.subheadline).foregroundStyle(.secondary)
            }
            VStack(spacing: 12) {
                ForEach(CourseCollection.catalogue) { pack in
                    Button {
                        selectedPack = pack
                    } label: {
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
            }
        }
    }

    // MARK: - Level 2: Courses within a pack

    private func packDetailView(_ pack: CourseCollection) -> some View {
        VStack(spacing: 28) {
            HStack {
                Button {
                    selectedPack = nil
                } label: {
                    Label("All Courses", systemImage: "chevron.left")
                        .font(.subheadline)
                }
                Spacer()
            }

            VStack(spacing: 6) {
                Image(systemName: pack.symbol).font(.system(size: 44))
                    .foregroundStyle(.correctGreen)
                Text(pack.title).font(.largeTitle.bold())
            }

            VStack(spacing: 12) {
                ForEach(pack.courses, id: \.resource) { entry in
                    let isLocked = entry.isPremium && !CourseCollection.purchased
                    if let course = loadedCourses[entry.resource] {
                        courseRow(entry: entry, course: course, isLocked: isLocked)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func courseRow(entry: CourseEntry, course: Course, isLocked: Bool) -> some View {
        let startPoints = course.startPoints ?? []
        let record = recordsByResource[entry.resource]
        HStack(spacing: 0) {
            Button {
                if !isLocked { onSelect(entry.resource, 0) }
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
            } else if !startPoints.isEmpty {
                Menu {
                    Button("Play from beginning") { onSelect(entry.resource, 0) }
                    Menu("Start from\u{2026}") {
                        ForEach(startPoints, id: \.name) { sp in
                            Button(sp.name) { onSelect(entry.resource, sp.nodeIndex) }
                        }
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

    // MARK: - Data loading

    private func loadAllCourses() {
        for entry in CourseCollection.catalogue.flatMap(\.courses) {
            if let course = try? PlaceLoader.course(fromResource: entry.resource) {
                loadedCourses[entry.resource] = course
            }
        }
    }
}
