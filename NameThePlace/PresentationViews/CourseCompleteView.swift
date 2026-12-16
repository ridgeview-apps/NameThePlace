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

    @Environment(\.mapTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var detent: PresentationDetent = .medium
    /// Height of the collapsed strip, scaled so the score and buttons still fit with larger text.
    @ScaledMetric(relativeTo: .headline) private var collapsedHeight: CGFloat = 150

    private var isPerfect: Bool { correctCount == totalCount }

    /// Swiping the sheet down collapses it to this strip instead of dismissing it, so the
    /// finished map never sits on screen without a visible way to play on.
    private var collapsedDetent: PresentationDetent { .height(collapsedHeight) }

    var body: some View {
        Group {
            if detent == collapsedDetent {
                collapsedContent
            } else {
                expandedContent
            }
        }
        .presentationDetents([collapsedDetent, .medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        // Opaque so map fills don't bleed through behind the text.
        .presentationBackground(theme.panelBackground)
        .presentationBackgroundInteraction(.enabled(upThrough: collapsedDetent))
        .interactiveDismissDisabled()
        .onAppear {
            // At accessibility sizes the score and buttons alone overflow half the screen.
            if dynamicTypeSize.isAccessibilitySize { detent = .large }
        }
    }

    /// Score and both CTAs on their own, leaving the map behind free to pan and zoom.
    private var collapsedContent: some View {
        VStack(spacing: 12) {
            Text(isPerfect ? .courseCompletePerfectScore : .courseCompleteScore(correctCount, totalCount))
                .font(.system(.headline, design: .rounded))
                .foregroundStyle(isPerfect ? theme.correctBadge : Color.primary)
            // Side by side when they fit, stacked once larger text makes them too wide.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    playAgainButton
                    chooseCourseButton
                }
                VStack(spacing: 10) {
                    playAgainButton
                    chooseCourseButton
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder private var expandedContent: some View {
        if dynamicTypeSize.isAccessibilitySize {
            // At accessibility sizes the header and footer alone fill the screen, so the whole
            // sheet scrolls as one column instead.
            ScrollView {
                VStack(spacing: 0) {
                    header
                    if !missedEntries.isEmpty {
                        Divider()
                        missedHeading
                        missedList
                    }
                    footer
                }
            }
            .scrollBottomFade()
        } else {
            // Fixed compact header + fixed footer, with only the review list scrolling
            // between them. This keeps the score and the CTAs visible at the .medium
            // detent no matter how many answers there are to review.
            VStack(spacing: 0) {
                header

                if !missedEntries.isEmpty {
                    Divider()
                    missedHeading
                    ScrollView { missedList }
                        .scrollBottomFade()
                } else {
                    Spacer(minLength: 0)
                }

                footer
            }
        }
    }

    private var missedHeading: some View {
        Label {
            Text(.courseCompleteIncorrectAnswers)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
        } icon: {
            // Matches the missed-place badge on the map (PlaceVisualState.visitedIcon),
            // with the lighter answer red in Dark Mode, where the badge red is too dark.
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(Color(light: theme.missedBadge, dark: .answerWrong))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 12)
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text(courseTitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text(isPerfect ? .courseCompletePerfectScore : .courseCompleteTitle)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)

            Text(.courseCompleteScore(correctCount, totalCount))
                .font(.system(.title2, design: .rounded).weight(.semibold))
                .foregroundStyle(isPerfect ? theme.correctBadge : Color.primary)
                .padding(.top, 2)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 16)
    }

    private var missedList: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(missedEntries, id: \.name) { entry in
                Text(entry.flagEmoji.map { "\($0) \(entry.name)" } ?? entry.name)
                    .font(.callout)
                    // VoiceOver would otherwise read the flag's country name before the name.
                    .accessibilityLabel(Text(verbatim: entry.name))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            playAgainButton
            chooseCourseButton
            if playbackMode == .inOrder {
                Button {
                    onShuffle()
                } label: {
                    Label(.courseCompleteTryShuffle, systemImage: "shuffle")
                        .font(.subheadline)
                }
                .buttonStyle(.borderless)
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 24)
        .background(theme.panelBackground)
        .overlay(alignment: .top) { Divider() }
    }

    private var playAgainButton: some View {
        Button {
            onReplay()
        } label: {
            Text(.courseCompletePlayAgain)
        }
        .buttonStyle(InkButtonStyle(ink: theme.ink, paper: theme.panelBackground, isFilled: true))
        .accessibilityIdentifier("courseComplete.playAgain")
    }

    private var chooseCourseButton: some View {
        Button {
            onChooseCourse()
        } label: {
            Text(.courseCompleteNewCourse)
        }
        .buttonStyle(InkButtonStyle(ink: theme.ink, paper: theme.panelBackground, isFilled: false))
    }
}

/// Full-width capsule CTA drawn in the theme's ink: solid ink with paper-coloured text when
/// filled, or an ink outline otherwise. Reads like print on the paper sheet, where tinted
/// system bordered styles came out muddy.
private struct InkButtonStyle: ButtonStyle {
    let ink: Color
    let paper: Color
    let isFilled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(isFilled ? paper : ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(isFilled ? ink : .clear, in: Capsule())
            .overlay(Capsule().stroke(ink.opacity(isFilled ? 0 : 0.55), lineWidth: 1.5))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

#Preview {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            CourseCompleteView(
                courseTitle: "Europe Countries",
                correctCount: 43,
                totalCount: 46,
                missedEntries: [
                    (name: "Liechtenstein", flagEmoji: "🇱🇮"),
                    (name: "Moldova", flagEmoji: "🇲🇩"),
                    (name: "North Macedonia", flagEmoji: "🇲🇰")
                ],
                playbackMode: .inOrder,
                onReplay: {},
                onShuffle: {},
                onChooseCourse: {}
            )
        }
        .tint(MapTheme.atlas.controlTint)
}
