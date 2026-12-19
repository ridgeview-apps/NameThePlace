import SwiftUI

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
