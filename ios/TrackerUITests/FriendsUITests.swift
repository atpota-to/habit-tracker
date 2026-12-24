// Friends, one check-in and Discover (docs/ios/port/13-screens-social-you.md
// §2), as a finger meets them. The words and the rules are FriendsPageTests',
// FriendCardTests', ThreadRowsTests', ActivityPageTests', PeopleSearchTests' and
// DiscoverPageTests'.

import XCTest

nonisolated final class FriendsUITests: XCTestCase {
    @MainActor private func open(_ route: String = "/friends", _ arguments: [String] = ["-social"]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-route", route] + arguments
        app.launch()
        return app
    }

    @MainActor private func button(_ app: XCUIApplication, starting words: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
    }

    @MainActor private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// The buttons of a card that stay down, a like among them, are switches here.
    @MainActor private func toggle(_ app: XCUIApplication, starting words: String) -> XCUIElement {
        app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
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

    /// An AppView that has never answered is coming online, not empty.
    @MainActor func testWithoutTheAppView() {
        let app = open("/friends", [])
        XCTAssertTrue(app.staticTexts["Friends’ check-ins are coming online"].waitForExistence(timeout: 60))
        app.buttons["Discover"].tap()
        XCTAssertTrue(app.staticTexts["Discover is coming online"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.searchFields["Search public trackers"].exists)
    }

    @MainActor func testItPassesTheSystemsAudit() throws {
        for arguments in [["-social"], []] {
            let app = open("/friends", arguments)
            let here = arguments.isEmpty ? app.staticTexts["Friends’ check-ins are coming online"] : app.buttons["Mira Okafor"]
            XCTAssertTrue(here.firstMatch.waitForExistence(timeout: 60))
            try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) { issue in
                XCTContext.runActivity(named: "\(arguments): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                return issue.element?.elementType == .tabBar
            }
        }
    }
}
