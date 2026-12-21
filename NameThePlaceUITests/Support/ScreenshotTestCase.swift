import XCTest

nonisolated class ScreenshotTestCase: UITestCase {

    private var captureCount = 0

    @MainActor
    override func prepareForLaunch(_ app: XCUIApplication) {
        setupSnapshot(app)
    }

    @MainActor
    func capture(
        _ page: some Page,
        as name: String,
        settleTime: TimeInterval = 0,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        page.rootElement.waitToBeHittable(file: file, line: line)
        // The map's camera moves in `Task.sleep` steps that XCTest's idle wait can't see
        if settleTime > 0 {
            Thread.sleep(forTimeInterval: settleTime)
        }
        captureCount += 1
        snapshot(String(format: "%02d-%@", captureCount, name))
    }
}
