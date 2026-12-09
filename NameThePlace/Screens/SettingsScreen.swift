import SwiftData
import SwiftUI

struct SettingsScreen: View {
    @Environment(\.appConfig) private var appConfig
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(PurchaseStore.self) private var purchases

    @State private var showFeatureFlags = false

    var body: some View {
        SettingsView(
            appVersion: appVersion,
            appReviewURL: appConfig.appReviewURL,
            privacyPolicyURL: appConfig.privacyPolicyURL,
            contactUs: contactUs,
            onRestorePurchases: {
                try await purchases.restorePurchases()
                return purchases.hasFullVersion
            },
            onOpenFeatureFlags: { showFeatureFlags = true }
        )
        .sheet(isPresented: $showFeatureFlags) {
            NavigationStack { FeatureFlagsScreen() }
        }
        .navigationTitle(Text(.settingsTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                CloseButton { dismiss() }
            }
        }
    }

    private var appVersion: String {
        Bundle.main.appVersionDisplayString ?? ""
    }

    private var contactUs: Settings.ContactUs {
        Settings.ContactUs(
            emailAddress: appConfig.contactUsEmail,
            appVersion: appVersion,
            deviceModel: Self.deviceModel,
            localeIdentifier: locale.identifier,
            osVersion: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
        )
    }

    /// The model identifier, e.g. "iPhone17,1". The simulator reports the Mac's architecture
    /// instead, so it's read from the simulated device's environment there.
    private static var deviceModel: String {
        if let simulatedModel = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
            return simulatedModel
        }
        var systemInfo = utsname()
        uname(&systemInfo)
        return withUnsafeBytes(of: systemInfo.machine) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}

#Preview {
    let modelContainer = ModelContainer.appContainer(isStoredInMemoryOnly: true)
    NavigationStack {
        SettingsScreen()
    }
    .appEnvironment(AppDataStore(dependencies: .live, modelContext: modelContainer.mainContext))
}
