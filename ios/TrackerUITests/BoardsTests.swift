// Your own boards as a finger and VoiceOver meet them (docs/ios/port/
// 12-screens-trackers.md §5): making one and its first chart, arranging,
// changing, removing with Undo, sharing, renaming and deleting. What each
// writes is DashboardViewModelTests'.

import XCTest

nonisolated final class BoardsTests: XCTestCase {
    /// Weekly review: Run, Mood, Water, Reading time and Strength volume.
    private static let weekly = "/trackers/board?board=3mwmmtv73pwk2"

    @MainActor private func open(_ route: String = BoardsTests.weekly, size: String = "L") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // A simulator keeps the text size it was last given.
        app.launchArguments = ["-fixture", "dashboards", "-route", route, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
        app.launch()
        return app
    }

    @MainActor private func starting(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
    }
    @MainActor private func wait(_ element: XCUIElement, _ seconds: TimeInterval = 60, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: seconds), "\(element)", line: line)
    }
    /// The picker reads the board it is on after its name.
    @MainActor private func isOn(_ app: XCUIApplication, _ board: String, line: UInt = #line) {
        let picker = app.buttons.matching(NSPredicate(format: "label == 'Board' AND value == %@", board)).firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10), board, line: line)
    }

    @MainActor func testMakingABoardAndItsFirstChart() {
        let app = open("/trackers/board")
        let make = app.buttons["New board"]
        wait(make)
        make.tap()
        let name = app.textFields["Name"]
        wait(name, 10)
        // As tall as what is in it, with its keyboard up.
        wait(app.keyboards.keys.firstMatch, 10)
        Thread.sleep(forTimeInterval: 1)
        let title = app.staticTexts["New board"].firstMatch.frame.minY, foot = app.buttons["Make the board"].frame.maxY
        XCTAssertLessThan(foot - title, 320)
        app.buttons["Make the board"].tap()
        wait(starting(app, "Give the board a name"), 10)
        name.typeText("Strength block\n")
        XCTAssertTrue(name.waitForNonExistence(timeout: 10))
        isOn(app, "Strength block")
        wait(app.staticTexts["No charts on Strength block yet"], 10)
        app.buttons["Add a chart"].tap()
        wait(app.buttons["Add the chart"], 10)
        app.buttons["Add the chart"].tap()
        wait(starting(app, "Edit the chart "), 10)
    }

    @MainActor func testArranging() {
        let app = open()
        wait(app.buttons["Arrange"])
        app.buttons["Arrange"].tap()
        let down = app.buttons["Move Run down"]
        wait(down, 10)
        XCTAssertFalse(app.buttons["Move Run up"].isEnabled)
        XCTAssertFalse(app.buttons["Move Strength volume down"].isEnabled)
        down.tap()
        XCTAssertTrue(app.buttons["Move Run up"].wait(for: \.isEnabled, toEqual: true, timeout: 10))
        XCTAssertGreaterThan(app.buttons["Edit Run"].frame.minY, app.buttons["Edit Mood"].frame.minY)
        // By hand, any distance.
        app.staticTexts["Run"].firstMatch.press(
            forDuration: 0.8, thenDragTo: app.staticTexts["Strength volume"].firstMatch, withVelocity: 200, thenHoldForDuration: 0.4)
        // The row lands after the finger has left it.
        let landed = Date(timeIntervalSinceNow: 10)
        while app.buttons["Edit Run"].frame.minY <= app.buttons["Edit Water"].frame.minY, Date() < landed {}
        XCTAssertGreaterThan(app.buttons["Edit Run"].frame.minY, app.buttons["Edit Water"].frame.minY)
        XCTAssertFalse(app.buttons["Move Mood up"].isEnabled)
        app.buttons["Done"].tap()
        wait(app.buttons["Edit the chart Run"], 10)
    }

    @MainActor func testChangingAChartAndRemovingItWithUndo() {
        let app = open()
        let edit = app.buttons["Edit the chart Mood"]
        wait(edit)
        edit.tap()
        wait(app.buttons["Save"], 10)
        XCTAssertTrue(starting(app, "Mood is off your profile").exists)
        app.buttons["Remove"].tap()
        XCTAssertTrue(edit.waitForNonExistence(timeout: 10))
        wait(app.buttons["Undo"], 5)
        app.buttons["Undo"].tap()
        wait(edit, 10)
    }

    @MainActor func testSharingAChart() {
        let app = open()
        wait(app.buttons["Edit the chart Run"])
        app.buttons["Edit the chart Run"].tap()
        let share = app.buttons["Share to Bluesky"]
        wait(share, 10)
        share.tap()
        // The chart's sheet has gone, and the composer has its figure.
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 10))
        // Its message is a text view to one system and a field to another.
        let post = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == 'Message' AND value CONTAINS '163.4 km'")).firstMatch
        wait(post, 10)
    }

    @MainActor func testRenamingAndDeleting() {
        let app = open()
        let more = app.buttons["More for Weekly review"]
        wait(more)
        more.tap()
        wait(app.buttons["Rename the board"], 10)
        app.buttons["Rename the board"].tap()
        let name = app.textFields["Name"]
        wait(name, 10)
        // The key itself: `typeText` puts the keyboard away for a second, and
        // the sheet moves under the next press.
        wait(app.keys["s"], 10)
        app.keys["s"].tap()
        app.buttons["Save"].tap()
        isOn(app, "Weekly reviews")
        app.buttons["More for Weekly reviews"].tap()
        wait(app.buttons["Delete the board"], 10)
        app.buttons["Delete the board"].tap()
        wait(starting(app, "Its 5 charts go with it."), 10)
        app.buttons.matching(NSPredicate(format: "label == 'Delete the board'")).allElementsBoundByIndex.last?.tap()
        isOn(app, "Your trackers")
    }

    @MainActor func testTheBoardIsSaid() throws {
        let app = open()
        wait(app.buttons["Edit the chart Run"])
        try assertReads(app, ["Board", "Arrange", "More for Weekly review", "Run", "Edit the chart Run", "Mood, off your profile"], "the board")
        try auditThemes(app, "the board")
        app.buttons["Arrange"].tap()
        wait(app.buttons["Edit Run"], 10)
        try assertReads(app, ["Run", "Move Run up", "Move Run down", "Edit Run", "Mood"], "Arrange")
        try auditThemes(app, "Arrange")
        app.buttons["Edit Run"].tap()
        wait(app.buttons["Save"], 10)
        try assertReads(app, ["Change the chart", "On Weekly review", "Close", "How the chart will look"], "the chart sheet")
        try auditThemes(app, "the chart sheet", isSheet: true)
    }

    /// At the largest text nothing runs past the page's side.
    @MainActor func testTheLargestTextFits() throws {
        let app = open(size: "AccessibilityXXXL")
        wait(app.buttons["Edit the chart Run"])
        try assertFits(app, "the board")
        app.buttons["Arrange"].tap()
        wait(app.buttons["Edit Run"], 10)
        try assertFits(app, "Arrange")
        app.buttons["Edit Run"].tap()
        wait(app.buttons["Close"], 10)
        try assertFits(app, "the chart sheet")
        app.swipeUp(velocity: .slow)
        try assertFits(app, "the chart sheet, further down")
    }
}
