import XCTest

@MainActor
protocol Page {
    var app: XCUIApplication { get }
    var rootElement: XCUIElement { get }

    init(app: XCUIApplication)
}

extension Page {

    static func waitingToAppear(
        in app: XCUIApplication,
        timeout: TimeInterval = XCUIElement.defaultTimeout,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> Self {
        let page = Self(app: app)
        page.rootElement.waitToBeHittable(timeout: timeout, file: file, line: line)
        return page
    }
}
