import XCTest

nonisolated final class ZZProbeF71C: XCTestCase {
    @MainActor func testFound() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-route", "/settings", "-social", "-sheet", "accounts:add"]
        app.launch()
        let field = app.textFields["Your handle"]
        XCTAssertTrue(field.waitForExistence(timeout: 60))
        field.tap()
        let a = Date.now
        field.typeText("samlee.bsky.social")
        let b = Date.now
        field.typeText("\n")
        let c = Date.now
        XCTAssertTrue(app.buttons["Not you?"].waitForExistence(timeout: 20))
        add(XCTAttachment(screenshot: XCUIScreen.main.screenshot()))
        let d = Date.now
        app.buttons["Not you?"].tap()
        let e = Date.now
        XCTFail("typed \(b.timeIntervalSince(a)) return \(c.timeIntervalSince(b)) found \(d.timeIntervalSince(c)) back \(e.timeIntervalSince(d))")
    }
}
