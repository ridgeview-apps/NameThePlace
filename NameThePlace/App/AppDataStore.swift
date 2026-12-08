import Foundation
import Observation
import SwiftData

/// Owns the app's data stores. Created once in `NameThePlaceApp` and shared through the
/// environment, along with each store it owns.
@MainActor
@Observable
final class AppDataStore {
    private(set) var purchases: PurchaseStore
    private(set) var progress: ProgressStore
    private(set) var featureFlags: FeatureFlagsStore

    init(dependencies: AppDependencies, modelContext: ModelContext) {
        self.purchases = PurchaseStore(
            unlockEverythingProductID: dependencies.unlockEverythingProductID
        )
        self.progress = ProgressStore(modelContext: modelContext)
        self.featureFlags = FeatureFlagsStore(userDefaults: dependencies.userDefaults)
    }

    func start() async {
        await purchases.start()
    }
}
