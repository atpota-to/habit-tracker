// An area's page as a finger and VoiceOver meet it (docs/ios/port/
// 12-screens-trackers.md §3.4 to §3.7): its rows, Edit, and More's three
// sheets. What it writes and says is AreaViewModelTests' and AreaEditTests'.

import XCTest

nonisolated final class AreaUITests: XCTestCase {
    @MainActor private func open(_ route: String = "area:Body", size: String = "L") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // A simulator keeps the text size it was last given.
        let size = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
        app.launchArguments = ["-fixture", "areas", "-spaces", "-route", route] + size
        app.launch()
        return app
    }

    @MainActor private func starting(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
    }
    @MainActor private func wait(_ element: XCUIElement, _ seconds: TimeInterval = 10, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: seconds), "\(element)", line: line)
    }
    @MainActor private func named(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch
    }
    @MainActor private func more(_ app: XCUIApplication, _ item: String) {
        app.buttons["More for Body"].firstMatch.tap()
        wait(app.buttons[item].firstMatch)
        app.buttons[item].firstMatch.tap()
    }

    /// Presses it once it stays where it is: the sheet's foot moves with the
    /// keyboard, and with a line that comes or goes under a field.
    @MainActor private func press(_ button: XCUIElement) {
        var last = CGRect.null
        for _ in 0 ..< 20 where button.frame != last {
            last = button.frame
            Thread.sleep(forTimeInterval: 0.3)
        }
        button.tap()
    }

    /// A tracker's button logs from here; its name opens it, and Back returns.
    @MainActor func testItsRows() {
        let app = open()
        wait(starting(app, "Water, 5 of 8 glasses"), 60)
        // One is kept in the private space, which is read last.
        wait(app.staticTexts["8 trackers"].firstMatch, 30)
        app.buttons["Add 1 to Water"].firstMatch.tap()
        wait(starting(app, "Water, 6 of 8 glasses"))
        starting(app, "Water, 6 of 8 glasses").tap()
        XCTAssertTrue(app.buttons["More for Body"].firstMatch.waitForNonExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        wait(app.buttons["More for Body"].firstMatch)
    }

    @MainActor func testEdit() {
        let app = open()
        wait(starting(app, "Run, 14.1"), 60)
        app.buttons["Edit"].firstMatch.tap()
        let run = app.buttons["Remove Run"].firstMatch, strength = app.buttons["Remove Strength"].firstMatch
        wait(run)
        XCTAssertLessThan(run.frame.minY, strength.frame.minY)
        app.buttons["Move Strength up"].firstMatch.tap()
        XCTAssertTrue(becomes { strength.frame.minY < run.frame.minY })
        // At the end of the list it stays, and does nothing.
        XCTAssertTrue(app.buttons["Move Strength up"].firstMatch.isEnabled)
        app.buttons["Move Strength up"].firstMatch.tap()

        // Held by its name, a row goes where it is dropped.
        let water = app.buttons["Remove Water"].firstMatch
        named(app, "Water").press(forDuration: 0.8, thenDragTo: named(app, "Run"), withVelocity: 200, thenHoldForDuration: 0.6)
        XCTAssertTrue(becomes { water.frame.minY < run.frame.minY })

        app.buttons["Remove Water"].firstMatch.tap()
        wait(starting(app, "Removed Water from Body."))
        XCTAssertFalse(app.buttons["Remove Water"].firstMatch.exists)
        app.buttons["Undo"].firstMatch.tap()
        wait(app.buttons["Remove Water"].firstMatch)

        app.buttons["Add trackers and challenges"].firstMatch.tap()
        let reading = app.switches["Reading"].firstMatch
        wait(reading)
        XCTAssertFalse(app.buttons["Add"].firstMatch.isEnabled)
        reading.tap()
        app.buttons["Add 1"].firstMatch.tap()
        XCTAssertTrue(reading.waitForNonExistence(timeout: 10))
        app.buttons["Done"].firstMatch.tap()
        wait(app.staticTexts["9 trackers"].firstMatch)
    }

    /// Esc empties a search in a sheet, and closes the sheet once it is empty.
    @MainActor func testEscapeInTheAddSheetsSearch() {
        let app = open()
        wait(starting(app, "Run, 14.1"), 60)
        app.buttons["Edit"].firstMatch.tap()
        app.buttons["Add trackers and challenges"].firstMatch.tap()
        let search = app.descendants(matching: .any).matching(
            NSPredicate(format: "elementType IN %@", [XCUIElement.ElementType.textField, .searchField].map(\.rawValue))).firstMatch
        wait(search)
        search.tap()
        search.typeText("Read")
        let clear = app.buttons["Clear search"].firstMatch
        wait(clear)
        XCTAssertTrue(HardwareKey.escape.press())
        XCTAssertTrue(clear.waitForNonExistence(timeout: 5), "it empties")
        XCTAssertTrue(search.exists, "and the sheet stays")
        XCTAssertTrue(HardwareKey.escape.press())
        XCTAssertTrue(search.waitForNonExistence(timeout: 5), "then it closes")
        XCTAssertTrue(app.buttons["Add trackers and challenges"].firstMatch.exists)
    }

    @MainActor func testItsDetails() {
        let app = open()
        wait(starting(app, "Run, 14.1"), 60)
        more(app, "Edit details")
        let name = app.textFields["Name"].firstMatch
        wait(name)
        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4))
        press(app.buttons["Save"].firstMatch)
        wait(starting(app, "Give the area a name"))
        name.typeText("Health")
        press(app.buttons["Save"].firstMatch)
        XCTAssertTrue(name.waitForNonExistence(timeout: 10))
        wait(app.staticTexts["Health"].firstMatch)
        wait(app.buttons["More for Health"].firstMatch)
    }

    /// It leaves for the list grouped by area, and Undo brings the area back.
    @MainActor func testDeleting() {
        let app = open()
        wait(starting(app, "Run, 14.1"), 60)
        more(app, "Delete area")
        let title = app.staticTexts["Delete the Body area?"].firstMatch
        wait(title)
        app.buttons["Keep it"].firstMatch.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))
        more(app, "Delete area")
        wait(title)
        app.buttons["Delete area"].firstMatch.tap()
        wait(starting(app, "Deleted the Body area. Its trackers are still here."))
        XCTAssertTrue(app.buttons["More for Body"].firstMatch.waitForNonExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["This area is gone"].firstMatch.exists)
        app.buttons["Undo"].firstMatch.tap()
        let body = starting(app, "Body")
        wait(body)
        body.tap()
        wait(app.buttons["More for Body"].firstMatch)
    }

    @MainActor func testItsPlaceOnTrackers() {
        let app = open()
        wait(starting(app, "Run, 14.1"), 60)
        more(app, "Open on Trackers")
        XCTAssertTrue(app.buttons["More for Body"].firstMatch.waitForNonExistence(timeout: 10))
        wait(starting(app, "Body"))
    }

    @MainActor func testThePagePassesTheSystemsAudit() throws {
        let app = open()
        wait(starting(app, "Run, 14.1"), 60)
        try assertReads(app, ["Body", "8 trackers", "Run, 14.1", "Log Run", "Strength"], "as it reads")
        try auditThemes(app, "as it reads")
        app.buttons["Edit"].firstMatch.tap()
        wait(app.buttons["Remove Run"].firstMatch)
        // The buttons are taller than the name beside them.
        try assertReads(app, ["Body, in order", "Run", "Move Run up", "Move Run down", "Remove Run", "Strength"], "Edit")
        try auditThemes(app, "Edit")
    }

    /// At the largest text nothing runs past the page's side.
    @MainActor func testTheLargestTextFits() throws {
        let app = open(size: "AccessibilityXXXL")
        wait(starting(app, "Run, 14.1"), 60)
        try assertFits(app, "Body")
        app.buttons["Edit"].firstMatch.tap()
        wait(app.buttons["Remove Run"].firstMatch)
        try assertFits(app, "Edit")
        let add = app.buttons["Add trackers and challenges"]
        for _ in 0..<12 where !(add.exists && add.isHittable) { app.swipeUp() }
        add.tap()
        wait(starting(app, "Add to Body"))
        try assertFits(app, "Add to Body")
    }

    @MainActor private func becomes(_ done: () -> Bool) -> Bool {
        for _ in 0..<50 {
            if done() { return true }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return false
    }
}
