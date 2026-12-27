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

    /// The way out of New tracker, whose word is Cancel.
    private static let leavesNewTracker = "Cancel the new tracker"

    /// N opens New tracker from a page.
    @MainActor func testAKeyOpensNewTracker() {
        let app = open()
        XCTAssertTrue(app.staticTexts["Good evening"].waitForExistence(timeout: 60))
        app.typeKey("n", modifierFlags: [])
        XCTAssertTrue(app.buttons[Self.leavesNewTracker].waitForExistence(timeout: 10))
    }

    /// The system's cancel key is a flow's way out; the page's own keys rest
    /// under it. XCTest's Esc never reaches an app on the simulator (27.2), so
    /// these two press the key's other form, ⌘.
    @MainActor func testTheCancelKeyLeavesAFlow() {
        let app = open("-route", "/trackers/new")
        let cancel = app.buttons[Self.leavesNewTracker]
        XCTAssertTrue(cancel.waitForExistence(timeout: 60))
        app.typeKey("n", modifierFlags: [])
        app.typeKey(".", modifierFlags: .command)
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 10))
    }

    /// And a sheet's.
    @MainActor func testTheCancelKeyClosesASheet() {
        let app = open("-sheet", "compose")
        let title = app.staticTexts["Post to Bluesky"]
        XCTAssertTrue(title.waitForExistence(timeout: 60))
        app.typeKey(".", modifierFlags: .command)
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))
    }

    /// The composer's message. A field that grows is a text view to one system
    /// and a field to another.
    @MainActor private func message(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "label == 'Message' AND elementType IN %@", [XCUIElement.ElementType.textView, .textField].map(\.rawValue))).firstMatch
    }

    /// In a field a letter is only a letter, and it goes after what is written.
    @MainActor func testAKeyInAFieldIsTyped() throws {
        let app = open("-sheet", "compose")
        let message = message(app)
        XCTAssertTrue(message.waitForExistence(timeout: 60))
        // The blank lines under the words.
        message.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(CGVector(dx: 0, dy: 24)).tap()
        let before = try XCTUnwrap(message.value as? String)
        app.typeKey("n", modifierFlags: [])
        app.typeKey("/", modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])
        app.typeKey("n", modifierFlags: [])
        XCTAssertTrue(message.wait(for: \.valueWords, toEqual: before + "n/ n", timeout: 10), "\(message.value ?? "")")
        XCTAssertTrue(app.staticTexts["Post to Bluesky"].exists)
    }

    /// A touch in the words puts the caret there.
    @MainActor func testATouchInTheWordsPlacesTheCaret() throws {
        // More than once: it went to the end now and then.
        for _ in 0..<4 {
            let app = open("-sheet", "compose")
            let message = message(app)
            XCTAssertTrue(message.waitForExistence(timeout: 60))
            let before = try XCTUnwrap(message.value as? String)
            message.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 2, dy: 10)).tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5) || message.wait(for: \.hasKeyboard, toEqual: true, timeout: 5))
            app.typeKey("n", modifierFlags: [])
            XCTAssertTrue(message.wait(for: \.valueWords, toEqual: "N" + before, timeout: 10)
                            || message.valueWords == "n" + before, message.valueWords)
        }
    }

    /// With a keyboard there, an iPad types on after the message at once.
    @MainActor func testAKeyboardAddsToTheMessage() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
        let app = open("-sheet", "compose", "-keyboard")
        let message = message(app)
        XCTAssertTrue(message.waitForExistence(timeout: 60))
        let before = try XCTUnwrap(message.value as? String)
        XCTAssertTrue(message.wait(for: \.hasKeyboard, toEqual: true, timeout: 10))
        app.typeKey("n", modifierFlags: [])
        XCTAssertTrue(message.wait(for: \.valueWords, toEqual: before + "n", timeout: 10), message.valueWords)
    }

    /// Under a sheet the page's keys rest.
    @MainActor func testUnderASheetAKeyDoesNothing() {
        let app = open("-sheet", "accounts")
        XCTAssertTrue(app.staticTexts["Accounts"].waitForExistence(timeout: 60))
        app.typeKey("n", modifierFlags: [])
        XCTAssertTrue(settles(app.buttons[Self.leavesNewTracker]))
        XCTAssertTrue(app.staticTexts["Accounts"].exists)
    }

    // MARK: The composer

    /// Emptied, Post waits and says why; Cancel leaves without a word.
    @MainActor func testTheComposerSaysWhyItWaits() {
        let app = open("-sheet", "compose:empty")
        XCTAssertTrue(app.staticTexts["Good evening"].waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["Post"].waitForExistence(timeout: 20))
        app.buttons["Post"].tap()
        XCTAssertTrue(app.staticTexts["Write something to post."].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Post"].waitForNonExistence(timeout: 10))
    }

    /// A first post swiped away is a Not now: a toast says so, over the page.
    @MainActor func testAPreviewSwipedAwayIsNotNow() {
        let app = open("-sheet", "compose:first")
        let title = app.staticTexts["Post to Bluesky"]
        XCTAssertTrue(title.waitForExistence(timeout: 60))
        let from = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 600)), withVelocity: .fast, thenHoldForDuration: 0)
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

    @MainActor func testTheComposerPassesTheSystemsAudit() throws {
        let app = open("-sheet", "compose:mentions")
        XCTAssertTrue(app.staticTexts["Post to Bluesky"].waitForExistence(timeout: 60))
        // The page's own words show round a sheet on an iPad.
        try auditSheet(app, "the composer", covers: UIDevice.current.userInterfaceIdiom == .phone)
    }

    /// On a page with no words where the toasts stand: the audit has no element
    /// for a word half covered, as some of Home's are on an iPad.
    @MainActor func testTheToastsPassTheSystemsAudit() throws {
        // On its side a phone has no such page.
        if UIDevice.current.userInterfaceIdiom == .phone { XCUIDevice.shared.orientation = .portrait }
        let app = open("-toast", "three", "-route", "/settings/blocked")
        XCTAssertTrue(app.staticTexts["Logged 42m of Reading"].waitForExistence(timeout: 60))
        try auditSheet(app, "the toasts", covers: true)
        try assertReads(app, ["Your sign-in has ended", "Sign in", "Logged 42m of Reading", "Dismiss"], "the toasts")
    }
}

extension XCUIElement {
    @objc var valueWords: String { value as? String ?? "" }
    @objc var hasKeyboard: Bool { value(forKey: "hasKeyboardFocus") as? Bool ?? false }
}
