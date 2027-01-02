// Someone else's tracker (docs/ios/port/12-screens-trackers.md §9), as a finger
// meets it. The words and the rules are RemoteTrackerPageTests' and
// RemoteTrackerModelTests'.

import XCTest

nonisolated final class RemoteTrackerTests: XCTestCase {
    @MainActor private func open(_ route: String, _ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "metrics", "-social", "-route", route] + arguments
        app.launch()
        return app
    }

    @MainActor private func anything(_ app: XCUIApplication, _ format: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: format)).firstMatch
    }

    /// Out of a tracker of yours, whose page has no tab bar on an iPhone, and
    /// to Friends by the tab bar or the iPad's sidebar.
    @MainActor private func backToFriends(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let place = UIDevice.current.userInterfaceIdiom == .pad ? app.buttons["Friends"].firstMatch : app.tabBars.buttons["Friends"]
        XCTAssertTrue(place.waitForExistence(timeout: 20))
        place.tap()
    }

    /// From a menu, which lets a press go by while it is still opening.
    @MainActor private func choose(_ app: XCUIApplication, _ menu: XCUIElement, _ name: String) {
        menu.tap()
        let item = app.buttons[name]
        XCTAssertTrue(item.waitForExistence(timeout: 20))
        item.tap()
        if !item.waitForNonExistence(timeout: 5) { item.tap() }
    }

    @MainActor private func keep(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Your own copy: its page opens, and theirs has the way to it from then on.
    @MainActor func testTrackThisToo() {
        let app = open("detail:Mira/Run")
        let track = app.buttons["Track this too"]
        XCTAssertTrue(track.waitForExistence(timeout: 90))
        XCTAssertTrue(anything(app, "label == 'This month' AND value CONTAINS 'km'").waitForExistence(timeout: 30), "a figure from their entries")
        keep(app, "theirs")
        track.tap()
        // The toast first: it goes by itself.
        XCTAssertTrue(anything(app, "label CONTAINS 'Run is in your trackers now.'").waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["Edit Run"].waitForExistence(timeout: 30), "a tracker of yours")
        // Yours is in Trackers; theirs is still where it was.
        backToFriends(app)
        let tracking = app.buttons["Tracking it. Open your copy of Run"]
        XCTAssertTrue(tracking.waitForExistence(timeout: 30))
        XCTAssertFalse(track.exists, "never a second copy")
        keep(app, "tracking it")
        tracking.tap()
        XCTAssertTrue(app.buttons["Edit Run"].waitForExistence(timeout: 30))
        backToFriends(app)
        XCTAssertTrue(tracking.waitForExistence(timeout: 30))

        anything(app, "label == 'Whose it is'").tap()
        XCTAssertTrue(app.staticTexts["Mira Okafor"].firstMatch.waitForExistence(timeout: 30))
    }

    /// Report it, and block whoever it belongs to: then nothing of theirs shows.
    @MainActor func testMore() {
        let app = open("detail:Mira/Run")
        let more = app.buttons["More: report Run or block Mira Okafor"]
        XCTAssertTrue(more.waitForExistence(timeout: 90))
        choose(app, more, "Report this tracker")
        XCTAssertTrue(app.buttons["Send report"].waitForExistence(timeout: 20))
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Send report"].waitForNonExistence(timeout: 20))

        choose(app, more, "Block Mira Okafor")
        XCTAssertTrue(anything(app, "label == 'Block Mira Okafor?'").waitForExistence(timeout: 20))
        app.buttons["Block"].tap()
        XCTAssertTrue(anything(app, "label == 'You blocked Mira Okafor'").waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Track this too"].exists || more.exists)
        keep(app, "blocked")
        app.buttons["Unblock"].tap()
        XCTAssertTrue(app.buttons["Track this too"].waitForExistence(timeout: 20))
    }

    /// In a group's space: who can see it is the group, whose page it opens.
    @MainActor func testOneInASpace() {
        let app = open("space:Rowan/Crew km", "-spaces")
        let who = anything(app, "label == 'Who can see it'")
        XCTAssertTrue(who.waitForExistence(timeout: 90))
        XCTAssertTrue(anything(app, "label BEGINSWITH 'Only the circle’s members can ask for it. '").exists)
        XCTAssertTrue(app.staticTexts["Track this too makes your own copy in this circle: the same setup, none of their entries."].exists)
        keep(app, "in a space")
        who.tap()
        XCTAssertTrue(app.staticTexts["Morning run crew"].firstMatch.waitForExistence(timeout: 30))
    }

    @MainActor func testItPassesTheSystemsAudit() throws {
        for (route, arguments, here) in [("detail:Mira/Run", [], "Track this too"), ("detail:Mira/Run", ["-pds", "error"], "Try again")] {
            continueAfterFailure = false
            let app = XCUIApplication()
            app.launchArguments = ["-fixture", "metrics", "-social", "-route", route] + arguments
            app.launch()
            XCTAssertTrue(app.buttons[here].firstMatch.waitForExistence(timeout: 90))
            keep(app, here)
            try auditThemes(app, here)
        }
    }
}
