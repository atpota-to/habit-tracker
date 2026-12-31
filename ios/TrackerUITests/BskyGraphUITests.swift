// Your Bluesky follows and blocks, counted here (docs/ios/port/
// 27-bluesky-graph.md §4), as a finger meets them: the switches in Settings and
// in first run, and undoing one that Bluesky still has. The rules and the words
// are BskyGraphTests', the store's part BskyGraphStoreTests'.
//
// The sample account follows Priya and Ben only there, and blocks Tomas; one
// more of each isn't here.

import XCTest

nonisolated final class BskyGraphUITests: XCTestCase {
    private static let size = "-UIPreferredContentSizeCategoryName"
    private static let row = "Bluesky follows and blocks", follow = "Follow who you follow there", block = "Block who you block there"

    /// A page of the account that counts both, or first run's profile step.
    @MainActor private func open(_ route: String?, _ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // At a size of its own: a shared simulator keeps the last one it was given.
        app.launchArguments = ["-social", "-fixture"] + (route.map { ["bluesky", "-route", $0] } ?? ["first-run,bluesky", "-first-run", "you"])
            + (arguments.contains(Self.size) ? [] : [Self.size, "UICTContentSizeCategoryL"]) + arguments
        app.launch()
        return app
    }

    @MainActor private func says(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    @MainActor private func box(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    /// Each switch applies as it is pressed, and what it counts comes and goes
    /// with it: the row, Blocked accounts, and whom you follow.
    @MainActor func testEachSwitchAppliesAtOnce() {
        let app = open("/settings")
        let row = app.buttons[Self.row].firstMatch, blocked = app.buttons["Blocked accounts"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        XCTAssertTrue(row.wait(for: \.valueText, toEqual: "On", timeout: 20), row.valueText)
        XCTAssertTrue(blocked.wait(for: \.valueText, toEqual: "3", timeout: 20), blocked.valueText)

        row.tap()
        let follow = box(Self.follow, in: app), block = box(Self.block, in: app)
        XCTAssertTrue(says("3 accounts, 2 here so far", in: app).waitForExistence(timeout: 20))
        XCTAssertTrue(says("2 accounts, 1 here so far", in: app).exists)
        XCTAssertEqual([follow, block].map(\.valueText), ["1", "1"])
        let told = "A change on Bluesky shows here too. A change here stays here."
        XCTAssertTrue(says("\(told) People you follow who are here are told, as with any follow.", in: app).exists)
        XCTAssertTrue(says("Your settings are public, and they list anyone you unfollow or unblock only here.", in: app).exists)
        follow.tap()
        XCTAssertTrue(follow.wait(for: \.valueText, toEqual: "0", timeout: 10))
        XCTAssertTrue(says(told, in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(says("People you follow who are here", in: app).exists)
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(row.wait(for: \.valueText, toEqual: "Blocks", timeout: 10), row.valueText)

        if UIDevice.current.userInterfaceIdiom == .pad {
            // Priya was followed there alone, so she is somebody to suggest again.
            app.buttons["Friends"].firstMatch.tap()
            XCTAssertTrue(app.buttons["Follow Priya Nair"].firstMatch.waitForExistence(timeout: 30))
            app.buttons["You"].firstMatch.tap()
        } else {
            // A phone suggests nobody (13 §2.11). Her and Ben, You no longer counts.
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(says("3 following", in: app).waitForExistence(timeout: 20))
            app.buttons["All settings"].firstMatch.tap()
        }
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        XCTAssertTrue(block.waitForExistence(timeout: 20))
        block.tap()
        XCTAssertTrue(block.wait(for: \.valueText, toEqual: "0", timeout: 10))
        XCTAssertFalse(says(told, in: app).exists, "with neither on nothing carries over")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(row.wait(for: \.valueText, toEqual: "Off", timeout: 10), row.valueText)
        XCTAssertTrue(blocked.wait(for: \.valueText, toEqual: "2", timeout: 10), blocked.valueText)
    }

    /// Unfollow and Unblock say that Bluesky still has it, and Undo takes them
    /// back.
    @MainActor func testUndoingOneThatBlueskyHas() {
        var app = open("person:Priya")
        let following = app.buttons["Following Priya Nair. Unfollow"].firstMatch
        XCTAssertTrue(following.waitForExistence(timeout: 60))
        following.tap()
        XCTAssertTrue(says("Unfollowed Priya Nair here. You still follow them on Bluesky.", in: app).waitForExistence(timeout: 10))
        let follow = app.buttons["Follow Priya Nair"].firstMatch
        XCTAssertTrue(follow.waitForExistence(timeout: 10))
        follow.tap()
        XCTAssertTrue(following.waitForExistence(timeout: 10))

        app = open("person:Tomas")
        let title = says("You blocked Tomas Kral", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 60))
        app.buttons["Unblock"].firstMatch.tap()
        XCTAssertTrue(says("Unblocked Tomas Kral here. You still block them on Bluesky.", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Follow Tomas Kral"].firstMatch.waitForExistence(timeout: 20))
        app.buttons["Undo"].firstMatch.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 10))
    }

    /// With no network one is still undone, and a switch still goes off.
    @MainActor func testOffline() {
        let app = open("/settings/blocked", "-offline", "told")
        let unblock = app.buttons["Unblock Tomas Kral"].firstMatch
        XCTAssertTrue(unblock.waitForExistence(timeout: 60))
        XCTAssertTrue(says("1 account you block on Bluesky isn’t here so far.", in: app).exists)
        app.goOffline()
        unblock.tap()
        XCTAssertTrue(says("Unblocked Tomas Kral here. You still block them on Bluesky.", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(unblock.waitForNonExistence(timeout: 10))
        app.buttons["Undo"].firstMatch.tap()
        XCTAssertTrue(unblock.waitForExistence(timeout: 10))

        app.buttons["Settings"].firstMatch.tap()
        let row = app.buttons[Self.row].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        XCTAssertTrue(says("You’re offline. Your Bluesky follows and blocks load when you’re back online.", in: app).waitForExistence(timeout: 20))
        XCTAssertTrue(says("2 accounts, 1 here so far", in: app).exists, "as last read")
        XCTAssertFalse(app.buttons["Try again"].exists)
        let block = box(Self.block, in: app)
        block.tap()
        XCTAssertTrue(block.wait(for: \.valueText, toEqual: "0", timeout: 10))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(row.wait(for: \.valueText, toEqual: "Follows", timeout: 10), row.valueText)
    }

    /// First run offers them on the profile step, both on, and Finish writes
    /// what is picked there.
    @MainActor func testFirstRunOffersThem() {
        let app = open(nil)
        XCTAssertTrue(says("Your Bluesky follows and blocks", in: app).waitForExistence(timeout: 60))
        let follow = box(Self.follow, in: app), block = box(Self.block, in: app)
        XCTAssertEqual([follow, block].map(\.valueText), ["1", "1"])
        for _ in 0..<4 where !block.isHittable { app.swipeUp(velocity: .slow) }
        block.tap()
        XCTAssertTrue(block.wait(for: \.valueText, toEqual: "0", timeout: 10))
        app.buttons["Next"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["When should we check in?"].waitForExistence(timeout: 20))
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(block.waitForExistence(timeout: 20))
        XCTAssertEqual([follow, block].map(\.valueText), ["1", "0"], "kept on the way back")
    }

    @MainActor func testTheyPassTheSystemsAudit() throws {
        for (words, size) in [("the usual text", "UICTContentSizeCategoryL"), ("the largest", "UICTContentSizeCategoryAccessibilityXXXL")] {
            var app = open("/settings", "-sheet", "setting:bskyGraph", Self.size, size)
            XCTAssertTrue(says("3 accounts, 2 here so far", in: app).waitForExistence(timeout: 60))
            try assertFits(app, "the sheet, \(words)")
            try auditThemes(app, "the sheet, \(words)", isSheet: true)

            app = open("/settings/blocked", Self.size, size)
            XCTAssertTrue(app.buttons["Unblock Tomas Kral"].firstMatch.waitForExistence(timeout: 60))
            try assertFits(app, "Blocked accounts, \(words)")
            try auditThemes(app, "Blocked accounts, \(words)")

            // With no field in it for a drag to begin in.
            app = open(nil, "-bsky-profile", Self.size, size)
            XCTAssertTrue(says("Your Bluesky follows and blocks", in: app).waitForExistence(timeout: 60))
            for _ in 0..<5 { app.swipeUp() }
            try assertFits(app, "the profile step, \(words)")
            try auditThemes(app, "the profile step, \(words)")
        }
    }
}

extension XCUIElement {
    fileprivate var valueText: String { value as? String ?? "" }
}
