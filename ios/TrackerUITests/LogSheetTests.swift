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
        // Short of the week's 20 km: "Goal reached" would take this toast's place.
        field.typeText("2.5")
        let log = app.buttons["Log 2.5 km"]
        XCTAssertTrue(log.waitForExistence(timeout: 5))
        log.tap()
        XCTAssertTrue(app.staticTexts["Logged 2.5 km of Run"].waitForExistence(timeout: 10))
    }

    /// A figure is typed as its region writes one: a German "1.500" is fifteen
    /// hundred, never one and a half, and is written back as it writes one.
    @MainActor func testAFigureIsTypedAsTheRegionWritesIt() {
        for (region, typed, value) in [("de_DE", "1.500", "1500,0"), ("fr_FR", "1 500,5", "1500,5"), ("en_IN", "1,50,000", "150000.0"), ("de_CH", "1'500.5", "1500.5"),
                                       ("ar_EG", "١٬٥٠٠٫٥", "١٥٠٠٫٥")] {
            let app = open("log:Run", "-region", region)
            let figure = app.descendants(matching: .any)["Run in km"].firstMatch
            XCTAssertTrue(figure.waitForExistence(timeout: 60), region)
            figure.tap()
            let field = app.textFields.firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 5), region)
            field.typeText(typed)
            let log = app.buttons["Log \(value) km"]
            XCTAssertTrue(log.waitForExistence(timeout: 5), "\(region): \(value), not \(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log '")).allElementsBoundByIndex.map(\.label))")
            log.tap()
            // Over the week's 20 km, as 1.5 wouldn't be: said in place of "Logged".
            XCTAssertTrue(app.staticTexts["Goal reached · Run"].waitForExistence(timeout: 10), "\(region): \(value)")
        }
    }

    /// A past match's score that isn't a number says so, and nothing is logged.
    @MainActor func testAScoreThatCantBeReadSaysWhy() {
        let app = open("log:Game night", fixture: "depth")
        let mine = app.textFields["Your score"]
        XCTAssertTrue(mine.waitForExistence(timeout: 60))
        app.buttons["Won"].firstMatch.tap()
        mine.tap()
        mine.typeText("1.234,5")
        press(app.buttons["Log the match"])
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'A number, like 12 or 7.5'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Log Game night"].exists)
    }

    /// A moving time that can't be read keeps Log live, which says why.
    @MainActor func testAMovingTimeThatCantBeReadSaysWhy() {
        let app = open("log:Running", fixture: "workouts")
        let time = app.textFields["Moving time"]
        XCTAssertTrue(time.waitForExistence(timeout: 60))
        time.tap()
        time.typeText("fast")
        press(app.buttons["Log the run"])
        XCTAssertTrue(app.staticTexts["Moving time needs h:mm:ss, mm:ss or minutes."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Log a run"].exists)
    }

    /// The press that opened a journal asked for its keyboard.
    @MainActor func testAJournalOpensReadyToType() {
        let app = open("log:Garden log")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 60))
        app.typeText("First frost.")
        press(app.buttons["Log it"])
        XCTAssertTrue(app.staticTexts["Added to Garden log"].waitForExistence(timeout: 10))
    }

    /// The keyboard takes its height from the sheet: the field being typed in
    /// is still all there, between the sheet's title and its foot. An iPad on
    /// its side has the least room.
    @MainActor func testWhatIsTypedStaysInView() {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        defer { XCUIDevice.shared.orientation = .portrait }
        for (sheet, title, name, log) in [
            ("log:Garden log", "Add a note to Garden log", "Entry", "Log it"), ("log:Strength", "Log Strength", "Note", "Log the row"),
        ] {
            let app = open(sheet)
            let field = app.descendants(matching: .any)[name].firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 60))
            for _ in 0..<4 where !field.isHittable { app.swipeUp(velocity: 400) }
            field.tap()
            app.typeText("First")
            let foot = app.buttons[log]
            holdStill(foot)
            XCTAssertGreaterThanOrEqual(field.frame.minY, app.staticTexts[title].frame.maxY, sheet)
            XCTAssertLessThanOrEqual(field.frame.maxY, foot.frame.minY, sheet)
        }
    }

    /// Once the sheet stands still: a test's keys put an iPad's keyboard away
    /// for a second or two, and the sheet falls and rises with it.
    @MainActor private func press(_ button: XCUIElement) {
        holdStill(button)
        button.tap()
    }

    @MainActor private func holdStill(_ element: XCUIElement) {
        var frame = CGRect.null, still = 0
        for _ in 0..<20 where still < 3 {
            still = element.frame == frame ? still + 1 : 0
            frame = element.frame
            sleep(1)
        }
    }

    /// A sheet of each kind, over the page it was opened from.
    @MainActor func testTheSheetsPassTheSystemsAudit() throws {
        try audit([("log", "default"), ("log:Mood", "default"), ("log:Reading", "default")])
    }

    @MainActor func testTheFormsPassTheSystemsAudit() throws {
        try audit([("log:Garden log", "default"), ("log:Running", "workouts"), ("log:Darts", "depth")])
    }

    @MainActor private func audit(_ sheets: [(sheet: String, fixture: String)]) throws {
        for (sheet, fixture) in sheets {
            let app = open(sheet, fixture: fixture)
            XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 60))
            try auditThemes(app, sheet, isSheet: true)
        }
    }

    /// Every word on a sheet can be read. At the largest text, where the sheet
    /// covers the page: at the usual one the page's own words show above it,
    /// dimmed, and the audit takes them for words that can't be reached.
    ///
    /// An iPad's sheet never covers the page. Its audit names no element for
    /// the page's words round it, nor for any on the sheet it couldn't place,
    /// so those are left out there and only what it can name is held to.
    @MainActor func testEveryWordOnTheSheetsIsRead() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        for (sheet, fixture) in [("log", "default"), ("log:Run", "default"), ("log:Garden log", "default"), ("log:Running", "workouts")] {
            let app = open(
                sheet, fixture: fixture, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
            XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 60))
            try auditSheet(app, sheet, covers: !isPad)
        }
    }
}
