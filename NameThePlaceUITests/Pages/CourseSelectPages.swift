import XCTest

struct CourseSelectPage: Page {
    let app: XCUIApplication

    var rootElement: XCUIElement { continueButton }

    private var continueButton: XCUIElement { app.buttons["courseSelect.continue"] }

    func tapContinue() -> QuestionPage {
        continueButton.tapWhenHittable()
        return .waitingToAppear(in: app)
    }

    func tapCategory(_ id: String) -> CategoryPage {
        app.buttons["courseSelect.category-\(id)"].tapWhenHittable()
        return .waitingToAppear(in: app)
    }
}

struct CategoryPage: Page {
    let app: XCUIApplication

    var rootElement: XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'courseSelect.course-'")).firstMatch
    }
}
