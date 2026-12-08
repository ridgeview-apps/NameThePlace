import Foundation
import Observation
import StoreKit

@MainActor
@Observable
final class PurchaseStore {
    let unlockEverythingProductID: String

    private(set) var hasUnlockedEverything = false

    /// Whether the Feature Flags paywall bypass can apply: only for installs from outside the
    /// App Store, such as TestFlight. The same build is installed from both, so this is read at
    /// launch rather than set at build time. Off until confirmed, and off if it can't be, so an
    /// App Store install never bypasses the paywall, even with a bypass saved by a TestFlight
    /// install it replaced.
    private(set) var allowsPaywallBypass = false

    /// Whether premium courses are playable, through a purchase or the paywall bypass. Every
    /// course lock and the paywall check this rather than `hasUnlockedEverything`.
    var hasFullAccess: Bool {
        (allowsPaywallBypass && featureFlags.flags.isPaywallBypassed) || hasUnlockedEverything
    }

    private let featureFlags: FeatureFlagsStore
    private let readInstallEnvironment: @Sendable () async -> AppStore.Environment?
    private let syncWithAppStore: @Sendable () async throws -> Void
    private var didStart = false
    private var updatesTask: Task<Void, Never>?

    /// - Parameters:
    ///   - readInstallEnvironment: For tests: the environment that signed the app's install, or
    ///     `nil` if it can't be read. Defaults to reading the app's install record.
    ///   - syncWithAppStore: For tests: stands in for `AppStore.sync()`, which needs a signed-in
    ///     Apple Account.
    init(
        unlockEverythingProductID: String,
        featureFlags: FeatureFlagsStore,
        readInstallEnvironment: (@Sendable () async -> AppStore.Environment?)? = nil,
        syncWithAppStore: (@Sendable () async throws -> Void)? = nil
    ) {
        self.unlockEverythingProductID = unlockEverythingProductID
        self.featureFlags = featureFlags
        self.readInstallEnvironment = readInstallEnvironment ?? Self.readAppTransactionEnvironment
        self.syncWithAppStore = syncWithAppStore ?? { try await AppStore.sync() }
    }

    func start() async {
        guard !didStart else { return }
        didStart = true
        await refreshAllowsPaywallBypass()
        await refreshEntitlements()
        listenForTransactionUpdates()
    }

    /// Completes a purchase made in a StoreKit view, such as the paywall's `ProductView`.
    /// Cancelled purchases need nothing; pending ones arrive later through `Transaction.updates`.
    func handlePurchaseResult(_ result: Product.PurchaseResult) async {
        if case .success(let verification) = result {
            await finish(verification)
        }
    }

    /// Internal so tests can check the bypass without starting StoreKit.
    func refreshAllowsPaywallBypass() async {
        guard let environment = await readInstallEnvironment() else { return }
        allowsPaywallBypass = environment != .production
    }

    /// Callers check `hasUnlockedEverything` afterwards to tell whether a purchase was found.
    func restorePurchases() async throws {
        try await syncWithAppStore()
        await refreshEntitlements()
    }

    private func refreshEntitlements() async {
        var unlocked = false

        for await verification in Transaction.currentEntitlements {
            guard case .verified(let transaction) = verification,
                transaction.productID == unlockEverythingProductID,
                transaction.revocationDate == nil
            else { continue }

            unlocked = true
        }

        hasUnlockedEverything = unlocked
    }

    /// Only reports transactions made outside the app's store views, such as refunds, approved
    /// Ask to Buy requests and purchases on other devices. Purchases made in the paywall arrive
    /// through `handlePurchaseResult(_:)` instead.
    private func listenForTransactionUpdates() {
        updatesTask?.cancel()
        updatesTask = Task {
            for await verification in Transaction.updates {
                await finish(verification)
            }
        }
    }

    /// Unverified transactions aren't finished, but entitlements are still refreshed (they only
    /// count verified ones).
    private func finish(_ verification: VerificationResult<Transaction>) async {
        if case .verified(let transaction) = verification {
            await transaction.finish()
        }
        await refreshEntitlements()
    }

    /// The environment from the app's install record, which Apple signs: `.production` for the
    /// App Store, `.sandbox` for TestFlight and development builds, `.xcode` with StoreKit Testing
    /// in Xcode. Debug builds only come from Xcode, so they count as `.xcode` where there's no
    /// record to read, such as on the simulator.
    private static func readAppTransactionEnvironment() async -> AppStore.Environment? {
        guard case .verified(let appTransaction) = try? await AppTransaction.shared else {
            #if DEBUG
                return .xcode
            #else
                return nil
            #endif
        }
        return appTransaction.environment
    }
}
