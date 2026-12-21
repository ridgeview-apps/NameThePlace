import XCTest

nonisolated final class ScreenshotTests: ScreenshotTestCase {

    private let mapSettleTime: TimeInterval = 2

    @MainActor
    func testAppStoreScreenshots() throws {
        let europe = CourseSelectPage.waitingToAppear(in: launchApp(with: .europeCountries)).tapContinue()
        capture(europe, as: "EuropeCountries", settleTime: mapSettleTime)

        let usStates = CourseSelectPage.waitingToAppear(in: launchApp(with: .usStates)).tapContinue()
        capture(usStates, as: "USStates", settleTime: mapSettleTime)

        let asiaCapitals = CourseSelectPage.waitingToAppear(in: launchApp(with: .asiaCapitals)).tapContinue()
        capture(asiaCapitals, as: "AsiaCapitals", settleTime: mapSettleTime)

        let africaComplete =
            CourseSelectPage
            .waitingToAppear(in: launchApp(with: .africaCountriesLastQuestion))
            .tapContinue()
            .tapFinalAnswer("MUS")
        capture(africaComplete, as: "AfricaCountriesComplete", settleTime: mapSettleTime + 1)

        let courseSelect = CourseSelectPage.waitingToAppear(in: launchApp(with: .europeCountries))
        capture(courseSelect, as: "CourseSelect", settleTime: 1)

        let regions = courseSelect.tapCategory("regions")
        capture(regions, as: "Regions", settleTime: 1)
    }
}
