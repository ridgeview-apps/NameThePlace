import Foundation
import SwiftUI

/// App-wide settings that come from `Config/*.xcconfig` through Info.plist.
struct AppConfig {
    let contactUsEmail: String
    /// The main app's App Store page. Beta builds use it too, so reviews always go to the app
    /// players install.
    let appStoreProductURL: URL

    /// Opens the App Store page straight on its "Write a Review" sheet.
    var appReviewURL: URL {
        guard var urlComponents = URLComponents(url: appStoreProductURL, resolvingAgainstBaseURL: false)
        else {
            return appStoreProductURL
        }
        urlComponents.queryItems = [URLQueryItem(name: "action", value: "write-review")]
        return urlComponents.url ?? appStoreProductURL
    }
}

extension AppConfig {
    static let main = AppConfig(
        contactUsEmail: infoPlistString(forKey: "contactUsEmail"),
        appStoreProductURL: infoPlistURL(forKey: "appStoreProductURL")
    )

    private static func infoPlistString(forKey key: String) -> String {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String, !value.isEmpty
        else {
            fatalError("\(key) missing from Info.plist")
        }
        return value
    }

    private static func infoPlistURL(forKey key: String) -> URL {
        guard let url = URL(string: infoPlistString(forKey: key)) else {
            fatalError("\(key) in Info.plist isn't a valid URL")
        }
        return url
    }
}

extension EnvironmentValues {
    @Entry var appConfig = AppConfig.main
}
