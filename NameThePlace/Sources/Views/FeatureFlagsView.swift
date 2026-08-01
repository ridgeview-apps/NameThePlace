import SwiftUI

struct FeatureFlagsView: View {
    @AppStorage("featureFlag.fastPlay") private var fastPlay = false
    @AppStorage("featureFlag.mapTheme") private var mapThemeID: MapThemeID = .classic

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
                } header: {
                    Text("Appearance")
                }
            }
            .navigationTitle("Feature Flags")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
