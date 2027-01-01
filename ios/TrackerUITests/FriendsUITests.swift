// Friends, one check-in and Discover (docs/ios/port/13-screens-social-you.md
// §2), as a finger meets them. The words and the rules are FriendsPageTests',
// FriendCardTests', ThreadRowsTests', ActivityPageTests', PeopleSearchTests' and
// DiscoverPageTests'.

import XCTest

nonisolated final class FriendsUITests: XCTestCase {
    private static let size = "-UIPreferredContentSizeCategoryName"
    private static let largest = [size, "UICTContentSizeCategoryAccessibilityXXXL"]

    @MainActor private func open(_ route: String = "/friends", _ arguments: [String] = ["-social"],
                                 fixture: String = "default") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // At a size of its own: a shared simulator keeps the last one it was given.
        app.launchArguments = ["-fixture", fixture, "-route", route]
            + (arguments.contains(Self.size) ? [] : [Self.size, "UICTContentSizeCategoryL"]) + arguments
        app.launch()
        return app
    }

    @MainActor private func button(_ app: XCUIApplication, starting words: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
    }

    @MainActor private func anything(_ app: XCUIApplication, _ format: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: format)).firstMatch
    }

    @MainActor private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// The buttons of a card that stay down, a like among them, are switches here.
    @MainActor private func toggle(_ app: XCUIApplication, starting words: String) -> XCUIElement {
        app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
    }

    /// A supporter's badge is read with their name, on a card and in a reply.
    @MainActor func testASupporterIsReadAsOne() {
        var app = open()
        XCTAssertTrue(app.buttons["Mira Okafor"].firstMatch.waitForExistence(timeout: 60))
        app.buttons["All"].tap()
        let priya = app.buttons["Priya Nair · Supporter"].firstMatch
        XCTAssertTrue(priya.waitForExistence(timeout: 20), app.debugDescription)
        // A row of people to follow says what they track, and has no badge.
        let cards = app.buttons.matching(NSPredicate(format: "label == 'Priya Nair'")).allElementsBoundByAccessibilityElement
            .compactMap { try? $0.snapshot() }.filter { ($0.value as? String ?? "").isEmpty }
        XCTAssertEqual(cards.map(\.frame), [], "never without it")

        app = open("person:Priya/check-ins")
        // Every card there is hers, so its heading says when too.
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Priya Nair · Supporter · '")).firstMatch
            .waitForExistence(timeout: 60), app.debugDescription)
        let replies = app.buttons["Replies, 1"].firstMatch
        for _ in 0..<6 where !(replies.exists && replies.isHittable) { app.swipeUp() }
        replies.tap()
        let reply = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Next week, the roof.'")).firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 20))
        XCTAssertTrue(reply.label.hasPrefix("Priya Nair · Supporter"), reply.label)
    }

    /// A like goes and comes back, and a reply is left: on a phone on the
    /// check-in's page, on iPad under its card.
    @MainActor func testALikeAndAReply() {
        let app = open()
        XCTAssertTrue(app.buttons["Mira Okafor"].firstMatch.waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["Following"].isSelected)
        let like = toggle(app, starting: "Like")
        XCTAssertTrue(like.waitForExistence(timeout: 20))
        XCTAssertEqual(like.label, "Like, 3 likes")
        XCTAssertEqual(like.value as? String, "1", "yours is one of them")
        like.tap()
        XCTAssertTrue(like.wait(for: \.label, toEqual: "Like, 2 likes", timeout: 5))
        XCTAssertEqual(like.value as? String, "0")
        like.tap()
        XCTAssertTrue(like.wait(for: \.label, toEqual: "Like, 3 likes", timeout: 5))

        button(app, starting: "Replies").tap()
        let field = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == 'Reply to Mira' AND elementType IN %@", [XCUIElement.ElementType.textField, .textView].map(\.rawValue))).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        XCTAssertEqual(app.staticTexts["Mira Okafor’s check-in"].firstMatch.exists, !isPad)
        field.tap()
        field.typeText("Well run")
        app.buttons["Reply"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Well run'")).firstMatch
            .waitForExistence(timeout: 10))
    }

    /// The search finds people and lets go. A phone's opens under the title;
    /// iPad's is always there, beside it.
    @MainActor func testFindingPeople() {
        let app = open()
        let field = app.searchFields["Find people"].firstMatch
        let find = isPad ? field : app.buttons["Find people"].firstMatch
        XCTAssertTrue(find.waitForExistence(timeout: 60))
        find.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        app.typeText("mira")
        let mira = app.buttons.matching(NSPredicate(format: "label == 'Mira Okafor' AND value BEGINSWITH '@'")).firstMatch
        XCTAssertTrue(mira.waitForExistence(timeout: 20))
        app.buttons[isPad ? "Clear search" : "Cancel"].tap()
        XCTAssertTrue((isPad ? mira : field).waitForNonExistence(timeout: 5))

        if !isPad { find.tap() }
        app.typeText("mira")
        XCTAssertTrue(mira.waitForExistence(timeout: 20))
        mira.tap()
        XCTAssertTrue(app.buttons["Following Mira Okafor. Unfollow"].waitForExistence(timeout: 20))
    }

    /// The same with a hardware keyboard alone: / goes to the search, Esc lets
    /// its list go, and an arrow and Return open the person.
    @MainActor func testFindingPeopleWithTheKeyboard() {
        let app = open()
        XCTAssertTrue(app.buttons["Discover"].waitForExistence(timeout: 60))
        app.typeKey("/", modifierFlags: [])
        XCTAssertTrue(app.searchFields["Find people"].firstMatch.waitForExistence(timeout: 10))
        app.typeText("mira")
        let mira = app.buttons.matching(NSPredicate(format: "label == 'Mira Okafor' AND value BEGINSWITH '@'")).firstMatch
        XCTAssertTrue(mira.waitForExistence(timeout: 20))
        XCTAssertTrue(HardwareKey.escape.press())
        XCTAssertTrue(mira.waitForNonExistence(timeout: 5))
        app.typeText(" o")
        XCTAssertTrue(mira.waitForExistence(timeout: 20))
        XCTAssertTrue(HardwareKey.downArrow.press() && HardwareKey.enter.press())
        XCTAssertTrue(app.buttons["Following Mira Okafor. Unfollow"].waitForExistence(timeout: 20))
    }

    /// Someone's tracker becomes yours, once.
    @MainActor func testDiscover() {
        let app = open()
        XCTAssertTrue(app.buttons["Discover"].waitForExistence(timeout: 60))
        app.buttons["Discover"].tap()
        let copy = button(app, starting: "Track this too")
        XCTAssertTrue(copy.waitForExistence(timeout: 20))
        copy.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'is in your trackers'")).firstMatch
            .waitForExistence(timeout: 10))
        XCTAssertTrue(button(app, starting: "Open").waitForExistence(timeout: 5))
    }

    /// A Discover tile says only its kind; a press on it opens the rest in a
    /// sheet: what it is, whose it is, and Track this too, which makes the copy
    /// once the sheet has gone.
    @MainActor func testADiscoverTilesSheet() {
        let app = open()
        XCTAssertTrue(app.buttons["Discover"].waitForExistence(timeout: 60))
        app.buttons["Discover"].tap()
        let tile = app.buttons["Run by @jonasberg.bsky.social. See what it tracks"]
        XCTAssertTrue(tile.waitForExistence(timeout: 20))
        XCTAssertEqual(tile.valueWords, "An amount, @jonasberg.bsky.social")
        tile.tap()
        // Only the sheet has this row (Kind is the page's filter too).
        let whose = anything(app, "label == 'Whose it is'")
        XCTAssertTrue(whose.waitForExistence(timeout: 10))
        XCTAssertEqual(whose.valueWords, "@jonasberg.bsky.social")
        XCTAssertEqual(anything(app, "label == 'Kind' AND value == 'An amount'").exists, true)
        XCTAssertTrue(anything(app, "label == 'Goal'").valueWords.hasSuffix("a week"))
        // Whose it is: the sheet goes, and their profile opens.
        whose.tap()
        XCTAssertTrue(app.staticTexts["Jonas Berg"].firstMatch.waitForExistence(timeout: 30))
        XCTAssertFalse(whose.exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Track this too, from the sheet: the copy is made and said on the page.
        XCTAssertTrue(tile.waitForExistence(timeout: 20))
        tile.tap()
        let copy = app.buttons["Track this too"]
        XCTAssertTrue(copy.waitForExistence(timeout: 10))
        copy.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'is in your trackers'")).firstMatch
            .waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Tracking it. Open your copy of Run by @jonasberg.bsky.social"].waitForExistence(timeout: 10))
        XCTAssertFalse(whose.exists, "the sheet has gone")

        // Once you have your copy, the sheet leads to it.
        tile.tap()
        let tracking = app.buttons["Tracking it. Open your copy of Run"]
        XCTAssertTrue(tracking.waitForExistence(timeout: 10))
        XCTAssertFalse(copy.exists, "never a second copy")
        tracking.tap()
        XCTAssertTrue(app.buttons["Edit Run"].waitForExistence(timeout: 30), "a tracker of yours")
    }

    /// With no challenge and no group there is one to start.
    @MainActor func testNothingTogetherYet() throws {
        try XCTSkipIf(isPad, "an iPad says it in the column beside the feed")
        let app = open(fixture: "no-trackers")
        let start = button(app, starting: "Start a challenge")
        XCTAssertTrue(start.waitForExistence(timeout: 60))
        XCTAssertEqual(start.valueWords, "Run it with friends, in public or in a private group")
        start.tap()
        XCTAssertTrue(app.buttons["Cancel starting something together"].firstMatch.waitForExistence(timeout: 20))
    }

    /// An AppView that has never answered is coming online, not empty.
    @MainActor func testWithoutTheAppView() {
        let app = open("/friends", [])
        XCTAssertTrue(app.staticTexts["Friends’ check-ins are coming online"].waitForExistence(timeout: 60))
        app.buttons["Discover"].tap()
        XCTAssertTrue(app.staticTexts["Discover is coming online"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.searchFields["Search public trackers"].exists)
    }

    @MainActor func testItPassesTheSystemsAudit() throws {
        var app = open("/friends", ["-social", "-spaces"])
        XCTAssertTrue(app.buttons["Mira Okafor"].firstMatch.waitForExistence(timeout: 60))
        // On an iPad the groups stand beside the feed, after it.
        let groups = ["Groups and challenges", "See all groups and challenges", "Group · 2 days left, Crew 400 km"]
        // The list, its heading, and only then the first card.
        let feed = ["Check-ins", "Check-ins", "Mira Okafor", "Evening check-in · 20:12", "More: report or block Mira Okafor",
                    "Run 8.4 km", "On Run Canal loop", "Like, 3 likes", "Replies, 1", "Sam Lee"]
        try assertReads(app, ["Friends"] + (isPad ? feed : ["Following"] + groups + feed), "Friends")
        try auditThemes(app, "Friends")

        app = open("/friends", [])
        XCTAssertTrue(app.staticTexts["Friends’ check-ins are coming online"].firstMatch.waitForExistence(timeout: 60))
        try auditThemes(app, "Friends, coming online")

        app = open("activity:Mira/Run")
        XCTAssertTrue(app.textFields["Reply to Mira"].waitForExistence(timeout: 60))
        try assertReads(app, ["Mira Okafor’s check-in", "Mira Okafor", "Run · 20:06", "More: report or block Mira Okafor", "Run 8.4 km",
                              "Like, 3 likes", "Sam Lee Dry at last", "More: Sam Lee’s reply", "Reply to Mira", "Reply"], "a check-in")
        try auditThemes(app, "a check-in")
    }

    /// Nothing is cut or past the side at the largest text, and it is all read:
    /// the top of Friends, a check-in down its feed, and one's own page.
    @MainActor func testTheLargestText() throws {
        var app = open("/friends", ["-social", "-spaces"] + Self.largest)
        XCTAssertTrue(app.buttons["Discover"].waitForExistence(timeout: 60))
        try assertFits(app, "Friends")
        try auditPage(app, "Friends")
        scroll(app, to: app.buttons["More: report or block Mira Okafor"].firstMatch)
        try assertFits(app, "Friends, further down")
        try auditPage(app, "Friends, further down")

        app = open("activity:Mira/Run", ["-social", "-spaces"] + Self.largest)
        XCTAssertTrue(app.buttons["More: Sam Lee’s reply"].firstMatch.waitForExistence(timeout: 60))
        try assertFits(app, "a check-in")
        try auditPage(app, "a check-in")
    }
}
