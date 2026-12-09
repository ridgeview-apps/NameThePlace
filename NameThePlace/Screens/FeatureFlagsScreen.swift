import SwiftUI

struct FeatureFlagsScreen: View {
    @Environment(FeatureFlagsStore.self) private var featureFlags
    @Environment(PurchaseStore.self) private var purchases
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var featureFlags = featureFlags
        Form {
            Section {
                Toggle("Fast Play", isOn: $featureFlags.flags.isFastPlayEnabled)
            } header: {
                Text("Gameplay")
            } footer: {
                Text("Speeds up camera animations to 0.15× and shortens the answer-feedback pause to 150 ms.")
            }

            // Hidden on App Store installs, where `PurchaseStore` ignores the bypass.
            if purchases.allowsPaywallBypass {
                Section {
                    Toggle("Bypass Paywall", isOn: $featureFlags.flags.isPaywallBypassed)
                } header: {
                    Text("Purchases")
                } footer: {
                    Text("Unlocks every course without buying. Only works on TestFlight and Xcode installs.")
                }
            }
        }
        .navigationTitle("Feature Flags")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                CloseButton { dismiss() }
            }
        }
    }
}
