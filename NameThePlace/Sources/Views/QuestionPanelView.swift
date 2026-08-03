import SwiftUI

/// Floating MCQ card shown during `.questionShown` and `.answered` session states.
struct QuestionPanelView: View {
    let question: Question
    let questionNumber: Int
    let totalCount: Int
    let correctCount: Int
    let missedCount: Int
    let onAnswer: (String) -> Void

    @State private var selectedId: String?

    var body: some View {
        VStack(spacing: 16) {
            progressSection
            Text(question.prompt).font(.headline).foregroundStyle(.primary)

            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    answerButton(for: question.options[0])
                    answerButton(for: question.options[1])
                }
                GridRow {
                    answerButton(for: question.options[2])
                    answerButton(for: question.options[3])
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }.padding(20).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20)).shadow(
            color: .black.opacity(0.12),
            radius: 16,
            x: 0,
            y: 4
        ).padding(.horizontal, 16).frame(maxWidth: 540).sensoryFeedback(
            .success,
            trigger: answeredCorrectly
        )
        .sensoryFeedback(.error, trigger: answeredIncorrectly)
        .onChange(of: question.correctPlace.id) { selectedId = nil }
    }

    private func answerButton(for place: Place) -> some View {
        AnswerButton(name: place.name, state: buttonState(for: place.id)) {
            guard selectedId == nil else { return }
            selectedId = place.id
            onAnswer(place.id)
        }
    }

    private var progressSection: some View {
        VStack(spacing: 5) {
            HStack {
                if correctCount > 0 || missedCount > 0 {
                    HStack(spacing: 6) {
                        scoreChip(count: correctCount, icon: "checkmark", color: .correctGreen)
                        scoreChip(count: missedCount, icon: "xmark", color: .red)
                    }
                }
                Spacer()
                Text("\(questionNumber) / \(totalCount)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: Double(correctCount + missedCount), total: Double(totalCount))
                .tint(.correctGreen)
                .animation(.spring(duration: 0.4), value: correctCount + missedCount)
        }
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

    private var answeredCorrectly: Bool { selectedId == question.correctPlace.id }
    private var answeredIncorrectly: Bool {
        selectedId != nil && selectedId != question.correctPlace.id
    }

    private func buttonState(for placeId: String) -> AnswerButtonState {
        guard selectedId != nil else { return .unanswered }
        if placeId == question.correctPlace.id { return .correct }
        if placeId == selectedId { return .wrong }
        return .unselected
    }
}

// MARK: - Answer button

private enum AnswerButtonState: Equatable { case unanswered, correct, wrong, unselected }

private struct AnswerButton: View {
    let name: String
    let state: AnswerButtonState
    let onTap: () -> Void

    @State private var isShaking = false
    // Floor every button to roughly a two-line answer so single-line rows don't sit shorter
    // than rows with a wrapped answer. Scaled so it tracks Dynamic Type.
    @ScaledMetric(relativeTo: .callout) private var minButtonHeight: CGFloat = 68

    var body: some View {
        Button(action: onTap) {
            Text(name)
                .font(.callout.weight(.medium))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .padding(.horizontal, 8)
                // In a Grid cell, .infinity fills only the row's natural max height, not the
                // screen. Background applied after so it fills the full equalised height.
                .frame(minHeight: minButtonHeight, maxHeight: .infinity)
                .background(fillColor, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(strokeColor, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .disabled(state != .unanswered)
        .animation(.easeInOut(duration: 0.2), value: state)
        .keyframeAnimator(initialValue: CGFloat(0), trigger: isShaking) { view, offset in
            view.offset(x: offset)
        } keyframes: { _ in
            LinearKeyframe(8, duration: 0.07)
            LinearKeyframe(-8, duration: 0.07)
            LinearKeyframe(6, duration: 0.07)
            LinearKeyframe(-6, duration: 0.07)
            LinearKeyframe(3, duration: 0.07)
            LinearKeyframe(0, duration: 0.07)
        }.onChange(of: state) { _, newState in
            guard newState == .wrong else { return }
            isShaking.toggle()
        }
    }

    private var fillColor: Color {
        switch state {
        case .unanswered: .secondary.opacity(0.12)
        case .correct: .green.opacity(0.25)
        case .wrong: .red.opacity(0.25)
        case .unselected: .secondary.opacity(0.05)
        }
    }

    private var strokeColor: Color {
        switch state {
        case .unanswered: .secondary.opacity(0.25)
        case .correct: .green.opacity(0.8)
        case .wrong: .red.opacity(0.75)
        case .unselected: .secondary.opacity(0.10)
        }
    }
}
