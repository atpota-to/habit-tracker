// The pages a shared link opens for somebody who isn't signed in
// (docs/ios/port/11-screens-home-checkin.md §2.15, 12-screens-trackers.md §9.4,
// 13-screens-social-you.md §1.5), as a finger meets them: what is there to read,
// nothing that writes, and the way in and back. Which address is public is
// GatePhaseTests', and the visitor's stack AppRouterTests'.

import XCTest

nonisolated final class PublicPagesUITests: XCTestCase {
    @MainActor private func open(_ route: String, _ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // A simulator keeps the text size it was last given.
        let size = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launchArguments = ["-fixture", "signed-out", "-social", "-route", route] + size + arguments
        app.launch()
        return app
    }

    @MainActor private func anything(_ app: XCUIApplication, _ format: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: format)).firstMatch
    }

    @MainActor private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// The way in is there, the app's places are not, and no button writes.
    @MainActor private func readsOnly(_ app: XCUIApplication, _ page: String) {
        XCTAssertTrue(app.buttons["Create an account"].exists && app.buttons["Sign in"].exists, "\(page): the way in")
        XCTAssertEqual(app.tabBars.count, 0, "\(page): none of the places is a visitor's")
        let writes = ["Follow", "Unfollow", "Like", "Reply", "Send", "Track this too", "Join", "Invite", "Log", "Add a note", "Report", "Block"]
        for word in writes {
            // "Followers" and "Following" are pages to read.
            let found = app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", word, word + " ")).allElementsBoundByIndex
            XCTAssertTrue(found.isEmpty, "\(page): \(found.map(\.label))")
        }
        XCTAssertEqual(app.textFields.count + app.textViews.count, 0, "\(page): nothing to write in")
    }

    @MainActor func testAProfile() throws {
        let app = open("person:Mira")
        let name = app.staticTexts["Mira Okafor"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 90))
        XCTAssertTrue(anything(app, "label BEGINSWITH '32.1' OR label CONTAINS 'Run, 32.1'").waitForExistence(timeout: 30))
        readsOnly(app, "Trackers")
        XCTAssertTrue(app.buttons["Share profile"].exists)

        // A tile's sheet reads too, with nothing to copy it into.
        app.buttons["Run. See what it tracks"].tap()
        let kind = anything(app, "label == 'Kind' AND value == 'An amount'")
        XCTAssertTrue(kind.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Track this too"].exists || anything(app, "label CONTAINS 'your own copy'").exists)
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(kind.waitForNonExistence(timeout: 20))

        app.buttons["More for Mira Okafor: open on Bluesky"].tap()
        let bluesky = app.buttons["Open on Bluesky"]
        XCTAssertTrue(bluesky.waitForExistence(timeout: 20))
        readsOnly(app, "More")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).tap()
        XCTAssertTrue(bluesky.waitForNonExistence(timeout: 20))

        app.buttons["Check-ins"].tap()
        XCTAssertTrue(anything(app, "label == '4 likes'").waitForExistence(timeout: 30), "a figure to read")
        readsOnly(app, "Check-ins")
        try assertReads(app, ["4 likes", "Replies, 2"], "Check-ins")
        app.buttons["Badges"].tap()
        XCTAssertTrue(anything(app, "label == 'The badge they wear'").waitForExistence(timeout: 30))
        readsOnly(app, "Badges")

        anything(app, "label MATCHES '[0-9]+ followers'").tap()
        let ana = app.buttons["Ana Ruiz"]
        XCTAssertTrue(ana.waitForExistence(timeout: 30))
        readsOnly(app, "Followers")
        // A swipe bares nothing: it is a press like any other, and leaves no row open.
        ana.swipeLeft()
        XCTAssertFalse(app.buttons["Follow"].exists, "nor under a swipe")
        let theirs = app.buttons["More for Ana Ruiz: open on Bluesky"]
        if !theirs.waitForExistence(timeout: 10) { ana.tap() }
        XCTAssertTrue(theirs.waitForExistence(timeout: 30))
        readsOnly(app, "Somebody on it")
    }

    /// Back from the first page of a link is its owner's profile, and from there
    /// the landing's words say what the app is.
    @MainActor func testACheckIn() {
        let app = open("activity:Mira")
        XCTAssertTrue(app.staticTexts["Mira Okafor’s check-in"].waitForExistence(timeout: 90))
        XCTAssertTrue(anything(app, "label == '4 likes'").waitForExistence(timeout: 30))
        XCTAssertTrue(anything(app, "label CONTAINS 'Dry at last.'").waitForExistence(timeout: 30))
        readsOnly(app, "A check-in")

        app.navigationBars.buttons["Profile"].tap()
        XCTAssertTrue(app.buttons["Share profile"].waitForExistence(timeout: 30))
        let landing = app.buttons["What is Ethogram?"]
        if isPad {
            XCTAssertFalse(landing.exists, "the brand over the page goes there")
            app.buttons["Ethogram"].tap()
        } else {
            landing.tap()
        }
        XCTAssertTrue(app.staticTexts["Track anything in your life, alone or with friends."].waitForExistence(timeout: 30))
        app.navigationBars.buttons["Profile"].tap()
        XCTAssertTrue(app.buttons["Share profile"].waitForExistence(timeout: 30))
    }

    /// The page and its history are one page, whoever's the tracker is.
    @MainActor func testATracker() {
        for route in ["detail:Mira/Run", "history:Mira/Run"] {
            let app = open(route)
            XCTAssertTrue(anything(app, "label CONTAINS 'Mira Okafor’s tracker'").waitForExistence(timeout: 90), route)
            let whose = anything(app, "label == 'Whose it is'")
            XCTAssertTrue(whose.waitForExistence(timeout: 30))
            readsOnly(app, route)
            XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More'")).count, 0, "\(route): no report, no block")
            XCTAssertFalse(anything(app, "label CONTAINS 'your own copy' OR label BEGINSWITH 'Tracking it'").exists, "\(route): nothing to copy it into")

            app.navigationBars.buttons["Profile"].tap()
            XCTAssertTrue(app.buttons["Share profile"].waitForExistence(timeout: 30), "opened by its link, its owner is under it")
        }
        let app = open("detail:Mira/Run")
        let whose = anything(app, "label == 'Whose it is'")
        XCTAssertTrue(whose.waitForExistence(timeout: 90))
        whose.tap()
        XCTAssertTrue(app.buttons["Share profile"].waitForExistence(timeout: 30))
        readsOnly(app, "Whose it is")
    }

    /// The standings and the notes are there to read, and the people in it lead
    /// to their profiles. One that can't be shown has one way on.
    @MainActor func testAChallenge() {
        var app = open("challenge:Autumn kilometres")
        XCTAssertTrue(app.staticTexts["Standings"].firstMatch.waitForExistence(timeout: 90))
        let jonas = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Jonas Berg'")).firstMatch
        XCTAssertTrue(jonas.waitForExistence(timeout: 30))
        readsOnly(app, "Its standings")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More' OR label BEGINSWITH 'Share'")).count, 0)
        // With nothing to put in it, an iPad's bar would be a gap over the page.
        if isPad { XCTAssertEqual(app.navigationBars.count, 0) }
        jonas.tap()
        XCTAssertTrue(app.buttons["Share profile"].waitForExistence(timeout: 30))
        readsOnly(app, "Somebody in it")

        app = open("challenge:100 km in November")
        XCTAssertTrue(anything(app, "label CONTAINS 'Canal loop on the 1st, anyone?'").waitForExistence(timeout: 90))
        readsOnly(app, "Its notes")
        XCTAssertFalse(anything(app, "label CONTAINS 'Join it to add a note.'").exists)

        // Gone: the way on is in the card on iPad, and in the bar on a phone.
        app = open("/challenge/did:plc:preview7friend7ana/3knone")
        XCTAssertTrue(anything(app, "label == 'This challenge is gone'").waitForExistence(timeout: 90))
        let way = app.buttons.matching(NSPredicate(format: "label == 'What is Ethogram?'"))
        XCTAssertTrue(way.firstMatch.waitForExistence(timeout: 90))
        XCTAssertEqual(way.count, 1)
        readsOnly(app, "One that isn't there")
        way.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Track anything in your life, alone or with friends."].waitForExistence(timeout: 30))
    }

    /// The page the way in was pressed on is where it comes back to, on the tab
    /// it had, with what an account may do.
    @MainActor func testSigningInComesBackToThePage() {
        let app = open("person:Mira")
        XCTAssertTrue(app.buttons["Badges"].waitForExistence(timeout: 90))
        app.buttons["Badges"].tap()
        XCTAssertTrue(anything(app, "label == 'The badge they wear'").waitForExistence(timeout: 30))
        app.buttons["Sign in"].tap()
        let field = app.textFields["Your handle"]
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        field.tap()
        field.typeText("alexrivera.bsky.social\n")
        XCTAssertTrue(app.staticTexts["Is this you?"].waitForExistence(timeout: 30))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Continue'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Following Mira Okafor. Unfollow"].waitForExistence(timeout: 90))
        XCTAssertTrue(app.buttons["Badges"].isSelected)
    }

    /// A handle nobody has: no profile to go back to, and one way on.
    @MainActor func testALinkThatNamesNobody() {
        for record in ["entry", "number"] {
            let app = open("/profile/nobody.at.all.test/app.ethogram.\(record)/3kabc")
            let way = app.buttons.matching(NSPredicate(format: "label == 'What is Ethogram?'"))
            XCTAssertTrue(way.firstMatch.waitForExistence(timeout: 90))
            XCTAssertEqual(way.count, 1, record)
            XCTAssertFalse(app.navigationBars.buttons["Profile"].exists, "the profile under it would be nobody’s")
            XCTAssertFalse(app.buttons["All trackers"].exists)
            readsOnly(app, record)
            way.firstMatch.tap()
            XCTAssertTrue(app.staticTexts["Track anything in your life, alone or with friends."].waitForExistence(timeout: 30))
        }
    }

    /// The bar's words are white over the page's colour, so the colour stays
    /// behind them while the head goes under: the system's own edge is pale.
    @MainActor func testTheBarKeepsTheColourBehindItsWords() throws {
        try XCTSkipIf(isPad, "a page's colour is a card on an iPad")
        let app = open("challenge:Autumn kilometres", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
        let words = app.buttons["What is Ethogram?"]
        XCTAssertTrue(words.waitForExistence(timeout: 90) && app.staticTexts["Standings"].waitForExistence(timeout: 30))
        let beside = CGPoint(x: words.frame.minX - 6, y: words.frame.midY)
        let atRest = try colour(at: beside)
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -130)), withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertEqual(try colour(at: beside), atRest)
        app.swipeUp()
        app.swipeUp()
        XCTAssertNotEqual(try colour(at: beside), atRest, "and gives way to the page")
    }

    /// The red, green and blue of a point of the screen, to the nearest 16.
    @MainActor private func colour(at point: CGPoint) throws -> [Int] {
        let screen = XCUIScreen.main.screenshot().image
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let size = screen.size
        context.draw(try XCTUnwrap(screen.cgImage), in: CGRect(x: -point.x, y: point.y - size.height + 1, width: size.width, height: size.height))
        return pixel.prefix(3).map { (Int($0) + 8) / 16 }
    }

    @MainActor func testTheyPassTheSystemsAudit() throws {
        for (route, here) in [("person:Mira", "Mira Okafor"), ("activity:Mira", "Mira Okafor’s check-in"), ("detail:Mira/Run", "Run"), ("challenge:Autumn kilometres", "Standings")] {
            let app = open(route)
            XCTAssertTrue(app.staticTexts[here].firstMatch.waitForExistence(timeout: 90))
            try auditThemes(app, route)
        }
    }
}
