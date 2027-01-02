// The plus in the middle of a phone's tab bar (docs/ios/port/
// 11-screens-home-checkin.md §2.20; web D-72) as a finger meets it: a glass
// logged by one press and taken back, what needs more opening its own sheet, and
// what can be started. Which tile does what is TrackerKit's AddSheetTests'.

import XCTest

nonisolated final class AddSheetUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        try await MainActor.run {
            try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "an iPad has its sidebar, and no bar to hold a plus")
        }
    }

    @MainActor private func open(_ arguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture"] + arguments
        app.launch()
        return app
    }

    /// Presses the plus, over the place named.
    @MainActor private func pressPlus(over place: String, in app: XCUIApplication) {
        let tab = app.tabBars.buttons[place].firstMatch, plus = app.tabBars.buttons["Log or start something"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 60))
        tab.tap()
        plus.tap()
        XCTAssertTrue(app.buttons["New challenge"].firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor func testAGlassIsLoggedByOnePressAndTakenBack() {
        let app = open("default")
        pressPlus(over: "Trackers", in: app)
        let water = app.buttons["Add 1 to Water"].firstMatch
        XCTAssertTrue(water.waitForExistence(timeout: 10))
        water.tap()
        XCTAssertTrue(water.waitForNonExistence(timeout: 10), "the sheet goes")
        XCTAssertTrue(app.staticTexts["Added 1 to Water, 6 glasses today"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["Trackers"].firstMatch.isSelected, "the page behind stays where it was")
        app.buttons["Undo"].firstMatch.tap()
        // One press again says where the day stands now.
        pressPlus(over: "Trackers", in: app)
        water.tap()
        XCTAssertTrue(app.staticTexts["Added 1 to Water, 6 glasses today"].waitForExistence(timeout: 10))
    }

    @MainActor func testWhatNeedsMoreOpensItsOwnSheet() {
        let app = open("default")
        pressPlus(over: "Home", in: app)
        app.buttons["Log Run"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Run in km"].firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor func testATrackerIsStartedFromIt() {
        let app = open("no-trackers")
        pressPlus(over: "Home", in: app)
        XCTAssertFalse(app.buttons["More trackers, or another day"].exists, "nothing to log, so only what can be started")
        // Home behind it, with no tracker, may have a button of that name too.
        let make = app.buttons.matching(NSPredicate(format: "label == 'New tracker'")).allElementsBoundByIndex.last(where: \.isHittable)
        XCTAssertNotNil(make)
        make?.tap()
        XCTAssertTrue(app.staticTexts["What do you want to track?"].waitForExistence(timeout: 10))
    }

    @MainActor func testItPassesTheSystemsAudit() throws {
        let app = open("default", "-spaces")
        pressPlus(over: "Home", in: app)
        try assertReads(app, ["Log something", "Add 1 to Water", "More trackers, or another day", "Start something", "New tracker", "Invite friends"], "the plus")
        try auditThemes(app, "the plus", isSheet: true)
    }
}
