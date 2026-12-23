import XCTest

nonisolated final class ZZProbeTests: XCTestCase {
    @MainActor func testWhatTheAuditMeans() throws {
        continueAfterFailure = true
        func look(_ name: String, _ app: XCUIApplication) throws {
            var found: [String] = []
            try app.performAccessibilityAudit(for: .elementDetection) { issue in
                found.append(issue.compactDescription + " " + (issue.element?.debugDescription ?? "none"))
                return true
            }
            XCTContext.runActivity(named: "PROBE \(name): \(found.count) \(found)") { $0.add(XCTAttachment(screenshot: app.screenshot())) }
        }
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-social", "-route", "/friends"]
        app.launch()
        XCTAssertTrue(app.buttons["Mira Okafor"].firstMatch.waitForExistence(timeout: 90))
        try look("at once", app)
        try look("again", app)
        app.swipeUp(velocity: 200)
        try look("scrolled", app)
        app.swipeDown(velocity: 200)
        app.searchFields.firstMatch.tap()
        app.typeText("zz")
        try look("no placeholder", app)
        app.launchArguments = ["-fixture", "default", "-route", "/friends"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Friends’ check-ins are coming online"].waitForExistence(timeout: 60))
        try look("no friends", app)
    }
}
