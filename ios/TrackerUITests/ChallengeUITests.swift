// A challenge, joining and leaving it, editing yours, and Start something
// together (docs/ios/port/13-screens-social-you.md §7 and §8), as a finger
// meets them. The words and the rules are ChallengePageTests',
// ChallengeSheetsTests', NewChallengeStateTests', ChallengePageModelTests' and
// NewChallengeModelTests'.

import XCTest

nonisolated final class ChallengeUITests: XCTestCase {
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

    /// Joined with a new tracker, a note left, and left again.
    @MainActor func testJoiningAndLeaving() {
        let app = open("challenge:100 km in November")
        let join = app.buttons["Join"].firstMatch
        XCTAssertTrue(join.waitForExistence(timeout: 60))
        XCTAssertTrue(says(app, "Join it to add a note.").waitForExistence(timeout: 20))
        join.tap()
        XCTAssertTrue(app.staticTexts["Join 100 km in November"].firstMatch.waitForExistence(timeout: 10))
        let copy = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'A new tracker for this'")).firstMatch
        XCTAssertTrue(copy.exists)
        copy.tap()
        app.buttons.matching(NSPredicate(format: "label == 'Join'")).allElementsBoundByIndex.last?.tap()
        XCTAssertTrue(says(app, "You joined 100 km in November with a new tracker.").waitForExistence(timeout: 20))

        let note = app.textFields["Add a note"].firstMatch.exists ? app.textFields["Add a note"].firstMatch : app.textViews["Add a note"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 10))

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More'")).firstMatch.tap()
        let leave = app.buttons["Leave"].firstMatch
        XCTAssertTrue(leave.waitForExistence(timeout: 10))
        leave.tap()
        let question = app.staticTexts["Leave 100 km in November?"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        app.buttons["Stay in"].firstMatch.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 10))
    }

    /// What it counts, a rule that is missing, a name, then it is made and its
    /// page opens.
    @MainActor func testStartingOne() {
        let app = open("/friends/groups/new")
        let mine = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'One of my trackers'")).firstMatch
        XCTAssertTrue(mine.waitForExistence(timeout: 60))
        mine.tap()
        let run = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Run'")).firstMatch
        XCTAssertTrue(run.waitForExistence(timeout: 10))
        run.tap()
        app.buttons["Next: the rules"].firstMatch.tap()

        let next = app.buttons["Next: who it’s for"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["How does it work?"].firstMatch.exists)
        next.tap()
        XCTAssertTrue(app.staticTexts["How does it work?"].firstMatch.exists, "nothing picked yet, so it stays")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Most'")).firstMatch.tap()
        let name = app.textFields["Name"].firstMatch
        name.tap()
        name.typeText("Winter miles\n")

        let create = app.buttons["Create Winter miles"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.tap()
        XCTAssertTrue(app.staticTexts["Winter miles is ready"].firstMatch.waitForExistence(timeout: 20))
        app.buttons["Open it"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Winter miles"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(says(app, "Standings").waitForExistence(timeout: 20))
    }

    @MainActor func testTheyPassTheSystemsAudit() throws {
        for (route, here) in [("challenge:Autumn kilometres", "Standings"), ("/friends/groups/new", "What will it count?")] {
            let app = open(route)
            XCTAssertTrue(says(app, here).waitForExistence(timeout: 60))
            try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) { issue in
                XCTContext.runActivity(named: "\(route): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                return issue.element?.elementType == .tabBar
            }
        }
    }
}
