import SwiftUI

struct ContinueRow: View {
    let courseTitle: String
    let questionNumber: Int
    let questionCount: Int
    let playbackMode: PlaybackMode
    let onContinue: () -> Void
    let onStartOver: (PlaybackMode) -> Void
    let onDiscard: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button {
                onContinue()
            } label: {
                CourseBrowseRow(
                    title: Text(verbatim: courseTitle),
                    subtitle: Text(progress),
                    symbol: "play.circle.fill",
                    showsChevron: false,
                    appliesBackground: false
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("courseSelect.continue")

            menu
        }
        .courseCardBackground()
    }

    private var progress: LocalizedStringResource {
        guard let modeLabel = playbackMode.progressLabel else {
            return .courseSelectContinueProgressInOrder(questionNumber, questionCount)
        }
        return .courseSelectContinueProgress(questionNumber, questionCount, String(localized: modeLabel))
    }

    private var menu: some View {
        Menu {
            Button {
                onContinue()
            } label: {
                Label(.courseSelectMenuContinue, systemImage: "play.fill")
            }
            Menu {
                PlaybackModeButtons(onSelect: onStartOver)
            } label: {
                Label(.courseSelectMenuStartOver, systemImage: "arrow.counterclockwise")
            }
            Divider()
            Button(role: .destructive) {
                onDiscard()
            } label: {
                Label(.courseSelectMenuDiscardProgress, systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .foregroundStyle(.secondary)
                .padding(16)
        }
        .accessibilityLabel(Text(.courseSelectAccessibilitySavedGameOptions))
    }
}

#Preview(traits: .sizeThatFitsLayout) {
    ContinueRow(
        courseTitle: "Europe Countries",
        questionNumber: 3,
        questionCount: 46,
        playbackMode: .reverseOrder,
        onContinue: {},
        onStartOver: { _ in },
        onDiscard: {}
    )
    .padding()
    .pickerBackground()
}

#Preview("In order", traits: .sizeThatFitsLayout) {
    ContinueRow(
        courseTitle: "Europe Countries",
        questionNumber: 3,
        questionCount: 46,
        playbackMode: .inOrder,
        onContinue: {},
        onStartOver: { _ in },
        onDiscard: {}
    )
    .padding()
    .pickerBackground()
}
