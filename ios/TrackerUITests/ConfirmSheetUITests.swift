// A question that takes the place of the sheet that brought it up
// (docs/ios/port/13-screens-social-you.md §1.4): the wide answer is where the
// button was, so the end of a double tap lands on it before a word is read.
// One the system brings up takes no tap while it comes.

import XCTest

nonisolated final class ConfirmSheetUITests: XCTestCase {
    /// Copied into the tracker, its figures are anyone's to read; stopped, they
    /// no longer come in.
    @MainActor func testADoubleTapAgreesToNothing() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-route", "settings:Water/health", "-fixture", "default", "-health", "samples",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        press("Use Apple Health", in: app, within: 60)
        press("Copied into the tracker", in: app)
        app.buttons["Next"].firstMatch.doubleTap()
        // Still there to be read, and answered.
        press("Copy them", in: app)
        press("Continue", in: app)
        press("Done", in: app)

        press("Change it", in: app)
        press("Save what you log here", in: app, among: app.switches)
        press("Fill it in from Apple Health", in: app, among: app.switches)
        app.buttons["Next"].firstMatch.doubleTap()
        press("Stop filling in", in: app)
    }

    /// Presses the one whose name begins so, scrolled clear of what is over it.
    @MainActor private func press(_ name: String, in app: XCUIApplication, among: XCUIElementQuery? = nil, within: Double = 15, line: UInt = #line) {
        let element = (among ?? app.buttons).matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: within), name, line: line)
        for _ in 0..<8 where !element.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.isHittable, name, line: line)
        element.tap()
    }
}
