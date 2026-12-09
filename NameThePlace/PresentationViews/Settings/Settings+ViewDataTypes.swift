import Foundation

enum Settings {}

extension Settings {
    struct ContactUs: Equatable {
        let emailAddress: String
        let appVersion: String
        let deviceModel: String
        let localeIdentifier: String
        let osVersion: String

        var emailSubject: String {
            String(localized: .contactUsSubject)
        }

        var emailBody: String {
            """


            \(String(localized: .contactUsBodyIntro))

            \(String(localized: .contactUsBodyAppVersion)): \(appVersion)
            \(String(localized: .contactUsBodyDevice)): \(deviceModel)
            \(String(localized: .contactUsBodyLocale)): \(localeIdentifier)
            \(String(localized: .contactUsBodyOsVersion)): \(osVersion)
            """
        }

        static let preview = ContactUs(
            emailAddress: "feedback@example.com",
            appVersion: "1.0.0 (42)",
            deviceModel: "iPhone17,1",
            localeIdentifier: "en_GB",
            osVersion: "iOS 26.5"
        )
    }
}
