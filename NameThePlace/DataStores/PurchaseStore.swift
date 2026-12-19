import Foundation
import Observation
import StoreKit

@MainActor
@Observable
final class PurchaseStore {
    let fullVersionProductID: String

    private(set) var hasFullVersion = false

    private(set) var allowsPaywallBypass = false

    var hasFullAccess: Bool {
        (allowsPaywallBypass && featureFlags.flags.isPaywallBypassed) || hasFullVersion
    }

    private let featureFlags: FeatureFlagsStore
    private let readInstallEnvironment: @Sendable () async -> AppStore.Environment?
    private let syncWithAppStore: @Sendable () async throws -> Void
    private var didStart = false
    private var updatesTask: Task<Void, Never>?

    /// - Parameters:
    ///   - readInstallEnvironment: Returns `nil` if the environment can't be read. Nil reads the
    ///     app's install record.
    ///   - syncWithAppStore: Nil calls `AppStore.sync()`, which needs a signed-in Apple Account.
    init(
        fullVersionProductID: String,
        featureFlags: FeatureFlagsStore,
        readInstallEnvironment: (@Sendable () async -> AppStore.Environment?)? = nil,
        syncWithAppStore: (@Sendable () async throws -> Void)? = nil
    ) {
        self.fullVersionProductID = fullVersionProductID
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

    func refreshAllowsPaywallBypass() async {
        guard let environment = await readInstallEnvironment() else { return }
        allowsPaywallBypass = environment != .production
    }

    /// Callers check `hasFullVersion` afterwards to tell whether a purchase was found.
    func restorePurchases() async throws {
        try await syncWithAppStore()
        await refreshEntitlements()
    }

    private func refreshEntitlements() async {
        var unlocked = false

        for await verification in Transaction.currentEntitlements {
            guard case .verified(let transaction) = verification,
                transaction.productID == fullVersionProductID,
                transaction.revocationDate == nil
            else { continue }

            unlocked = true
        }

        hasFullVersion = unlocked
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
