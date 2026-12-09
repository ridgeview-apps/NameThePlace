import Foundation

extension Bundle {
    var appVersion: String? {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    var appVersionDisplayString: String? {
        Self.appVersionDisplayString(
            version: appVersion,
            build: object(forInfoDictionaryKey: "CFBundleVersion") as? String
        )
    }

    /// Internal so tests can cover a missing version or build.
    static func appVersionDisplayString(version: String?, build: String?) -> String? {
        switch (version, build) {
        case (let version?, let build?): "\(version) (\(build))"
        case (let version?, nil): version
        case (nil, let build?): build
        case (nil, nil): nil
        }
    }
}
