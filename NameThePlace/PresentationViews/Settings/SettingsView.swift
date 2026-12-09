import SwiftUI

struct SettingsView: View {
    let appVersion: String
    let appReviewURL: URL
    let privacyPolicyURL: URL
    let contactUs: Settings.ContactUs
    /// Restores purchases and returns whether the Full Version was found.
    let onRestorePurchases: () async throws -> Bool
    let onOpenFeatureFlags: () -> Void

    var body: some View {
        Form {
            supportSection
            aboutSection
        }
    }

    private var supportSection: some View {
        Section {
            MailButton(
                recipient: contactUs.emailAddress,
                subject: contactUs.emailSubject,
                messageBody: contactUs.emailBody
            ) {
                Label(.settingsContactUs, systemImage: "envelope.fill")
            }
            Link(destination: appReviewURL) {
                Label(.settingsRateApp, systemImage: "star.fill")
            }
            RestorePurchasesButton(restore: onRestorePurchases, showsRestoredAlert: true) {
                Label(.restorePurchasesButton, systemImage: "arrow.clockwise")
            }
        } header: {
            Text(.settingsSectionSupport)
        }
    }

    private var aboutSection: some View {
        Section {
            LabeledContent {
                Text(verbatim: appVersion)
            } label: {
                Label(.settingsAppVersion, systemImage: "info.circle.fill")
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 10, perform: onOpenFeatureFlags)
            NavigationLink {
                AcknowledgementsView()
            } label: {
                Label(.settingsAcknowledgements, systemImage: "doc.text.fill")
            }
            Link(destination: privacyPolicyURL) {
                Label(.settingsPrivacyPolicy, systemImage: "hand.raised.fill")
            }
        } header: {
            Text(.settingsSectionAbout)
        }
    }
}

private struct AcknowledgementsView: View {
    private static let naturalEarthURL = URL(string: "https://www.naturalearthdata.com")

    var body: some View {
        Form {
            Section {
                Text(.settingsAcknowledgementsNaturalEarth)
                if let naturalEarthURL = Self.naturalEarthURL {
                    Link(destination: naturalEarthURL) {
                        Text(verbatim: "naturalearthdata.com")
                    }
                }
            }
        }
        .navigationTitle(Text(.settingsAcknowledgements))
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        SettingsView(
            appVersion: "1.0.0 (42)",
            appReviewURL: URL(filePath: "/"),
            privacyPolicyURL: URL(filePath: "/"),
            contactUs: .preview,
            onRestorePurchases: { false },
            onOpenFeatureFlags: {}
        )
        .navigationTitle(Text(.settingsTitle))
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview("Acknowledgements") {
    NavigationStack {
        AcknowledgementsView()
    }
}
