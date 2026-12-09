import MessageUI
import SwiftUI

/// Opens a pre-filled email in Mail. Where Mail isn't set up (always the case in the simulator),
/// an alert gives the address instead, with a button to copy it.
struct MailButton<Label: View>: View {
    let recipient: String
    let subject: String
    let messageBody: String
    @ViewBuilder let label: Label

    @State private var showsComposer = false
    @State private var showsMailUnavailable = false

    var body: some View {
        Button {
            if MFMailComposeViewController.canSendMail() {
                showsComposer = true
            } else {
                showsMailUnavailable = true
            }
        } label: {
            label
        }
        .sheet(isPresented: $showsComposer) {
            MailComposeView(recipient: recipient, subject: subject, messageBody: messageBody) {
                showsComposer = false
            }
            .ignoresSafeArea()
        }
        .alert(Text(.mailUnavailableTitle), isPresented: $showsMailUnavailable) {
            Button(.mailUnavailableCopyAddress) {
                UIPasteboard.general.string = recipient
            }
            Button(.commonOk, role: .cancel) {}
        } message: {
            Text(.mailUnavailableMessage(recipient))
        }
    }
}

private struct MailComposeView: UIViewControllerRepresentable {
    let recipient: String
    let subject: String
    let messageBody: String
    let onFinish: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let composer = MFMailComposeViewController()
        composer.mailComposeDelegate = context.coordinator
        composer.setToRecipients([recipient])
        composer.setSubject(subject)
        composer.setMessageBody(messageBody, isHTML: false)
        return composer
    }

    func updateUIViewController(_ composer: MFMailComposeViewController, context: Context) {}

    /// Sent, saved, cancelled or failed, the composer just closes: Mail reports a failed send
    /// itself.
    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let onFinish: () -> Void

        init(onFinish: @escaping () -> Void) {
            self.onFinish = onFinish
        }

        func mailComposeController(
            _ controller: MFMailComposeViewController,
            didFinishWith result: MFMailComposeResult,
            error: Error?
        ) {
            onFinish()
        }
    }
}

#Preview {
    Form {
        MailButton(
            recipient: "feedback@example.com",
            subject: "Name the Place feedback",
            messageBody: "Hello"
        ) {
            Label {
                Text(verbatim: "Contact us")
            } icon: {
                Image(systemName: "envelope.fill")
            }
        }
    }
}
