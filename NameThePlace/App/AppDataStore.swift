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
    private(set) var game: GameStore

    init(dependencies: AppDependencies, modelContext: ModelContext) {
        let progress = ProgressStore(modelContext: modelContext)
        let featureFlags = FeatureFlagsStore(userDefaults: dependencies.userDefaults)
        self.purchases = PurchaseStore(
            fullVersionProductID: dependencies.fullVersionProductID,
            featureFlags: featureFlags,
            readInstallEnvironment: dependencies.readInstallEnvironment
        )
        self.progress = progress
        self.featureFlags = featureFlags
        self.game = GameStore(
            progress: progress,
            featureFlags: featureFlags,
            reviewPrompt: ReviewPromptStore(
                userDefaults: dependencies.userDefaults,
                appVersion: Bundle.main.appVersion ?? ""
            )
        )
    }

    func start() async {
        await purchases.start()
    }
}
