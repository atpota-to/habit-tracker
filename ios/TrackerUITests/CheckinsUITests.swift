// The check-ins list and a check-in's setup, as a finger meets them
// (docs/ios/port/11-screens-home-checkin.md §6, §7): the order by its buttons
// and by dragging, making one, the question before leaving, and deleting. What
// is written is CheckinSetupViewModelTests'.

import XCTest

nonisolated final class CheckinsUITests: XCTestCase {
    @MainActor private func open(_ route: String, _ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-route", route] + arguments
        app.launch()
        return app
    }

    /// A row, a card or a checkbox by how its words start.
    @MainActor private func starting(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND (elementType == 9 OR elementType == 40 OR elementType == 41)", words)).firstMatch
    }

    @MainActor private func bring(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<12 where !(element.exists && element.isHittable) { app.swipeUp(velocity: 900) }
    }

    @MainActor private func back(_ app: XCUIApplication) { app.navigationBars.buttons.firstMatch.tap() }

    @MainActor func testTheOrder() {
        let app = open("/check-ins")
        let morning = starting("Morning", in: app), evening = starting("Evening", in: app)
        XCTAssertTrue(morning.waitForExistence(timeout: 60))
        app.buttons["Change the order"].tap()
        let up = app.buttons["Move Evening up"]
        XCTAssertTrue(up.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["New check-in"].exists)
        up.tap()
        XCTAssertTrue(app.buttons["Move Evening up"].wait(for: \.isEnabled, toEqual: false, timeout: 5))

        // And back, by hand.
        let from = app.staticTexts["Evening"].firstMatch, to = app.staticTexts["Mood"].firstMatch
        from.press(forDuration: 0.8, thenDragTo: to, withVelocity: 200, thenHoldForDuration: 0.4)
        XCTAssertTrue(app.buttons["Move Morning up"].wait(for: \.isEnabled, toEqual: false, timeout: 5), "Morning is first again")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["New check-in"].waitForExistence(timeout: 5))
        evening.tap()
        XCTAssertTrue(app.staticTexts["Evening check-in"].waitForExistence(timeout: 10))
    }

    @MainActor func testMakingOne() {
        let app = open("/check-ins")
        XCTAssertTrue(app.buttons["New check-in"].waitForExistence(timeout: 60))
        app.buttons["New check-in"].tap()
        let create = app.buttons["Create check-in"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        // Nothing is typed yet, so there is nothing to ask about.
        create.tap()
        XCTAssertTrue(app.staticTexts["Give it a name, like Midday."].waitForExistence(timeout: 5))
        // The field that is wrong has the keyboard.
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.typeText("Lunch")
        let run = starting("Run", in: app)
        bring(run, in: app)
        run.tap()

        back(app)
        XCTAssertTrue(app.staticTexts["Create this check-in?"].waitForExistence(timeout: 5))
        app.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["Created the Lunch check-in."].waitForExistence(timeout: 5))
        XCTAssertTrue(starting("Lunch", in: app).waitForExistence(timeout: 5))
    }

    @MainActor func testLeavingAsks() {
        let app = open("/check-ins/evening")
        let reading = starting("Reading", in: app)
        XCTAssertTrue(app.staticTexts["Evening check-in"].waitForExistence(timeout: 60))
        XCTAssertFalse(app.buttons["Save changes"].exists)
        bring(reading, in: app)
        reading.tap()
        XCTAssertTrue(app.buttons["Save changes"].waitForExistence(timeout: 5))

        // The question, and staying.
        back(app)
        XCTAssertTrue(app.staticTexts["Save your changes?"].waitForExistence(timeout: 5))
        app.buttons["Keep editing"].tap()
        XCTAssertTrue(app.staticTexts["Save your changes?"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Save changes"].exists)

        // The place it is in, pressed again, would leave it too.
        app.tabBars.buttons["You"].tap()
        XCTAssertTrue(app.staticTexts["Save your changes?"].waitForExistence(timeout: 5))
        app.buttons["Keep editing"].tap()
        XCTAssertTrue(app.staticTexts["Save your changes?"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Save changes"].exists)

        // Another place asks too, and the page is as it was when you are back.
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["Save your changes?"].waitForExistence(timeout: 5))
        app.buttons["Keep editing"].tap()
        XCTAssertTrue(app.staticTexts["Save your changes?"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["You"].isSelected, "the bar waits for the answer")
        XCTAssertTrue(app.buttons["Save changes"].exists)
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["Save your changes?"].waitForExistence(timeout: 5))
        app.buttons["Discard"].firstMatch.tap()
        XCTAssertTrue(app.tabBars.buttons["Home"].wait(for: \.isSelected, toEqual: true, timeout: 5))
        app.tabBars.buttons["You"].tap()
        XCTAssertTrue(app.staticTexts["Evening check-in"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Save changes"].exists)
        // Clean, the system's own way back.
        back(app)
        XCTAssertTrue(app.buttons["New check-in"].waitForExistence(timeout: 5))
    }

    @MainActor func testDeletingOne() {
        let app = open("/check-ins/evening")
        XCTAssertTrue(app.staticTexts["Evening check-in"].waitForExistence(timeout: 60))
        let delete = app.buttons["Delete this check-in"]
        bring(delete, in: app)
        delete.tap()
        XCTAssertTrue(app.staticTexts["Delete the Evening check-in?"].waitForExistence(timeout: 5))
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["Deleted the Evening check-in."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["New check-in"].waitForExistence(timeout: 5))
        XCTAssertFalse(starting("Evening", in: app).exists)
    }

    @MainActor func testTheyPassTheSystemsAudit() throws {
        for route in ["/check-ins", "/check-ins/evening"] {
            let app = open(route)
            XCTAssertTrue(app.staticTexts.firstMatch.waitForExistence(timeout: 60))
            try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) { issue in
                XCTContext.runActivity(named: "\(route): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                return issue.element?.elementType == .tabBar
            }
        }
    }
}
