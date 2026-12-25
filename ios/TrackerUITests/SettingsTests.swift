// The settings, as a finger meets them (docs/ios/port/
// 13-screens-social-you.md §11, §12, §17): each row opens its sheet, a choice
// applies at once, and what can't be undone asks first. Their rules are
// SettingsRowsTests' and the view models' own.

import XCTest

nonisolated final class SettingsTests: XCTestCase {
    @MainActor private func open(_ route: String, _ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // At a size of its own: a shared simulator keeps the last one it was given.
        app.launchArguments = ["-fixture", "default", "-route", route,
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"] + arguments
        app.launch()
        return app
    }

    @MainActor func testEachRowOpensItsSheet() {
        let app = open("/settings", "-stripe", "supporter")
        XCTAssertTrue(app.buttons["Pause check-ins"].waitForExistence(timeout: 60))
        for (row, says, out) in [
            ("Pause check-ins", "A day you pick", "Cancel"), ("New trackers start as", "Off your profile", "Done"),
            ("Who can like and reply", "Followers", "Done"), ("Show my streak on my profile", "On", "Done"),
            ("Post to Bluesky as you log", "Paused", "Done"), ("Theme", "Dark", "Done"), ("Units", "Imperial", "Done"),
            ("Accounts", "Accounts", "Close"), ("Your data", "Download", "Cancel"), ("Agent access", "Download SKILL.md", "Close"),
            ("Support the app", "Support the app", "Done"),
        ] {
            app.buttons[row].firstMatch.tap()
            let close = app.buttons[out].firstMatch
            XCTAssertTrue(close.waitForExistence(timeout: 10), row)
            XCTAssertTrue(app.descendants(matching: .any)[says].firstMatch.exists, "\(row): \(says)")
            close.tap()
            XCTAssertTrue(close.waitForNonExistence(timeout: 10), row)
        }
    }

    @MainActor func testTheLegalPagesAreLinks() {
        let app = open("/settings")
        XCTAssertTrue(app.buttons["Pause check-ins"].waitForExistence(timeout: 60))
        XCTAssertEqual(app.links.allElementsBoundByIndex.map(\.label), ["Privacy policy", "Terms of use", "Contact"])
    }

    @MainActor func testAChoiceAppliesAtOnce() {
        let app = open("/settings")
        let row = app.buttons["Units"]
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        row.tap()
        app.buttons["Imperial"].firstMatch.tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(row.wait(for: \.valueWords, toEqual: "Imperial", timeout: 10))
    }

    @MainActor func testPausingAndResuming() {
        let app = open("/settings")
        let row = app.buttons["Pause check-ins"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        row.tap()
        app.buttons["A week from now"].firstMatch.tap()
        app.button("Pause check-ins", beside: app.buttons["Cancel"])?.tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(row.wait(for: \.isPaused, toEqual: true, timeout: 10), row.valueWords)
        row.tap()
        XCTAssertTrue(app.buttons["Resume now"].waitForExistence(timeout: 10))
        app.buttons["Resume now"].tap()
        XCTAssertTrue(row.wait(for: \.valueWords, toEqual: "Off", timeout: 10))
    }

    @MainActor func testSignOutAsksWhenItWouldForgetSomething() {
        let app = open("/settings")
        XCTAssertTrue(app.buttons["Sign out"].waitForExistence(timeout: 60))
        app.buttons["Sign out"].tap()
        let stay = app.buttons["Stay signed in"]
        XCTAssertTrue(stay.waitForExistence(timeout: 10))
        stay.tap()
        XCTAssertTrue(stay.waitForNonExistence(timeout: 10))
        app.buttons["Sign out"].tap()
        XCTAssertTrue(stay.waitForExistence(timeout: 10))
        app.button("Sign out", beside: stay)?.tap()
        XCTAssertTrue(app.buttons["Create an account"].waitForExistence(timeout: 20))
    }

    /// The invite this account came by is asked once: a yes takes its row away.
    @MainActor func testAnInviteIsAnsweredOnce() {
        let app = open("/settings", "-referral", "Mira")
        let row = app.buttons["You were invited"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        row.tap()
        XCTAssertTrue(app.buttons["Yes, they did"].waitForExistence(timeout: 10))
        app.buttons["Yes, they did"].tap()
        XCTAssertTrue(app.buttons["No thanks"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(row.waitForNonExistence(timeout: 10))
    }

    /// An account that didn't load has nothing to put in a file, until Try
    /// again brings it.
    @MainActor func testYourDataWaitsForTheAccount() {
        let app = open("/settings", "-first-load", "fail", "-cold")
        XCTAssertTrue(app.buttons["Your data"].waitForExistence(timeout: 60))
        app.buttons["Your data"].tap()
        let again = app.buttons["Try again"].firstMatch
        XCTAssertTrue(again.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Download"].isEnabled)
        again.tap()
        XCTAssertTrue(again.waitForNonExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Download"].wait(for: \.isEnabled, toEqual: true, timeout: 10))
    }

    @MainActor func testUnblockOffersUndo() {
        let app = open("/settings/blocked", "-social")
        let unblock = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Unblock '"))
        XCTAssertTrue(unblock.firstMatch.waitForExistence(timeout: 60))
        let before = unblock.count, name = unblock.firstMatch.label
        unblock.firstMatch.tap()
        XCTAssertTrue(app.buttons[name].waitForNonExistence(timeout: 10))
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.buttons[name].waitForExistence(timeout: 10))
        XCTAssertEqual(unblock.count, before)
    }

    @MainActor func testTheyPassTheSystemsAudit() throws {
        for (route, here) in [("/settings", "Pause check-ins"), ("/settings/blocked", "Blocked accounts"),
                              ("/settings/spaces", "Private spaces"), ("/settings/invites", "Your link")] {
            let app = open(route, "-social", "-spaces")
            XCTAssertTrue(app.descendants(matching: .any)[here].firstMatch.waitForExistence(timeout: 60), route)
            try auditPage(app, route)
        }
        for (row, out) in [("Pause check-ins", "Cancel"), ("Theme", "Done"), ("Your data", "Cancel"), ("Agent access", "Close")] {
            let app = open("/settings")
            XCTAssertTrue(app.buttons[row].firstMatch.waitForExistence(timeout: 60), row)
            app.buttons[row].firstMatch.tap()
            XCTAssertTrue(app.buttons[out].firstMatch.waitForExistence(timeout: 10), row)
            try auditSheet(app, row)
        }
    }
}

extension XCUIApplication {
    /// A sheet's own button, where the page under it has one of the same name.
    @MainActor func button(_ name: String, beside other: XCUIElement) -> XCUIElement? {
        // The sheet may still be rising between one frame and the next.
        for _ in 0..<5 {
            let line = other.frame.midY
            if let found = buttons.matching(identifier: name).allElementsBoundByIndex.first(where: { abs($0.frame.midY - line) < 2 }) { return found }
        }
        return nil
    }
}

private extension XCUIElement {
    var isPaused: Bool { valueWords.hasPrefix("Until ") }
}
