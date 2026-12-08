import SwiftUI

/// Flies the camera back to the current question's place after the player has panned away.
struct ReturnToCurrentButton: View {
    let action: () -> Void

    var body: some View {
        MapOverlayButton(
            systemName: "location.fill",
            accessibilityLabel: .mapOverlayReturnToCurrentPlace,
            action: action
        )
    }
}

#Preview(traits: .sizeThatFitsLayout) {
    ReturnToCurrentButton {}
        .padding()
        .background(MapTheme.atlas.ocean)
        .tint(MapTheme.atlas.controlTint)
}
