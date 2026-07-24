import SwiftUI

struct FeatureFlagsView: View {
    @AppStorage("featureFlag.fastPlay") private var fastPlay = false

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
            }
            .navigationTitle("Feature Flags")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
