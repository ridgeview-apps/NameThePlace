import Foundation
import StoreKit

/// What the data stores need from outside the app, so tests can supply their own.
struct AppDependencies: Sendable {
    let userDefaults: UserDefaults
    let unlockEverythingProductID: String
    /// The environment that signed the app's install, or `nil` to read the real one.
    let readInstallEnvironment: (@Sendable () async -> AppStore.Environment?)?

    init(
        userDefaults: UserDefaults,
        unlockEverythingProductID: String,
        readInstallEnvironment: (@Sendable () async -> AppStore.Environment?)? = nil
    ) {
        self.userDefaults = userDefaults
        self.unlockEverythingProductID = unlockEverythingProductID
        self.readInstallEnvironment = readInstallEnvironment
    }
}

extension AppDependencies {
    static let live = AppDependencies(
        userDefaults: .standard,
        unlockEverythingProductID: liveUnlockEverythingProductID
    )

    /// Set per build configuration in `Config/*.xcconfig`, because each App Store
    /// Connect app (main and Beta) needs its own product ID.
    private static var liveUnlockEverythingProductID: String {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "unlockEverythingProductID") as? String,
            !id.isEmpty
        else {
            fatalError("unlockEverythingProductID missing from Info.plist")
        }
        return id
    }
}
