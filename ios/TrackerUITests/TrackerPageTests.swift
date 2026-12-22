// A tracker's page as a finger meets it (docs/ios/port/12-screens-trackers.md
// §7): the head's Edit, the month's arrows and its swipe, a quick pick, a row's
// menu, its swipe and its Undo, and all of the history. What each writes and
// says is TrackerPageViewModelTests'.

import XCTest

nonisolated final class TrackerPageTests: XCTestCase {
    @MainActor private func open(_ route: String, _ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // A simulator keeps the text size it was last given.
        app.launchArguments = ["-fixture", "default", "-route", route] + arguments
            + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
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
        let app = open("/trackers/board")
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

    /// Moves an iPad's page until its foot cuts no line of words: the audit
    /// reads the picture too, and takes half a line for text nobody can reach.
    @MainActor private func clearTheFoot(of app: XCUIApplication) throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        func texts(in element: any XCUIElementSnapshot) -> [CGRect] {
            (element.elementType == .staticText ? [element.frame] : []) + element.children.flatMap(texts)
        }
        let foot = app.frame.maxY
        for _ in 0..<16 {
            // A row's words, without the 12 points of air over and under them.
            let isCut = texts(in: try app.snapshot()).contains { frame in
                let words = frame.height < 44 ? frame : frame.insetBy(dx: 0, dy: 12)
                return words.minY < foot && words.maxY > foot
            }
            guard isCut else { return }
            // In the margin, where there is nothing to press.
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.985, dy: 0.7))
            from.press(
                forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -24)),
                withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTFail("The foot always cuts a line")
    }

    @MainActor func testThePagePassesTheSystemsAudit() throws {
        for (route, title) in [("detail:Run", "Run"), ("detail:Strength", "Strength"), ("history:Run", "History, Run")] {
            let app = open(route)
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 60))
            try clearTheFoot(of: app)
            try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) { issue in
                XCTContext.runActivity(named: "\(route): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                return issue.element?.elementType == .tabBar
            }
        }
    }
}
