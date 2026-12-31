// Groups and challenges, a group's page, New group and the leaderboard (docs/
// ios/port/13-screens-social-you.md §6 and §9), as a finger meets them. The
// words and the rules are GroupPageTests', NewGroupStateTests',
// GroupPageModelTests', NewGroupModelTests', PeoplePickerModelTests' and
// LeaderboardWordsTests'. Atmosphere Groups have tests of their own
// (`AtGroupsUITests`).

import XCTest

nonisolated final class GroupsUITests: XCTestCase {
    private static let size = "-UIPreferredContentSizeCategoryName"
    private static let crew = "/friends/groups?group=at:space/did:plc:preview7harness7fixturez/app.ethogram.group/3mvs7x7u722k2"

    @MainActor private func open(_ route: String, _ arguments: [String] = ["-social", "-spaces"]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // At a size of its own: a shared simulator keeps the last one it was given.
        app.launchArguments = ["-fixture", "default", "-route", route]
            + (arguments.contains(Self.size) ? [] : [Self.size, "UICTContentSizeCategoryL"]) + arguments
        app.launch()
        return app
    }

    /// An iPad has its places in the sidebar, and no tab bar on any page.
    @MainActor private func hasTabBar(_ app: XCUIApplication, _ expected: Bool) -> Bool {
        let bar = app.tabBars.firstMatch
        guard expected, UIDevice.current.userInterfaceIdiom == .phone else { return !bar.exists }
        return bar.waitForExistence(timeout: 5)
    }

    @MainActor private func says(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    /// From the list to a group: someone is added, someone taken out, and the
    /// question before that can be kept from.
    @MainActor func testAGroup() {
        let app = open("/friends/groups")
        let crew = app.buttons["Morning run crew"].firstMatch
        XCTAssertTrue(crew.waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["Autumn kilometres"].firstMatch.exists)
        XCTAssertTrue(app.buttons["Start something together"].exists)
        XCTAssertTrue(hasTabBar(app, false), "its own foot is in the tab bar's place")
        crew.tap()

        let add = app.buttons["Add people"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        XCTAssertTrue(hasTabBar(app, true))
        XCTAssertTrue(says(app, "103 km together").waitForExistence(timeout: 20))
        add.tap()
        let field = app.searchFields["Who to add"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Add them"].isEnabled)
        field.tap()
        field.typeText("mira")
        let mira = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add ' AND label CONTAINS 'Mira'")).firstMatch
        XCTAssertTrue(mira.waitForExistence(timeout: 20))
        // Letters typed by a test put the keyboard away, and the first touch
        // after brings it back: the sheet moves from under the finger.
        let addThem = app.buttons["Add them"].firstMatch
        for _ in 0..<3 where !addThem.isEnabled {
            mira.tap()
            _ = addThem.wait(for: \.isEnabled, toEqual: true, timeout: 3)
        }
        XCTAssertTrue(addThem.isEnabled)
        app.buttons["Add them"].tap()
        XCTAssertTrue(says(app, "is in Morning run crew now").waitForExistence(timeout: 20))

        let more = app.buttons["More for Rowan"].firstMatch, remove = app.buttons["Remove from group"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        XCTAssertTrue(remove.waitForExistence(timeout: 10))
        remove.tap()
        let title = app.staticTexts["Remove Rowan from Morning run crew?"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        app.buttons["Keep them"].firstMatch.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))
        more.tap()
        XCTAssertTrue(remove.waitForExistence(timeout: 10))
        remove.tap()
        let go = app.buttons["Remove"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 10))
        go.tap()
        XCTAssertTrue(more.waitForNonExistence(timeout: 20))
    }

    /// Its owner deletes it, once asked, with what they kept in it.
    @MainActor func testAGroupIsDeleted() {
        let app = open(Self.crew)
        let delete = app.buttons["Delete the group"].firstMatch, question = app.staticTexts["Delete Morning run crew?"].firstMatch
        XCTAssertTrue(says(app, "103 km together").waitForExistence(timeout: 60))
        for answer in ["Keep it", "Delete it and 1 tracker"] {
            scroll(app, to: delete)
            delete.tap()
            XCTAssertTrue(question.waitForExistence(timeout: 10), answer)
            app.buttons[answer].tap()
            XCTAssertTrue(question.waitForNonExistence(timeout: 20), answer)
        }
        XCTAssertTrue(says(app, "Morning run crew is deleted.").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Autumn kilometres"].firstMatch.waitForExistence(timeout: 20), "the list of groups")
        XCTAssertFalse(app.buttons["Morning run crew"].exists)
    }

    /// In a group someone else made nothing is yours to change. Who is in it is
    /// read from the list it publishes, and one that publishes none says so.
    @MainActor func testAGroupYouAreIn() throws {
        for (state, people) in [("member", true), ("member-closed", false)] {
            let app = open("/friends/groups", ["-social", "-spaces", state])
            let crew = app.buttons["Morning run crew"].firstMatch
            XCTAssertTrue(crew.waitForExistence(timeout: 60), state)
            crew.tap()
            XCTAssertTrue(says(app, "103 km together").waitForExistence(timeout: 20), state)
            let line = app.staticTexts["Only the group’s owner can add or remove people."].firstMatch
            scroll(app, to: line)
            XCTAssertEqual(app.staticTexts["Only the group’s owner can see who’s in it."].exists, !people, state)
            try assertReads(app, ["Private group" + (people ? " · 3 members" : ""), "Morning run crew", "Crew 400 km", "Members"]
                            + (people ? ["You", "Rowan", "Owner", "Imani"] : []) + ["Only the group’s owner can add or remove people."], state)
            for theirs in ["Add people", "Delete the group", "Start one in this group", "More for Imani"] {
                XCTAssertFalse(app.buttons[theirs].exists, "\(state): \(theirs)")
            }
            try auditThemes(app, state)
        }
    }

    /// Someone is found, a name is asked for, then the group is made and its
    /// page opens.
    @MainActor func testANewGroup() {
        let app = open("/friends/groups/new-group")
        let create = app.buttons["Create the group"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 60))
        // Return in the search adds the top match and never makes the group.
        let people = app.searchFields["Who’s in it"].firstMatch
        people.tap()
        people.typeText("mira")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add ' AND label CONTAINS 'Mira'")).firstMatch
            .waitForExistence(timeout: 20))
        people.typeText("\n")
        XCTAssertTrue(app.buttons["Remove Mira Okafor"].waitForExistence(timeout: 10))
        XCTAssertFalse(says(app, "Give the group a name.").exists)
        create.tap()
        XCTAssertTrue(says(app, "Give the group a name.").waitForExistence(timeout: 5))
        let name = app.textFields["Name"].firstMatch
        name.tap()
        name.typeText("Sunday swims")
        // Leaving asks, and staying loses nothing typed.
        app.buttons["Cancel the new group"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Leave without making Sunday swims?"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Keep going"].tap()
        XCTAssertTrue(app.buttons["Keep going"].waitForNonExistence(timeout: 10))
        // The bar's keyboard is over it on a phone.
        app.buttons["Create Sunday swims"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Sunday swims"].firstMatch.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["Start one in this group"].firstMatch.waitForExistence(timeout: 20))
    }

    /// The board, one nobody has filled yet, and one that didn't answer.
    @MainActor func testTheLeaderboard() {
        var app = open("/leaderboard")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH '1st, '")).firstMatch
            .waitForExistence(timeout: 60))
        app = open("/leaderboard", ["-spaces"])
        XCTAssertTrue(app.staticTexts["The leaderboard comes online soon"].waitForExistence(timeout: 60))
        XCTAssertTrue(says(app, "Level 8").exists)
    }

    @MainActor func testTheyPassTheSystemsAudit() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let pages: [(route: String, here: String, reads: [String])] = [
            ("/friends/groups", "Your challenges",
             ["Groups and challenges", "Your challenges", "Autumn kilometres", "Read every day", "Private groups", "New group, Private groups",
              "Morning run crew", "Only members can open a group."]),
            (Self.crew, "103 km together",
             ["Private group · 3 members", "Morning run crew", "Challenges", "Crew 400 km", "Rank 1, Rowan", "Rank 2, You", "Rank 3, Imani",
              "103 km together", "Members", "You", "Rowan", "More for Rowan", "Imani", "Add people", "Delete the group"]),
            ("/friends/groups/new-group", "Make a private group",
             ["Make a private group", "Name", "Who’s in it", "Create the group"] + (isPad ? ["How it will look"] : [])),
            ("/leaderboard", "1st, Jonas Berg", ["Leaderboard", "1st, Jonas Berg", "2nd, Mira Okafor", "Show more"]),
        ]
        for page in pages {
            let app = open(page.route)
            XCTAssertTrue(says(app, page.here).waitForExistence(timeout: 60), page.route)
            try assertReads(app, page.reads, page.route)
            try auditThemes(app, page.route)
        }
    }

    /// Nothing is cut or past the side at the largest text, and it is all read.
    @MainActor func testTheLargestText() throws {
        for (route, here) in [("/friends/groups", "Your challenges"), (Self.crew, "103 km together"),
                              ("/friends/groups/new-group", "Make a private group"), ("/leaderboard", "1st, Jonas Berg")] {
            let app = open(route, ["-social", "-spaces", Self.size, "UICTContentSizeCategoryAccessibilityXXXL"])
            XCTAssertTrue(says(app, here).waitForExistence(timeout: 60), route)
            try assertFits(app, route)
            try auditPage(app, route)
        }
    }
}
