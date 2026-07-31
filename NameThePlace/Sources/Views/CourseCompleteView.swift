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
        // Fixed compact header + fixed footer, with only the review list scrolling
        // between them. This keeps the score and the CTAs visible at the .medium
        // detent no matter how many answers there are to review.
        VStack(spacing: 0) {
            header

            if !missedEntries.isEmpty {
                Divider()
                Label {
                    Text("Incorrect answers")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                } icon: {
                    // Matches the missed-place badge on the map (PlaceVisualState.visitedIcon).
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(.red)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 12)
                reviewList
            } else {
                Spacer(minLength: 0)
            }

            footer
        }
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text(courseTitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text(isPerfect ? "Perfect Score!" : "Course Complete")
                .font(.title2.bold())

            Text("\(correctCount) / \(totalCount) correct")
                .font(.system(.title2, design: .rounded).weight(.semibold))
                .foregroundStyle(isPerfect ? Color.green : Color.primary)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 16)
    }

    private var reviewList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(missedEntries, id: \.name) { entry in
                    Text(entry.flagEmoji.map { "\($0) \(entry.name)" } ?? entry.name)
                        .font(.callout)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .scrollBottomFade()
    }

    private var footer: some View {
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
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 24)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}
