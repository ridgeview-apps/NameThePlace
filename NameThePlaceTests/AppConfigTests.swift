import Foundation
import Testing

@testable import NameThePlace

struct AppConfigTests {

    @Test func reviewURLOpensTheWriteAReviewSheet() throws {
        let config = AppConfig(
            contactUsEmail: "feedback@example.com",
            appStoreProductURL: try #require(URL(string: "https://apps.apple.com/app/id123")),
            privacyPolicyURL: try #require(URL(string: "https://example.com/privacy-policy.html"))
        )

        #expect(config.appReviewURL.absoluteString == "https://apps.apple.com/app/id123?action=write-review")
    }

    @Test(
        arguments: [
            ("1.0.0", "42", "1.0.0 (42)"),
            ("1.0.0", nil, "1.0.0"),
            (nil, "42", "42"),
            (nil, nil, nil)
        ] as [(String?, String?, String?)]
    )
    func versionDisplayStringShowsVersionAndBuild(version: String?, build: String?, expected: String?) {
        #expect(Bundle.appVersionDisplayString(version: version, build: build) == expected)
    }

    @Test func liveConfigIsReadFromInfoPlist() {
        #expect(AppConfig.main.contactUsEmail.contains("@"))
        #expect(AppConfig.main.appStoreProductURL.absoluteString.hasPrefix("https://apps.apple.com/app/id"))
        #expect(AppConfig.main.privacyPolicyURL.absoluteString.hasPrefix("https://www.ridgeviewapps.com/"))
    }
}
