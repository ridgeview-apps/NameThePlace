import XCTest

nonisolated class UITestCase: XCTestCase {

    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = false
    }

    @MainActor
    func launchApp(with scenario: UITestScenario) -> XCUIApplication {
        // The simulator keeps the last test's orientation
        XCUIDevice.shared.orientation = UIDevice.current.userInterfaceIdiom == .pad ? .landscapeLeft : .portrait
        let app = XCUIApplication()
        app.launchArguments += [UITestScenario.launchArgument, scenario.rawValue]
        prepareForLaunch(app)
        app.launch()
        return app
    }

    @MainActor
    func prepareForLaunch(_ app: XCUIApplication) {}
}

// Must match the app's `UITestScenario` names
enum UITestScenario: String {
    case europeCountries
    case usStates
    case asiaCapitals
    case africaCountriesLastQuestion

    static let launchArgument = "-ui-test-scenario"
}
