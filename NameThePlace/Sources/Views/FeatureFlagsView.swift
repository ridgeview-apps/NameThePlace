import SwiftUI

struct FeatureFlagsView: View {
    @AppStorage("featureFlag.fastPlay") private var fastPlay = false
    @AppStorage("featureFlag.mapTheme") private var mapThemeID: MapThemeID = .classic
    @AppStorage("featureFlag.mapAccent") private var mapAccentID: MapAccentID = .themeDefault

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Fast Play", isOn: $fastPlay)
                } header: {
                    Text("Gameplay")
                } footer: {
                    Text("Speeds up camera animations to 0.15× and shortens the answer-feedback pause to 150 ms.")
                }

                Section {
                    Picker("Map Theme", selection: $mapThemeID) {
                        ForEach(MapThemeID.allCases) { theme in
                            Text(theme.displayName).tag(theme)
                        }
                    }
                    Picker("Accent", selection: $mapAccentID) {
                        ForEach(MapAccentID.allCases) { accent in
                            Label {
                                Text(accent.displayName)
                            } icon: {
                                Image(systemName: "circle.fill")
                                    .foregroundStyle(accent.accent ?? MapTheme.resolve(mapThemeID).accent)
                            }
                            .tag(accent)
                        }
                    }
                } header: {
                    Text("Appearance")
                } footer: {
                    Text("Overrides the current-place highlight and pin for comparison.")
                }
            }
            .navigationTitle("Feature Flags")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
