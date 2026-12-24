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

    /// Water's plus logs one and the row stays; Undo is not needed to keep on.
    @MainActor func testARowIsLoggedWhereItStands() {
        let app = open("no-checkins")
        XCTAssertTrue(app.staticTexts["Still to log today"].waitForExistence(timeout: 60))
        let plus = app.buttons["Add 1 to Water"].firstMatch
        XCTAssertTrue(plus.exists)
        let before = plus.frame.minY
        plus.tap()
        plus.tap()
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

    /// Every card and row that leads somewhere does.
    @MainActor func testEachWayOut() {
        let morning = ["evening:2", "-clock", "2026-10-19T07:30"]
        let phone = [
            (["default"], "23-day streak"), (["default"], "Friends’ check-ins are coming online."), (["no-checkins"], "Stretch"),
            (["no-checkins"], "Set up a check-in"), (["all-archived"], "See archived trackers"), (["no-trackers"], "New tracker"),
            (morning, "Answer it now"),
        ]
        let pad = [
            (["default"], "All trackers"), (["default"], "Water"), (["default"], "Autumn kilometres"), (["default", "-social"], "Mira Okafor"),
            (["default", "-social"], "See all"),
        ]
        for (state, name) in isPad ? pad : phone {
            let app = XCUIApplication()
            app.launchArguments = ["-fixture"] + state
            app.launch()
            let greeting = app.staticTexts[state == morning ? "Good morning" : "Good evening"]
            XCTAssertTrue(greeting.waitForExistence(timeout: 60), name)
            let way = app.scrollViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            XCTAssertTrue(way.waitForExistence(timeout: 10), name)
            // Clear of the tab bar, and of the window's foot.
            for _ in 0..<5 where way.frame.maxY > app.frame.height - 120 { app.swipeUp(velocity: .slow) }
            way.tap()
            let gone = expectation(for: NSPredicate(format: "exists == false OR isHittable == false"), evaluatedWith: greeting)
            XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 10), .completed, name)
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
            XCTAssertTrue(app.buttons[isPad ? "Log something" : "Log"].firstMatch.waitForExistence(timeout: 60))
            try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) { issue in
                XCTContext.runActivity(named: "\(state): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                // The system's own tab bar and its accessory's edges.
                return issue.element?.elementType == .tabBar
            }
        }
    }
}
