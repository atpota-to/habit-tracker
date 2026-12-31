// A challenge, joining and leaving it, editing yours, and Start something
// together (docs/ios/port/13-screens-social-you.md §7 and §8), as a finger
// meets them. The words and the rules are ChallengePageTests',
// ChallengeSheetsTests', NewChallengeStateTests', ChallengePageModelTests' and
// NewChallengeModelTests'.

import XCTest

nonisolated final class ChallengeUITests: XCTestCase {
    private static let size = "-UIPreferredContentSizeCategoryName"
    /// Start something together's three, and what each one's button says.
    private static let steps = [("", "Next: the rules"), ("rules;tracker=Run", "Next: who it’s for"),
                                ("who;tracker=Run;win=most;name=Winter miles", "Create Winter miles")]

    /// What each of them reads before that button.
    private static let reads = [
        "Next: the rules": ["What will it count?", "Start from", "One of my trackers", "Something new"],
        "Next: who it’s for": ["How does it work?", "How it’s won", "Most km", "Reach a target", "Every day", "Name", "Starts", "Ends"],
        "Create Winter miles": ["Who’s it for?", "Where it runs", "A public challenge", "A private group", "Invite people", "Take part, counting Run"],
    ]

    @MainActor private func open(_ route: String, _ arguments: [String] = ["-social", "-spaces"]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // The size a finger meets them at, whatever this device was left at.
        app.launchArguments = ["-fixture", "default", "-route", route]
            + (arguments.contains(Self.size) ? [] : [Self.size, "UICTContentSizeCategoryL"]) + arguments
        app.launch()
        return app
    }

    @MainActor private func says(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    /// Presses it once it stays where it is: a keyboard on its way up or down
    /// takes a sheet with it.
    @MainActor private func press(_ button: XCUIElement) {
        var last = CGRect.null
        for _ in 0 ..< 20 where button.frame != last {
            last = button.frame
            Thread.sleep(forTimeInterval: 0.3)
        }
        button.tap()
    }

    /// A page's More menu, and one of its rows.
    @MainActor private func choose(_ item: String, in app: XCUIApplication) {
        let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More: '")).firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 20))
        more.tap()
        let row = app.buttons[item].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
    }

    /// Joined with a tracker of yours, a note left, and left again.
    @MainActor func testJoiningAndLeaving() {
        let app = open("challenge:100 km in November")
        let join = app.buttons["Join"].firstMatch
        XCTAssertTrue(join.waitForExistence(timeout: 60))
        XCTAssertTrue(says(app, "Join it to add a note.").waitForExistence(timeout: 20))
        join.tap()
        XCTAssertTrue(app.staticTexts["Join 100 km in November"].firstMatch.waitForExistence(timeout: 10))
        // One of yours comes first, and is what it starts on.
        let mine = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your Run tracker'")).firstMatch
        let copy = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'A new tracker for this'")).firstMatch
        let asks = NSPredicate(format: "label BEGINSWITH 'Add it to the Evening check-in'")
        let ask = app.descendants(matching: .any).matching(asks).firstMatch
        XCTAssertTrue(mine.exists && mine.isSelected && copy.exists && !copy.isSelected)
        XCTAssertFalse(ask.exists)
        copy.tap()
        XCTAssertTrue(ask.waitForExistence(timeout: 5), "a new one can go in a check-in")
        XCTAssertFalse(mine.isSelected)
        mine.tap()
        XCTAssertTrue(ask.waitForNonExistence(timeout: 5))
        // The sheet's own, which is beside Cancel; the page has one under it.
        app.button("Join", beside: app.buttons["Cancel"].firstMatch)?.tap()
        XCTAssertTrue(says(app, "You joined 100 km in November. Run counts for it.").waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Log Run"].firstMatch.waitForExistence(timeout: 10))

        let field = NSPredicate(format: "label BEGINSWITH 'Add a note'")
        let note = app.textFields.matching(field).firstMatch.exists ? app.textFields.matching(field).firstMatch : app.textViews.matching(field).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        note.tap()
        note.typeText("See you out there")
        app.buttons["Post"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'See you out there'")).firstMatch.waitForExistence(timeout: 20))

        choose("Leave the challenge", in: app)
        let question = app.staticTexts["Leave 100 km in November?"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        app.buttons["Stay in"].firstMatch.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 10))
        choose("Leave the challenge", in: app)
        XCTAssertTrue(app.buttons["Leave"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Leave"].firstMatch.tap()
        XCTAssertTrue(says(app, "You left 100 km in November. Run and everything in it stay yours.").waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Join"].firstMatch.waitForExistence(timeout: 10))
    }

    /// Your own takes a new name, and a name it can't do without, then goes
    /// for everyone.
    @MainActor func testChangingAndDeletingYours() {
        let app = open("challenge:Autumn kilometres")
        choose("Edit the challenge", in: app)
        let name = app.textFields["Name"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        // Its own keys: `typeText` puts the keyboard away and back, and the
        // sheet's foot goes with it (OnScreenKeys.swift).
        let delete = app.keyboards.keys["delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        for _ in 0 ..< 17 { delete.tap() }
        XCTAssertTrue(app.keyboards.firstMatch.exists, "it stays while it is typed on")
        press(app.buttons["Save"].firstMatch)
        XCTAssertTrue(says(app, "Give it a name.").waitForExistence(timeout: 5))
        app.tapKeys("Leaf miles")
        press(app.buttons["Save"].firstMatch)
        XCTAssertTrue(says(app, "Leaf miles is saved.").waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Leaf miles"].firstMatch.waitForExistence(timeout: 10))

        choose("Delete the challenge", in: app)
        XCTAssertTrue(app.staticTexts["Delete Leaf miles?"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(says(app, "Leaf miles is deleted.").waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Start something together"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Leaf miles"].firstMatch.exists)
    }

    /// One in a group: from the group's page to its board, which only members
    /// see, where Invite adds someone to the group and nothing is shared.
    @MainActor func testAGroupsChallenge() {
        let app = open("/friends/groups")
        let crew = app.buttons["Morning run crew"].firstMatch
        XCTAssertTrue(crew.waitForExistence(timeout: 60))
        crew.tap()
        let league = app.buttons["Crew 400 km"].firstMatch
        XCTAssertTrue(league.waitForExistence(timeout: 20))
        league.tap()
        XCTAssertTrue(says(app, "Only the group’s members can see these standings and notes.").waitForExistence(timeout: 20))
        XCTAssertTrue(says(app, "Behind the pace").exists)
        XCTAssertTrue(app.buttons["Log Crew km"].firstMatch.exists)
        XCTAssertFalse(app.buttons["Share this challenge"].exists)
        app.buttons["Invite"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Add people to the group"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Add them"].firstMatch.exists)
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
        // Leaving asks, and staying loses nothing picked.
        app.buttons["Cancel starting something together"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Leave without making Winter miles?"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Keep going"].tap()
        XCTAssertTrue(app.buttons["Keep going"].waitForNonExistence(timeout: 10))
        create.tap()
        XCTAssertTrue(app.staticTexts["Winter miles is ready"].firstMatch.waitForExistence(timeout: 20))
        app.buttons["Open it"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Winter miles"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(says(app, "Standings").waitForExistence(timeout: 20))
    }

    /// Return is the field's while someone types in it: in the people search
    /// it adds the first match and never makes the challenge, and in a note it
    /// posts it and never logs.
    @MainActor func testReturnWhileTyping() {
        var app = open("/friends/groups/new", ["-social", "-spaces", "-new-challenge", "who;tracker=Run;win=most;name=Winter miles"])
        let create = app.buttons["Create Winter miles"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 60))
        let people = app.searchFields["Invite people"].firstMatch
        people.tap()
        people.typeText("mira")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Invite ' AND label CONTAINS 'Mira'")).firstMatch
            .waitForExistence(timeout: 20))
        people.typeText("\n")
        XCTAssertTrue(app.buttons["Remove Mira Okafor"].waitForExistence(timeout: 10))
        XCTAssertTrue(create.exists)

        app = open("challenge:Autumn kilometres")
        let note = app.textFields["Add a note"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 60))
        // On a phone the foot is over the end of the page.
        let foot = app.buttons["Log Run"].firstMatch.frame
        for _ in 0 ..< 5 where foot.midY > app.frame.midY && note.frame.maxY > foot.minY - 8 { app.swipeUp(velocity: .slow) }
        note.tap()
        note.typeText("See you by the canal\n")
        XCTAssertTrue(says(app, "See you by the canal").waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Cancel"].exists, "no log sheet")
        XCTAssertNotEqual(note.value as? String, "See you by the canal", "the field is empty for the next")
    }

    @MainActor func testTheyPassTheSystemsAudit() throws {
        var app = open("challenge:Autumn kilometres")
        XCTAssertTrue(app.textFields["Add a note"].waitForExistence(timeout: 60))
        try assertReads(app, ["Autumn kilometres", "Standings", "Rank 1, ", "Rank 2, ", "Notes", "Add a note", "Post"], "a challenge")
        try auditThemes(app, "a challenge")

        app = open("challenge:100 km in November")
        press(app.buttons["Join"].firstMatch)
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 20))
        try auditThemes(app, "joining one", isSheet: true)
    }

    @MainActor func testStartingOnePassesTheSystemsAudit() throws {
        for (step, next) in Self.steps {
            let app = open("/friends/groups/new", ["-social", "-spaces"] + (step.isEmpty ? [] : ["-new-challenge", step]))
            XCTAssertTrue(app.buttons[next].firstMatch.waitForExistence(timeout: 60), step)
            // An iPad shows how it will look beside the form: read after it.
            let isPad = UIDevice.current.userInterfaceIdiom == .pad
            try assertReads(app, (Self.reads[next] ?? []) + [next] + (isPad ? ["How it will look"] : []), next)
            try auditThemes(app, "starting one: \(next)")
        }
    }

    /// Nothing is cut or past the side at the largest text, and it is all read.
    @MainActor func testTheLargestText() throws {
        let largest = ["-social", "-spaces", Self.size, "UICTContentSizeCategoryAccessibilityXXXL"]
        var app = open("challenge:Autumn kilometres", largest)
        XCTAssertTrue(says(app, "Standings").waitForExistence(timeout: 60))
        try assertFits(app, "a challenge")
        try auditPage(app, "a challenge")
        for (step, next) in Self.steps {
            app = open("/friends/groups/new", largest + (step.isEmpty ? [] : ["-new-challenge", step]))
            XCTAssertTrue(app.buttons[next].firstMatch.waitForExistence(timeout: 60), step)
            try assertFits(app, next)
            try auditPage(app, next)
        }
    }
}
