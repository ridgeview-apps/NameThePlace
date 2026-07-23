import SwiftUI

struct CourseCompleteView: View {
    let courseTitle: String
    let correctCount: Int
    let totalCount: Int
    let missedEntries: [(name: String, flagEmoji: String?)]
    let onReplay: () -> Void
    let onChooseCourse: () -> Void

    private var isPerfect: Bool { correctCount == totalCount }

    var body: some View {
        VStack(spacing: 20) {
            Text(courseTitle).font(.headline).foregroundStyle(.secondary)

            Text(isPerfect ? "Perfect Score!" : "Course Complete").font(.largeTitle.bold())

            Text("\(correctCount) / \(totalCount)").font(
                .system(size: 56, weight: .bold, design: .rounded)
            ).foregroundStyle(isPerfect ? Color.green : Color.primary)

            Text("correct").font(.subheadline).foregroundStyle(.secondary).offset(y: -12)

            if !missedEntries.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text("Missed").font(.caption.bold()).foregroundStyle(.secondary)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(missedEntries, id: \.name) { entry in
                                Text(entry.flagEmoji.map { "\($0) \(entry.name)" } ?? "• \(entry.name)")
                                    .font(.callout)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 200)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(spacing: 10) {
                Button(action: onReplay) {
                    Text("Play Again").frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent).controlSize(.large)
                Button(action: onChooseCourse) {
                    Text("Choose Course").frame(maxWidth: .infinity)
                }.buttonStyle(.bordered).controlSize(.large)
            }.padding(.top, 4)
        }.padding(28).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24)).shadow(
            color: .black.opacity(0.2),
            radius: 24,
            y: 8
        ).padding(.horizontal, 32).frame(maxWidth: 500)
    }
}
