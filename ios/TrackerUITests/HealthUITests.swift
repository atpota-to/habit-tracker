// Apple Health's opt-in, as a finger meets it (docs/ios/port/
// 25-health-opt-in.md §3 to §6), over samples in memory: an existing tracker
// linked from its settings, changed and stopped, the Apple Health screen, and
// first run's step. What each writes is HealthLinkModelTests' and
// FirstRunViewModelTests'; Apple's own sheet isn't drawn here.

import XCTest

nonisolated final class HealthUITests: XCTestCase {
    /// At the usual text size, whatever the device was left at.
    private static let usual = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]

    @MainActor private func open(_ route: String, health: String, _ arguments: [String] = usual) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-route", route, "-fixture", "default", "-health", health] + arguments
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

    /// Filled in and saving too: it is still logged by hand, and what is logged
    /// shows, though it goes only into Apple Health.
    @MainActor func testATrackerBothWaysIsStillLoggedByHand() {
        let app = XCUIApplication()
        continueAfterFailure = false
        app.launchArguments = ["-fixture", "default", "-health", "samples", "-route", "/trackers/new/details",
                               "-new-tracker", "health/water"] + Self.usual
        app.launch()
        waitFor(app.staticTexts["What it reads"].firstMatch, 60)
        press(starting("Save what you log here", app.switches), in: app)
        press(starting("Next", app.buttons), in: app)
        waitFor(app.staticTexts["Want a goal?"].firstMatch)
        press(starting("Next", app.buttons), in: app)
        press(app.buttons["Create Water"].firstMatch, in: app)
        press(app.buttons["Continue"].firstMatch, in: app)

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
        let answers = app.buttons.matching(NSPredicate(format: "label == 'Stop everything'")).allElementsBoundByIndex
        answers.first { $0.frame.minX > app.buttons["Keep using it"].firstMatch.frame.maxX }?.tap()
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
        press(starting("Next", app.buttons), in: app)
        waitFor(app.staticTexts["Want a goal?"].firstMatch)
        press(starting("Next", app.buttons), in: app)
        waitFor(app.staticTexts["When, and who sees it"].firstMatch)
        press(starting("Copied into the tracker", app.buttons), in: app)
        press(app.buttons["Create Steps"].firstMatch, in: app)
        waitFor(app.buttons["Copy them"].firstMatch)
        press(starting("Keep on this", app.buttons), in: app)
        waitFor(app.staticTexts["Apple Health asks next"].firstMatch)
        press(app.buttons["Continue"].firstMatch, in: app)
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
        try checkWidth(app, "the section")
        press(app.buttons["Use Apple Health"].firstMatch, in: app)
        waitFor(app.buttons["Next"].firstMatch)
        try checkWidth(app, "the choices")
        press(app.buttons["Next"].firstMatch, in: app)
        waitFor(app.buttons["Continue"].firstMatch)
        try checkWidth(app, "the explainer")
        press(app.buttons["Continue"].firstMatch, in: app)
        waitFor(app.buttons["Done"].firstMatch)
        try checkWidth(app, "the outcome")
    }

    @MainActor private func checkWidth(_ app: XCUIApplication, _ what: String) throws {
        let width = app.frame.width
        func check(_ element: any XCUIElementSnapshot) {
            if [.button, .textField, .staticText, .radioButton, .switch].contains(element.elementType), !element.frame.isEmpty {
                XCTAssertLessThanOrEqual(element.frame.maxX, width + 0.5, "\(what): \(element.label)")
                XCTAssertGreaterThanOrEqual(element.frame.minX, -0.5, "\(what): \(element.label)")
            }
            element.children.forEach(check)
        }
        for scroll in app.scrollViews.allElementsBoundByIndex where scroll.exists { check(try scroll.snapshot()) }
    }

    @MainActor func testItPassesTheSystemsAudit() throws {
        // Words it reads off the picture are looked for on a page alone: round
        // a sheet it finds the page's own.
        func audit(_ app: XCUIApplication, _ what: String, isSheet: Bool = false) throws {
            let kinds: XCUIAccessibilityAuditType = [.hitRegion, .sufficientElementDescription, .trait]
            try app.performAccessibilityAudit(for: isSheet ? kinds : kinds.union(.elementDetection)) { issue in
                XCTContext.runActivity(named: "\(what): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                return issue.element?.elementType == .tabBar
            }
        }
        let review = openReview()
        waitFor(review.buttons["Stop everything"].firstMatch, 60)
        try audit(review, "Apple Health")

        let app = open("settings:Weight/health", health: "samples")
        waitFor(app.buttons["Use Apple Health"].firstMatch, 60)
        try audit(app, "the section")
        press(app.buttons["Use Apple Health"].firstMatch, in: app)
        waitFor(app.buttons["Next"].firstMatch)
        try audit(app, "the choices", isSheet: true)
        press(app.buttons["Next"].firstMatch, in: app)
        waitFor(app.buttons["Continue"].firstMatch)
        try audit(app, "the explainer", isSheet: true)
        press(app.buttons["Continue"].firstMatch, in: app)
        waitFor(app.buttons["Done"].firstMatch)
        try audit(app, "the outcome", isSheet: true)
    }
}
