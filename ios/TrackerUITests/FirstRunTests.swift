// First run, as a finger meets it (docs/ios/port/11-screens-home-checkin.md
// §9): its three steps, a way back, a way out, and what is waiting once it is
// done. What it writes is FirstRunViewModelTests'.

import XCTest

nonisolated final class FirstRunTests: XCTestCase {
    @MainActor private func open(_ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // At the usual text size, whatever the phone was left at.
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL", "-now", "2026-09-28T19:00:00Z", "-fixture"]
            + arguments
        app.launch()
        XCTAssertTrue(app.staticTexts["What would you like to keep track of?"].waitForExistence(timeout: 90))
        return app
    }

    /// Home, in a phone's tab bar or an iPad's sidebar.
    @MainActor private func home(_ app: XCUIApplication) -> XCUIElement {
        UIDevice.current.userInterfaceIdiom == .pad ? app.buttons["Home"].firstMatch : app.tabBars.buttons["Home"]
    }

    @MainActor func testANewAccountIsSetUp() {
        let app = open("first-run")
        XCTAssertTrue(app.staticTexts["1 of 3"].exists)
        XCTAssertFalse(app.buttons["Back"].exists)

        // Nothing picked: it says what would help, and stays.
        let next = app.buttons["Next"]
        next.tap()
        XCTAssertTrue(app.staticTexts["Pick one or more to go on, or skip for now."].waitForExistence(timeout: 5))

        app.switches["Water"].firstMatch.tap()
        app.switches["Mood"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["2 picked"].waitForExistence(timeout: 5))
        let own = app.textFields["Something else to track"].firstMatch
        own.tap()
        own.typeText("Guitar\n")
        XCTAssertTrue(app.staticTexts["3 picked"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches["Guitar"].firstMatch.value as? String, "1")

        next.tap()
        XCTAssertTrue(app.staticTexts["How friends see you"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["2 of 3"].exists)
        app.buttons["Back"].tap()
        XCTAssertTrue(app.staticTexts["3 picked"].waitForExistence(timeout: 10), "going back keeps the answers")
        next.tap()
        XCTAssertTrue(app.staticTexts["How friends see you"].waitForExistence(timeout: 10))
        next.tap()
        XCTAssertTrue(app.staticTexts["When should we check in?"].waitForExistence(timeout: 10))

        let evenings = app.switches["Evenings"].firstMatch, mornings = app.switches["Mornings"].firstMatch
        XCTAssertTrue(evenings.exists)
        XCTAssertTrue(app.datePickers["Evening check-in time"].firstMatch.exists)
        if evenings.value as? String == "1" { evenings.tap() }
        if mornings.value as? String == "1" { mornings.tap() }
        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "no check-in to open")
        done.tap()
        XCTAssertTrue(app.staticTexts["When should we check in?"].waitForNonExistence(timeout: 20))
        XCTAssertTrue(home(app).waitForExistence(timeout: 20))
    }

    @MainActor func testItEndsInTheFirstCheckin() {
        let app = open("first-run")
        app.switches["Mood"].firstMatch.tap()
        app.buttons["Next"].tap()
        XCTAssertTrue(app.staticTexts["How friends see you"].waitForExistence(timeout: 10))
        app.buttons["Next"].tap()
        let first = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'First check-in'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.tap()
        XCTAssertTrue(first.waitForNonExistence(timeout: 20))
        XCTAssertFalse(home(app).isHittable, "the check-in covers the places")
    }

    @MainActor func testSkippingAsksOnceSomethingWouldBeLost() {
        let app = open("first-run")
        let skip = app.buttons["Skip setting up. You can do it later from Settings"]
        app.switches["Water"].firstMatch.tap()
        skip.tap()
        XCTAssertTrue(app.staticTexts["Skip setting up?"].waitForExistence(timeout: 10))
        app.buttons["Keep going"].tap()
        XCTAssertTrue(app.staticTexts["Skip setting up?"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["1 picked"].exists)

        app.switches["Water"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Nothing picked yet"].waitForExistence(timeout: 5))
        skip.tap()
        XCTAssertTrue(skip.waitForNonExistence(timeout: 20), "nothing to lose, so nothing to ask")
        XCTAssertTrue(home(app).waitForExistence(timeout: 20))
    }

    @MainActor func testTheStepsPassTheSystemsAudit() throws {
        let app = open("first-run", "-bsky-profile")
        try audit(app, "ideas")
        app.switches["Water"].firstMatch.tap()
        app.buttons["Next"].tap()
        XCTAssertTrue(app.staticTexts["How friends see you"].waitForExistence(timeout: 10))
        try audit(app, "you")
        app.buttons["Next"].tap()
        XCTAssertTrue(app.staticTexts["When should we check in?"].waitForExistence(timeout: 10))
        try audit(app, "setup")
    }

    @MainActor private func audit(_ app: XCUIApplication, _ step: String) throws {
        try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) { issue in
            XCTContext.runActivity(named: "\(step): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
            return false
        }
    }
}
