import SwiftUI

/// Floating MCQ card shown during `.questionShown` and `.answered` session states.
struct QuestionPanelView: View {
    let question: Question
    let onAnswer: (String) -> Void

    @Environment(\.mapTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedId: String?
    @AccessibilityFocusState private var isPromptFocused: Bool

    var body: some View {
        VStack(spacing: 16) {
            Text(question.prompt).font(.headline).foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isPromptFocused)

            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                // One answer per row at accessibility sizes, where two side by side would wrap
                // every name onto several lines.
                if isSingleColumn {
                    ForEach(question.options, id: \.id) { place in
                        GridRow { answerButton(for: place) }
                    }
                } else {
                    GridRow {
                        answerButton(for: question.options[0])
                        answerButton(for: question.options[1])
                    }
                    GridRow {
                        answerButton(for: question.options[2])
                        answerButton(for: question.options[3])
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        // Cap the text size so the panel never grows tall enough to bury the map, while still
        // reaching twice the default size.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .padding(20).background(theme.panelBackground, in: RoundedRectangle(cornerRadius: 20)).shadow(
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
        .task(id: question.correctPlace.id) {
            // VoiceOver's focus stays on the previous answer, so bring it to each new question.
            // Waits for any slide-in to finish first, since VoiceOver can't focus the prompt
            // until it's on screen.
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            isPromptFocused = true
        }
    }

    private var isSingleColumn: Bool { dynamicTypeSize.isAccessibilitySize }

    private func answerButton(for place: Place) -> some View {
        AnswerButton(
            name: place.name,
            state: buttonState(for: place.id),
            usesTwoLineMinimumHeight: !isSingleColumn,
            accessibilityResult: accessibilityResult(for: place.id)
        ) {
            guard selectedId == nil else { return }
            selectedId = place.id
            onAnswer(place.id)
        }
        .accessibilityIdentifier("answer-\(place.id)")
    }

    // A value (not an announcement): VoiceOver re-reads the tapped answer after an announcement.
    private func accessibilityResult(for placeId: String) -> Text? {
        guard placeId == selectedId else { return nil }
        return question.isCorrect(placeId)
            ? Text(.gameQuestionResultCorrect)
            : Text(.gameQuestionResultWrong(question.correctPlace.name))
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
    /// False in the single-column layout, where rows needn't match a wrapped neighbour.
    let usesTwoLineMinimumHeight: Bool
    let accessibilityResult: Text?
    let onTap: () -> Void

    @State private var isShaking = false
    // Floor every button to roughly a two-line answer so single-line rows don't sit shorter
    // than rows with a wrapped answer. Scaled so it tracks Dynamic Type.
    @ScaledMetric(relativeTo: .callout) private var minButtonHeight: CGFloat = 68

    var body: some View {
        Button(action: onTap) {
            // Always present (not inserted): inserting the symbol replaces the button's VoiceOver
            // element, and VoiceOver reads the answer's name again.
            HStack(spacing: resultSymbol == nil ? 0 : 6) {
                Image(systemName: resultSymbol ?? "checkmark.circle.fill")
                    .frame(width: resultSymbol == nil ? 0 : nil)
                    .opacity(resultSymbol == nil ? 0 : 1)
                    .accessibilityHidden(true)
                Text(name)
            }
            .font(.callout.weight(state == .correct || state == .wrong ? .semibold : .medium))
            .foregroundStyle(textColor)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 8)
            // In a Grid cell, .infinity fills only the row's natural max height, not the
            // screen. Background applied after so it fills the full equalised height.
            .frame(minHeight: usesTwoLineMinimumHeight ? minButtonHeight : nil, maxHeight: .infinity)
            .background(fillColor, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(strokeColor, lineWidth: strokeWidth))
        }
        .buttonStyle(.plain)
        .accessibilityValue(accessibilityResult ?? Text(verbatim: ""))
        // Block taps after answering without `.disabled`, which would grey out the text of
        // the very answers the player needs to read.
        .allowsHitTesting(state == .unanswered)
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

    // Right/wrong get a light tint, a strong border and dark text plus a ✓/✗, so the result
    // reads at a glance without heavy solid blocks; untouched options recede.
    private var fillColor: Color {
        switch state {
        case .unanswered: .primary.opacity(0.06)
        case .correct: .answerCorrect.opacity(0.16)
        case .wrong: .answerWrong.opacity(0.14)
        case .unselected: .primary.opacity(0.03)
        }
    }

    private var strokeColor: Color {
        switch state {
        case .unanswered: .primary.opacity(0.14)
        case .correct: .answerCorrect
        case .wrong: .answerWrong
        case .unselected: .primary.opacity(0.06)
        }
    }

    private var strokeWidth: CGFloat {
        state == .correct || state == .wrong ? 2 : 1.5
    }

    private var textColor: Color {
        switch state {
        case .unanswered: .primary
        case .correct: .answerCorrectText
        case .wrong: .answerWrongText
        case .unselected: .secondary
        }
    }

    private var resultSymbol: String? {
        switch state {
        case .correct: "checkmark.circle.fill"
        case .wrong: "xmark.circle.fill"
        case .unanswered, .unselected: nil
        }
    }
}
