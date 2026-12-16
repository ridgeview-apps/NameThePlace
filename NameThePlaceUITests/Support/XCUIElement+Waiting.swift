import XCTest

// Each wait checks once straight away: XCTest's own waits only re-check about once a second
@MainActor
extension XCUIElement {

    nonisolated static let defaultTimeout: TimeInterval = 15

    @discardableResult
    func waitToExist(
        timeout: TimeInterval = defaultTimeout,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> Self {
        if !exists, !waitForExistence(timeout: timeout) {
            XCTFail("Not found within \(timeout)s: \(self)", file: file, line: line)
        }
        return self
    }

    @discardableResult
    func waitToBeHittable(
        timeout: TimeInterval = defaultTimeout,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> Self {
        waitToExist(timeout: timeout, file: file, line: line)
        if !isHittable, !wait(for: \.isHittable, toEqual: true, timeout: timeout) {
            XCTFail("Not hittable within \(timeout)s: \(self)", file: file, line: line)
        }
        return self
    }

    func tapWhenHittable(
        timeout: TimeInterval = defaultTimeout,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        waitToBeHittable(timeout: timeout, file: file, line: line).tap()
    }
}
