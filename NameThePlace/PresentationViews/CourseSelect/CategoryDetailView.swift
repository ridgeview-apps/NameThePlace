import SwiftData
import SwiftUI

struct CategoryDetailView: View {
    let category: CourseCategory
    let allCourses: [String: Course]
    let hasFullAccess: Bool
    let records: [String: CourseRecord]
    let onSelect: (String, PlaybackMode) -> Void
    let onLockedCourse: (Course) -> Void

    @ScaledMetric(relativeTo: .title2) private var iconWidth: CGFloat = 28

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(category.sections) { section in
                    if let title = section.title {
                        CourseSectionHeader(title: title)
                            .padding(.top, section.id == category.sections.first?.id ? 0 : 8)
                    }
                    ForEach(section.courses, id: \.resource) { entry in
                        if let course = allCourses[entry.resource] {
                            courseRow(
                                entry: entry,
                                course: course,
                                isLocked: entry.isPremium && !hasFullAccess
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(Text(category.title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .pickerBackground()
    }

    @ViewBuilder
    private func courseRow(entry: CourseEntry, course: Course, isLocked: Bool) -> some View {
        let record = records[entry.resource]
        if isLocked {
            lockedRow(entry: entry, course: course, record: record)
        } else {
            unlockedRow(entry: entry, course: course, record: record)
        }
    }

    private func lockedRow(entry: CourseEntry, course: Course, record: CourseRecord?) -> some View {
        Button {
            onLockedCourse(course)
        } label: {
            courseRowContent(entry: entry, course: course, record: record, isLocked: true)
        }
        .buttonStyle(.plain)
        .courseCardBackground()
    }

    private func unlockedRow(entry: CourseEntry, course: Course, record: CourseRecord?) -> some View {
        HStack(spacing: 0) {
            Button {
                onSelect(entry.resource, .inOrder)
            } label: {
                courseRowContent(entry: entry, course: course, record: record, isLocked: false)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("courseSelect.course-\(entry.resource)")

            CoursePlaybackMenu(
                resource: entry.resource,
                onSelect: onSelect
            )
        }
        .courseCardBackground()
    }

    private func courseRowContent(
        entry: CourseEntry,
        course: Course,
        record: CourseRecord?,
        isLocked: Bool
    ) -> some View {
        HStack(spacing: 14) {
            Image(systemName: entry.symbol).font(.title2).frame(width: iconWidth)
                .foregroundStyle(.correctGreen)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title).font(.headline).foregroundStyle(.primary)
                Text(.courseSelectCourseQuestionCount(course.nodes.count))
                    .font(.subheadline).foregroundStyle(.secondary)
                if isLocked {
                    Text(.courseSelectCourseIncludedInFullVersion)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let record {
                    Text(.courseSelectCourseBestScore(record.bestCorrect, record.bestTotal))
                        .font(.caption)
                        // The darker answer green: `correctGreen` is too light to read as text.
                        .foregroundStyle(
                            record.bestCorrect == record.bestTotal
                                ? Color.answerCorrectText : .secondary
                        )
                }
            }
            Spacer()
            if isLocked {
                LockIcon()
            }
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
