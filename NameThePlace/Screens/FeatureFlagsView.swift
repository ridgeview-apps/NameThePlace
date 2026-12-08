import SwiftUI

struct FeatureFlagsView: View {
    @Environment(FeatureFlagsStore.self) private var featureFlags

    var body: some View {
        @Bindable var featureFlags = featureFlags
        NavigationStack {
            Form {
                Section {
                    Toggle("Fast Play", isOn: $featureFlags.flags.isFastPlayEnabled)
                } header: {
                    Text("Gameplay")
                } footer: {
                    Text("Speeds up camera animations to 0.15× and shortens the answer-feedback pause to 150 ms.")
                }

                Section {
                    Picker("Map Theme", selection: $featureFlags.flags.mapThemeID) {
                        ForEach(MapThemeID.allCases) { theme in
                            Text(theme.displayName).tag(theme)
                        }
                    }
                    Picker("Accent", selection: $featureFlags.flags.mapAccentID) {
                        ForEach(MapAccentID.allCases) { accent in
                            Label {
                                Text(accent.displayName)
                            } icon: {
                                Image(systemName: "circle.fill")
                                    .foregroundStyle(accent.accent ?? MapTheme.resolve(featureFlags.flags.mapThemeID).accent)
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
