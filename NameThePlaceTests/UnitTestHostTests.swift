import Foundation
import Testing

@testable import NameThePlace

struct UnitTestHostTests {

    /// The host app shows a placeholder instead of the game only if the scheme's Test action
    /// passes `-unit-tests`.
    @Test func hostAppKnowsUnitTestsAreRunning() {
        #expect(ProcessInfo.isRunningUnitTests)
    }
}
