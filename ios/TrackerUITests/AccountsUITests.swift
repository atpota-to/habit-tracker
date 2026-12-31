// The accounts on this device, as a finger meets them (docs/ios/port/
// 11-screens-home-checkin.md §11.3), over the preview's three: Alex, who the
// app is in, Mira, signed in here too, and Jonas, signed out. What each press
// leads to is AccountSwitchTests', and the words AccountsFlowTests'.

import XCTest

nonisolated final class AccountsUITests: XCTestCase {
    @MainActor private func open(_ route: String, _ arguments: String..., size: String = "UICTContentSizeCategoryL") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // At a size of its own: a shared simulator keeps the last one it was given.
        app.launchArguments = ["-fixture", "default", "-accounts", "-route", route,
                               "-UIPreferredContentSizeCategoryName", size] + arguments
        app.launch()
        return app
    }

    /// A place in the tab bar, or in the iPad's sidebar.
    @MainActor private func place(_ name: String, in app: XCUIApplication) -> XCUIElement {
        UIDevice.current.userInterfaceIdiom == .pad ? app.buttons[name].firstMatch : app.tabBars.buttons[name]
    }

    @MainActor private func account(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    @MainActor private func openSheet(_ app: XCUIApplication) {
        let row = app.buttons["Accounts"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        XCTAssertEqual(row.value as? String, "2 signed in")
        row.tap()
        XCTAssertTrue(app.buttons["Add an account"].waitForExistence(timeout: 10))
    }

    /// Types it once the field has the keyboard, and Return once it is there:
    /// letters sent while the keyboard comes up are lost, and Return isn't.
    @MainActor private func enter(_ handle: String, in field: XCUIElement, of app: XCUIApplication) {
        XCTAssertTrue(field.wait(for: \.hasKeyboard, toEqual: true, timeout: 10))
        XCTAssertTrue(app.keyboards.keys["a"].waitForExistence(timeout: 10))
        field.typeText(handle)
        XCTAssertTrue(field.wait(for: \.valueWords, toEqual: handle, timeout: 10), "the field holds \(field.valueWords)")
        field.typeText("\n")
    }

    @MainActor func testASwitchLandsOnHome() {
        let app = open("/settings")
        openSheet(app)
        // The iPad's sidebar names the account too, and isn't chosen.
        let current = NSPredicate(format: "label BEGINSWITH 'Alex Rivera' AND selected == TRUE")
        XCTAssertTrue(app.descendants(matching: .any).matching(current).firstMatch.exists)
        account("Mira Okafor", in: app).tap()
        XCTAssertTrue(app.buttons["Add an account"].waitForNonExistence(timeout: 20))
        XCTAssertTrue(place("Home", in: app).waitForExistence(timeout: 20))
        XCTAssertTrue(place("Home", in: app).isSelected)
    }

    /// The places' own pages stay alive behind each other, and an account that
    /// has been here opens at once, from what this device kept of it: what was
    /// chosen as the one before isn't on them.
    @MainActor func testNothingChosenSurvives() {
        let app = open("/settings", "-social")
        openSheet(app)
        account("Mira Okafor", in: app).tap()
        XCTAssertTrue(app.buttons["Add an account"].waitForNonExistence(timeout: 20))
        let kind = app.buttons["Kind"].firstMatch
        discover(kind, in: app)
        kind.tap()
        app.buttons["Time spent"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == 'Kind' AND value == 'Time spent'")).firstMatch.waitForExistence(timeout: 10))

        place("You", in: app).tap()
        openSheet(app)
        account("Alex Rivera", in: app).tap()
        XCTAssertTrue(app.buttons["Add an account"].waitForNonExistence(timeout: 20))
        XCTAssertTrue(place("Home", in: app).isSelected)
        discover(kind, in: app)
        XCTAssertEqual(kind.value as? String, "Any kind")
    }

    /// Friends' Discover, whose Kind stays as it was left while the app runs.
    @MainActor private func discover(_ kind: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(place("Friends", in: app).waitForExistence(timeout: 60))
        place("Friends", in: app).tap()
        let discover = app.buttons["Discover"].firstMatch
        XCTAssertTrue(discover.waitForExistence(timeout: 60))
        discover.tap()
        XCTAssertTrue(kind.waitForExistence(timeout: 20))
    }

    @MainActor func testEditingSignsOutAndForgets() {
        let app = open("/settings")
        openSheet(app)
        app.switches["Edit"].tap()
        XCTAssertFalse(app.buttons["Add an account"].isEnabled)
        let mira = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sign out of @mira'")).firstMatch
        mira.tap()
        XCTAssertTrue(mira.waitForNonExistence(timeout: 10))
        let forget = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Forget @'"))
        XCTAssertEqual(forget.count, 2)
        forget.element(boundBy: 0).tap()
        XCTAssertTrue(forget.element(boundBy: 1).waitForNonExistence(timeout: 10))
        forget.element(boundBy: 0).tap()
        XCTAssertTrue(app.switches["Done"].waitForNonExistence(timeout: 10), "nothing left to edit")
        XCTAssertFalse(app.switches["Edit"].exists)
        XCTAssertTrue(app.buttons["Add an account"].isEnabled)
    }

    @MainActor func testAHandleIsFoundAndTurnedDown() {
        let app = open("/settings", "-social")
        openSheet(app)
        app.buttons["Add an account"].tap()
        XCTAssertTrue(app.staticTexts["Add an account"].waitForExistence(timeout: 10))
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["Type your handle, like alex.bsky.social."].waitForExistence(timeout: 10))
        let field = app.textFields["Your handle"]
        enter("samlee.bsky.social", in: field, of: app)
        XCTAssertTrue(app.staticTexts["Is this you?"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Continue at bsky.social"].exists)
        app.buttons["Not you?"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        app.buttons["Back"].tap()
        XCTAssertTrue(app.switches["Edit"].waitForExistence(timeout: 10))
        app.buttons["Close"].tap()
        XCTAssertTrue(app.switches["Edit"].waitForNonExistence(timeout: 10))
    }

    /// A tracker's settings with something unsaved, in another tab: they ask
    /// on their own page, and the sheet goes on once they are answered.
    @MainActor func testUnsavedSettingsAskFirst() {
        let app = open("settings:Run")
        let name = app.textFields["Name"], title = app.staticTexts["Save your changes?"]
        XCTAssertTrue(name.waitForExistence(timeout: 60))
        name.tap()
        name.typeText(" club\n")
        XCTAssertTrue(app.buttons["Save changes"].waitForExistence(timeout: 10))
        place("You", in: app).tap()
        openSheet(app)
        account("Mira Okafor", in: app).tap()
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        app.buttons["Keep editing"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Add an account"].exists)

        place("You", in: app).tap()
        openSheet(app)
        account("Mira Okafor", in: app).tap()
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        let discard = app.button("Discard", beside: app.buttons["Save"])
        XCTAssertNotNil(discard)
        discard?.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Add an account"].waitForNonExistence(timeout: 20))
        XCTAssertTrue(place("Home", in: app).isSelected)
    }

    /// Offline, with a change waiting: the question, which a swipe down answers
    /// as Stay does, and Switch goes on from.
    @MainActor func testUnsentChangesAskFirst() {
        let app = open("/settings", "-offline")
        let units = app.buttons["Units"].firstMatch
        XCTAssertTrue(units.waitForExistence(timeout: 60))
        units.tap()
        app.buttons["Imperial"].firstMatch.tap()
        app.buttons["Done"].tap()
        openSheet(app)
        account("Jonas Berg", in: app).tap()
        XCTAssertTrue(app.staticTexts["You’re offline. Signing in needs a connection."].waitForExistence(timeout: 10))
        account("Mira Okafor", in: app).tap()
        let title = app.staticTexts["Switch to @miraokafor.bsky.social?"]
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        // As far as a sheet has to go before it would leave.
        let from = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 400)))
        XCTAssertTrue(app.buttons["Add an account"].waitForExistence(timeout: 10))
        XCTAssertFalse(title.exists)

        account("Mira Okafor", in: app).tap()
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        app.buttons["Switch"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 20))
        // Nothing of Mira's is on this device yet, and there is no connection.
        XCTAssertTrue(app.staticTexts["You’re offline"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Units"].exists)
    }

    @MainActor func testTheStepsPassTheSystemsAudit() throws {
        try audit(open("/settings", "-social"), covers: false)
    }

    /// Every word on it can be read. At the largest text, where the sheet
    /// covers the page: at the usual one the page's own words show round it,
    /// dimmed, and the audit takes them for words that can't be reached.
    @MainActor func testEveryWordIsRead() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "The card covers no page on an iPad, and its words are the phone's")
        try audit(open("/settings", "-social", "-sheet", "accounts", size: "UICTContentSizeCategoryAccessibilityXXXL"), covers: true)
    }

    @MainActor private func audit(_ app: XCUIApplication, covers: Bool) throws {
        func look(_ step: String) throws {
            // Where it covers the page its words are the only ones there.
            if covers {
                try auditSheet(app, step, covers: true)
                try assertFits(app, step)
            } else {
                try auditThemes(app, step, isSheet: true)
            }
        }
        let edit = app.switches["Edit"]
        if !covers { openSheet(app) }
        XCTAssertTrue(edit.waitForExistence(timeout: 60))
        try look("list")
        edit.tap()
        try look("editing")
        app.switches["Done"].tap()
        app.buttons["Add an account"].tap()
        let field = app.textFields["Your handle"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        try look("add")
        field.tap()
        enter("samlee.bsky.social", in: field, of: app)
        XCTAssertTrue(app.buttons["Not you?"].waitForExistence(timeout: 20))
        try look("found")
    }
}
