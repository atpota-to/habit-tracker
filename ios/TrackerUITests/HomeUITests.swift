// Home, as a finger meets it (docs/ios/port/11-screens-home-checkin.md §3): a
// row logged where it stands, last night let go and put back, Start, and each
// state under the system's audit. What it says is `HomeDayTests`'.

import XCTest

nonisolated final class HomeUITests: XCTestCase {
    /// The sidebar in place of the tab bar, and wider words.
    @MainActor private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    @MainActor private func open(_ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture"] + arguments
        app.launch()
        return app
    }

    @MainActor private func starting(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
    }

    /// Water's plus logs one and the row stays; Undo is not needed to keep on.
    @MainActor func testARowIsLoggedWhereItStands() {
        let app = open("no-checkins")
        XCTAssertTrue(app.staticTexts["Still to log today"].waitForExistence(timeout: 60))
        let plus = app.buttons["Add 1 to Water"].firstMatch
        XCTAssertTrue(starting("Water, 5 of 8 today", in: app).exists)
        let before = plus.frame.minY
        plus.tap()
        plus.tap()
        XCTAssertTrue(starting("Water, 7 of 8 today", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(plus.frame.minY, before, accuracy: 1, "a log never moves a row from under the finger")
    }

    /// A row's done button is a switch, and reads as on once pressed.
    @MainActor func testARowsDoneIsASwitch() {
        let app = open("no-checkins")
        let stretch = app.switches["Stretch done today"].firstMatch
        XCTAssertTrue(stretch.waitForExistence(timeout: 60))
        XCTAssertFalse(stretch.isOn)
        stretch.tap()
        XCTAssertTrue(stretch.wait(for: \.isOn, toEqual: true, timeout: 10))
    }

    @MainActor func testLastNightIsLetGoAndPutBack() {
        let app = open("evening:2", "-clock", "2026-10-19T07:30")
        let letGo = app.buttons["Let it go"]
        XCTAssertTrue(letGo.waitForExistence(timeout: 60))
        letGo.tap()
        XCTAssertTrue(letGo.waitForNonExistence(timeout: 10))
        app.buttons["Undo"].tap()
        XCTAssertTrue(letGo.waitForExistence(timeout: 10))
    }

    private let leave = "Leave the check-in. Answers so far are saved"

    @MainActor func testStartOpensTheCheckin() {
        let app = open("default")
        let start = app.buttons["Start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 60))
        start.tap()
        // The flow covers Home, which stays under it.
        XCTAssertTrue(app.buttons[leave].waitForExistence(timeout: 10))
    }

    /// "or press Space", beside an iPad's Start.
    @MainActor func testSpaceStartsTheCheckin() {
        let app = open("default")
        XCTAssertTrue(app.buttons["Start"].firstMatch.waitForExistence(timeout: 60))
        app.typeKey(.space, modifierFlags: [])
        XCTAssertTrue(app.buttons[leave].waitForExistence(timeout: 10))
    }

    /// They are You's, so Back goes there.
    @MainActor func testTheBellOpensNotifications() {
        let app = open("default")
        XCTAssertTrue(app.buttons["Notifications"].waitForExistence(timeout: 60))
        app.buttons["Notifications"].tap()
        XCTAssertTrue(app.staticTexts["Notifications"].waitForExistence(timeout: 10))
        let places = isPad ? app.buttons : app.tabBars.buttons
        XCTAssertTrue(places["You"].firstMatch.isSelected)
    }

    /// Every card and row that leads somewhere leads there: each has a word
    /// that only the place it opens has.
    @MainActor func testEachWayOut() {
        let morning = ["evening:2", "-clock", "2026-10-19T07:30"]
        let phone = [
            (["default"], "23-day streak", "Your answers"), (["default"], "Friends’ check-ins are coming online.", "Find people"),
            (["no-checkins"], "Stretch", "Edit Stretch"), (["no-checkins"], "Set up a check-in", "Create check-in"),
            (["all-archived"], "See archived trackers", "Unarchive one to log it again"), (["no-trackers"], "New tracker", "Cancel the new tracker"),
            (morning, "Answer it now", leave),
        ]
        let pad = [
            (["default"], "All trackers", "Search trackers"), (["default"], "Water", "Edit Water"),
            (["default"], "Autumn kilometres", "More: "), (["default", "-social"], "Mira Okafor", "More for Mira Okafor"),
            (["default", "-social"], "See all", "Find people"),
        ]
        for (state, name, opens) in isPad ? pad : phone {
            let app = XCUIApplication()
            app.launchArguments = ["-fixture"] + state
            app.launch()
            let greeting = app.staticTexts[state == morning ? "Good morning" : "Good evening"]
            XCTAssertTrue(greeting.waitForExistence(timeout: 60), name)
            let way = app.scrollViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            XCTAssertTrue(way.waitForExistence(timeout: 10), name)
            // Clear of the tab bar, and of the window's foot.
            for _ in 0..<5 where way.frame.maxY > app.frame.height - 120 { app.swipeUp(velocity: .slow) }
            let there = starting(opens, in: app)
            XCTAssertFalse(there.exists, opens)
            way.tap()
            XCTAssertTrue(there.waitForExistence(timeout: 10), "\(name): \(opens)")
        }
    }

    @MainActor func testHomePassesTheSystemsAudit() throws {
        let states = [
            ["default"], ["default", "-social"], ["evening:2", "-clock", "2026-10-19T07:30"], ["no-checkins", "-spaces", "-social"], ["no-trackers"],
            ["all-archived"], ["default", "-first-load", "fail"],
        ]
        for state in states {
            continueAfterFailure = false
            let app = XCUIApplication()
            app.launchArguments = ["-fixture"] + state
            app.launch()
            let log = isPad ? app.buttons["Log something"] : app.tabBars.buttons["Log or start something"]
            XCTAssertTrue(log.firstMatch.waitForExistence(timeout: 60))
            if state == ["default"] { try assertReads(app, ["Good evening", "Evening check-in", "23-day streak", "6 to go", "Start"], "Home") }
            try auditThemes(app, state.joined(separator: " "))
        }
    }
}
