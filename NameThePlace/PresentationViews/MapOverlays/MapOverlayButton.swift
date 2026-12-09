import SwiftUI

/// A round icon button floating over the map.
struct MapOverlayButton: View {
    let systemName: String
    let accessibilityLabel: LocalizedStringResource
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            MapOverlayIcon(systemName: systemName)
        }
        .circularGlassButtonOrMaterial()
        .accessibilityLabel(Text(accessibilityLabel))
    }
}

/// The icon inside a map overlay control, coloured with the current tint.
struct MapOverlayIcon: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(.tint)
            .frame(width: 32, height: 32)
    }
}

#Preview(traits: .sizeThatFitsLayout) {
    HStack(spacing: 16) {
        LeaveCourseButton {}
        ReturnToCurrentButton {}
        MapOverlayButton(systemName: "star.fill", accessibilityLabel: "Star") {}
    }
    .padding()
    .background(MapTheme.atlas.ocean)
    .tint(MapTheme.atlas.controlTint)
}
