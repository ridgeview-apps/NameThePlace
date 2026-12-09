import SwiftUI

/// Persistent top-of-screen progress readout: score chips, question count, and a slim progress
/// bar. Lives above the map rather than inside `QuestionPanelView` so it stays visible through
/// the flight transitions between questions, instead of blinking out with the panel.
struct ProgressHUDView: View {
    let questionNumber: Int
    let totalCount: Int
    let correctCount: Int
    let missedCount: Int

    @Environment(\.mapTheme) private var theme

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                if correctCount > 0 || missedCount > 0 {
                    scoreChip(count: correctCount, icon: "checkmark", color: theme.correctBadge)
                    scoreChip(count: missedCount, icon: "xmark", color: theme.missedBadge)
                }
                Text(.gameHudProgress(questionNumber, totalCount))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }
            // Always size the row to its content: when a count gains a digit mid-animation,
            // SwiftUI can otherwise lay the text out at its old width and truncate it to "…".
            .fixedSize()
            ProgressView(value: Double(correctCount + missedCount), total: Double(totalCount))
                .tint(theme.correctBadge)
                .frame(width: 130)
                .animation(.spring(duration: 0.4), value: correctCount + missedCount)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 10, x: 0, y: 3)
        // The HUD shares the top edge with the close and location buttons, so cap its text
        // size to keep the fixed-size row from overflowing between them. Long-pressing shows
        // the readout at full size in the Large Content Viewer instead.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityShowsLargeContentViewer {
            summary
        }
        // One sentence for VoiceOver, rather than the chips' symbols and digits one by one.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
    }

    private var summary: Text {
        Text(.gameHudAccessibilitySummary(correctCount, missedCount, questionNumber, totalCount))
    }

    private func scoreChip(count: Int, icon: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.caption2.weight(.bold))
            Text(count, format: .number).font(.caption.weight(.semibold))
        }
        // Solid chip with white text: a tinted-on-tint chip washes out over the frosted HUD.
        .foregroundStyle(.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(color, in: Capsule())
    }
}

#Preview("Text sizes", traits: .sizeThatFitsLayout) {
    VStack(spacing: 16) {
        ForEach([DynamicTypeSize.large, .xxxLarge, .accessibility1, .accessibility5], id: \.self) { size in
            // Widest realistic readout: the largest course (Africa) has 55 places.
            ProgressHUDView(questionNumber: 55, totalCount: 55, correctCount: 28, missedCount: 27)
                .dynamicTypeSize(size)
        }
    }
    .padding()
}
