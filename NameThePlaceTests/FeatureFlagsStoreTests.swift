import Foundation
import Testing

@testable import NameThePlace

@MainActor
struct FeatureFlagsStoreTests {

    /// A fresh, empty suite per test, so tests never touch the app's real defaults.
    private let userDefaults: UserDefaults

    init() throws {
        userDefaults = try #require(UserDefaults(suiteName: "FeatureFlagsStoreTests-\(UUID().uuidString)"))
    }

    @Test func usesDefaultsWhenNothingIsSaved() {
        let store = FeatureFlagsStore(userDefaults: userDefaults)

        #expect(store.flags == .default)
    }

    @Test func savesChangesForTheNextLaunch() {
        let store = FeatureFlagsStore(userDefaults: userDefaults)
        store.flags.isFastPlayEnabled = true
        store.flags.isPaywallBypassed = true

        let reloaded = FeatureFlagsStore(userDefaults: userDefaults)

        #expect(reloaded.flags == store.flags)
    }

    @Test func missingFlagsTakeTheirDefaults() {
        save(#"{"isFastPlayEnabled": true}"#)

        let store = FeatureFlagsStore(userDefaults: userDefaults)

        #expect(store.flags == FeatureFlags(isFastPlayEnabled: true))
    }

    @Test func invalidValueFallsBackWithoutResettingOtherFlags() {
        save(#"{"isFastPlayEnabled": true, "isPaywallBypassed": "yes"}"#)

        let store = FeatureFlagsStore(userDefaults: userDefaults)

        #expect(store.flags == FeatureFlags(isFastPlayEnabled: true))
    }

    @Test func removedFlagsAreIgnored() {
        save(#"{"isFastPlayEnabled": true, "mapThemeID": "classic", "mapAccentID": "violet"}"#)

        let store = FeatureFlagsStore(userDefaults: userDefaults)

        #expect(store.flags == FeatureFlags(isFastPlayEnabled: true))
    }

    private func save(_ json: String) {
        userDefaults.set(Data(json.utf8), forKey: FeatureFlagsStore.userDefaultsKey)
    }
}
