import Foundation
import Observation

/// Loads the feature flags from `UserDefaults` and saves every change. Observable, so
/// anything reading a flag updates as soon as it changes.
@MainActor
@Observable
final class FeatureFlagsStore {
    static let userDefaultsKey = "featureFlags"

    var flags: FeatureFlags {
        didSet { save() }
    }

    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults) {
        self.userDefaults = userDefaults
        self.flags =
            userDefaults.data(forKey: Self.userDefaultsKey)
            .flatMap { try? JSONDecoder().decode(FeatureFlags.self, from: $0) } ?? .default
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(flags) else { return }
        userDefaults.set(data, forKey: Self.userDefaultsKey)
    }
}
