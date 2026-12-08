import Foundation
import StoreKit

/// What the data stores need from outside the app, so tests can supply their own.
struct AppDependencies: Sendable {
    let userDefaults: UserDefaults
    let fullVersionProductID: String
    /// The environment that signed the app's install, or `nil` to read the real one.
    let readInstallEnvironment: (@Sendable () async -> AppStore.Environment?)?

    init(
        userDefaults: UserDefaults,
        fullVersionProductID: String,
        readInstallEnvironment: (@Sendable () async -> AppStore.Environment?)? = nil
    ) {
        self.userDefaults = userDefaults
        self.fullVersionProductID = fullVersionProductID
        self.readInstallEnvironment = readInstallEnvironment
    }
}

extension AppDependencies {
    static let live = AppDependencies(
        userDefaults: .standard,
        fullVersionProductID: liveFullVersionProductID
    )

    /// Set per build configuration in `Config/*.xcconfig`, because each App Store
    /// Connect app (main and Beta) needs its own product ID.
    private static var liveFullVersionProductID: String {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "fullVersionProductID") as? String,
            !id.isEmpty
        else {
            fatalError("fullVersionProductID missing from Info.plist")
        }
        return id
    }
}
