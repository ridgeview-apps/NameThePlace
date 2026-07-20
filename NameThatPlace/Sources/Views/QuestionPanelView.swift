import SwiftUI

/// Floating MCQ card shown during `.questionShown` and `.answered` session states.
struct QuestionPanelView: View {
    let question: Question
    let onAnswer: (String) -> Void

    @State private var selectedId: String?

    var body: some View {
        VStack(spacing: 16) {
            Text(question.prompt).font(.headline).foregroundStyle(.primary)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(question.options) { place in
                    AnswerButton(name: place.name, state: buttonState(for: place.id)) {
                        guard selectedId == nil else { return }
                        selectedId = place.id
                        onAnswer(place.id)
                    }
                }
            }
        }.padding(20).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20)).shadow(
            color: .black.opacity(0.12), radius: 16, x: 0, y: 4
        ).padding(.horizontal, 16).frame(maxWidth: 540)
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

    var body: some View {
        Button(action: onTap) {
            Text(name).font(.callout.weight(.medium)).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                .padding(.vertical, 14).padding(.horizontal, 8).background(
                    fillColor, in: RoundedRectangle(cornerRadius: 12)
                ).overlay(RoundedRectangle(cornerRadius: 12).stroke(strokeColor, lineWidth: 1.5))
        }.buttonStyle(.plain).disabled(state != .unanswered).animation(.easeInOut(duration: 0.2), value: state)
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
