import Foundation
import Observation

/// Owns the app's data stores. Created once in `NameThePlaceApp` and shared through the
/// environment, along with each store it owns.
@MainActor
@Observable
final class AppDataStore {
    private(set) var purchases: PurchaseStore
    private(set) var featureFlags: FeatureFlagsStore

    init(dependencies: AppDependencies) {
        self.purchases = PurchaseStore(
            unlockEverythingProductID: dependencies.unlockEverythingProductID
        )
        self.featureFlags = FeatureFlagsStore(userDefaults: dependencies.userDefaults)
    }

    func start() async {
        await purchases.start()
    }
}
