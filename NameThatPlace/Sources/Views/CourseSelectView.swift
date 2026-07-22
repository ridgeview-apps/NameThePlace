import SwiftUI

struct CourseSelectView: View {
    let onSelect: (String) -> Void

    private static let courseResources = [
        "europe-countries",
        "europe-capitals",
        "south-america-countries",
        "us-states",
        "us-state-capitals"
    ]

    @State private var courses: [(resource: String, course: Course)] = []

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 6) {
                Text("Name That Place").font(.largeTitle.bold())
                Text("Choose a course").font(.subheadline).foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                ForEach(courses, id: \.resource) { entry in
                    Button {
                        onSelect(entry.resource)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(entry.course.title).font(.headline).foregroundStyle(.primary)
                                Text("\(entry.course.nodes.count) questions").font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }.padding(16).background(
                            .regularMaterial,
                            in: RoundedRectangle(cornerRadius: 14)
                        )
                    }
                }
            }
        }.padding(28).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24)).shadow(
            color: .black.opacity(0.2),
            radius: 24,
            y: 8
        ).padding(.horizontal, 32).frame(maxWidth: 500).task { loadCourses() }
    }

    private func loadCourses() {
        courses = Self.courseResources.compactMap { resource in
            guard let course = try? PlaceLoader.course(fromResource: resource) else { return nil }
            return (resource, course)
        }
    }
}
