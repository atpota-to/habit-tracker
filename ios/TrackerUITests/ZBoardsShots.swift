// Scratch: pictures of the boards' sheets, written to the host. Never committed.
import XCTest

nonisolated final class ZBoardsShots: XCTestCase {
    private static let out = "/private/tmp/claude-501/s/285632413746/scratchpad/shots/a57-boards/sheets/"

    @MainActor private func open(_ fixture: String = "dashboards", _ route: String = "/trackers/board?board=3mwmmtv73pwk2", _ more: [String] = []) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture, "-route", route] + (more.isEmpty ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"] : more)
        app.launch()
        return app
    }

    @MainActor private func shoot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.9)
        let kind = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        try? FileManager.default.createDirectory(atPath: Self.out, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: Self.out + "\(name)-\(kind).png"))
    }

    @MainActor private func tap(_ element: XCUIElement, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 60), "\(element)", line: line)
        element.tap()
    }

    @MainActor private func walk(_ theme: String, _ more: [String] = []) {
        let app = open("dashboards", "/trackers/board?board=3mwmmtv73pwk2", more)
        tap(app.buttons["Edit the chart Run"])
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 10))
        shoot("edit-\(theme)")
        app.swipeUp()
        shoot("edit-end-\(theme)")
        tap(app.buttons["Close"].firstMatch)
        tap(app.buttons["Edit the chart Mood"])
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 10))
        shoot("edit-mood-\(theme)")
        tap(app.buttons["Remove"])
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 5))
        shoot("removed-\(theme)")
        tap(app.buttons["Undo"])
        tap(app.buttons["Arrange"])
        shoot("arrange-\(theme)")
        tap(app.buttons["Done"])
        tap(app.buttons["More for Weekly review"])
        shoot("menu-\(theme)")
        tap(app.buttons["Rename the board"])
        shoot("rename-\(theme)")
        tap(app.buttons["Cancel"])
        tap(app.buttons["More for Weekly review"])
        tap(app.buttons["New board"])
        shoot("new-\(theme)")
        tap(app.buttons["Make the board"])
        shoot("new-error-\(theme)")
        tap(app.buttons["Cancel"])
        tap(app.buttons["More for Weekly review"])
        tap(app.buttons["Delete the board"])
        shoot("delete-\(theme)")
        tap(app.buttons["Cancel"])
    }

    @MainActor func testLight() { XCUIDevice.shared.appearance = .light; walk("light") }
    @MainActor func testDark() {
        XCUIDevice.shared.appearance = .dark
        walk("dark")
        XCUIDevice.shared.appearance = .light
    }
    @MainActor func testLargest() { walk("ax", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]) }

    /// A drag, a row's private hold, a refusal and an empty board.
    @MainActor func testRest() {
        var app = open()
        tap(app.buttons["Arrange"])
        let run = app.staticTexts["Run"].firstMatch, last = app.buttons["Edit Strength volume"]
        XCTAssertTrue(last.waitForExistence(timeout: 10))
        run.press(forDuration: 0.8, thenDragTo: last)
        shoot("dragged")
        app = open("dashboards", "/trackers/board")
        shoot("yours")
        tap(app.buttons["New board"])
        tap(app.textFields["Name"])
        app.textFields["Name"].typeText("Quiet week")
        tap(app.buttons["Make the board"])
        shoot("empty")
        tap(app.buttons["Add a chart"])
        shoot("add")
        app.terminate()
    }
}

extension ZBoardsShots {
    @MainActor func testProbe() {
        for ms in ["0", "100", "400", "800"] {
            let app = open("dashboards", "/trackers/board", ["-nameFocus", ms, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"])
            tap(app.buttons["New board"])
            shoot("probe-\(ms)-a")
            Thread.sleep(forTimeInterval: 2)
            shoot("probe-\(ms)-b")
            app.terminate()
        }
        let app = open()
        tap(app.buttons["Edit the chart Run"])
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 10))
        shoot("fixed-edit")
        app.swipeUp()
        shoot("fixed-edit-end")
        tap(app.buttons["Close"].firstMatch)
        tap(app.buttons["Arrange"])
        let from = app.staticTexts["Run"].firstMatch, to = app.staticTexts["Strength volume"].firstMatch
        XCTAssertTrue(to.waitForExistence(timeout: 10))
        from.press(forDuration: 0.8, thenDragTo: to, withVelocity: 200, thenHoldForDuration: 0.4)
        shoot("dragged")
        XCTAssertTrue(app.buttons["Move Run up"].wait(for: \.isEnabled, toEqual: true, timeout: 5), "dragged")
    }
}
