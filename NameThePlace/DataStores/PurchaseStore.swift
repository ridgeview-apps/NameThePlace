import Foundation
import Observation
import StoreKit

@MainActor
@Observable
final class PurchaseStore {
    let unlockEverythingProductID: String

    private(set) var hasUnlockedEverything = false
    private(set) var isRestoringPurchases = false
    private(set) var restoreMessage: String?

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
    private var didStart = false
    private var updatesTask: Task<Void, Never>?

    /// - Parameter readInstallEnvironment: For tests: the environment that signed the app's
    ///   install, or `nil` if it can't be read. Defaults to reading the app's install record.
    init(
        unlockEverythingProductID: String,
        featureFlags: FeatureFlagsStore,
        readInstallEnvironment: (@Sendable () async -> AppStore.Environment?)? = nil
    ) {
        self.unlockEverythingProductID = unlockEverythingProductID
        self.featureFlags = featureFlags
        self.readInstallEnvironment = readInstallEnvironment ?? Self.readAppTransactionEnvironment
    }

    func start() async {
        guard !didStart else { return }
        didStart = true
        await refreshAllowsPaywallBypass()
        await refreshEntitlements()
        listenForTransactionUpdates()
    }

    /// Internal so tests can check the bypass without starting StoreKit.
    func refreshAllowsPaywallBypass() async {
        guard let environment = await readInstallEnvironment() else { return }
        allowsPaywallBypass = environment != .production
    }

    func restorePurchases() async {
        restoreMessage = nil
        isRestoringPurchases = true
        defer { isRestoringPurchases = false }

        do {
            try await AppStore.sync()
            await refreshEntitlements()
            if !hasUnlockedEverything {
                restoreMessage = "No unlock purchase was found."
            }
        } catch {
            restoreMessage = "Purchases could not be restored."
        }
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

    private func listenForTransactionUpdates() {
        updatesTask?.cancel()
        updatesTask = Task {
            for await verification in Transaction.updates {
                await apply(verification)
            }
        }
    }

    private func apply(_ verification: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = verification else { return }

        if transaction.productID == unlockEverythingProductID {
            hasUnlockedEverything = transaction.revocationDate == nil
            await transaction.finish()
        }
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
