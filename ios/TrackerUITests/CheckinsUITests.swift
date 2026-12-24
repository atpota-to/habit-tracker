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

    /// A check-in in the list. An iPad's sidebar names one too, as "Evening check-in".
    @MainActor private func row(_ name: String, in app: XCUIApplication) -> XCUIElement { app.buttons[name].firstMatch }

    /// A card or a checkbox by how its words start.
    @MainActor private func starting(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND (elementType == 9 OR elementType == 40 OR elementType == 41)", words)).firstMatch
    }

    @MainActor private func bring(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<12 where !(element.exists && element.isHittable) { app.swipeUp(velocity: 900) }
    }

    /// The system's own, or the one that asks first.
    @MainActor private func back(_ app: XCUIApplication) {
        app.buttons.matching(NSPredicate(format: "identifier == 'BackButton' OR label == 'Back'")).firstMatch.tap()
    }

    /// One of the four, in a phone's tab bar or an iPad's sidebar.
    @MainActor private func place(_ name: String, in app: XCUIApplication) -> XCUIElement {
        UIDevice.current.userInterfaceIdiom == .pad ? app.buttons[name].firstMatch : app.tabBars.buttons[name]
    }

    @MainActor func testTheOrder() {
        let app = open("/check-ins")
        let morning = row("Morning", in: app), evening = row("Evening", in: app)
        XCTAssertTrue(morning.waitForExistence(timeout: 60))
        app.buttons["Change the order"].tap()
        let up = app.buttons["Move Evening up"]
        XCTAssertTrue(up.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["New check-in"].exists)
        up.tap()
        XCTAssertTrue(app.buttons["Move Evening up"].wait(for: \.isEnabled, toEqual: false, timeout: 5))

        // And back, by hand. The row takes a moment to lift, longer on a busy
        // Mac: a finger gone before it has puts it back where it was.
        let from = app.staticTexts["Evening"].firstMatch, to = app.staticTexts["Mood"].firstMatch
        from.press(forDuration: 1.5, thenDragTo: to, withVelocity: 100, thenHoldForDuration: 1.5)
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
        XCTAssertTrue(row("Lunch", in: app).waitForExistence(timeout: 5))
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
        place("You", in: app).tap()
        XCTAssertTrue(app.staticTexts["Save your changes?"].waitForExistence(timeout: 5))
        app.buttons["Keep editing"].tap()
        XCTAssertTrue(app.staticTexts["Save your changes?"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Save changes"].exists)

        // Another place asks too, and the page is as it was when you are back.
        place("Home", in: app).tap()
        XCTAssertTrue(app.staticTexts["Save your changes?"].waitForExistence(timeout: 5))
        app.buttons["Keep editing"].tap()
        XCTAssertTrue(app.staticTexts["Save your changes?"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(place("You", in: app).isSelected, "the bar waits for the answer")
        XCTAssertTrue(app.buttons["Save changes"].exists)
        place("Home", in: app).tap()
        XCTAssertTrue(app.staticTexts["Save your changes?"].waitForExistence(timeout: 5))
        app.buttons["Discard"].firstMatch.tap()
        XCTAssertTrue(place("Home", in: app).wait(for: \.isSelected, toEqual: true, timeout: 5))
        place("You", in: app).tap()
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
        XCTAssertFalse(row("Evening", in: app).exists)
    }

    @MainActor func testTheyPassTheSystemsAudit() throws {
        for (route, words) in [("/check-ins", "New check-in"), ("/check-ins/evening", "Delete this check-in")] {
            let app = open(route)
            // The page, not what opens it.
            XCTAssertTrue(app.buttons[words].waitForExistence(timeout: 60))
            try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) { issue in
                XCTContext.runActivity(named: "\(route): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                return issue.element?.elementType == .tabBar
            }
        }
    }
}
