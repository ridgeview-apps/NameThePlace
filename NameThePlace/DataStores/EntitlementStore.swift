import Foundation
import Observation
import StoreKit

@MainActor
@Observable
final class EntitlementStore {
    /// Set per build configuration in `Config/*.xcconfig`, because each App Store
    /// Connect app (main and Beta) needs its own product ID.
    static let unlockEverythingProductID: String = {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "unlockEverythingProductID") as? String,
            !id.isEmpty
        else {
            fatalError("unlockEverythingProductID missing from Info.plist")
        }
        return id
    }()

    private(set) var hasUnlockedEverything = false
    private(set) var isRestoringPurchases = false
    private(set) var restoreMessage: String?

    private var didPrepare = false
    private var updatesTask: Task<Void, Never>?

    func prepare() async {
        guard !didPrepare else { return }
        didPrepare = true
        await refreshEntitlements()
        listenForTransactionUpdates()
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
                transaction.productID == Self.unlockEverythingProductID,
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

        if transaction.productID == Self.unlockEverythingProductID {
            hasUnlockedEverything = transaction.revocationDate == nil
            await transaction.finish()
        }
    }
}
