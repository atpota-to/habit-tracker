// The app's own question under a finger that taps twice (`ConfirmSheet`): the
// second tap ends where the first one was, and the answer may have come up
// there. The two are laid over each other here, since where a page's button
// stands depends on how far it was scrolled.

import XCTest

nonisolated final class ConfirmSheetUITests: XCTestCase {
    /// "Delete this check-in" tapped twice asks, and deletes nothing.
    @MainActor func testADoubleTapDoesntAnswerIt() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL", "-route", "/check-ins/evening"]
        app.launch()
        let ask = app.buttons["Delete this check-in"].firstMatch, go = app.buttons["Delete"].firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 60))
        scroll(app, to: ask)
        ask.tap()
        XCTAssertTrue(go.waitForExistence(timeout: 10))
        let answer = go.frame
        app.buttons["Keep it"].firstMatch.tap()
        XCTAssertTrue(go.waitForNonExistence(timeout: 10))

        // As near the answer's own place as the tab bar lets it be.
        let bar = app.tabBars.firstMatch
        let aim = min(answer.midY, bar.exists ? bar.frame.minY - ask.frame.height / 2 - 4 : .infinity)
        for _ in 0..<6 where abs(ask.frame.midY - aim) > 4 {
            let from = app.coordinate(withNormalizedOffset: .init(dx: 0.98, dy: 0.5))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(.init(dx: 0, dy: aim - ask.frame.midY)), withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        let both = ask.frame.intersection(answer)
        XCTAssertFalse(both.isNull, "\(ask.frame) never lies under \(answer)")
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: both.midX, dy: both.midY)).doubleTap()

        XCTAssertTrue(go.waitForExistence(timeout: 10), "the question was answered")
        XCTAssertFalse(go.waitForNonExistence(timeout: 2), "the question was answered")
        // Read, it is answered as ever.
        go.tap()
        XCTAssertTrue(ask.waitForNonExistence(timeout: 10))
    }
}
