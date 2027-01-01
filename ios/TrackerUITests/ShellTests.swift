// The frame, as a finger meets it (docs/ios/port/11-screens-home-checkin.md
// §2.3 to §2.7): the four places and their stacks, a page's Back, a flow's way
// out, the running clock, and a visitor's pages. The router's own rules are
// AppRouterTests'; what the screens hold is each screen's.

import XCTest

nonisolated final class ShellTests: XCTestCase {
    @MainActor private func open(_ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture"] + arguments
        app.launch()
        return app
    }

    /// One of the four, in a phone's tab bar or an iPad's sidebar.
    @MainActor private func place(_ name: String, in app: XCUIApplication) -> XCUIElement {
        UIDevice.current.userInterfaceIdiom == .pad ? app.buttons[name].firstMatch : app.tabBars.buttons[name]
    }

    @MainActor private func back(_ app: XCUIApplication) {
        app.buttons.matching(NSPredicate(format: "identifier == 'BackButton' OR label == 'Back'")).firstMatch.tap()
    }

    @MainActor func testAPlaceIsFoundAsItWasLeft() {
        let app = open("default", "-route", "/settings/invites")
        XCTAssertTrue(app.staticTexts["Invite friends"].waitForExistence(timeout: 60))
        XCTAssertTrue(place("You", in: app).isSelected, "a page further in keeps its place selected")

        place("Trackers", in: app).tap()
        XCTAssertTrue(app.staticTexts["Trackers"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(place("Trackers", in: app).isSelected)

        place("You", in: app).tap()
        XCTAssertTrue(app.staticTexts["Invite friends"].waitForExistence(timeout: 10), "its stack was kept")

        place("You", in: app).tap()
        // You has a row of that name too.
        XCTAssertTrue(app.staticTexts["Your link"].waitForNonExistence(timeout: 10), "pressed again, it goes to its own page")
        XCTAssertTrue(app.staticTexts["Alex Rivera"].exists)
    }

    /// Ended by the system while it was away, the app opens where it was left.
    @MainActor func testTheAppComesBackToWhereItWas() {
        var app = open("default", "-keep-place", "-route", "/settings/invites")
        XCTAssertTrue(app.staticTexts["Your link"].waitForExistence(timeout: 60))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 30))
        Thread.sleep(forTimeInterval: 2)
        app.terminate()
        app = open("default", "-keep-place")
        XCTAssertTrue(app.staticTexts["Your link"].waitForExistence(timeout: 60))
        XCTAssertTrue(place("You", in: app).isSelected)
        back(app)
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 10), "with the page it was opened from under it")
    }

    @MainActor func testALinkIsOpenedOverThePageItsBackGoesTo() {
        let app = open("default", "-route", "/settings/invites")
        XCTAssertTrue(app.staticTexts["Invite friends"].waitForExistence(timeout: 60))
        back(app)
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 10))
        XCTAssertTrue(place("You", in: app).isSelected)
    }

    @MainActor func testAFlowCoversThePlacesAndItsWayOutLeavesIt() {
        let app = open("default", "-route", "/trackers/new")
        let cancel = app.buttons["Cancel the new tracker"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 60))
        XCTAssertTrue(place("Home", in: app).waitForNonExistence(timeout: 10), "a flow has no tabs")
        XCTAssertFalse(app.staticTexts["Good evening"].exists, "VoiceOver reads nothing under a flow")
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 10))
        XCTAssertTrue(place("Home", in: app).waitForExistence(timeout: 10))
    }

    @MainActor func testTheRunningClockOpensItsTrackerAndStops() throws {
        let app = open("legacy-extra")
        let stop = app.buttons["Stop Reading"]
        XCTAssertTrue(stop.waitForExistence(timeout: 60))
        try assertReads(app, ["Running clock", "Reading", "Category of the running Reading session", "Reading, running for", "Stop Reading"], "the running clock")
        app.buttons["Reading"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Discard the running Reading session"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == 'Stop Reading'")).count, 1, "its own page draws the clock itself")

        // A tracker's page has no tab bar on a phone.
        back(app)
        XCTAssertTrue(place("Trackers", in: app).wait(for: \.isSelected, toEqual: true, timeout: 10), "its Back goes to Trackers")
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        place("Home", in: app).tap()
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        stop.tap()
        XCTAssertTrue(stop.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Logged 42m of Reading"].waitForExistence(timeout: 5))
    }

    /// A page a place's own page opened has the clock too.
    @MainActor func testTheRunningClockIsOnAPageFurtherIn() {
        let app = open("legacy-extra", "-route", "/settings")
        XCTAssertTrue(app.buttons["Stop Reading"].waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["Stop Reading"].isHittable)
        XCTAssertTrue(app.staticTexts["Settings"].exists)
    }

    /// Gone back to from the page its clock was started on, a place draws its
    /// own heading only: the system's stood over the clock on an iPad.
    @MainActor func testAPlaceUnderTheClockHasOneHeading() {
        let app = open("default", "-route", "detail:Reading")
        let start = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Reading'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 60))
        start.tap()
        XCTAssertTrue(app.buttons["Discard the running Reading session"].waitForExistence(timeout: 10))
        back(app)
        XCTAssertTrue(app.buttons["Stop Reading"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.navigationBars.staticTexts["Trackers"].exists)
    }

    /// A page with a foot of its own has the clock over it, and once: not in the
    /// tab bar's place as well, whether the app starts there or comes to it.
    @MainActor func testAPageWithAFootOfItsOwnHasOneClock() {
        let clocks = NSPredicate(format: "label == 'Stop Reading'")
        var app = open("legacy-extra", "-route", "detail:Cribbage")
        XCTAssertTrue(app.buttons["Edit Cribbage"].waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["Stop Reading"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(clocks).count, 1, "opened there")
        // By check-in, as this was written: the list opens by area (web D-53).
        app = open("legacy-extra", "-route", "/trackers?group=checkin")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cribbage'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        // Clear of the strip over the tab bar, which would take the press.
        for _ in 0..<8 where row.frame.midY > app.frame.height * 0.6 { drag(app, by: -160) }
        row.tap()
        XCTAssertTrue(app.buttons["Edit Cribbage"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(clocks).count, 1, "come to from Trackers")
        back(app)
        XCTAssertTrue(app.buttons["Edit Cribbage"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Stop Reading"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(clocks).count, 1, "back on Trackers")
    }

    /// On a phone the page's bar leads to the landing, on an iPad the brand over
    /// the page does (§2.15).
    @MainActor func testAVisitorReadsAPageWithTheWayInUnderIt() {
        let app = open("signed-out", "-route", "/profile/mira.bsky.social")
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let landing = app.staticTexts["Track anything in your life, alone or with friends."]
        XCTAssertTrue(app.buttons["Create an account"].waitForExistence(timeout: 60))
        XCTAssertEqual(app.tabBars.count, 0, "none of the places is a visitor's")
        XCTAssertFalse(landing.exists)
        app.buttons[isPad ? "Ethogram" : "What is Ethogram?"].firstMatch.tap()
        XCTAssertTrue(landing.waitForExistence(timeout: 10))
        back(app)
        XCTAssertTrue(landing.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Create an account"].exists)
    }

    /// The page says the first load failed, and its button brings the account.
    @MainActor func testAFailedFirstLoadIsTriedAgain() {
        let app = open("default", "-first-load", "fail")
        let again = app.buttons["Try again"], words = app.staticTexts["Your trackers didn’t load"]
        XCTAssertTrue(again.waitForExistence(timeout: 60))
        XCTAssertTrue(words.exists)
        again.tap()
        XCTAssertTrue(words.waitForNonExistence(timeout: 20))
        let toGo = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '6 to go'")).firstMatch
        XCTAssertTrue(toGo.waitForExistence(timeout: 20))
    }

    /// Over a page that says it too, a flow has only the toast to say it.
    @MainActor func testAFlowSaysThatTheFirstLoadFailed() {
        let app = open("default", "-first-load", "fail", "-route", "/trackers/new")
        // The toast says "Error" before them.
        let words = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH 'Couldn’t read your trackers from your account. Anything you change is kept on this device.'")).firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 60))
        app.buttons["Try again"].firstMatch.tap()
        XCTAssertTrue(words.waitForNonExistence(timeout: 20))
    }

    /// An address with no page says so, and leads to Home.
    @MainActor func testAnAddressNothingLivesAt() throws {
        for size in ["AccessibilityXXXL", "L"] {
            let app = open("default", "-route", "/nowhere", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)")
            XCTAssertTrue(app.staticTexts["Nothing lives at this address"].waitForExistence(timeout: 60), size)
            try assertFits(app, "/nowhere, \(size)")
            try auditThemes(app, "/nowhere, \(size)")
            let home = app.buttons["Go to Home"].firstMatch
            scroll(app, to: home)
            home.tap()
            XCTAssertTrue(app.staticTexts["Good evening"].waitForExistence(timeout: 10), size)
        }
    }

    /// Turned, an iPad keeps the page, its way back and the sidebar.
    @MainActor func testAnIPadTurnedKeepsItsPage() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
        let app = open("default", "-route", "/settings/invites")
        let link = app.staticTexts["Your link"]
        XCTAssertTrue(link.waitForExistence(timeout: 60))
        defer { XCUIDevice.shared.orientation = .portrait }
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = orientation
            let isWide = NSPredicate { _, _ in (app.frame.width > app.frame.height) == (orientation == .landscapeLeft) }
            wait(for: [XCTNSPredicateExpectation(predicate: isWide, object: nil)], timeout: 20)
            XCTAssertTrue(link.isHittable, "\(orientation.rawValue)")
            XCTAssertTrue(place("You", in: app).isSelected && place("Home", in: app).isHittable, "\(orientation.rawValue)")
        }
        back(app)
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 10))
    }

    @MainActor func testTheFramePassesTheSystemsAudit() throws {
        for route in ["/", "/settings/blocked", "/settings/invites", "/trackers/new"] {
            let app = open("legacy-extra", "-route", route)
            XCTAssertTrue(app.staticTexts.firstMatch.waitForExistence(timeout: 60))
            try auditPage(app, route)
        }
    }
}
