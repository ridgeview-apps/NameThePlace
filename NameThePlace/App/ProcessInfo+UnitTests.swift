import Foundation

extension ProcessInfo {
    /// Set by the scheme's Test action.
    static var isRunningUnitTests: Bool {
        processInfo.arguments.contains("-unit-tests")
    }
}
