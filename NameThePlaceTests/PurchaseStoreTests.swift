import Foundation
import StoreKit
import Testing

@testable import NameThePlace

@MainActor
struct PurchaseStoreTests {

    /// A fresh, empty suite per test, so tests never touch the app's real defaults.
    private let userDefaults: UserDefaults

    init() throws {
        userDefaults = try #require(UserDefaults(suiteName: "PurchaseStoreTests-\(UUID().uuidString)"))
    }

    @Test func bypassDoesNotApplyBeforeTheInstallEnvironmentIsRead() {
        let store = makeStore(isPaywallBypassed: true, installEnvironment: .sandbox)

        #expect(store.allowsPaywallBypass == false)
        #expect(store.hasFullAccess == false)
    }

    @Test(arguments: [AppStore.Environment.sandbox, .xcode])
    func bypassAppliesOutsideTheAppStore(installEnvironment: AppStore.Environment) async {
        let store = makeStore(isPaywallBypassed: true, installEnvironment: installEnvironment)

        await store.refreshAllowsPaywallBypass()

        #expect(store.allowsPaywallBypass)
        #expect(store.hasFullAccess)
    }

    @Test func savedBypassIsIgnoredForAppStoreInstalls() async {
        let store = makeStore(isPaywallBypassed: true, installEnvironment: .production)

        await store.refreshAllowsPaywallBypass()

        #expect(store.allowsPaywallBypass == false)
        #expect(store.hasFullAccess == false)
    }

    @Test func bypassIsIgnoredWhenTheInstallEnvironmentCantBeRead() async {
        let store = makeStore(isPaywallBypassed: true, installEnvironment: nil)

        await store.refreshAllowsPaywallBypass()

        #expect(store.allowsPaywallBypass == false)
        #expect(store.hasFullAccess == false)
    }

    @Test func bypassFlagOffDoesNotGrantAccessOutsideTheAppStore() async {
        let store = makeStore(isPaywallBypassed: false, installEnvironment: .sandbox)

        await store.refreshAllowsPaywallBypass()

        #expect(store.allowsPaywallBypass)
        #expect(store.hasFullAccess == false)
    }

    @Test func turningTheBypassOnGrantsAccessStraightAway() async {
        let featureFlags = FeatureFlagsStore(userDefaults: userDefaults)
        let store = makeStore(featureFlags: featureFlags, installEnvironment: .sandbox)
        await store.refreshAllowsPaywallBypass()

        featureFlags.flags.isPaywallBypassed = true

        #expect(store.hasFullAccess)
    }

    @Test(arguments: [Product.PurchaseResult.userCancelled, .pending])
    func purchaseThatDidNotCompleteDoesNotGrantAccess(result: Product.PurchaseResult) async {
        let store = makeStore(isPaywallBypassed: false, installEnvironment: .production)

        await store.handlePurchaseResult(result)

        #expect(store.hasFullAccess == false)
    }

    @Test func restoreThatFailsThrowsAndKeepsCoursesLocked() async {
        let store = makeStore(
            isPaywallBypassed: false,
            installEnvironment: .production,
            syncWithAppStore: { throw SyncError() }
        )

        await #expect(throws: SyncError.self) {
            try await store.restorePurchases()
        }
        #expect(store.hasFullAccess == false)
    }

    @Test func restoreThatFindsNoPurchaseKeepsCoursesLocked() async throws {
        let store = makeStore(isPaywallBypassed: false, installEnvironment: .production)

        try await store.restorePurchases()

        #expect(store.hasUnlockedEverything == false)
        #expect(store.hasFullAccess == false)
    }

    /// The paywall says "nothing to restore" from the purchase alone, so a tester with the bypass
    /// on still hears that no purchase was found.
    @Test func restoreReportsThePurchaseNotTheBypass() async throws {
        let store = makeStore(isPaywallBypassed: true, installEnvironment: .sandbox)
        await store.refreshAllowsPaywallBypass()

        try await store.restorePurchases()

        #expect(store.hasFullAccess)
        #expect(store.hasUnlockedEverything == false)
    }

    private struct SyncError: Error {}

    private func makeStore(
        isPaywallBypassed: Bool,
        installEnvironment: AppStore.Environment?,
        syncWithAppStore: @escaping @Sendable () async throws -> Void = {}
    ) -> PurchaseStore {
        let featureFlags = FeatureFlagsStore(userDefaults: userDefaults)
        featureFlags.flags.isPaywallBypassed = isPaywallBypassed
        return makeStore(
            featureFlags: featureFlags,
            installEnvironment: installEnvironment,
            syncWithAppStore: syncWithAppStore
        )
    }

    private func makeStore(
        featureFlags: FeatureFlagsStore,
        installEnvironment: AppStore.Environment?,
        syncWithAppStore: @escaping @Sendable () async throws -> Void = {}
    ) -> PurchaseStore {
        PurchaseStore(
            unlockEverythingProductID: "test.name-the-place.unlock-everything",
            featureFlags: featureFlags,
            readInstallEnvironment: { installEnvironment },
            syncWithAppStore: syncWithAppStore
        )
    }
}
