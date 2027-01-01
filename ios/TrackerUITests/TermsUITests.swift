// Accepting the terms, as a finger meets it (docs/ios/port/
// 11-screens-home-checkin.md §2.19; D-40), over the preview's own server. What
// each press comes to is `TermsTests`' and `AppContainerTests`'.

import XCTest

nonisolated final class TermsUITests: XCTestCase {
    private static let ordinary = "UICTContentSizeCategoryL", largest = "UICTContentSizeCategoryAccessibilityXXXL"

    @MainActor private func open(_ arguments: String..., size: String = ordinary) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-UIPreferredContentSizeCategoryName", size] + arguments
        app.launch()
        return app
    }

    @MainActor private func step(in app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)["accept-terms"].firstMatch }

    /// The step, then the app. Nobody is asked twice.
    @MainActor func testAgreeing() throws {
        let app = open("-terms", "due", "-email", "kept")
        XCTAssertTrue(step(in: app).waitForExistence(timeout: 60))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        try auditPage(app, "the terms")
        app.buttons["Agree and continue"].firstMatch.tap()
        XCTAssertTrue(step(in: app).waitForNonExistence(timeout: 20))
    }

    /// At the largest text every part of it is still reached, and a server that
    /// doesn't answer is said and leaves the step up.
    @MainActor func testAServerThatFails() throws {
        let app = open("-terms", "fail", size: Self.largest)
        XCTAssertTrue(step(in: app).waitForExistence(timeout: 60))
        let agree = app.buttons["Agree and continue"].firstMatch
        for _ in 0..<12 where !agree.isHittable { app.swipeUp() }
        agree.tap()
        XCTAssertTrue(agree.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        XCTAssertTrue(step(in: app).exists)
    }
}
