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

    private var didStart = false
    private var updatesTask: Task<Void, Never>?

    init(unlockEverythingProductID: String) {
        self.unlockEverythingProductID = unlockEverythingProductID
    }

    func start() async {
        guard !didStart else { return }
        didStart = true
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
}
