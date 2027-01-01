// Atmosphere Groups as a finger meets them (docs/ios/port/
// 13-screens-social-you.md §6.10, §6.7 and §8.4): finding one and joining it,
// running it, making one, a challenge in it, and where else it is met. The
// words and the rules are the package's (`AtGroupPageModelTests`,
// `AtGroupSheetModelsTests`, `AtGroupRolesModelTests`, `NewAtGroupModelTests`).
//
// The groups are the preview's five (docs/ios/README.md, `-groups`): Saturday
// Long Run is yours to run, Riverside Walkers invited you, anyone can join Lido
// Early Swimmers, and Tuesday Track Club asks people in.

import XCTest
import notify

nonisolated final class AtGroupsUITests: XCTestCase {
    private static let size = "-UIPreferredContentSizeCategoryName"
    private static let largest = [size, "UICTContentSizeCategoryAccessibilityXXXL"]
    /// Signed in as Saturday Long Run already.
    private static let running = ["-social", "-group-session"]

    @MainActor private func open(_ route: String, _ arguments: [String] = ["-social", "-groups"]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // At a size of its own: a shared simulator keeps the last one it was given.
        app.launchArguments = ["-fixture", "default", "-route", route]
            + (arguments.contains(Self.size) ? [] : [Self.size, "UICTContentSizeCategoryL"]) + arguments
        app.launch()
        return app
    }

    @MainActor private func says(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    /// A button whose name starts so: a choice's goes on with its description.
    @MainActor private func button(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    /// A field of several lines, by how its name starts.
    @MainActor private func area(_ start: String, in app: XCUIApplication) -> XCUIElement {
        let kinds = [XCUIElement.ElementType.textField, .textView].map(\.rawValue)
        return app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND elementType IN %@", start, kinds)).firstMatch
    }

    /// Down the page to it, and pressed. The list's own foot lies over what
    /// scrolls under it, and takes a press meant for what is half below it.
    @MainActor private func press(_ name: String, in app: XCUIApplication) {
        let button = app.buttons[name].firstMatch, foot = app.buttons["Start something together"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20), name)
        scroll(app, to: button)
        for _ in 0..<6 where foot.exists && settled(button).intersects(foot.frame) { app.swipeUp(velocity: .slow) }
        button.tap()
    }

    /// What a member's three dots hold.
    @MainActor private func press(_ item: String, inMenuOf name: String, in app: XCUIApplication) {
        press("More for \(name)", in: app)
        let button = app.buttons[item].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "\(name): \(item)")
        _ = settled(button)
        button.tap()
    }

    /// A sheet's own button, beside the way out of it, once the sheet stands
    /// still: a keyboard on its way up takes it along.
    @MainActor private func press(_ name: String, beside way: String, in app: XCUIApplication) {
        let out = app.buttons[way].firstMatch
        XCTAssertTrue(out.waitForExistence(timeout: 10), way)
        _ = settled(out)
        app.button(name, beside: out)?.tap()
    }

    /// Typed on the keyboard on screen, which stays where it is.
    @MainActor private func type(_ words: String, in field: XCUIElement, of app: XCUIApplication) {
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        app.tapKeys(words)
    }

    /// Its delete key, held: the caret is at the end.
    @MainActor private func empty(_ field: XCUIElement, of app: XCUIApplication) {
        let delete = app.keyboards.keys["delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        for _ in 0..<8 where !field.valueWords.isEmpty { delete.press(forDuration: 2) }
        XCTAssertEqual(field.valueWords, "")
    }

    /// What is wrong with a field is in sight, over the button that says so.
    @MainActor private func isInSight(_ problem: String, over button: XCUIElement, in app: XCUIApplication) {
        let line = says(app, problem)
        XCTAssertTrue(line.waitForExistence(timeout: 10), problem)
        let foot = settled(button)
        XCTAssertLessThanOrEqual(settled(line).maxY, foot.minY, problem)
    }

    /// The sheet that is up has gone.
    @MainActor private func isClosed(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["Close"].firstMatch.waitForNonExistence(timeout: 20))
    }

    /// A question, kept from and then answered.
    @MainActor private func ask(_ opener: String, inMenuOf name: String? = nil, _ question: String, keep: String, go: String, in app: XCUIApplication) {
        let title = app.staticTexts[question].firstMatch
        for answer in [keep, go] {
            if let name { press(opener, inMenuOf: name, in: app) } else { press(opener, in: app) }
            XCTAssertTrue(title.waitForExistence(timeout: 10), answer)
            // The page may have a button of the same name under it.
            press(answer, beside: answer == go ? keep : go, in: app)
            XCTAssertTrue(title.waitForNonExistence(timeout: 20), answer)
        }
    }

    // MARK: Finding one, and joining

    /// Each says how you stand with it and opens its page; Join a group wants a
    /// handle, and opens the group that answers to it.
    @MainActor func testTheListAndJoiningByHandle() {
        let app = open("/friends/groups")
        for (name, line) in [("Riverside Walkers", "Invited you: We walk at noon. Come along."), ("Saturday Long Run", "Admin · 3 members"),
                             ("Lido Early Swimmers", "Open to join · Cold water at 7, coffee at 8.")] {
            let row = app.buttons[name].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 60), name)
            XCTAssertTrue(row.valueWords.hasPrefix(line), "\(name): \(row.valueWords)")
            press(name, in: app)
            XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 20), name)
            app.buttons["BackButton"].firstMatch.tap()
            XCTAssertTrue(app.buttons["Join a group"].firstMatch.waitForExistence(timeout: 20), name)
        }

        press("Join a group", in: app)
        let go = app.buttons["Open it"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 10))
        press("Open it", beside: "Cancel", in: app)
        isInSight("Type the group’s handle.", over: go, in: app)
        app.tapKeys("swim")
        press("Open it", beside: "Cancel", in: app)
        isInSight("A handle looks like crew.groups.example.com.", over: go, in: app)
        app.tapKeys(".groups.test")
        press("Open it", beside: "Cancel", in: app)
        XCTAssertTrue(app.navigationBars["Lido Early Swimmers"].waitForExistence(timeout: 20))
        XCTAssertFalse(go.exists)
        XCTAssertTrue(app.buttons["Join"].firstMatch.waitForExistence(timeout: 20))
    }

    @MainActor func testAnInvite() {
        let app = open("group:walkers")
        XCTAssertTrue(says(app, "The group invited you: “We walk at noon. Come along.”").waitForExistence(timeout: 60))
        press("Join", in: app)
        XCTAssertTrue(says(app, "You’re in Riverside Walkers.").waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Join"].firstMatch.waitForNonExistence(timeout: 10))
        ask("Leave the group", "Leave Riverside Walkers?", keep: "Stay", go: "Leave", in: app)
        XCTAssertTrue(says(app, "You left Riverside Walkers.").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Join a group"].firstMatch.waitForExistence(timeout: 20), "the list of groups")
    }

    @MainActor func testAnInviteTurnedDown() {
        let app = open("group:walkers")
        let invite = says(app, "The group invited you")
        XCTAssertTrue(invite.waitForExistence(timeout: 60))
        press("Turn down", in: app)
        XCTAssertTrue(says(app, "The invite is turned down.").waitForExistence(timeout: 20))
        XCTAssertTrue(invite.waitForNonExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Turn down"].exists)
        XCTAssertTrue(app.buttons["Join"].firstMatch.exists, "anyone can still join it")
    }

    /// The message outlasts a closed sheet, and goes with the request.
    @MainActor func testAskingAndWithdrawing() {
        let app = open("group:track")
        let message = area("Message", in: app), title = app.staticTexts["Ask to join Tuesday Track Club"].firstMatch
        press("Ask to join", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        type("I run on Tuesdays", in: message, of: app)
        press("Cancel", beside: "Ask to join", in: app)
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))
        press("Ask to join", in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        XCTAssertEqual(message.valueWords, "I run on Tuesdays")
        press("Ask to join", beside: "Cancel", in: app)
        XCTAssertTrue(says(app, "Asked. An admin lets you in.").waitForExistence(timeout: 20))
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))
        XCTAssertTrue(says(app, "You asked to join. An admin lets you in.").waitForExistence(timeout: 10))
        press("Withdraw the request", in: app)
        XCTAssertTrue(says(app, "Your request is withdrawn.").waitForExistence(timeout: 20))
        press("Ask to join", in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        XCTAssertNotEqual(message.valueWords, "I run on Tuesdays", "it was sent")
    }

    /// Whoever doesn't run it can report what it says (C-298).
    @MainActor func testReportingAGroup() {
        let app = open("group:swimmers")
        press("More: report the group", in: app)
        app.buttons["Report the group"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Report Lido Early Swimmers"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Spam"].firstMatch.tap()
        app.buttons["Send report"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Report sent"].firstMatch.waitForExistence(timeout: 20))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Done"].firstMatch.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Join"].firstMatch.exists)
    }

    // MARK: Running one

    /// Until you're signed in as it, all there is to press is the way in.
    @MainActor func testSigningInAsTheGroup() {
        let app = open("group:longrun")
        let signIn = app.buttons["Sign in as the group"].firstMatch, rows = ["Details", "Who can join", "Roles", "Rules", "Invite people"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 60))
        for row in rows { XCTAssertFalse(app.buttons[row].exists, row) }
        press("Sign in as the group", in: app)
        XCTAssertTrue(says(app, "You’re signed in as the group.").waitForExistence(timeout: 20))
        for row in rows { XCTAssertTrue(app.buttons[row].firstMatch.waitForExistence(timeout: 20), row) }
        XCTAssertFalse(signIn.exists)
        press("Sign out as the group", in: app)
        XCTAssertTrue(says(app, "You’re signed out as the group.").waitForExistence(timeout: 20))
        XCTAssertTrue(signIn.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Details"].exists)
    }

    /// Its host says why, and the way in is still there.
    @MainActor func testASignInThatIsRefused() {
        let app = open("group:longrun", ["-social", "-group-session", "denied"])
        press("Sign in as the group", in: app)
        XCTAssertTrue(says(app, "Couldn’t sign in as the group: The request was denied").waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Sign in as the group"].firstMatch.exists)
        XCTAssertFalse(app.buttons["Details"].exists)
    }

    /// Its people, and who else may be one: someone let in, someone given a
    /// role, someone taken out once asked, the door opened, an invite taken back.
    @MainActor func testRunningAGroup() {
        let app = open("group:longrun", Self.running)
        press("Let in Jo", in: app)
        XCTAssertTrue(says(app, "Jo is in.").waitForExistence(timeout: 20))
        XCTAssertTrue(says(app, "Nobody is waiting to join.").waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["More: report the group"].exists, "it is yours to run")

        app.swipeDown(velocity: .fast)
        press("Change roles", inMenuOf: "Rowan", in: app)
        let admin = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Admin'")).firstMatch
        XCTAssertTrue(admin.waitForExistence(timeout: 10))
        _ = settled(admin)
        admin.tap()
        press("Save", beside: "Cancel", in: app)
        XCTAssertTrue(says(app, "Rowan’s roles are saved.").waitForExistence(timeout: 20))
        isClosed(app)

        ask("Remove from group", inMenuOf: "Imani", "Remove Imani from Saturday Long Run?", keep: "Keep them", go: "Remove", in: app)
        XCTAssertTrue(says(app, "Imani is out of Saturday Long Run.").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["More for Imani"].firstMatch.waitForNonExistence(timeout: 10))

        press("Who can join", in: app)
        let anyone = button("Anyone can join", in: app)
        XCTAssertTrue(anyone.waitForExistence(timeout: 10))
        _ = settled(anyone)
        anyone.tap()
        press("Save", beside: "Cancel", in: app)
        XCTAssertTrue(says(app, "Anyone can join.").waitForExistence(timeout: 20))
        isClosed(app)
        XCTAssertEqual(app.buttons["Who can join"].firstMatch.valueWords, "Open to join")

        press("Invites waiting", in: app)
        let kai = app.buttons["Take back the invite to Kai"].firstMatch
        XCTAssertTrue(kai.waitForExistence(timeout: 20))
        _ = settled(kai)
        kai.tap()
        XCTAssertTrue(says(app, "No invites waiting.").waitForExistence(timeout: 20))
    }

    /// What is wrong shows over the keyboard, under the field it is about, and
    /// what is saved is on the page.
    @MainActor func testWhatAGroupSaysAboutItself() {
        let app = open("group:longrun", Self.running)
        press("Details", in: app)
        let website = app.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Website'")).firstMatch
        XCTAssertTrue(website.waitForExistence(timeout: 10))
        _ = settled(website)
        // At its end, wherever the words in it stop.
        website.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        empty(website, of: app)
        app.tapKeys("longrun")
        press("Save", beside: "Cancel", in: app)
        isInSight("A web address starting with http:// or https://.", over: app.buttons["Cancel"].firstMatch, in: app)
        empty(website, of: app)
        press("Save", beside: "Cancel", in: app)
        XCTAssertTrue(says(app, "The group’s details are saved.").waitForExistence(timeout: 20))
        isClosed(app)
        XCTAssertFalse(says(app, "longrun.example").exists, "its website is gone")
    }

    /// The list, its order and its editor take each other's place in the one
    /// sheet. What moves a rule is a page away from what opens it, and what
    /// takes it away is inside it.
    @MainActor func testTheRulesOfAGroup() {
        let app = open("group:longrun", Self.running)
        press("Rules", in: app)
        let kind = button("Be kind on the board", in: app), miles = button("Log real miles", in: app), lights = button("Lights after dark", in: app)
        XCTAssertTrue(kind.waitForExistence(timeout: 10))
        XCTAssertFalse(says(app, "Move ").exists || says(app, "Remove this rule").exists, "the list only opens them")
        press("Add a rule", beside: "Done", in: app)
        let title = app.textFields["Title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Remove this rule"].exists, "it isn't one yet")
        press("Add the rule", beside: "Back", in: app)
        isInSight("Give the rule a title.", over: app.buttons["Back"].firstMatch, in: app)
        app.tapKeys("Lights after dark")
        press("Add the rule", beside: "Back", in: app)
        XCTAssertTrue(lights.waitForExistence(timeout: 20))

        // Up to the top, where the button stays and does nothing.
        press("Change the order", in: app)
        let up = app.buttons["Move Lights after dark up"].firstMatch, save = app.buttons["Save"].firstMatch
        XCTAssertTrue(up.waitForExistence(timeout: 10))
        XCTAssertFalse(save.isEnabled, "nothing has moved")
        let first = app.buttons["Move Log real miles up"].firstMatch, last = app.buttons["Move Be kind on the board up"].firstMatch
        XCTAssertGreaterThan(settled(up).minY - last.frame.maxY, 14, "the round buttons stand clear of the lines between the rows")
        for _ in 0..<3 {
            _ = settled(up)
            up.tap()
        }
        XCTAssertTrue(becomes { up.frame.minY < first.frame.minY })
        XCTAssertTrue(up.isEnabled && save.isEnabled)
        press("Save", beside: "Back", in: app)
        XCTAssertTrue(app.buttons["Add a rule"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(becomes { lights.frame.minY < miles.frame.minY && miles.frame.minY < kind.frame.minY })

        // Held by its title, one goes where it is dropped. Back drops the order.
        press("Change the order", in: app)
        XCTAssertTrue(up.waitForExistence(timeout: 10))
        _ = settled(up)
        says(app, "Be kind on the board").press(forDuration: 1.5, thenDragTo: says(app, "Lights after dark"), withVelocity: 100, thenHoldForDuration: 1.5)
        XCTAssertTrue(becomes { last.frame.minY < up.frame.minY })
        XCTAssertTrue(save.isEnabled)
        press("Back", in: app)
        XCTAssertTrue(app.buttons["Add a rule"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(becomes { lights.frame.minY < miles.frame.minY && miles.frame.minY < kind.frame.minY })

        lights.tap()
        press("Remove this rule", in: app)
        XCTAssertTrue(says(app, "Lights after dark is gone.").waitForExistence(timeout: 20))
        XCTAssertTrue(lights.waitForNonExistence(timeout: 10))
        press("Done", beside: "Add a rule", in: app)
        isClosed(app)
        XCTAssertEqual(app.buttons["Rules"].firstMatch.valueWords, "2")
    }

    /// One is made. One that holds a permission this app has no box for says
    /// so, and saving something else of it leaves that where it is.
    @MainActor func testTheRolesOfAGroup() {
        let app = open("group:longrun", Self.running)
        press("Roles", in: app)
        press("New role", beside: "Done", in: app)
        type("Route lead", in: app.textFields["Name"].firstMatch, of: app)
        press("Make the role", beside: "Back", in: app)
        XCTAssertTrue(says(app, "Route lead is a role now.").waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Route lead"].firstMatch.waitForExistence(timeout: 10))

        let keeps = says(app, "It has one more permission this app doesn’t name. It stays as it is.")
        let about = area("What it’s for", in: app)
        press("Admin", in: app)
        XCTAssertTrue(keeps.waitForExistence(timeout: 20))
        type("Runs it all", in: about, of: app)
        press("Save", beside: "Back", in: app)
        XCTAssertTrue(says(app, "Admin is saved.").waitForExistence(timeout: 20))
        XCTAssertTrue(about.waitForNonExistence(timeout: 10))
        press("Admin", in: app)
        XCTAssertTrue(keeps.waitForExistence(timeout: 20))
        XCTAssertEqual(about.valueWords, "Runs it all")
    }

    @MainActor func testAGroupIsDeleted() {
        let app = open("group:longrun", Self.running)
        XCTAssertTrue(app.buttons["Delete the group"].firstMatch.waitForExistence(timeout: 60))
        ask("Delete the group", "Delete Saturday Long Run?", keep: "Keep it", go: "Delete the group", in: app)
        XCTAssertTrue(says(app, "Saturday Long Run is deleted.").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Join a group"].firstMatch.waitForExistence(timeout: 20), "the list of groups")
        XCTAssertFalse(app.buttons["Saturday Long Run"].exists)
    }

    // MARK: Making one

    /// From its own section New group starts on a group of its own. Its address
    /// follows its name until it is typed, the other kind keeps what was typed,
    /// and a taken address says so.
    @MainActor func testMakingAGroup() {
        let app = open("/friends/groups")
        press("New group, Groups", in: app)
        let make = app.buttons["Make the group"].firstMatch, name = app.textFields["Name"].firstMatch
        XCTAssertTrue(make.waitForExistence(timeout: 20))
        make.tap()
        isInSight("Give the group a name.", over: make, in: app)
        XCTAssertLessThan(name.frame.maxY, make.frame.minY)
        // A word: the keyboard corrects anything else once the field lets go.
        app.tapKeys("Swim")
        XCTAssertTrue(says(app, "Its handle: swim.groups.test").waitForExistence(timeout: 5))

        for (kind, there) in [("A private group", "Create the group"), ("A group of its own", "Make Swim")] {
            let choice = button(kind, in: app)
            for _ in 0..<4 where !choice.isHittable { app.swipeDown() }
            choice.tap()
            XCTAssertTrue(app.buttons[there].firstMatch.waitForExistence(timeout: 10), kind)
        }
        let mine = app.buttons["Make Swim"].firstMatch
        _ = settled(mine)
        mine.tap()
        isInSight("That address is taken. Try another.", over: mine, in: app)
        // It has the keyboard now, and is its own from here on.
        app.tapKeys("ming")
        XCTAssertTrue(says(app, "Its handle: swimming.groups.test").waitForExistence(timeout: 5))
        _ = settled(mine)
        mine.tap()
        XCTAssertTrue(says(app, "Swim is made.").waitForExistence(timeout: 30))
        XCTAssertTrue(says(app, "@swimming.groups.test").waitForExistence(timeout: 20))

        XCTAssertTrue(app.buttons["Sign in as the group"].firstMatch.waitForExistence(timeout: 20))
        press("Set up tracking", in: app)
        XCTAssertTrue(says(app, "Tracking is set up. Start a challenge in the group.").waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["Start one in this group"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Sign in as the group"].exists, "it signed in first")
        // Its form isn't behind it.
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Swim"].firstMatch.waitForExistence(timeout: 20))
    }

    /// Leaving with something typed asks first, by the group's name.
    @MainActor func testLeavingANewGroup() {
        let app = open("/friends/groups/new-group?kind=own")
        let cancel = app.buttons["Cancel the new group"].firstMatch, name = app.textFields["Name"].firstMatch
        let question = app.staticTexts["Leave without making Sunday swims?"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 60))
        type("Sunday swims", in: name, of: app)
        cancel.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        press("Keep going", beside: "Leave", in: app)
        XCTAssertTrue(question.waitForNonExistence(timeout: 10))
        XCTAssertEqual(name.valueWords, "Sunday swims")
        XCTAssertTrue(says(app, "Its handle: sunday-swims.groups.test").exists)
        cancel.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        press("Leave", beside: "Keep going", in: app)
        XCTAssertTrue(app.buttons["Join a group"].firstMatch.waitForExistence(timeout: 20), "the list of groups")
        XCTAssertFalse(app.buttons["Sunday swims"].exists)
    }

    /// Everyone in the group can join one, so nobody is asked who to invite.
    @MainActor func testAChallengeInAGroup() {
        let app = open("/friends/groups/new", ["-social", "-groups", "-new-challenge", "who;tracker=Run;win=most;name=Winter miles"])
        let people = app.searchFields["Invite people"].firstMatch, which = app.buttons["Which group"].firstMatch
        XCTAssertTrue(people.waitForExistence(timeout: 60))
        button("A private group", in: app).tap()
        XCTAssertTrue(which.waitForExistence(timeout: 20))
        scroll(app, to: which)
        which.tap()
        let long = app.buttons["Saturday Long Run"].firstMatch
        XCTAssertTrue(long.waitForExistence(timeout: 10))
        long.tap()
        XCTAssertTrue(says(app, "Everyone in the group can open it and join.").waitForExistence(timeout: 10))
        XCTAssertEqual(which.valueWords, "Saturday Long Run")
        XCTAssertFalse(app.searchFields.firstMatch.exists)
        press("Create Winter miles", in: app)
        XCTAssertTrue(app.staticTexts["Winter miles is ready"].firstMatch.waitForExistence(timeout: 20))
    }

    // MARK: Where else one is met

    @MainActor func testAGroupOnFriends() {
        let app = open("/friends")
        // A phone's are cards to swipe along; an iPad's, rows of a card that is
        // under the feed where there is no room for a rail.
        let card = app.buttons.matching(NSPredicate(format: "label == 'Saturday Long Run' OR label BEGINSWITH 'Group, Saturday Long Run'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 60))
        if UIDevice.current.userInterfaceIdiom == .pad {
            scroll(app, to: card)
        } else {
            // Asking whether one past the side can be pressed fails the test.
            for _ in 0..<6 where card.frame.maxX > app.frame.width {
                let row = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.frame.width * 0.85, dy: card.frame.midY))
                row.press(forDuration: 0.05, thenDragTo: row.withOffset(CGVector(dx: -app.frame.width * 0.7, dy: 0)))
            }
        }
        card.tap()
        XCTAssertTrue(app.navigationBars["Saturday Long Run"].waitForExistence(timeout: 20))
    }

    /// An invite and who is waiting each open the group, under Friends. They are
    /// read from the groups, so they are there before the social side is.
    @MainActor func testNotificationsOfGroups() {
        for arguments in [Self.running, ["-group-session"]] {
            let app = open("/notifications", arguments)
            // An iPad's places are in its sidebar.
            let places = UIDevice.current.userInterfaceIdiom == .pad ? app.buttons : app.tabBars.buttons
            for (line, group) in [("Riverside Walkers invited you to join", "Riverside Walkers"),
                                  ("One person is waiting to join Saturday Long Run", "Saturday Long Run")] {
                let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", line)).firstMatch
                XCTAssertTrue(row.waitForExistence(timeout: 60), line)
                XCTAssertFalse(says(app, "Notifications are coming online").exists)
                scroll(app, to: row)
                row.tap()
                XCTAssertTrue(app.navigationBars[group].waitForExistence(timeout: 20), group)
                places["You"].firstMatch.tap()
            }
        }
    }

    // MARK: Offline, not there, and off

    /// Nothing is taken away: a press says why it waits, and does nothing.
    @MainActor func testNothingOffline() {
        var app = open("group:longrun", Self.running + ["-offline", "told"])
        let waits = says(app, "This needs a connection.")
        for name in ["Let in Jo", "Who can join", "More for Rowan"] {
            XCTAssertTrue(app.buttons[name].firstMatch.waitForExistence(timeout: 60), name)
        }
        app.goOffline()
        XCTAssertTrue(says(app, "Leaving needs a connection.").waitForExistence(timeout: 20))
        for name in ["Let in Jo", "Who can join"] {
            press(name, in: app)
            XCTAssertTrue(waits.waitForExistence(timeout: 10), name)
            XCTAssertTrue(waits.waitForNonExistence(timeout: 20), "one toast at a time")
        }
        for item in ["Change roles", "Remove from group"] {
            press(item, inMenuOf: "Rowan", in: app)
            XCTAssertTrue(waits.waitForExistence(timeout: 10), item)
            XCTAssertTrue(waits.waitForNonExistence(timeout: 20), "one toast at a time")
        }
        XCTAssertFalse(app.buttons["Close"].exists || app.buttons["Cancel"].exists || app.buttons["Keep them"].exists, "no sheet opened")
        XCTAssertTrue(app.buttons["Let in Jo"].firstMatch.exists, "Jo still waits")
        press("Leave the group", in: app)
        XCTAssertFalse(app.staticTexts["Leave Saturday Long Run?"].firstMatch.waitForExistence(timeout: 2))

        app = open("group:walkers", ["-social", "-groups", "-offline", "told"])
        let join = app.buttons["Join"].firstMatch
        XCTAssertTrue(join.waitForExistence(timeout: 60))
        app.goOffline()
        XCTAssertTrue(says(app, "This needs a connection.").waitForExistence(timeout: 20))
        join.tap()
        XCTAssertFalse(says(app, "You’re in Riverside Walkers.").waitForExistence(timeout: 2))
        XCTAssertTrue(join.exists && app.buttons["Turn down"].firstMatch.exists)
    }

    /// A sheet whose read fails says so, with the way to try again and nothing
    /// to save; one that is open as the network goes says what it waits for.
    @MainActor func testASheetThatCantBeRead() {
        var app = open("group:longrun", ["-social", "-groups", "error", "-group-session", "-sheet", "group:longrun/visibility"])
        XCTAssertTrue(app.buttons["Try again"].firstMatch.waitForExistence(timeout: 60))
        XCTAssertFalse(app.buttons["Save"].firstMatch.isEnabled)

        app = open("group:longrun", Self.running + ["-offline", "told", "-sheet", "group:longrun/visibility"])
        let members = button("Only its members", in: app), save = app.buttons["Save"].firstMatch
        XCTAssertTrue(members.waitForExistence(timeout: 60))
        _ = settled(members)
        members.tap()
        XCTAssertTrue(members.wait(for: \.isSelected, toEqual: true, timeout: 5))
        app.goOffline()
        XCTAssertTrue(says(app, "This needs a connection.").waitForExistence(timeout: 20))
        XCTAssertTrue(save.isEnabled, "in reach, and says why it waits")
        save.tap()
        XCTAssertTrue(app.buttons["Cancel"].firstMatch.exists && members.isSelected, "nothing was sent")
    }

    @MainActor func testNotFoundAndOff() {
        var app = open("/friends/groups?group=nobody.groups.test")
        XCTAssertTrue(app.staticTexts["Nothing answered to that name"].firstMatch.waitForExistence(timeout: 60))
        press("Groups and challenges", in: app)
        XCTAssertTrue(app.buttons["Join a group"].firstMatch.waitForExistence(timeout: 20))

        app = open("/friends/groups?group=longrun.groups.test", ["-social", "-spaces"])
        XCTAssertTrue(app.staticTexts["Groups don’t work on this account yet"].firstMatch.waitForExistence(timeout: 60))
        XCTAssertTrue(says(app, "This app isn’t set up for Atmosphere Groups yet.").exists)
        XCTAssertTrue(app.navigationBars["Groups aren’t available here"].exists)
    }

    // MARK: How they read, in both themes and the largest text

    private struct Page { let route: String, arguments: [String], here: String, reads: [String] }

    private static let pages = [
        Page(route: "/friends/groups", arguments: ["-social", "-groups"], here: "Lido Early Swimmers",
             reads: ["Groups", "New group, Groups", "Riverside Walkers", "Saturday Long Run", "Join a group", "Find a group", "Lido Early Swimmers",
                     "Private groups", "Morning run crew"]),
        Page(route: "group:longrun", arguments: running, here: "Waiting to join",
             reads: ["Group · 3 members", "Saturday Long Run", "@longrun.groups.test", "Challenges", "Long runs this month", "Start one in this group"]),
        Page(route: "group:longrun", arguments: ["-social", "-groups"], here: "Sign in as the group",
             reads: ["Group · 3 members", "Saturday Long Run", "@longrun.groups.test", "Challenges", "Long runs this month", "Start one in this group"]),
        Page(route: "group:walkers", arguments: ["-social", "-groups"], here: "Turn down",
             reads: ["Group · Open to join", "Riverside Walkers", "@walkers.groups.test", "Join", "Turn down", "The group invited you",
                     "Atmosphere Groups is still in beta"]),
        Page(route: "/friends/groups?group=nobody.groups.test", arguments: ["-social", "-groups"], here: "Nothing answered to that name",
             reads: ["Group", "Nothing answered to that name", "Groups and challenges"]),
        Page(route: "/friends/groups/new-group?kind=own", arguments: ["-social", "-groups"], here: "What kind of group",
             reads: ["Make a group", "What kind of group", "A group of its own", "A private group", "Name", "Address", "About it (optional)",
                     "Who can join", "Anyone can see its name and about", "Make the group"]),
        // The private kind, where there is another to pick.
        Page(route: "/friends/groups/new-group", arguments: ["-social", "-groups"], here: "What kind of group",
             reads: ["Make a private group", "What kind of group", "Name", "Who’s in it", "Create the group"]),
    ]

    @MainActor func testTheyPassTheSystemsAudit() throws {
        for page in Self.pages {
            let app = open(page.route, page.arguments), place = "\(page.route) \(page.arguments.last ?? "")"
            XCTAssertTrue(says(app, page.here).waitForExistence(timeout: 60), place)
            try assertReads(app, page.reads, place)
            try auditThemes(app, place)
        }
    }

    @MainActor func testTheLargestText() throws {
        for page in Self.pages {
            let app = open(page.route, page.arguments + Self.largest), place = "\(page.route) \(page.arguments.last ?? "")"
            XCTAssertTrue(says(app, page.here).waitForExistence(timeout: 60), place)
            try assertFits(app, place)
            try auditPage(app, place)
        }
    }

    /// A group's sheets, the pages that take a list's place in one, and those
    /// that only a press on the page opens.
    private struct Sheet {
        let route: String, kind: String?, opens: String?, here: String, reads: [String]
        /// Whose three dots hold what opens it.
        var member: String?

        init(_ kind: String, of group: String = "longrun", opens: String? = nil, here: String, _ reads: [String]) {
            (self.route, self.kind, self.opens, self.here, self.reads) = ("group:\(group)", kind, opens, here, reads)
        }

        init(on route: String, opens: String, inMenuOf member: String? = nil, here: String, _ reads: [String]) {
            (self.route, kind, self.opens, self.member, self.here, self.reads) = (route, nil, opens, member, here, reads)
        }

        var place: String { [kind ?? route, opens].compactMap(\.self).joined(separator: ", ") }
    }

    private static let sheets = [
        Sheet("details", here: "Website", ["Edit the group’s details", "Add a picture", "Name", "About it", "Website", "Cancel", "Save"]),
        Sheet("policy", here: "Anyone can join", ["Who can join", "Anyone can join", "Cancel", "Save"]),
        Sheet("visibility", here: "Only its members", ["Who can see it", "Cancel", "Save"]),
        Sheet("listing", here: "Listed for finding", ["Who can find it", "Cancel", "Save"]),
        Sheet("tracking", here: "Pace setter", ["Who takes part", "Cancel", "Save"]),
        Sheet("invite", here: "Who to invite", ["Invite people to Saturday Long Run", "Who to invite", "Message", "Cancel", "Invite"]),
        Sheet("sent", here: "Take back the invite to Kai", ["Invites waiting", "Kai", "Take back the invite to Kai", "Done"]),
        Sheet("rules", here: "Log real miles", ["Rules", "Log real miles", "Change the order", "Done", "Add a rule"]),
        Sheet("rules", opens: "Change the order", here: "Move Log real miles up",
              ["Change the order", "Log real miles", "Move Log real miles up", "Move Log real miles down", "Back", "Save"]),
        Sheet("rules", opens: "Log real miles", here: "Remove this rule", ["Edit the rule", "Title", "What it means", "Remove this rule", "Back", "Save"]),
        Sheet("rules", opens: "Add a rule", here: "Title", ["New rule", "Title", "What it means", "Back", "Add the rule"]),
        Sheet("roles", here: "Pace setter", ["Roles", "Pace setter", "Done", "New role"]),
        Sheet("roles", opens: "Pace setter", here: "What it can do",
              ["Pace setter", "Name", "What it’s for", "New members get it", "What it can do", "Back", "Save"]),
        Sheet("leave", here: "Stay", ["Leave Saturday Long Run?", "Stay", "Leave"]),
        Sheet("delete", here: "Keep it", ["Delete Saturday Long Run?", "Keep it", "Delete the group"]),
        // Its title, not "Message": the toast region is named Messages, so
        // waiting for that word waits for nothing.
        Sheet("ask", of: "track", here: "Ask to join Tuesday Track Club", ["Ask to join Tuesday Track Club", "Message", "Cancel", "Ask to join"]),
        Sheet(on: "group:longrun", opens: "Change roles", inMenuOf: "Rowan", here: "Pace setter", ["Rowan’s roles", "Admin", "Pace setter", "Cancel", "Save"]),
        Sheet(on: "/friends/groups", opens: "Join a group", here: "Open it", ["Join a group", "The group’s handle", "Cancel", "Open it"]),
    ]

    /// The sheet, open at its editor where that is what's looked at.
    @MainActor private func open(_ sheet: Sheet, _ arguments: [String] = []) -> XCUIApplication {
        let app = open(sheet.route, Self.running + (sheet.kind.map { ["-sheet", "\(sheet.route)/\($0)"] } ?? []) + arguments)
        if let opener = sheet.opens, sheet.kind == nil {
            let first = sheet.member.map { "More for \($0)" } ?? opener
            XCTAssertTrue(app.buttons[first].firstMatch.waitForExistence(timeout: 60), sheet.place)
            if let member = sheet.member { press(opener, inMenuOf: member, in: app) } else { press(opener, in: app) }
            XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitForExistence(timeout: 10), sheet.place)
        } else if let row = sheet.opens {
            let opener = button(row, in: app)
            XCTAssertTrue(app.buttons["Done"].firstMatch.waitForExistence(timeout: 60), sheet.place)
            _ = settled(app.buttons["Done"].firstMatch)
            scroll(app, to: opener)
            opener.tap()
            XCTAssertTrue(app.buttons["Back"].firstMatch.waitForExistence(timeout: 10), sheet.place)
        }
        XCTAssertTrue(says(app, sheet.here).waitForExistence(timeout: 60), sheet.place)
        return app
    }

    @MainActor func testTheSheetsPassTheAudit() throws {
        for sheet in Self.sheets {
            let app = open(sheet)
            try assertReads(app, sheet.reads, sheet.place)
            try auditThemes(app, sheet.place, isSheet: true)
        }
    }

    @MainActor func testTheSheetsAtTheLargestText() throws {
        for sheet in Self.sheets {
            let app = open(sheet, Self.largest)
            try assertFits(app, sheet.place)
            try auditSheet(app, sheet.place)
        }
    }
}

extension XCUIApplication {
    /// The network goes, for an app started with `-offline told`
    /// (`PreviewNetwork`, which listens from the start).
    func goOffline() { notify_post("app.ethogram.preview.offline") }
}
