import Testing

@testable import NameThePlace

struct SettingsContactUsTests {

    @Test func emailBodyListsTheDiagnosticDetails() {
        let body = Settings.ContactUs.preview.emailBody

        #expect(body.contains(": 1.0.0 (42)"))
        #expect(body.contains(": iPhone17,1"))
        #expect(body.contains(": en_GB"))
        #expect(body.contains(": iOS 26.5"))
    }

    @Test func emailBodyLeavesRoomAboveTheDetailsForTheMessage() {
        let body = Settings.ContactUs.preview.emailBody

        #expect(body.hasPrefix("\n\n"))
    }
}
