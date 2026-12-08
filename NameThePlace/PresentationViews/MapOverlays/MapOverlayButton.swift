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
        .mapOverlayButtonStyle()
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

extension View {
    /// Circular floating-button chrome for the controls overlaid on the map: Liquid Glass on
    /// iOS 26+, a material disc with a soft shadow on earlier versions.
    @ViewBuilder func mapOverlayButtonStyle() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glass).buttonBorderShape(.circle)
        } else {
            self.buttonStyle(.plain)
                .padding(7)
                .background(.regularMaterial, in: Circle())
                .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
        }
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
