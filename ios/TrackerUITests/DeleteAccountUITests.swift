// Deleting an account's data, as a finger meets it (docs/design/
// account-deletion.md §4, §13, §16), over the preview's own server: from
// Settings to Done, and one that the app was closed in the middle of. What each
// press leads to is DeleteAccountTests', and the words AccountDeletionTests'.

import XCTest

nonisolated final class DeleteAccountUITests: XCTestCase {
    private static let ordinary = "UICTContentSizeCategoryL", largest = "UICTContentSizeCategoryAccessibilityXXXL"
    private static let pageOrder = [
        "Delete account", "Delete my", "Your Atmosphere account stays", "Every other device", "This stays", "Privacy policy",
        "Download your data", "Delete my data", "Delete my whole account", "This deletes the account itself", "Open bsky.social",
    ]

    @MainActor private func open(_ arguments: String..., size: String = ordinary) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // At a size of its own: a shared simulator keeps the last one it was given.
        app.launchArguments = ["-fixture", "default", "-UIPreferredContentSizeCategoryName", size] + arguments
        app.launch()
        return app
    }

    @MainActor private func page(_ name: String, in app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)[name].firstMatch }

    /// Down to a button of the page, clear of the tab bar.
    @MainActor private func press(_ name: String, in app: XCUIApplication) {
        let button = app.buttons[name].firstMatch
        scroll(app, to: button)
        XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 10), name)
        button.tap()
    }

    /// Settings, the page, the question, and Done, over the account that is
    /// left: Mira's opens, and Alex isn't on this device any more.
    @MainActor func testFromSettingsToDone() throws {
        let app = open("-accounts", "-route", "/settings")
        XCTAssertTrue(app.buttons["Accounts"].firstMatch.waitForExistence(timeout: 60))
        press("Delete account", in: app)
        XCTAssertTrue(app.staticTexts["Delete my whole account"].waitForExistence(timeout: 20))
        try assertReads(app, Self.pageOrder, "Delete account")

        press("Delete my data", in: app)
        let all = app.buttons["Delete it all"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 10))
        try auditSheet(app, "the question")
        // Kept, it is as it was.
        app.buttons["Keep it"].firstMatch.tap()
        XCTAssertTrue(all.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Delete my data"].firstMatch.exists)

        press("Delete my data", in: app)
        XCTAssertTrue(all.waitForExistence(timeout: 10))
        all.tap()
        XCTAssertTrue(page("deleted", in: app).waitForExistence(timeout: 90))
        XCTAssertTrue(app.staticTexts["Your data is deleted"].exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        try assertReads(app, ["Your data is deleted", "Your ", "If bsky.social still lists", "Done"], "Done")
        try auditPage(app, "Done")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(page("deleted", in: app).waitForNonExistence(timeout: 20))
        let home = UIDevice.current.userInterfaceIdiom == .pad ? app.buttons["Home"].firstMatch : app.tabBars.buttons["Home"]
        XCTAssertTrue(home.waitForExistence(timeout: 20))
        XCTAssertTrue(home.isSelected)
    }

    /// With private spaces: the page and its question name the group that ends
    /// for its people, the spaces go once the records have, and nothing is left.
    @MainActor func testWithPrivateSpaces() {
        let group = "1 circle you made, for everyone in it: Morning run crew (3 people)."
        for stops in [true, false] {
            let app = stops ? open("-spaces", "-deletes", "spaces", "-route", "/settings/delete-account")
                : open("-spaces", "-route", "/settings/delete-account")
            XCTAssertTrue(app.staticTexts[group].firstMatch.waitForExistence(timeout: 60))
            XCTAssertTrue(app.staticTexts["Your private space, and what you added to groups and circles"].exists)
            press("Delete my data", in: app)
            let all = app.buttons["Delete it all"].firstMatch
            XCTAssertTrue(all.waitForExistence(timeout: 10))
            XCTAssertNotNil(app.staticTexts.matching(identifier: group).hittable, "the question names it too")
            all.tap()
            guard stops else {
                XCTAssertTrue(page("deleted", in: app).waitForExistence(timeout: 90))
                XCTAssertTrue(app.staticTexts["Your data is deleted"].exists)
                XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'rivate space'")).firstMatch.exists)
                return
            }
            XCTAssertTrue(app.staticTexts["Deleting your private spaces."].waitForExistence(timeout: 90))
            XCTAssertTrue(app.buttons["Stop"].firstMatch.exists)
            app.terminate()
        }
    }

    /// Where this app's server has them off nobody can look for any, and Done
    /// says so.
    @MainActor func testWithPrivateSpacesOff() {
        let app = open("-spaces", "off", "-route", "/settings/delete-account")
        XCTAssertTrue(app.staticTexts["Delete my whole account"].waitForExistence(timeout: 60))
        press("Delete my data", in: app)
        XCTAssertTrue(app.buttons["Delete it all"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Delete it all"].firstMatch.tap()
        XCTAssertTrue(page("deleted", in: app).waitForExistence(timeout: 90))
        XCTAssertTrue(app.staticTexts["Your data is deleted"].exists)
        XCTAssertTrue(app.staticTexts["Private spaces are switched off here at the moment, so none was looked for."].exists)
    }

    /// Closed while records go, the next launch asks and does nothing by
    /// itself; Stop gives the account back, and the launch after that opens it.
    @MainActor func testClosedHalfwayItAsks() throws {
        let app = open("-keep", "new", "-deletes", "records", "-route", "/settings/delete-account")
        XCTAssertTrue(app.staticTexts["Delete my whole account"].waitForExistence(timeout: 60))
        press("Delete my data", in: app)
        XCTAssertTrue(app.buttons["Delete it all"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Delete it all"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Deleting your data"].waitForExistence(timeout: 30))
        // "200 of 1,316 deleted".
        let figure = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[1-9][0-9,]* of [0-9,]+ deleted")).firstMatch
        XCTAssertTrue(figure.waitForExistence(timeout: 30))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        app.terminate()

        app.launchArguments = ["-fixture", "default", "-UIPreferredContentSizeCategoryName", Self.ordinary, "-keep", "on"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Go on deleting?"].waitForExistence(timeout: 60))
        let gone = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'records are gone.'")).firstMatch
        XCTAssertTrue(gone.exists)
        let said = gone.label
        try assertReads(app, ["Go on deleting?", "@", "You started deleting", "Everything", "Go on deleting", "Stop", "Accounts"], "the question")
        try auditPage(app, "the question")
        // Nothing went while it asked.
        XCTAssertEqual(gone.label, said)

        app.buttons["Stop"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Stop deleting?"].waitForExistence(timeout: 10))
        try auditSheet(app, "Stop deleting?")
        // The page under it has both of the sheet's buttons too, and neither can be pressed now.
        let stop = app.buttons.matching(identifier: "Stop").hittable
        XCTAssertNotNil(stop)
        stop?.tap()
        XCTAssertTrue(page("deleting", in: app).waitForNonExistence(timeout: 30))
        let home = UIDevice.current.userInterfaceIdiom == .pad ? app.buttons["Home"].firstMatch : app.tabBars.buttons["Home"]
        XCTAssertTrue(home.waitForExistence(timeout: 30))
        app.terminate()

        app.launch()
        XCTAssertTrue(home.waitForExistence(timeout: 60))
        XCTAssertFalse(app.staticTexts["Go on deleting?"].exists)
    }

    /// The page and every kind of state at the largest text: nothing past the
    /// side, every button reached, light and dark.
    @MainActor func testAtTheLargestText() throws {
        let app = open("-spaces", "-stripe", "supporter", "-route", "/settings/delete-account", size: Self.largest)
        XCTAssertTrue(app.staticTexts["Delete account"].firstMatch.waitForExistence(timeout: 60))
        try assertFits(app, "Delete account")
        try auditThemes(app, "Delete account")
        press("Delete my data", in: app)
        XCTAssertTrue(app.buttons["Delete it all"].firstMatch.waitForExistence(timeout: 10))
        try assertFits(app, "the question")
        app.terminate()

        for (state, words, button) in [("limit", "Deleting your data", "Stop"), ("deactivated", "Your account is deactivated", "Accounts"),
                                       ("left", "Most of your data is deleted", "Done")] {
            app.launchArguments = ["-fixture", "default", "-UIPreferredContentSizeCategoryName", Self.largest, "-deleting", state]
            app.launch()
            let said = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
            XCTAssertTrue(said.waitForExistence(timeout: 60), state)
            try assertFits(app, state)
            try auditThemes(app, state)
            scroll(app, to: app.buttons[button].firstMatch)
            app.terminate()
        }
    }
}
