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
        ScrollView {
            VStack(spacing: 20) {
                Text(courseTitle)
                    .font(.headline)
                    .foregroundStyle(.secondary)

                Text(isPerfect ? "Perfect Score!" : "Course Complete")
                    .font(.largeTitle.bold())

                Text("\(correctCount) / \(totalCount)")
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .foregroundStyle(isPerfect ? Color.green : Color.primary)

                Text("correct")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .offset(y: -12)

                if !missedEntries.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Missed")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        ForEach(missedEntries, id: \.name) { entry in
                            Text(entry.flagEmoji.map { "\($0) \(entry.name)" } ?? "• \(entry.name)")
                                .font(.callout)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                VStack(spacing: 10) {
                    Button(action: onReplay) {
                        Text("Play Again").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Button(action: onChooseCourse) {
                        Text("Choose Course").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                .padding(.top, 4)
            }
            .padding(24)
        }
    }
}
