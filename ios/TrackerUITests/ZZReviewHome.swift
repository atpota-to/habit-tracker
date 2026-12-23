import XCTest

nonisolated final class ZZReviewHome: XCTestCase {
    @MainActor private func open(_ route: String, _ fixture: String, _ more: [String] = []) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture, "-route", route] + more
        app.launchEnvironment["TZ"] = "Europe/London"
        app.launch()
        return app
    }

    @MainActor private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "zz-" + name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor private func tree(_ app: XCUIApplication, _ name: String) {
        let words = XCTAttachment(string: app.debugDescription)
        words.name = "zz-tree-" + name
        words.lifetime = .keepAlways
        add(words)
    }

    @MainActor func testNoteSheetAndAway() {
        let app = open("/check-in/evening", "evening:3")
        XCTAssertTrue(app.staticTexts["How far did you run?"].waitForExistence(timeout: 60))
        tree(app, "run")
        app.buttons["Add a note"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Keep the note"].waitForExistence(timeout: 10))
        app.typeText("Windy on the way back")
        keep("note")
        // Away and back: nothing typed is lost.
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        XCTAssertTrue(app.buttons["Keep the note"].waitForExistence(timeout: 10))
        keep("note-back")
        app.buttons["Keep the note"].tap()
        XCTAssertTrue(app.buttons["Keep the note"].waitForNonExistence(timeout: 10))
        keep("noted")
        app.descendants(matching: .any)["Distance in km"].firstMatch.tap()
        app.typeText("8.4")
        keep("typing")
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        XCTAssertTrue(app.staticTexts["How far did you run?"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Log 8.4 km"].waitForExistence(timeout: 5))
        keep("typing-back")
    }

    @MainActor func testShare() {
        let app = open("/check-in/evening/done", "evening:done")
        XCTAssertTrue(app.buttons["Share to Bluesky"].waitForExistence(timeout: 60))
        tree(app, "done")
        app.buttons["Share to Bluesky"].tap()
        sleep(3)
        keep("share")
    }

    /// Two at once: one left half way, the other answered, and each is where it was left.
    @MainActor func testTwoAtOnce() {
        let app = open("/", "random-due")
        XCTAssertTrue(app.buttons["Start"].firstMatch.waitForExistence(timeout: 60))
        keep("two-home")
        tree(app, "two-home")
        app.buttons["Start"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Leave the check-in. Answers so far are saved"].waitForExistence(timeout: 10))
        sleep(1)
        keep("two-first")
        app.buttons["Leave the check-in. Answers so far are saved"].tap()
        XCTAssertTrue(app.buttons["Leave the check-in. Answers so far are saved"].waitForNonExistence(timeout: 10))
        let other = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start' OR label BEGINSWITH 'Continue'")).element(boundBy: 1)
        XCTAssertTrue(other.waitForExistence(timeout: 10))
        other.tap()
        XCTAssertTrue(app.buttons["Leave the check-in. Answers so far are saved"].waitForExistence(timeout: 10))
        sleep(1)
        keep("two-second")
    }
}
