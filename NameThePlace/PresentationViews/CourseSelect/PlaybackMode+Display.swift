import SwiftUI

extension PlaybackMode {
    static let menuOrder: [PlaybackMode] = [.inOrder, .reverseOrder, .random]

    var menuTitle: LocalizedStringResource {
        switch self {
        case .inOrder: .playbackMenuInOrder
        case .reverseOrder: .playbackMenuReverse
        case .random: .playbackMenuShuffle
        }
    }

    /// Nil for in order, which isn't named.
    var progressLabel: LocalizedStringResource? {
        switch self {
        case .inOrder: nil
        case .reverseOrder: .courseSelectPlaybackReverse
        case .random: .courseSelectPlaybackShuffle
        }
    }

    var systemImage: String {
        switch self {
        case .inOrder: "forward.fill"
        case .reverseOrder: "backward.fill"
        case .random: "shuffle"
        }
    }
}

struct PlaybackModeButtons: View {
    let onSelect: (PlaybackMode) -> Void

    var body: some View {
        ForEach(PlaybackMode.menuOrder, id: \.self) { mode in
            Button {
                onSelect(mode)
            } label: {
                Label(mode.menuTitle, systemImage: mode.systemImage)
            }
        }
    }
}
