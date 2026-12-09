import SwiftUI

extension PlaybackMode {
    /// The order the playback menus list the modes in.
    static let menuOrder: [PlaybackMode] = [.inOrder, .reverseOrder, .random]

    /// A menu item that starts the course in this mode, e.g. "Play in order".
    var menuTitle: LocalizedStringResource {
        switch self {
        case .inOrder: .playbackMenuInOrder
        case .reverseOrder: .playbackMenuReverse
        case .random: .playbackMenuShuffle
        }
    }

    /// The saved game's mode, shown after its progress, e.g. "Shuffle". Nil for in order, the
    /// default, which isn't named.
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

/// One menu button per playback mode, shared by the course rows' menu and the Continue row's
/// Start over submenu.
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
