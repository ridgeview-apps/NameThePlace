import SwiftUI

/// Persistent top-of-screen progress readout: score chips, question count, and a slim progress
/// bar. Lives above the map rather than inside `QuestionPanelView` so it stays visible through
/// the flight transitions between questions, instead of blinking out with the panel.
struct ProgressHUDView: View {
    let questionNumber: Int
    let totalCount: Int
    let correctCount: Int
    let missedCount: Int

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                if correctCount > 0 || missedCount > 0 {
                    scoreChip(count: correctCount, icon: "checkmark", color: .correctGreen)
                    scoreChip(count: missedCount, icon: "xmark", color: .red)
                }
                Text("\(questionNumber) / \(totalCount)")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: Double(correctCount + missedCount), total: Double(totalCount))
                .tint(.correctGreen)
                .frame(width: 130)
                .animation(.spring(duration: 0.4), value: correctCount + missedCount)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 10, x: 0, y: 3)
    }

    private func scoreChip(count: Int, icon: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.caption2.weight(.bold))
            Text("\(count)").font(.caption.weight(.semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(color.opacity(0.12), in: Capsule())
    }
}
