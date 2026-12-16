import SwiftUI

/// The saved game's row: tap to continue, or use its menu to continue, start over in any
/// playback mode, or discard the progress.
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

    /// "Question 3 / 46", plus "• Reverse" or "• Shuffle" when the game isn't in order.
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
            // A submenu rather than a section, so starting over doesn't read as another way to
            // continue.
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
