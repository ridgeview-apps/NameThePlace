import SwiftUI

struct CourseCompleteView: View {
    let courseTitle: String
    let correctCount: Int
    let totalCount: Int
    let missedEntries: [(name: String, flagEmoji: String?)]
    /// The mode just played; the Shuffle suggestion only follows an in-order run.
    let playbackMode: PlaybackMode
    let onReplay: () -> Void
    let onShuffle: () -> Void
    let onChooseCourse: () -> Void

    /// Swiping the sheet down collapses it to this strip instead of dismissing it, so the
    /// finished map never sits on screen without a visible way to play on.
    private static let collapsedDetent = PresentationDetent.height(150)

    @State private var detent: PresentationDetent = .medium

    private var isPerfect: Bool { correctCount == totalCount }

    var body: some View {
        Group {
            if detent == Self.collapsedDetent {
                collapsedContent
            } else {
                expandedContent
            }
        }
        .presentationDetents([Self.collapsedDetent, .medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .presentationBackgroundInteraction(.enabled(upThrough: Self.collapsedDetent))
        .interactiveDismissDisabled()
    }

    /// Score and both CTAs on their own, leaving the map behind free to pan and zoom.
    private var collapsedContent: some View {
        VStack(spacing: 12) {
            Text(isPerfect ? "Perfect Score!" : "\(correctCount) / \(totalCount) correct")
                .font(.system(.headline, design: .rounded))
                .foregroundStyle(isPerfect ? Color.green : Color.primary)
            HStack(spacing: 12) {
                playAgainButton
                chooseCourseButton
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var expandedContent: some View {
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
            playAgainButton
            chooseCourseButton
            if playbackMode == .inOrder {
                Button(action: onShuffle) {
                    Label("Know the route? Try Shuffle", systemImage: "shuffle")
                        .font(.subheadline)
                }
                .buttonStyle(.borderless)
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 24)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private var playAgainButton: some View {
        Button(action: onReplay) {
            Text("Play Again").frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }

    private var chooseCourseButton: some View {
        Button(action: onChooseCourse) {
            Text("Choose Course").frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }
}
