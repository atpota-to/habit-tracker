// You, Achievements and Edit profile, as a finger meets them (docs/ios/port/
// 13-screens-social-you.md §10, §13, §15): a badge worn, the profile saved,
// the question before unsaved changes go, a picture picked and dropped, and
// each state under the system's audit. How they are laid out is `YouTests`'.

import XCTest

nonisolated final class YouUITests: XCTestCase {
    @MainActor private func open(_ route: String, _ arguments: [String] = [], fixture: String = "default") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // At a size of its own: a shared simulator keeps the last one it was given.
        let size = "-UIPreferredContentSizeCategoryName"
        app.launchArguments = ["-fixture", fixture, "-route", route] + (arguments.contains(size) ? [] : [size, "UICTContentSizeCategoryL"]) + arguments
        app.launch()
        return app
    }

    @MainActor private func named(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    /// Kept with the run, to be looked at.
    @MainActor private func keep(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    @MainActor private func editing(_ arguments: String...) -> XCUIApplication {
        let app = open("/profile", arguments)
        let edit = app.buttons["Edit your profile"]
        XCTAssertTrue(edit.waitForExistence(timeout: 60))
        edit.tap()
        XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10))
        return app
    }

    /// Words added to the name. XCTest types as a keyboard plugged in does: an
    /// iPad puts its own away, and brings it back at the next touch, which moves
    /// the sheet under the finger. So that touch is one on the title.
    @MainActor private func addToName(_ words: String, in app: XCUIApplication) {
        let name = app.textFields["Name"]
        name.tap()
        name.typeText(words)
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        app.navigationBars["Edit profile"].staticTexts.firstMatch.tap()
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 3)
        // Until the sheet stands still.
        var last = CGRect.null
        for _ in 0 ..< 20 where name.frame != last {
            last = name.frame
            _ = XCTWaiter.wait(for: [XCTestExpectation(description: "a moment")], timeout: 0.3)
        }
    }

    // MARK: Badges

    /// Chosen on Achievements, it is beside the name on You at once, and first
    /// in the stack.
    @MainActor func testABadgeIsWorn() {
        let app = open("/profile")
        let badges = named("7 badges", in: app)
        XCTAssertTrue(badges.waitForExistence(timeout: 60))
        badges.tap()
        let onFire = app.buttons["On fire"].firstMatch
        XCTAssertTrue(onFire.waitForExistence(timeout: 10))
        onFire.tap()
        XCTAssertTrue(onFire.isSelected)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(named("Wearing On fire", in: app).waitForExistence(timeout: 10))
        keep("you-wearing")
    }

    /// The settings are the last thing on the page, down to Sign out.
    @MainActor func testSettingsAreOnYou() {
        let app = open("/profile")
        XCTAssertTrue(app.buttons["Edit your profile"].waitForExistence(timeout: 60))
        let signOut = app.buttons["Sign out"].firstMatch
        for _ in 0 ..< 4 where !signOut.isHittable { app.swipeUp() }
        XCTAssertTrue(signOut.isHittable)
        keep("you-foot")
    }

    @MainActor func testTheCountsOpenTheirLists() {
        let app = open("/profile")
        let following = named("3 following", in: app)
        XCTAssertTrue(following.waitForExistence(timeout: 60))
        following.tap()
        XCTAssertTrue(following.waitForNonExistence(timeout: 10))
    }

    // MARK: Edit profile

    @MainActor func testTheNameIsSaved() {
        let app = editing()
        XCTAssertFalse(app.buttons["Save"].isEnabled, "nothing has changed")
        addToName(" Q", in: app)
        XCTAssertTrue(app.buttons["Save"].isEnabled)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.textFields["Name"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(named("Alex Rivera Q", in: app).waitForExistence(timeout: 10))
    }

    /// Swiped away or cancelled, it asks; Keep editing keeps what was typed and
    /// Discard drops it.
    @MainActor func testUnsavedChangesAsk() {
        let app = editing()
        let name = app.textFields["Name"], question = app.staticTexts["Save your profile?"]
        addToName(" Q", in: app)
        let title = app.navigationBars["Edit profile"].firstMatch
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        XCTAssertTrue(question.waitForExistence(timeout: 10), "a swipe asks")
        keep("edit-unsaved")
        app.buttons["Keep editing"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 10))
        XCTAssertEqual(name.value as? String, "Alex Rivera Q")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(question.waitForExistence(timeout: 10), "and Cancel")
        app.buttons["Discard"].tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 10))
        XCTAssertTrue(named("Alex Rivera", in: app).exists)
        XCTAssertFalse(named("Alex Rivera Q", in: app).exists)
    }

    /// With nothing changed it goes without a word.
    @MainActor func testCancelLeavesAnUnchangedProfile() {
        let app = editing()
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.textFields["Name"].waitForNonExistence(timeout: 10))
    }

    @MainActor func testAPictureIsPickedAndDropped() {
        let app = editing()
        app.buttons["Choose a picture"].tap()
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 30))
        photo.tap()
        XCTAssertTrue(app.buttons["Choose another picture"].waitForExistence(timeout: 30))
        keep("edit-picked")
        XCTAssertTrue(app.buttons["Save"].isEnabled)
        app.buttons["Remove picture"].tap()
        XCTAssertTrue(app.buttons["Choose a picture"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Save"].isEnabled)
    }

    /// The words save offline; a picture can't be chosen.
    @MainActor func testOfflineTheWordsStillSave() {
        let app = editing("-offline")
        XCTAssertTrue(named("You’re offline. A picture needs a connection to save.", in: app).waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["Choose a picture"].isEnabled)
        addToName(" Q", in: app)
        app.buttons["Save"].tap()
        XCTAssertTrue(named("Alex Rivera Q", in: app).waitForExistence(timeout: 10))
    }

    // MARK: The largest text

    /// Everything is still there and can be reached, at the largest size, and
    /// nothing is past the side.
    @MainActor func testTheLargestText() throws {
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        var app = open("/profile", largest)
        XCTAssertTrue(app.buttons["Edit your profile"].waitForExistence(timeout: 60))
        try assertFits(app, "You")
        try auditPage(app, "You")
        keep("largest-you")
        app.swipeUp()
        keep("largest-you-further")
        app = open("/achievements", largest)
        XCTAssertTrue(app.staticTexts["Achievements"].waitForExistence(timeout: 60))
        try assertFits(app, "Achievements")
        try auditPage(app, "Achievements")
        keep("largest-achievements")
        app.swipeUp()
        keep("largest-achievements-further")
        app = open("/profile/edit", largest)
        XCTAssertTrue(app.buttons["Choose a picture"].waitForExistence(timeout: 60))
        try assertFits(app, "Edit profile")
        keep("largest-edit")
        app.swipeUp()
        keep("largest-edit-further")
    }

    // MARK: The audit

    @MainActor func testTheyPassTheSystemsAudit() throws {
        let states: [(route: String, fixture: String, arguments: [String])] = [
            ("/profile", "default", []), ("/profile", "default", ["-social"]), ("/profile", "default", ["-first-load", "fail"]),
            ("/achievements", "default", []), ("/achievements", "no-trackers", []), ("/profile/edit", "default", []),
        ]
        for state in states {
            let app = open(state.route, state.arguments, fixture: state.fixture)
            let first = state.route == "/achievements" ? app.staticTexts["Achievements"] : app.buttons["Edit your profile"]
            XCTAssertTrue(first.waitForExistence(timeout: 60))
            keep((["audit", state.fixture] + state.route.split(separator: "/").map(String.init) + state.arguments).joined(separator: "-"))
            if state.route == "/profile/edit" {
                // The page's own words show round a sheet on an iPad.
                try auditSheet(app, "\(state)", covers: UIDevice.current.userInterfaceIdiom == .phone)
            } else {
                if state == states[0] {
                    try assertReads(app, ["Alex Rivera", "@alexrivera.bsky.social", "Edit your profile", "Level 9, Committed", "7 badges", "Settings",
                                          "All settings", "Check-ins"], state.route)
                }
                try auditPage(app, "\(state)")
            }
        }
    }

    /// The same three pages in the dark.
    @MainActor func testTheyPassInTheDark() throws {
        let device = XCUIDevice.shared
        device.appearance = .dark
        defer { device.appearance = .light }
        for (route, here) in [("/profile", "Edit your profile"), ("/achievements", "Leaderboard"), ("/profile/edit", "Choose a picture")] {
            let app = open(route)
            XCTAssertTrue(app.buttons[here].firstMatch.waitForExistence(timeout: 60), route)
            if route == "/profile/edit" { try auditSheet(app, route) } else { try auditPage(app, route) }
        }
    }
}
