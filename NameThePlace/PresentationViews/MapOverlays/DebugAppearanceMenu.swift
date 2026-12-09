import SwiftUI

/// Debug-only quick switcher for map theme and accent, so colour candidates can be
/// compared mid-course without leaving the map. Mirrors the Feature Flags pickers.
struct DebugAppearanceMenu: View {
    @Binding var accentID: MapAccentID
    @Binding var themeID: MapThemeID

    var body: some View {
        Menu {
            Picker("Accent", selection: $accentID) {
                ForEach(MapAccentID.allCases) { accent in
                    Text(accent.displayName).tag(accent)
                }
            }
            Picker("Map Theme", selection: $themeID) {
                ForEach(MapThemeID.allCases) { theme in
                    Text(theme.displayName).tag(theme)
                }
            }
        } label: {
            MapOverlayIcon(systemName: "paintpalette.fill")
        }
        .circularGlassButtonOrMaterial()
        .accessibilityLabel("Debug appearance")
    }
}

#Preview(traits: .sizeThatFitsLayout) {
    @Previewable @State var accentID = MapAccentID.allCases[0]
    @Previewable @State var themeID = MapThemeID.atlas
    DebugAppearanceMenu(accentID: $accentID, themeID: $themeID)
        .padding()
        .background(MapTheme.atlas.ocean)
        .tint(MapTheme.atlas.controlTint)
}
