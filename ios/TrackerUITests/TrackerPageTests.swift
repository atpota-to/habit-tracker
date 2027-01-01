// A tracker's page as a finger meets it (docs/ios/port/12-screens-trackers.md
// §7): the head's Edit, the month's arrows and its swipe, a quick pick, a row's
// menu, its swipe and its Undo, and all of the history. What each writes and
// says is TrackerPageViewModelTests'.

import XCTest

nonisolated final class TrackerPageTests: XCTestCase {
    private static let size = "-UIPreferredContentSizeCategoryName"

    @MainActor private func open(_ route: String, _ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // A simulator keeps the text size it was last given.
        app.launchArguments = (arguments.contains("-fixture") ? [] : ["-fixture", "default"]) + ["-route", route] + arguments
            + (arguments.contains(Self.size) ? [] : [Self.size, "UICTContentSizeCategoryL"])
        app.launch()
        return app
    }

    /// What the head's figure reads as, whole.
    @MainActor private func figure(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", words)).firstMatch
    }

    /// Scrolls the page until the element can be pressed.
    @MainActor private func reach(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<8 where !element.exists || !element.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.isHittable, "\(element)")
    }

    @MainActor func testAQuickPickLogsAndItsRowGoesAndComesBack() {
        let app = open("detail:Run")
        XCTAssertTrue(figure("This week, 14.1 of 20 km", in: app).waitForExistence(timeout: 60))
        app.buttons["Add 5 km to Run today"].firstMatch.tap()
        XCTAssertTrue(figure("This week, 19.1 of 20 km", in: app).waitForExistence(timeout: 10))
        let more = app.buttons["Change the entry from Today"].firstMatch
        reach(more, in: app)
        more.tap()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(more.waitForNonExistence(timeout: 10))
        app.buttons["Undo"].tap()
        XCTAssertTrue(more.waitForExistence(timeout: 10))
    }

    @MainActor func testARowSwipesToEditAndDelete() {
        let app = open("detail:Run")
        let more = app.buttons["Change the entry from Yesterday"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 60))
        reach(more, in: app)
        let from = more.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: -180, dy: 0)))
        XCTAssertTrue(app.buttons["Edit"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(more.waitForNonExistence(timeout: 10))
    }

    /// Edit opens the sheet on that day's entry, filled in, and Save changes the
    /// one there is.
    @MainActor func testARowsEditChangesItsEntry() {
        let app = open("detail:Run")
        let rows = app.buttons.matching(NSPredicate(format: "label == 'Change the entry from Yesterday'"))
        XCTAssertTrue(figure("Yesterday, 6.1 km", in: app).waitForExistence(timeout: 60))
        reach(rows.firstMatch, in: app)
        rows.firstMatch.tap()
        app.buttons["Edit"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Edit Run"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Saturday 17 October"].exists)
        XCTAssertTrue(app.buttons["Save 6.1 km"].exists)
        app.descendants(matching: .any)["Run in km"].firstMatch.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("7.4")
        let save = app.buttons["Save 7.4 km"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(figure("Yesterday, 7.4 km", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(rows.count, 1)
    }

    @MainActor func testTheMonthGoesBackAndForth() {
        let app = open("detail:Run")
        let back = app.buttons["Previous month"], on = app.buttons["Next month"]
        XCTAssertTrue(back.waitForExistence(timeout: 60))
        XCTAssertFalse(on.isEnabled)
        back.tap()
        XCTAssertTrue(app.staticTexts["September"].waitForExistence(timeout: 5))
        on.tap()
        XCTAssertTrue(app.staticTexts["October"].waitForExistence(timeout: 5))
        // The days follow a finger the same way.
        let days = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'October:'")).firstMatch
        XCTAssertTrue(days.exists)
        days.swipeRight()
        XCTAssertTrue(app.staticTexts["September"].waitForExistence(timeout: 5))
    }

    @MainActor func testEditAndTheRowsOpenWhatTheySay() {
        let app = open("detail:Run")
        let edit = app.buttons["Edit Run"]
        XCTAssertTrue(edit.waitForExistence(timeout: 60))
        edit.tap()
        XCTAssertTrue(edit.waitForNonExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 10))
        let all = app.buttons["See all, History"].firstMatch
        for _ in 0..<8 where !all.isHittable { app.swipeUp(velocity: .slow) }
        if all.exists {
            all.tap()
            XCTAssertTrue(app.staticTexts["History, Run"].waitForExistence(timeout: 10))
        }
    }

    /// The same page beside the board: its foot logs, and it leads to the page.
    @MainActor func testThePanelLogsAndOpensThePage() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "A phone's tile opens its page")
        // By check-in, as this was written: the board opens by area (web D-53).
        let app = open("/trackers/board?group=checkin")
        let tile = app.buttons["Run. Show in the panel"]
        XCTAssertTrue(tile.waitForExistence(timeout: 60))
        tile.tap()
        XCTAssertTrue(figure("This week, 14.1 of 20 km. 5.9 km to go this week.", in: app).waitForExistence(timeout: 10))
        app.buttons["Add 5 km to Run today"].firstMatch.tap()
        XCTAssertTrue(figure("This week, 19.1 of 20 km. 0.9 km to go this week.", in: app).waitForExistence(timeout: 10))
        let page = app.buttons["Open Run’s page"]
        reach(page, in: app)
        page.tap()
        XCTAssertTrue(app.buttons["Previous month"].waitForExistence(timeout: 10))
        XCTAssertTrue(tile.waitForNonExistence(timeout: 10))
    }

    @MainActor func testThePagePassesTheSystemsAudit() throws {
        // A heading and its figure come before the buttons beside them, which start higher.
        for (route, fixture, names) in [
            ("detail:Run", "default", ["Run", "This week, 14.1 of 20 km", "October", "47.6 km", "Previous month", "Next month",
                                       "History", "See all, History", "Yesterday", "Change the entry from Yesterday"]),
            ("detail:Strength", "default", ["Strength", "October", "Previous month", "Last session", "History", "See all, History"]),
            ("detail:Running", "routes", ["This week, 27.5 km", "Route of the run yesterday, 6.1 km", "October", "Previous month",
                                          "Yesterday, 09:00, 6.1",
                                          "Change the entry from Yesterday, 09:00"]),
            ("history:Running", "routes", ["History, Running", "12 runs", "Yesterday, 09:00, 6.1", "Change the entry from Yesterday, 09:00"]),
        ] {
            let app = open(route, "-fixture", fixture)
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Change the entry from'")).firstMatch.waitForExistence(timeout: 60))
            try assertReads(app, names, route)
            try auditThemes(app, route)
        }
    }

    /// At the largest text nothing runs past the page's side, down to its history.
    @MainActor func testTheLargestTextFits() throws {
        for (route, fixture) in [("detail:Run", "default"), ("detail:Running", "routes"), ("detail:Garden log", "default"), ("history:Running", "routes")] {
            let app = open(route, "-fixture", fixture, Self.size, "UICTContentSizeCategoryAccessibilityXXXL")
            XCTAssertTrue(app.staticTexts.firstMatch.waitForExistence(timeout: 60))
            try assertFits(app, route)
            for step in 1...3 {
                app.swipeUp()
                try assertFits(app, "\(route), \(step) down")
            }
        }
    }

    /// A quick pick is one button, once: its fuller name is its own, not a
    /// second element's laid over it.
    @MainActor func testAQuickPickIsReadOnce() {
        let app = open("detail:Run")
        let picks = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Add 5 km to Run today'"))
        XCTAssertTrue(picks.firstMatch.waitForExistence(timeout: 60))
        XCTAssertEqual(picks.count, 1)
    }
}
