import XCTest

nonisolated final class ZZTrace: XCTestCase {
    @MainActor private func rules(_ trace: String, presses: Bool) -> (XCUIApplication, XCUIElement) {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-route", "/friends/groups/new", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
                               "-social", "-spaces", "-new-challenge", "rules;tracker=Run",
                               "-a513-trace", "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/a513-challenge/trace-\(trace).txt"]
        app.launch()
        let next = app.buttons["Next: who it’s for"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 60))
        if presses { next.tap() }
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Most'")).firstMatch.tap()
        let name = app.textFields["Name"].firstMatch
        name.tap()
        return (app, name)
    }

    @MainActor func testA() {
        let (app, name) = rules("a", presses: true)
        name.typeText("Winter miles\n")
        XCTAssertTrue(app.buttons["Create Winter miles"].waitForExistence(timeout: 6))
    }

    @MainActor func testB() {
        let (app, name) = rules("b", presses: false)
        name.typeText("Winter miles\n")
        XCTAssertTrue(app.buttons["Create Winter miles"].waitForExistence(timeout: 6))
    }

    @MainActor func testC() {
        let (app, name) = rules("c", presses: true)
        name.typeText("W")
        Thread.sleep(forTimeInterval: 2)
        name.typeText("inter miles\n")
        XCTAssertTrue(app.buttons["Create Winter miles"].waitForExistence(timeout: 6))
    }
}
