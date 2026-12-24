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
        for way in ["A", "B", "C", "A", "B"] {
            let app = open("dashboards", "/trackers/board", ["-way", way, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"])
            tap(app.buttons["New board"])
            XCTAssertTrue(app.keyboards.keys.firstMatch.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 1)
            shoot("probe5-\(way)-new")
            let title = app.staticTexts["New board"].firstMatch.frame.minY, make = app.buttons["Make the board"].frame.maxY
            XCTAssertLessThan(make - title, 320, "\(way): \(title) to \(make)")
            app.buttons["Make the board"].tap()
            Thread.sleep(forTimeInterval: 1)
            shoot("probe5-\(way)-error")
            app.terminate()
        }
        for way in ["A", "B"] {
            let app = open("dashboards", "/trackers/board?board=3mwmmtv73pwk2", ["-way", way, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"])
            tap(app.buttons["Edit the chart Run"])
            XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 10))
            tap(app.textFields.firstMatch)
            XCTAssertTrue(app.keyboards.keys.firstMatch.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 1)
            shoot("probe5-\(way)-chart")
            app.terminate()
        }
    }
}
