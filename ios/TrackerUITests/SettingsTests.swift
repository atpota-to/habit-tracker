// The settings, as a finger meets them (docs/ios/port/
// 13-screens-social-you.md §11, §12, §17): each row opens its sheet, a choice
// applies at once, and what can't be undone asks first. Their rules are
// SettingsRowsTests' and the view models' own.

import XCTest

nonisolated final class SettingsTests: XCTestCase {
    private static let size = "-UIPreferredContentSizeCategoryName"

    @MainActor private func open(_ route: String, _ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // At a size of its own: a shared simulator keeps the last one it was given.
        app.launchArguments = ["-fixture", "default", "-route", route]
            + (arguments.contains(Self.size) ? [] : [Self.size, "UICTContentSizeCategoryL"]) + arguments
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

    /// The system asks where to keep each file, which has its name, and no
    /// further; and asks again after a Cancel.
    @MainActor func testDownloadAsksWhereToKeepTheFile() {
        for (sheet, button, file) in [("data", "Download", "tracker-data"), ("agent", "Download SKILL.md", "SKILL")] {
            let app = open("/settings", "-sheet", "setting:\(sheet)")
            let download = app.buttons[button].firstMatch
            let save = app.buttons["DOCPicker.actionButton"], name = app.textFields["DOCPicker.filenameTextField"]
            XCTAssertTrue(download.waitForExistence(timeout: 60), sheet)
            var named: String?
            // The system's sheet comes now and then without the bar that holds
            // the name, whatever app asks: then it is asked for again.
            for turn in 1...4 where turn < 3 || named == nil {
                // No sheet takes a press while it is still on its way up or down.
                _ = settled(download)
                download.tap()
                // Another process draws it, and a busy Mac is slow to start that.
                guard save.waitForExistence(timeout: 60) else { return XCTFail("\(sheet), \(turn): nothing came") }
                if name.waitForExistence(timeout: 10) { named = name.valueWords }
                app.button("Cancel", beside: save)?.tap()
                XCTAssertTrue(save.waitForNonExistence(timeout: 10), "\(sheet), \(turn)")
            }
            XCTAssertTrue(named?.hasPrefix(file) == true, "\(sheet): \(named ?? "no name")")
        }
    }

    /// The licences, from the last of the rows: no address opens them.
    @MainActor func testTheAcknowledgements() throws {
        for size in ["L", "AccessibilityXXXL"] {
            let app = open("/settings", Self.size, "UICTContentSizeCategory\(size)")
            let row = app.buttons["Acknowledgements"].firstMatch
            XCTAssertTrue(app.buttons["Pause check-ins"].waitForExistence(timeout: 60))
            for _ in 0..<12 where !(row.exists && row.isHittable) { app.swipeUp() }
            row.tap()
            XCTAssertTrue(app.staticTexts["Rethink Sans"].firstMatch.waitForExistence(timeout: 10), size)
            try assertFits(app, "Acknowledgements, \(size)")
            try auditThemes(app, "Acknowledgements, \(size)")
        }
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

    /// Private spaces says whether they work here. Where this app's server has
    /// them off no check can change it, so none is offered.
    @MainActor func testWhetherPrivateSpacesWork() {
        func says(_ words: String, in app: XCUIApplication) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        }
        var app = open("/settings/spaces", "-spaces")
        XCTAssertTrue(says("Private spaces work here. Spaces are new across the Atmosphere and may still change.", in: app)
            .waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["Check again"].exists)

        app = open("/settings/spaces", "-spaces", "off")
        XCTAssertTrue(says("Not switched on for this app yet", in: app).waitForExistence(timeout: 60))
        XCTAssertTrue(says("This app’s server hasn’t turned private spaces on, so everything you track stays on the public network for now. "
                           + "Once it does, sign out and back in to use them.", in: app).exists)
        XCTAssertFalse(app.buttons["Check again"].exists)
    }

    /// Each page, and the first words on it.
    private static let pages = [("/settings", "Pause check-ins"), ("/settings/blocked", "Blocked accounts"),
                                ("/settings/spaces", "Private spaces"), ("/settings/invites", "Your link")]

    @MainActor func testTheyPassTheSystemsAudit() throws {
        for (route, here) in Self.pages {
            let app = open(route, "-social", "-spaces")
            XCTAssertTrue(app.descendants(matching: .any)[here].firstMatch.waitForExistence(timeout: 60), route)
            try auditThemes(app, route)
        }
    }

    @MainActor func testTheSheetsPassTheSystemsAudit() throws {
        for (sheet, out) in [("pause", "A day you pick"), ("engagement", "Done"), ("data", "Download"), ("agent", "Copy")] {
            let app = open("/settings", "-sheet", "setting:\(sheet)")
            XCTAssertTrue(app.descendants(matching: .any)[out].firstMatch.waitForExistence(timeout: 60), sheet)
            try auditThemes(app, sheet, isSheet: true)
        }
    }

    /// Nothing is cut or past the side at the largest text, and it is all read.
    @MainActor func testTheLargestText() throws {
        for (route, here) in Self.pages {
            let app = open(route, "-social", "-spaces", Self.size, "UICTContentSizeCategoryAccessibilityXXXL")
            XCTAssertTrue(app.descendants(matching: .any)[here].firstMatch.waitForExistence(timeout: 60), route)
            try assertFits(app, route)
            try auditPage(app, route)
        }
    }
}

extension XCUIApplication {
    /// A sheet's own button, where the page under it has one of the same name.
    @MainActor func button(_ name: String, beside other: XCUIElement, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement? {
        // The sheet may still be rising between one frame and the next.
        for _ in 0..<5 {
            guard let row = try? other.snapshot().frame.midY else { continue }
            if let found = buttons.matching(identifier: name).now(where: { abs($0.frame.midY - row) < 2 }) { return found }
        }
        XCTFail("no \(name) beside \(other)", file: file, line: line)
        return nil
    }
}

extension XCUIElementQuery {
    /// The first there is now of which this is so.
    ///
    /// Not `allElementsBoundByIndex` and then a frame: that asks the screen
    /// again for "the second", which may be another by then, or none. On an iPad
    /// it is none even under a still sheet of the system's, whose Cancel is
    /// counted but never found by its number.
    @MainActor func now(where isIt: (any XCUIElementSnapshot) -> Bool) -> XCUIElement? {
        allElementsBoundByAccessibilityElement.first { (try? $0.snapshot()).map(isIt) ?? false }
    }

    /// The one a finger can press: a page under a sheet may have another.
    @MainActor var hittable: XCUIElement? { allElementsBoundByAccessibilityElement.first(where: \.isHittable) }
}

extension XCTestCase {
    /// Where an element is once what it is on has stopped moving: a page still
    /// finding its place, or a sheet on its way up, which takes no press yet.
    @MainActor func settled(_ element: XCUIElement) -> CGRect {
        var frame = element.frame
        for _ in 0..<20 {
            _ = element.waitForNonExistence(timeout: 1)
            let next = element.frame
            if next == frame { return frame }
            frame = next
        }
        XCTFail("it is still moving")
        return frame
    }

    /// Whether it is so within ten seconds.
    @MainActor func becomes(_ done: () -> Bool) -> Bool {
        for _ in 0..<50 {
            if done() { return true }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return false
    }
}

private extension XCUIElement {
    var isPaused: Bool { valueWords.hasPrefix("Until ") }
}
