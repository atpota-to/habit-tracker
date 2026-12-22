// What floats over every screen, as a finger and a keyboard meet it (docs/ios/
// port/11-screens-home-checkin.md §2.8 to §2.12): the composer, the toasts and
// the single-key shortcuts. Their rules are ComposerTests', ToastPlacementTests'
// and ShortcutTests'.

import XCTest

nonisolated final class OverlayTests: XCTestCase {
    @MainActor private func open(_ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default"] + arguments
        app.launch()
        return app
    }

    /// Nothing more than a moment's wait shows that nothing came of a press.
    @MainActor private func settles(_ element: XCUIElement) -> Bool { !element.waitForExistence(timeout: 3) }

    // MARK: Keys

    /// N opens New tracker from a page, and does nothing in the flow.
    @MainActor func testAKeyOpensNewTracker() {
        let app = open()
        XCTAssertTrue(app.staticTexts["Good evening"].waitForExistence(timeout: 60))
        app.typeKey("n", modifierFlags: [])
        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 10))
        app.typeKey("n", modifierFlags: [])
        // Esc is the flow's way out.
        app.typeKey(XCUIKeyboardKey.escape, modifierFlags: [])
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 10))
    }

    /// In a field a letter is only a letter.
    @MainActor func testAKeyInAFieldIsTyped() throws {
        let app = open("-sheet", "compose")
        let message = app.textViews["Message"]
        XCTAssertTrue(message.waitForExistence(timeout: 60))
        message.tap()
        let before = try XCTUnwrap(message.value as? String)
        app.typeKey("n", modifierFlags: [])
        app.typeKey("/", modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])
        app.typeKey("n", modifierFlags: [])
        XCTAssertTrue(message.wait(for: \.valueWords, toEqual: before + "n/ n", timeout: 10), "\(message.value ?? "")")
        XCTAssertTrue(app.staticTexts["Post to Bluesky"].exists)
    }

    /// Under a sheet the page's keys rest.
    @MainActor func testUnderASheetAKeyDoesNothing() {
        let app = open("-sheet", "accounts")
        XCTAssertTrue(app.staticTexts["Accounts"].waitForExistence(timeout: 60))
        app.typeKey("n", modifierFlags: [])
        XCTAssertTrue(settles(app.buttons["Cancel"]))
        XCTAssertTrue(app.staticTexts["Accounts"].exists)
    }

    // MARK: The composer

    /// Emptied, Post waits and says why; Cancel leaves without a word.
    @MainActor func testTheComposerSaysWhyItWaits() {
        let app = open("-sheet", "compose:empty")
        XCTAssertTrue(app.staticTexts["Good evening"].waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["Post"].waitForExistence(timeout: 20))
        app.buttons["Post"].tap()
        XCTAssertTrue(app.staticTexts["Post to Bluesky"].exists)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Post"].waitForNonExistence(timeout: 10))
    }

    /// A first post swiped away is a Not now: a toast says so, over the page.
    @MainActor func testAPreviewSwipedAwayIsNotNow() {
        let app = open("-sheet", "compose:first")
        let title = app.staticTexts["Post to Bluesky"]
        XCTAssertTrue(title.waitForExistence(timeout: 60))
        title.press(forDuration: 0.1, thenDragTo: app.windows.firstMatch, withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))
        let turnOff = app.buttons["Turn off"]
        XCTAssertTrue(turnOff.waitForExistence(timeout: 5))
        turnOff.tap()
        XCTAssertTrue(app.staticTexts["Run won’t post to Bluesky."].waitForExistence(timeout: 5))
    }

    /// A mention goes with its chip.
    @MainActor func testAMentionIsRemoved() {
        let app = open("-sheet", "compose:mentions")
        let remove = app.buttons["Remove @mira.bsky.social"]
        XCTAssertTrue(remove.waitForExistence(timeout: 60))
        remove.tap()
        XCTAssertTrue(remove.waitForNonExistence(timeout: 5))
    }

    @MainActor func testTheSheetsAndToastsPassTheSystemsAudit() throws {
        for arguments in [["-sheet", "compose:mentions"], ["-toast", "three"]] {
            let app = XCUIApplication()
            app.launchArguments = ["-fixture", "default"] + arguments
            app.launch()
            let here = arguments[0] == "-sheet" ? app.staticTexts["Post to Bluesky"] : app.staticTexts["Logged 42m of Reading"]
            XCTAssertTrue(here.waitForExistence(timeout: 60))
            try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) { issue in
                XCTContext.runActivity(named: "\(arguments): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                return issue.element?.elementType == .tabBar
            }
        }
    }
}

private extension XCUIElement {
    @objc var valueWords: String { value as? String ?? "" }
}
