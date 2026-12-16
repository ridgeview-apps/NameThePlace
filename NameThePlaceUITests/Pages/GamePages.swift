import XCTest

struct QuestionPage: Page {
    let app: XCUIApplication

    var rootElement: XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'answer-'")).firstMatch
    }

    func tapFinalAnswer(_ placeId: String) -> CourseCompletePage {
        app.buttons["answer-\(placeId)"].tapWhenHittable()
        return .waitingToAppear(in: app)
    }
}

struct CourseCompletePage: Page {
    let app: XCUIApplication

    var rootElement: XCUIElement { app.buttons["courseComplete.playAgain"] }
}
