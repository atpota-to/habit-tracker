// Apple Health's opt-in, as a finger meets it (docs/ios/port/
// 25-health-opt-in.md §3 to §6), over samples in memory: an existing tracker
// linked from its settings, changed and stopped, how far back it fills in and
// which past workouts come (26-health-history.md §1), the Apple Health screen,
// and first run's step. What each writes is HealthLinkModelTests' and
// FirstRunViewModelTests'; Apple's own sheet isn't drawn here.

import XCTest

nonisolated final class HealthUITests: XCTestCase {
    /// At the usual text size, whatever the device was left at.
    private static let usual = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]

    @MainActor private func open(_ route: String, health: String, fixture: String = "default", _ arguments: [String] = usual) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-route", route, "-fixture", fixture, "-health", health] + arguments
        app.launch()
        return app
    }

    @MainActor private func waitFor(_ element: XCUIElement, _ seconds: Double = 15, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: seconds), "\(element)", line: line)
    }

    /// A choice's name begins with its title and goes on with its line.
    @MainActor private func starting(_ title: String, _ among: XCUIElementQuery) -> XCUIElement {
        among.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    /// Scrolls it clear of what is over the page.
    @MainActor private func press(_ element: XCUIElement, in app: XCUIApplication, line: UInt = #line) {
        waitFor(element, line: line)
        // On a page still sliding in it is there and can't be hit yet; a swipe then goes past it.
        // Its place is asked, not whether it can be hit: that fails the test while a sheet closes over it.
        var place = CGRect.null
        for _ in 0..<10 where place != element.frame || place.midX > app.frame.maxX {
            place = element.frame
            Thread.sleep(forTimeInterval: 0.3)
        }
        for _ in 0..<8 where !element.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.isHittable, "\(element)", line: line)
        element.tap()
    }

    @MainActor func testATrackerIsLinkedChangedAndStoppedFromItsSettings() {
        let app = open("settings:Weight/health", health: "samples")
        waitFor(app.staticTexts["Not used"].firstMatch, 60)
        press(app.buttons["Use Apple Health"].firstMatch, in: app)

        let fill = starting("Fill it in from Apple Health", app.switches), next = app.buttons["Next"].firstMatch
        waitFor(fill)
        XCTAssertEqual(fill.value as? String, "1")
        // With neither on it stays, and says what is missing.
        press(fill, in: app)
        press(next, in: app)
        waitFor(app.staticTexts["Choose at least one to continue"].firstMatch)
        press(fill, in: app)
        press(next, in: app)

        waitFor(app.staticTexts["Apple Health asks next"].firstMatch)
        XCTAssertFalse(app.buttons["Cancel"].exists, "Apple’s sheet has the way to say no")
        XCTAssertFalse(app.buttons["Close"].exists)
        press(app.buttons["Continue"].firstMatch, in: app)
        // There are four weeks of it, so it asks how far back; as it says by itself.
        waitFor(app.staticTexts["How far back?"].firstMatch)
        press(app.buttons["Next"].firstMatch, in: app)
        waitFor(app.buttons["Done"].firstMatch)
        press(app.buttons["Done"].firstMatch, in: app)
        waitFor(app.buttons["Change it"].firstMatch)
        XCTAssertTrue(app.staticTexts["Fills in from Apple Health"].firstMatch.exists)

        // Copying is agreed to before it starts.
        press(app.buttons["Change it"].firstMatch, in: app)
        press(starting("Copied into the tracker", app.buttons), in: app)
        press(app.buttons["Next"].firstMatch, in: app)
        waitFor(app.buttons["Copy them"].firstMatch)
        XCTAssertTrue(app.buttons["Keep on this iPhone"].exists || app.buttons["Keep on this iPad"].exists)
        press(app.buttons["Copy them"].firstMatch, in: app)
        waitFor(app.staticTexts["Saved."].firstMatch)

        press(app.buttons["Stop using Apple Health"].firstMatch, in: app)
        waitFor(app.buttons["Keep using it"].firstMatch)
        press(app.buttons["Keep using it"].firstMatch, in: app)
        XCTAssertTrue(app.buttons["Keep using it"].waitForNonExistence(timeout: 10))
        press(app.buttons["Stop using Apple Health"].firstMatch, in: app)
        waitFor(app.buttons["Keep using it"].firstMatch)
        press(app.buttons["Stop filling in"].firstMatch, in: app)
        waitFor(app.buttons["Use Apple Health"].firstMatch)
    }

    // MARK: How far back

    /// Use Apple Health, as far as the step.
    @MainActor private func askHowFar(_ app: XCUIApplication, copies: Bool = false) {
        waitFor(app.staticTexts["Not used"].firstMatch, 60)
        press(app.buttons["Use Apple Health"].firstMatch, in: app)
        if copies { press(starting("Copied into the tracker", app.buttons), in: app) }
        press(app.buttons["Next"].firstMatch, in: app)
        if copies { press(app.buttons["Copy them"].firstMatch, in: app) }
        press(app.buttons["Continue"].firstMatch, in: app)
        waitFor(app.staticTexts["How far back?"].firstMatch)
    }

    /// A first link of a tracker of days, with everything there is, copied too.
    @MainActor func testEverythingComesInAndIsCopied() throws {
        let app = open("settings:Weight/health", health: "history")
        askHowFar(app, copies: true)
        let year = starting("The last 12 months", app.buttons), all = starting("Everything Apple Health shares", app.buttons)
        XCTAssertTrue(year.isSelected && year.label.contains("Default"))
        XCTAssertFalse(all.isSelected)
        let box = starting("Also copy the earlier days", app.switches)
        waitFor(box)
        XCTAssertEqual(box.value as? String, "0", "off until it is ticked")
        press(box, in: app)
        XCTAssertEqual(box.value as? String, "1")
        // Ticked for the year, not for all of it.
        press(all, in: app)
        XCTAssertTrue(all.isSelected)
        XCTAssertEqual(box.value as? String, "0")
        press(box, in: app)
        try assertReads(app, ["How far back?", "From today", "The last 12 months", "Everything Apple Health shares", "From a day you pick",
                              "Also copy the earlier days", "Copied figures are public data", "Cancel", "Next"], "How far back")
        press(app.buttons["Next"].firstMatch, in: app)
        waitFor(app.buttons["Done"].firstMatch)
        press(app.buttons["Done"].firstMatch, in: app)
        waitFor(app.buttons["Change how far back"].firstMatch)
        XCTAssertTrue(app.staticTexts["Everything it shares"].firstMatch.exists)
        waitFor(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Copied in from '")).firstMatch)
    }

    /// Of a workout tracker's, only what is ticked, and the two it had already
    /// can't be.
    @MainActor func testTwoPastRunsAreTicked() throws {
        let app = open("settings:Running/health", health: "history", fixture: "workouts")
        askHowFar(app)
        XCTAssertTrue(starting("From today", app.buttons).isSelected)
        XCTAssertFalse(app.buttons["Tick all"].exists || app.buttons["Untick all"].exists)
        press(starting("The last 12 months", app.buttons), in: app)
        let untick = app.buttons["Untick all"].firstMatch
        waitFor(untick)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH ' runs found'")).firstMatch.exists, "the list's name")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Bring in '")).firstMatch.exists)
        press(untick, in: app)
        waitFor(app.buttons["Tick all"].firstMatch)

        let here = app.switches.matching(NSPredicate(format: "label ENDSWITH 'Already here.'")).firstMatch
        scroll(app, to: here)
        XCTAssertFalse(here.isEnabled)
        XCTAssertEqual(here.value as? String, "0")
        let runs = app.switches.matching(NSPredicate(format: "label CONTAINS 'per kilometre' AND NOT (label ENDSWITH 'Already here.')"))
        for one in [0, 1] {
            let run = runs.element(boundBy: one)
            press(run, in: app)
            XCTAssertEqual(run.value as? String, "1", run.label)
        }
        let ticked = runs.element(boundBy: 0).label
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", ticked)).count, 1,
                       "VoiceOver finds one thing of each, the switch")
        press(app.buttons["Bring in 2 runs"].firstMatch, in: app)
        waitFor(app.buttons["Done"].firstMatch)
        press(app.buttons["Done"].firstMatch, in: app)
        waitFor(app.buttons["Choose earlier runs"].firstMatch)
        waitFor(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH 'and 2 earlier runs'")).firstMatch)
    }

    /// Later on, less of it: what goes is said first, and there is no outcome.
    @MainActor func testALaterChangeTakesInLess() {
        let app = open("settings:Weight/health", health: "history")
        askHowFar(app)
        press(starting("Everything Apple Health shares", app.buttons), in: app)
        press(app.buttons["Next"].firstMatch, in: app)
        press(app.buttons["Done"].firstMatch, in: app)

        let change = app.buttons["Change how far back"].firstMatch
        press(change, in: app)
        waitFor(app.staticTexts["How far back?"].firstMatch)
        XCTAssertTrue(starting("Everything Apple Health shares", app.buttons).isSelected, "what is so now")
        let save = app.buttons["Save"].firstMatch
        press(save, in: app)
        waitFor(app.staticTexts["Nothing has changed"].firstMatch)
        press(starting("From today", app.buttons), in: app)
        XCTAssertFalse(app.staticTexts["Nothing has changed"].exists)
        waitFor(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'earlier day' AND label CONTAINS 'leave' AND label CONTAINS 'Weight on this'")).firstMatch)
        press(save, in: app)
        waitFor(app.staticTexts["Saved."].firstMatch)
        XCTAssertTrue(app.staticTexts["How far back?"].waitForNonExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Everything it shares"].exists)
    }

    /// Put away on the step, nothing was written.
    @MainActor func testClosingTheStepCancels() {
        let app = open("settings:Weight/health", health: "history")
        askHowFar(app)
        press(starting("Everything Apple Health shares", app.buttons), in: app)
        press(app.buttons["Cancel"].firstMatch, in: app)
        XCTAssertTrue(app.staticTexts["How far back?"].waitForNonExistence(timeout: 10))
        waitFor(app.buttons["Use Apple Health"].firstMatch)
        XCTAssertTrue(app.staticTexts["Not used"].firstMatch.exists)
        XCTAssertFalse(app.buttons["Change how far back"].exists)
    }

    /// Filled in and saving too: it is still logged by hand, and what is logged
    /// shows, though it goes only into Apple Health.
    @MainActor func testATrackerBothWaysIsStillLoggedByHand() {
        let app = XCUIApplication()
        continueAfterFailure = false
        app.launchArguments = ["-fixture", "default", "-health", "samples", "-route", "/trackers/new/details",
                               "-new-tracker", "health/water"] + Self.usual
        app.launch()
        waitFor(app.staticTexts["What it reads"].firstMatch, 60)
        // Behind the page's foot it says it can be hit, and a tap there is lost.
        let save = starting("Save what you log here", app.switches), next = starting("Next", app.buttons)
        for _ in 0..<8 where !(save.isHittable && save.frame.maxY < next.frame.minY) { app.swipeUp(velocity: .slow) }
        press(save, in: app)
        XCTAssertEqual(save.value as? String, "1")
        press(next, in: app)
        waitFor(app.staticTexts["Want a goal?"].firstMatch)
        press(starting("Next", app.buttons), in: app)
        press(starting("Off your profile", app.buttons), in: app)
        press(app.buttons["Create Water"].firstMatch, in: app)
        press(app.buttons["Continue"].firstMatch, in: app)
        waitFor(app.staticTexts["How far back?"].firstMatch)
        press(app.buttons["Next"].firstMatch, in: app)

        press(app.buttons["Log Water"].firstMatch, in: app)
        waitFor(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'What you log here goes into Apple Health.'")).firstMatch)
        XCTAssertFalse(app.textFields["Note"].exists, "Apple Health keeps no note")
        let set = starting("Set to", app.buttons)
        waitFor(set)
        let before = set.label
        press(app.buttons["10 ml more"].firstMatch, in: app)
        XCTAssertNotEqual(set.label, before)
        let figure = set.label.replacingOccurrences(of: "Set to ", with: "")
        press(set, in: app)
        waitFor(app.descendants(matching: .any)["Latest, \(figure)"].firstMatch)
    }

    /// From its row in Settings: it has no address.
    @MainActor private func openReview() -> XCUIApplication {
        let app = open("/settings", health: "linked")
        let row = starting("Apple Health", app.buttons)
        waitFor(row, 60)
        press(row, in: app)
        waitFor(app.staticTexts["What Apple Health allows"].firstMatch)
        return app
    }

    @MainActor func testTheAppleHealthScreenOpensOneAndStopsThemAll() {
        let app = openReview()
        let run = starting("Run", app.buttons)
        waitFor(run, 60)
        press(run, in: app)
        waitFor(app.buttons["Change it"].firstMatch)
        // A tracker's pages are Trackers', so the list is still in You.
        app.buttons["You"].firstMatch.tap()

        press(app.buttons["Stop everything"].firstMatch, in: app)
        waitFor(app.buttons["Keep using it"].firstMatch)
        XCTAssertTrue(app.staticTexts["Anything linked only on another device stays linked there."].firstMatch.exists)
        // The page's own is under it.
        app.button("Stop everything", beside: app.buttons["Keep using it"].firstMatch)?.tap()
        waitFor(app.staticTexts["None of your trackers use Apple Health now."].firstMatch)
        waitFor(app.buttons["New tracker from Apple Health"].firstMatch)
    }

    /// New tracker's way in: what it reads, then Apple Health is asked, then it
    /// is made.
    @MainActor func testANewTrackerFromAppleHealth() {
        let app = open("/trackers/new", health: "samples")
        waitFor(app.staticTexts["What do you want to track?"].firstMatch, 60)
        let kind = starting("From Apple Health", app.buttons)
        press(kind, in: app)
        XCTAssertTrue(kind.isSelected)
        press(starting("Next", app.buttons), in: app)
        waitFor(app.staticTexts["What it reads"].firstMatch)
        // Next says what is missing.
        press(starting("Next", app.buttons), in: app)
        waitFor(app.staticTexts["Pick what it reads to continue"].firstMatch)
        let steps = starting("Steps", app.buttons)
        press(steps, in: app)
        XCTAssertTrue(steps.isSelected)
        let name = app.textFields["Name"].firstMatch
        waitFor(name)
        XCTAssertEqual(name.value as? String, "Steps")
        // Named, and with no emoji: a Health type that is no workout brings none (D-36).
        press(app.buttons["Pick an emoji"].firstMatch, in: app)
        let emoji = app.searchFields["Search every emoji"].firstMatch
        waitFor(emoji)
        emoji.tap()
        // Return in its search takes the first answer.
        emoji.typeText("foot\n")
        press(starting("Use ", app.buttons), in: app)
        XCTAssertTrue(emoji.waitForNonExistence(timeout: 10))
        press(starting("Next", app.buttons), in: app)
        waitFor(app.staticTexts["Want a goal?"].firstMatch)
        press(starting("Next", app.buttons), in: app)
        waitFor(app.staticTexts["When, and who sees it"].firstMatch)
        press(starting("Copied into the tracker", app.buttons), in: app)
        // Nothing is chosen for who can see it, and Create says so.
        press(app.buttons["Create Steps"].firstMatch, in: app)
        waitFor(app.staticTexts["Pick who can see it to continue"].firstMatch)
        press(starting("Off your profile", app.buttons), in: app)
        press(app.buttons["Create Steps"].firstMatch, in: app)
        waitFor(app.buttons["Copy them"].firstMatch)
        press(starting("Keep on this", app.buttons), in: app)
        waitFor(app.staticTexts["Apple Health asks next"].firstMatch)
        press(app.buttons["Continue"].firstMatch, in: app)
        waitFor(app.staticTexts["How far back?"].firstMatch)
        press(app.buttons["Next"].firstMatch, in: app)
        // It goes in a few seconds, so it is looked for first.
        waitFor(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Steps is ready. It fills in from Apple Health'")).firstMatch)
        XCTAssertTrue(app.staticTexts["When, and who sees it"].waitForNonExistence(timeout: 15))
        waitFor(app.staticTexts["Steps"].firstMatch)
        waitFor(app.staticTexts["Its figures"].firstMatch)
    }

    @MainActor func testFirstRunAsksOnlyForWhatWasTicked() {
        let app = XCUIApplication()
        continueAfterFailure = false
        app.launchArguments = ["-fixture", "first-run", "-health", "samples", "-first-run", "health"] + Self.usual
        app.launch()
        waitFor(app.staticTexts["Fill some in from Apple Health?"].firstMatch, 90)
        let switches = app.switches.allElementsBoundByIndex.filter { $0.isHittable }
        XCTAssertFalse(switches.isEmpty)
        XCTAssertTrue(switches.allSatisfy { $0.value as? String == "0" }, "none is ticked for you")
        switches[0].tap()
        press(app.buttons["Next"].firstMatch, in: app)
        waitFor(app.staticTexts["Apple Health asks next"].firstMatch)
        press(app.buttons["Continue"].firstMatch, in: app)
        waitFor(app.staticTexts["How friends see you"].firstMatch)
    }

    /// Nothing runs past the side at the largest text, on the sheet as well.
    @MainActor func testTheLargestTextStaysOnThePage() throws {
        let app = open("settings:Weight/health", health: "samples",
                       ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        waitFor(app.staticTexts["Not used"].firstMatch, 60)
        try assertFits(app, "the section")
        press(app.buttons["Use Apple Health"].firstMatch, in: app)
        waitFor(app.buttons["Next"].firstMatch)
        try assertFits(app, "the choices")
        press(app.buttons["Next"].firstMatch, in: app)
        waitFor(app.buttons["Continue"].firstMatch)
        try assertFits(app, "the explainer")
        press(app.buttons["Continue"].firstMatch, in: app)
        waitFor(app.staticTexts["How far back?"].firstMatch)
        press(starting("From a day you pick", app.buttons), in: app)
        try assertFits(app, "how far back")
        press(app.buttons["Next"].firstMatch, in: app)
        waitFor(app.buttons["Done"].firstMatch)
        try assertFits(app, "the outcome")

        let runs = open("settings:Running/health", health: "history", fixture: "workouts",
                        ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "-health-sheet", "history"])
        waitFor(runs.buttons["Untick all"].firstMatch, 60)
        scroll(runs, to: runs.switches.matching(NSPredicate(format: "label ENDSWITH 'Already here.'")).firstMatch)
        try assertFits(runs, "the past runs")
    }

    @MainActor func testItPassesTheSystemsAudit() throws {
        let review = openReview()
        waitFor(review.buttons["Stop everything"].firstMatch, 60)
        try auditThemes(review, "Apple Health")

        let app = open("settings:Weight/health", health: "samples")
        waitFor(app.buttons["Use Apple Health"].firstMatch, 60)
        try auditThemes(app, "the section")
        press(app.buttons["Use Apple Health"].firstMatch, in: app)
        waitFor(app.buttons["Next"].firstMatch)
        try auditThemes(app, "the choices", isSheet: true)
        press(app.buttons["Next"].firstMatch, in: app)
        waitFor(app.buttons["Continue"].firstMatch)
        try auditThemes(app, "the explainer", isSheet: true)
        press(app.buttons["Continue"].firstMatch, in: app)
        waitFor(app.staticTexts["How far back?"].firstMatch)
        press(starting("From a day you pick", app.buttons), in: app)
        try auditThemes(app, "how far back", isSheet: true)
        press(app.buttons["Next"].firstMatch, in: app)
        waitFor(app.buttons["Done"].firstMatch)
        try auditThemes(app, "the outcome", isSheet: true)

        let runs = open("settings:Running/health", health: "history", fixture: "workouts", Self.usual + ["-health-sheet", "history"])
        waitFor(runs.buttons["Untick all"].firstMatch, 60)
        try auditThemes(runs, "the past runs", isSheet: true)
    }
}
