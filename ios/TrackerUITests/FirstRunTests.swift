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

    /// Who can see one, in its menu on the last step.
    @MainActor private func choose(_ who: String, for idea: String, in app: XCUIApplication) {
        let menu = app.buttons["\(idea): who can see it"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertEqual(menu.value as? String, "Choose")
        for _ in 0..<6 where !menu.isHittable { app.swipeUp(velocity: .slow) }
        menu.tap()
        app.buttons[who].firstMatch.tap()
        XCTAssertTrue(menu.wait(for: \.valueText, toEqual: who, timeout: 5))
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
        // Mood is a health one: nothing is chosen for it, and Done waits.
        done.tap()
        XCTAssertTrue(app.staticTexts["Pick who can see Mood to go on."].waitForExistence(timeout: 5))
        choose("Off your profile", for: "Mood", in: app)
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
        choose("Off your profile", for: "Mood", in: app)
        first.tap()
        XCTAssertTrue(app.buttons["Leave the check-in. Answers so far are saved"].waitForExistence(timeout: 20))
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
        try auditThemes(app, "ideas")
        app.switches["Water"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["1 picked"].waitForExistence(timeout: 5))
        if UIDevice.current.userInterfaceIdiom == .phone {
            try assertReads(app, ["Ethogram", "1 of 3", "Skip setting up"], "ideas")
        }
        try assertReads(app, ["1 picked", "Next"], "ideas")
        app.buttons["Next"].tap()
        XCTAssertTrue(app.staticTexts["How friends see you"].waitForExistence(timeout: 10))
        try auditThemes(app, "you")
        app.buttons["Next"].tap()
        XCTAssertTrue(app.staticTexts["When should we check in?"].waitForExistence(timeout: 10))
        try auditThemes(app, "setup")
    }
}

extension XCUIElement {
    fileprivate var valueText: String { value as? String ?? "" }
}
