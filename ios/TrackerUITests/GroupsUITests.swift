// Groups and challenges, a group's page, New group and the leaderboard (docs/
// ios/port/13-screens-social-you.md §6 and §9), as a finger meets them. The
// words and the rules are GroupPageTests', NewGroupStateTests',
// GroupPageModelTests', NewGroupModelTests', PeoplePickerModelTests' and
// LeaderboardWordsTests'.

import XCTest

nonisolated final class GroupsUITests: XCTestCase {
    @MainActor private func open(_ route: String, _ arguments: [String] = ["-social", "-spaces"]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-route", route] + arguments
        app.launch()
        return app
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
        XCTAssertFalse(app.tabBars.firstMatch.exists, "its own foot is in the tab bar's place")
        crew.tap()

        let add = app.buttons["Add people"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(says(app, "103 km together").waitForExistence(timeout: 20))
        add.tap()
        let field = app.textFields["Who to add"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Add them"].isEnabled)
        field.tap()
        field.typeText("mira")
        let mira = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add ' AND label CONTAINS 'Mira'")).firstMatch
        XCTAssertTrue(mira.waitForExistence(timeout: 20))
        mira.tap()
        XCTAssertTrue(app.buttons["Add them"].isEnabled)
        app.buttons["Add them"].tap()
        XCTAssertTrue(says(app, "is in Morning run crew now").waitForExistence(timeout: 20))

        let remove = app.buttons["Remove Rowan from the group"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 10))
        remove.tap()
        let title = app.staticTexts["Remove Rowan from Morning run crew?"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        app.buttons["Keep them"].firstMatch.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))
        remove.tap()
        let go = app.buttons["Remove"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 10))
        go.tap()
        XCTAssertTrue(remove.waitForNonExistence(timeout: 20))
    }

    /// A name is asked for, then the group is made and its page opens.
    @MainActor func testANewGroup() {
        let app = open("/friends/groups/new-group")
        let create = app.buttons["Create the group"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 60))
        create.tap()
        XCTAssertTrue(says(app, "Give the group a name.").waitForExistence(timeout: 5))
        let name = app.textFields["Name"].firstMatch
        name.tap()
        name.typeText("Sunday swims")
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
        XCTAssertTrue(says(app, "Level 9").exists)
    }

    @MainActor func testTheyPassTheSystemsAudit() throws {
        for (route, here) in [("/friends/groups", "Your challenges"), ("/friends/groups/new-group", "Make a private group"), ("/leaderboard", "Leaderboard")] {
            let app = open(route)
            XCTAssertTrue(says(app, here).waitForExistence(timeout: 60))
            try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) { issue in
                XCTContext.runActivity(named: "\(route): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                return issue.element?.elementType == .tabBar
            }
        }
    }
}
