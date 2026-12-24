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

        let fill = app.switches["Fill it in from Apple Health"].firstMatch, next = app.buttons["Next"].firstMatch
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
        press(app.radioButtons.matching(NSPredicate(format: "label BEGINSWITH 'Copied into the tracker'")).firstMatch, in: app)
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

    /// From its row in Settings: it has no address.
    @MainActor private func openReview() -> XCUIApplication {
        let app = open("/settings", health: "linked")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Apple Health'")).firstMatch
        waitFor(row, 60)
        press(row, in: app)
        waitFor(app.staticTexts["What Apple Health allows"].firstMatch)
        return app
    }

    @MainActor func testTheAppleHealthScreenOpensOneAndStopsThemAll() {
        let app = openReview()
        let run = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Run'")).firstMatch
        waitFor(run, 60)
        press(run, in: app)
        waitFor(app.buttons["Change it"].firstMatch)
        app.navigationBars.buttons.firstMatch.tap()

        press(app.buttons["Stop everything"].firstMatch, in: app)
        waitFor(app.buttons["Keep using it"].firstMatch)
        XCTAssertTrue(app.staticTexts["Anything linked only on another device stays linked there."].firstMatch.exists)
        app.buttons.matching(identifier: "Stop everything").allElementsBoundByIndex.last?.tap()
        waitFor(app.staticTexts["None of your trackers use Apple Health now."].firstMatch)
        waitFor(app.buttons["New tracker from Apple Health"].firstMatch)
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
        func audit(_ app: XCUIApplication, _ what: String) throws {
            try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) { issue in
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
        try audit(app, "the choices")
        press(app.buttons["Next"].firstMatch, in: app)
        waitFor(app.buttons["Continue"].firstMatch)
        try audit(app, "the explainer")
        press(app.buttons["Continue"].firstMatch, in: app)
        waitFor(app.buttons["Done"].firstMatch)
        try audit(app, "the outcome")
    }
}
