import Foundation

extension ProcessInfo {
    /// Set by the scheme's Test action, because unit tests run inside the app.
    static var isRunningUnitTests: Bool {
        processInfo.arguments.contains("-unit-tests")
    }
}
