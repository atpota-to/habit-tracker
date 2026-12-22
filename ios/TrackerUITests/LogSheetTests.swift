// The log sheet as a finger meets it (docs/ios/port/11-screens-home-checkin.md
// §8): from the picker to the toast, a pick and a press, a time that can't be
// read, a journal that opens ready to type. What each writes is
// LogSheetViewModelTests'.

import XCTest

nonisolated final class LogSheetTests: XCTestCase {
    @MainActor private func open(_ sheet: String, fixture: String = "default", _ more: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture, "-sheet", sheet] + more
        app.launch()
        return app
    }

    /// Picked from the list, answered and logged: the sheet closes and a toast
    /// says what went.
    @MainActor func testPickingATrackerThenLoggingIt() {
        let app = open("log")
        XCTAssertTrue(app.staticTexts["Log something"].waitForExistence(timeout: 60))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mood'")).firstMatch.tap()
        let great = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Great'")).firstMatch
        XCTAssertTrue(great.waitForExistence(timeout: 10))
        great.tap()
        let log = app.buttons["Log Great"]
        XCTAssertTrue(log.waitForExistence(timeout: 5))
        log.tap()
        XCTAssertTrue(app.staticTexts["Logged Great for Mood"].waitForExistence(timeout: 10))
        XCTAssertTrue(log.waitForNonExistence(timeout: 10))
    }

    /// A figure typed and not kept yet is the one Log names and saves.
    @MainActor func testAFigureBeingTypedIsLogged() {
        let app = open("log:Run")
        let figure = app.descendants(matching: .any)["Run in km"].firstMatch
        XCTAssertTrue(figure.waitForExistence(timeout: 60))
        figure.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("7.5")
        let log = app.buttons["Log 7.5 km"]
        XCTAssertTrue(log.waitForExistence(timeout: 5))
        log.tap()
        XCTAssertTrue(app.staticTexts["Logged 7.5 km of Run"].waitForExistence(timeout: 10))
    }

    /// A moving time that can't be read keeps Log live, which says why.
    @MainActor func testAMovingTimeThatCantBeReadSaysWhy() {
        let app = open("log:Running", fixture: "workouts")
        let time = app.textFields["Moving time"]
        XCTAssertTrue(time.waitForExistence(timeout: 60))
        time.tap()
        time.typeText("fast")
        app.buttons["Log the run"].tap()
        XCTAssertTrue(app.staticTexts["Moving time needs h:mm:ss, mm:ss or minutes."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Log a run"].exists)
    }

    /// The press that opened a journal asked for its keyboard.
    @MainActor func testAJournalOpensReadyToType() {
        let app = open("log:Garden log")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 60))
        app.typeText("First frost.")
        app.buttons["Log it"].tap()
        XCTAssertTrue(app.staticTexts["Added to Garden log"].waitForExistence(timeout: 10))
    }

    @MainActor func testTheSheetsPassTheSystemsAudit() throws {
        try audit(for: [.hitRegion, .sufficientElementDescription, .trait])
    }

    /// Every word on a sheet can be read. At the largest text, where the sheet
    /// covers the page: at the usual one the page's own words show above it,
    /// dimmed, and the audit takes them for words that can't be reached.
    @MainActor func testEveryWordOnTheSheetsIsRead() throws {
        try audit(for: .elementDetection, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
    }

    @MainActor private func audit(for kinds: XCUIAccessibilityAuditType, _ more: String...) throws {
        for (sheet, fixture) in [("log", "default"), ("log:Run", "default"), ("log:Garden log", "default"), ("log:Running", "workouts")] {
            let app = XCUIApplication()
            app.launchArguments = ["-fixture", fixture, "-sheet", sheet] + more
            app.launch()
            XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 60))
            try app.performAccessibilityAudit(for: kinds) { issue in
                XCTContext.runActivity(named: "\(sheet): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                // The system's own tab bar, under the sheet, and its keyboard.
                return [.tabBar, .key, .keyboard].contains(issue.element?.elementType)
            }
        }
    }
}
