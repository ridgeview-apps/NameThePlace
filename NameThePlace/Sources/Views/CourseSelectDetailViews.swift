import SwiftData
import SwiftUI

struct GroupDetailView: View {
    let group: CourseCatalogueGroup

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(group.collections) { pack in
                    NavigationLink(value: CourseSelectDestination.pack(pack)) {
                        packRow(pack)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(group.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .pickerBackground()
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

struct PackDetailView: View {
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

            CoursePlaybackMenu(
                resource: entry.resource,
                onSelect: onSelect,
                onEditRoute: onEditRoute
            )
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
