import Foundation

extension Bundle {
    /// The version and build, e.g. "1.0.0 (42)", for Settings and support emails.
    var appVersionDisplayString: String? {
        Self.appVersionDisplayString(
            version: object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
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
