// Trackers as a finger, a keyboard and VoiceOver meet it (docs/ios/port/
// 12-screens-trackers.md §2, §3.1, §3.2, §4): the list and the board, their
// search and groups, the one-tap actions, New area and the panel beside the
// board. What each says is TrackerKit's and TrackersViewModelTests'.

import XCTest

nonisolated final class TrackersTests: XCTestCase {
    private static let size = "-UIPreferredContentSizeCategoryName"
    /// The list and the board by check-in, which most of these were written
    /// against. A plain `/trackers` or `/trackers/board` is grouped by area
    /// (web D-53, C-320): `testAreas` and the two sweeps at the end open that.
    private static let list = "/trackers?group=checkin", board = "/trackers/board?group=checkin"

    @MainActor private func open(_ route: String = TrackersTests.list, _ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        let fixture = arguments.contains("-fixture") ? [] : ["-fixture", "default"]
        // A simulator keeps the text size it was last given.
        let size = arguments.contains(Self.size) ? [] : [Self.size, "UICTContentSizeCategoryL"]
        app.launchArguments = fixture + ["-route", route] + arguments + size
        app.launch()
        return app
    }

    @MainActor private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    @MainActor private func element(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }
    @MainActor private func starting(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
    }
    @MainActor private func wait(_ element: XCUIElement, _ seconds: TimeInterval = 60, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: seconds), "\(element)", line: line)
    }

    // MARK: The list

    @MainActor func testARowsButtonLogsAndItsNameOpensIt() {
        let app = open()
        wait(starting(app, "Water, 5 of 8 glasses"))
        app.buttons["Add 1 to Water"].tap()
        wait(starting(app, "Water, 6 of 8 glasses"), 10)
        starting(app, "Water, 6 of 8 glasses").tap()
        XCTAssertTrue(starting(app, "Run, 14.1").waitForNonExistence(timeout: 10))
    }

    /// A row's done button is a switch that says how it stands, turned on and
    /// off again. (A real tile's one action is a counter's plus.)
    @MainActor func testARowsDoneIsASwitch() {
        let app = open()
        let stretch = app.switches["Stretch done today"].firstMatch
        wait(stretch)
        XCTAssertFalse(stretch.isOn)
        stretch.tap()
        XCTAssertTrue(stretch.wait(for: \.isOn, toEqual: true, timeout: 10))
        stretch.tap()
        XCTAssertTrue(stretch.wait(for: \.isOn, toEqual: false, timeout: 10))
    }

    @MainActor func testADoneCheckinFoldsAndOpens() {
        let app = open()
        let morning = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Morning check-in'")).firstMatch
        wait(morning)
        XCTAssertFalse(starting(app, "Meditate").exists)
        morning.tap()
        wait(starting(app, "Meditate, 13-day streak"), 10)
    }

    /// Held, a row lifts its tile over what it offers. The system draws the tile
    /// in a host with none of the app's environment.
    @MainActor func testHoldingARowShowsWhatItOffers() {
        let app = open()
        wait(starting(app, "Run, 14.1"))
        for name in ["Run", "Water", "Garden log"] {
            starting(app, "\(name), ").press(forDuration: 1.2)
            wait(app.buttons["Open \(name)"], 10)
            guard name != "Garden log" else { break }
            // A press outside puts it away.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
            XCTAssertTrue(app.buttons["Open \(name)"].waitForNonExistence(timeout: 10))
        }
        app.buttons["Edit"].tap()
        wait(app.textFields["Name"], 10)
        XCTAssertEqual(app.textFields["Name"].value as? String, "Garden log")
    }

    @MainActor func testSearch() {
        let app = open()
        wait(starting(app, "Water, "))
        if !isPad { app.buttons["Search trackers"].tap() }
        let field = app.searchFields["Search trackers"].exists ? app.searchFields["Search trackers"] : app.textFields["Search trackers"]
        wait(field, 10)
        if isPad { field.tap() }
        field.typeText("med")
        // One folded under a finished check-in shows too.
        wait(starting(app, "Meditate, "), 10)
        XCTAssertTrue(app.staticTexts["1 match"].exists)
        field.typeText("zzz")
        wait(app.staticTexts["No trackers match"], 10)
        app.buttons.matching(NSPredicate(format: "label == 'Clear search'")).allElementsBoundByAccessibilityElement.last?.tap()
        wait(starting(app, "Water, "), 10)
    }

    /// With a hardware keyboard / goes to the search, which a phone opens first, and Esc clears it.
    @MainActor func testTheKeyboardSearches() {
        let app = open()
        wait(starting(app, "Water, "))
        app.typeKey("/", modifierFlags: [])
        wait(app.searchFields["Search trackers"], 10)
        app.typeText("med")
        wait(app.staticTexts["1 match"], 10)
        XCTAssertTrue(HardwareKey.escape.press())
        wait(starting(app, "Water, "), 10)
    }

    /// A plain address: grouped by area without asking (web D-53).
    @MainActor func testAreas() {
        let app = open("/trackers", "-fixture", "areas", "-spaces")
        let body = starting(app, "Body")
        wait(body)
        // Home the area, as a heading; Home the place is a button.
        XCTAssertTrue(app.links["Home"].exists)
        XCTAssertTrue(app.staticTexts["3 trackers"].exists)
        body.tap()
        XCTAssertTrue(starting(app, "Garden log, ").waitForNonExistence(timeout: 10))
    }

    /// The address that names the grouping, as an area's Back does.
    @MainActor func testNewArea() {
        let app = open("/trackers?group=folder")
        let add = app.buttons["New area"]
        wait(starting(app, "Water, "))
        for _ in 0..<6 where !(add.exists && add.isHittable) { app.swipeUp() }
        add.tap()
        wait(app.buttons["Next"], 10)
        app.buttons["Next"].tap()
        let name = app.textFields["Name"]
        wait(name, 10)
        app.buttons["Make the area"].tap()
        wait(starting(app, "Give the area a name"), 10)
        name.tap()
        name.typeText("Winter")
        app.buttons["Make the area"].tap()
        // Its page is the confirmation.
        wait(app.staticTexts["Add trackers to this area"], 10)
        XCTAssertTrue(starting(app, "Winter").exists)
    }

    // MARK: The board

    @MainActor func testTheBoardsWeek() {
        let app = open(Self.board)
        wait(app.buttons["Add 1 to Water"])
        starting(app, "Show").tap()
        app.buttons["Last week"].tap()
        // Last week's counter takes no more.
        XCTAssertTrue(app.buttons["Add 1 to Water"].waitForNonExistence(timeout: 10))
    }

    @MainActor func testATileShowsItsTrackerBesideTheBoard() throws {
        try XCTSkipUnless(isPad, "A phone's tile opens its page")
        let device = XCUIDevice.shared
        defer { device.orientation = .portrait }
        let app = open(Self.board)
        // Over the board's end upright, and beside it on its side.
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            device.orientation = orientation
            let run = app.buttons["Run. Show in the panel"]
            wait(run)
            run.tap()
            let close = app.buttons["Close panel"]
            wait(close, 10)
            XCTAssertTrue(app.buttons["Edit Run"].exists)
            XCTAssertTrue(HardwareKey.escape.press())
            XCTAssertTrue(close.waitForNonExistence(timeout: 10), "\(orientation.rawValue)")
        }
    }

    /// The system puts the panel away as the iPad turns, then shows it beside
    /// the board: with the tracker still in it, never an empty column. One that
    /// was closed stays closed.
    @MainActor func testThePanelKeepsItsTrackerAsTheIPadTurns() throws {
        try XCTSkipUnless(isPad, "A phone's tile opens its page")
        let device = XCUIDevice.shared
        device.orientation = .portrait
        defer { device.orientation = .portrait }
        let app = open(Self.board), run = app.buttons["Run. Show in the panel"], edit = app.buttons["Edit Run"]
        for pressesTheBoard in [false, true] {
            wait(run, 60)
            run.tap()
            wait(edit, 10)
            if pressesTheBoard {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)).tap()
                XCTAssertTrue(edit.waitForNonExistence(timeout: 10))
            }
            device.orientation = .landscapeLeft
            XCTAssertTrue(run.wait(for: \.isSelected, toEqual: true, timeout: 10))
            wait(edit, 10)
            app.buttons["Close panel"].tap()
            XCTAssertTrue(edit.waitForNonExistence(timeout: 10))
            device.orientation = .portrait
            wait(run, 10)
            device.orientation = .landscapeLeft
            wait(run, 10)
            XCTAssertFalse(edit.waitForExistence(timeout: 2))
            device.orientation = .portrait
        }
    }

    @MainActor func testATileOpensItsPageOnAPhone() throws {
        try XCTSkipIf(isPad, "Beside the panel a tile selects")
        let app = open(Self.board)
        let run = element(app, "Run")
        wait(run)
        // A week's amount takes the whole width; a streak half of it.
        XCTAssertGreaterThan(run.frame.width, element(app, "Stretch").frame.width * 1.8)
        run.tap()
        XCTAssertTrue(app.buttons["Add 1 to Water"].waitForNonExistence(timeout: 10))
    }

    // MARK: VoiceOver

    @MainActor func testTheListAndTheBoardAreSaid() throws {
        // A row says its own words, then its button does.
        let grouping = isPad ? "Group by" : "Group trackers"
        for (route, fixture, names) in [
            (Self.list, "default", ["Trackers", "Search trackers", "12 trackers", grouping, "Evening check-in", "Water, 5 of 8", "Add 1 to Water"]),
            ("/trackers", "areas", [grouping, "Body", "Run, 14.1", "Log Run"]),
            (Self.board, "default", ["Board", grouping, "Water", "Add 1 to Water"]),
        ] {
            let app = open(route, "-fixture", fixture, "-spaces")
            wait(app.buttons["Add 1 to Water"])
            try assertReads(app, names, route)
            try auditThemes(app, route)
        }
    }

    /// At the largest text nothing runs past the page's side.
    @MainActor func testTheLargestTextFits() throws {
        for (route, fixture) in [(Self.list, "default"), ("/trackers", "areas"), (Self.board, "default")] {
            let app = open(route, "-fixture", fixture, "-spaces", Self.size, "UICTContentSizeCategoryAccessibilityXXXL")
            wait(starting(app, "Trackers"))
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Garden log' OR label CONTAINS 'Water'")).firstMatch.waitForExistence(timeout: 60))
            try assertFits(app, route)
            app.swipeUp(velocity: .slow)
            try assertFits(app, "\(route), further down")
        }
    }
}
