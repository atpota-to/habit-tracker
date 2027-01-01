// The way in, as a finger meets it (docs/ios/port/11-screens-home-checkin.md
// §10, §11): the landing, Sign in's steps and Create an account, over the
// preview's fakes. What each step says and when is SignInFlowTests'.

import XCTest

nonisolated final class AuthScreensTests: XCTestCase {
    @MainActor private func open(_ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "signed-out"] + arguments
        app.launch()
        return app
    }

    @MainActor private func typeHandle(_ handle: String, in app: XCUIApplication) {
        let field = app.textFields["Your handle"]
        XCTAssertTrue(field.waitForExistence(timeout: 60))
        field.tap()
        field.typeText(handle)
    }

    @MainActor func testTheLandingLeadsToBothPages() {
        let app = open()
        XCTAssertTrue(app.staticTexts["Track anything in your life, alone or with friends."].waitForExistence(timeout: 60))
        app.buttons["Create an account"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Create an account on Bluesky, United States, recommended"].waitForExistence(timeout: 10))
        app.buttons["Sign in"].firstMatch.tap()
        XCTAssertTrue(app.textFields["Your handle"].waitForExistence(timeout: 10))
    }

    /// Under the board: whose the data is, what else the app does, and how
    /// the data works (web P7.7; 00, I-139 as (c)). None of it is a control.
    @MainActor func testWhatElseItDoes() {
        let app = open()
        XCTAssertTrue(app.staticTexts["You own the data. Other apps can use it too."].firstMatch.waitForExistence(timeout: 60)
            || app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'You own the data.'")).firstMatch.exists)
        for words in ["What else it does", "Trackers that log themselves", "Posts, 12 posts this week, from Bluesky posts", "Challenges", "Groups",
                      "Saturday Long Run, 24 members · Open to join", "How your data works"] {
            XCTAssertTrue(app.descendants(matching: .any)[words].firstMatch.waitForExistence(timeout: 10), words)
        }
        XCTAssertFalse(app.buttons["Posts, 12 posts this week, from Bluesky posts"].exists)
    }

    /// The sample week takes a press (web P7.6; 00, I-136 as (b), C-310):
    /// a glass of water is added, Stretch is ticked and Reading's clock,
    /// running as the landing opens, stops. Nothing is saved, so the next
    /// launch opens on the same week.
    @MainActor func testTheLandingsTilesTakeAPress() {
        let app = open()
        let water = app.buttons["Water. Add 1"]
        XCTAssertTrue(water.waitForExistence(timeout: 60))
        let before = water.value as? String ?? ""
        XCTAssertTrue(before.contains("5"), "five glasses as it opens: \(before)")
        water.tap()
        let after = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Water.' AND value CONTAINS '6'")).firstMatch
        XCTAssertTrue(after.waitForExistence(timeout: 10), "the glass is counted")

        // A tile that is on or off is a toggle to the tests, not a button.
        let stretch = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Stretch done today'")).firstMatch
        XCTAssertTrue(stretch.waitForExistence(timeout: 10))
        XCTAssertFalse(stretch.isSelected)
        stretch.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Stretch done today' AND selected == true")).firstMatch
            .waitForExistence(timeout: 10), "Stretch is ticked")

        // Reading starts under the bar at the foot of a phone, which would take the tap.
        app.swipeUp()
        let stop = app.buttons["Reading. Stop the clock"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10), "the clock is running as it opens")
        stop.tap()
        XCTAssertTrue(app.buttons["Reading. Start the clock"].waitForExistence(timeout: 10), "the clock stopped")

        app.terminate()
        let again = open()
        let fresh = again.buttons["Water. Add 1"]
        XCTAssertTrue(fresh.waitForExistence(timeout: 60))
        XCTAssertEqual(fresh.value as? String, before, "nothing was kept")
        XCTAssertTrue(again.buttons["Reading. Stop the clock"].exists)
    }

    @MainActor func testAHandleNobodyHasIsSaidUnderTheField() {
        let app = open("-route", "/sign-in", "-social")
        typeHandle("nobody.at.all.test\n", in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'nobody.at.all.test'")).firstMatch
            .waitForExistence(timeout: 20))
        XCTAssertTrue(app.textFields["Your handle"].exists, "still on the handle")
    }

    @MainActor func testAnEmptyHandleAsksForOne() {
        let app = open("-route", "/sign-in")
        let next = app.buttons["Continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 60))
        next.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the field takes the keyboard")
    }

    /// A handle picked from the list, "Is this you?", Not you? and back, and
    /// then in. The host's page is the preview's, which answers at once.
    @MainActor func testAPickedSuggestionSignsIn() {
        let app = open("-route", "/sign-in", "-social")
        typeHandle("mira", in: app)
        let mira = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mira Okafor'")).firstMatch
        XCTAssertTrue(mira.waitForExistence(timeout: 30))
        mira.tap()
        XCTAssertTrue(mira.waitForNonExistence(timeout: 10), "picking closes the list")
        let handle = app.textFields["Your handle"].value as? String ?? ""
        XCTAssertTrue(handle.hasPrefix("mira"), handle)

        app.buttons["Continue"].tap()
        let title = app.staticTexts["Is this you?"]
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        XCTAssertTrue(app.textFields["Your handle"].waitForNonExistence(timeout: 10))
        app.buttons["Not you?"].tap()
        XCTAssertTrue(app.textFields["Your handle"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields["Your handle"].value as? String, handle, "what was typed is kept")

        app.buttons["Continue"].tap()
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Continue'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Trackers"].firstMatch.waitForExistence(timeout: 60), "signed in, the app is there")
    }

    /// A visitor's link to a page of the account's own is the sign-in (§2.15).
    @MainActor func testOfflineIsSaidAndAsksForNothing() {
        let app = open("-route", "/settings", "-offline")
        typeHandle("mira.test", in: app)
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["You’re offline. Signing in needs a connection."].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Continue"].exists)
    }

    @MainActor func testTheWayInPassesTheSystemsAudit() throws {
        for route in ["/", "/sign-in", "/create-account"] {
            let app = open("-route", route)
            XCTAssertTrue(app.staticTexts.firstMatch.waitForExistence(timeout: 60))
            switch route {
            case "/":
                // The panel whole on an iPad, though its buttons stand beside the
                // first tiles; a phone has them in the foot.
                let isPad = UIDevice.current.userInterfaceIdiom == .pad
                try assertReads(app, isPad
                    ? ["Track anything", "Create an account", "Sign in", "Sign in with Bluesky", "A sample week", "Run", "Water"]
                    : ["Track anything", "Sign in with Bluesky", "A sample week", "Run", "Water", "Create an account", "Sign in"], route)
            case "/create-account":
                let hosts = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'on Blacksky, United States'"))
                XCTAssertEqual(hosts.count, 1, "a host is said once")
            default: break
            }
            try auditThemes(app, route)
        }
    }
}
