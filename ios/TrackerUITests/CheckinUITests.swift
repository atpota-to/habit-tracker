// A check-in as a finger meets it (docs/ios/port/11-screens-home-checkin.md §4
// and §5): each kind of card answered in turn, the ways round an answer, and
// the summary they come to. What each answer writes is CheckinFlowStoreTests';
// what each card says, CheckinFaceTests' and CheckinCardsTests'.

import XCTest

nonisolated final class CheckinUITests: XCTestCase {
    /// - Parameter offline: The network goes once the account has loaded.
    @MainActor private func open(_ route: String = "/check-in/evening", fixture: String = "default", offline: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture, "-route", route] + (offline ? ["-offline"] : [])
        // The sample account's own time zone, wherever the simulator is.
        app.launchEnvironment["TZ"] = "Europe/London"
        app.launch()
        return app
    }

    /// The card whose question this is.
    @MainActor private func asks(_ question: String, in app: XCUIApplication, _ timeout: TimeInterval = 10) {
        XCTAssertTrue(app.staticTexts[question].waitForExistence(timeout: timeout), "asks \(question)")
    }

    @MainActor private func press(_ label: String, in app: XCUIApplication) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "has \(label)")
        button.tap()
    }

    @MainActor private func field(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "elementType IN %@", [XCUIElement.ElementType.textView, .textField].map(\.rawValue))).firstMatch
    }

    /// Every tracker the evening asks about, one after another, to the summary.
    @MainActor func testAWholeCheckIn() {
        let app = open(offline: true)
        asks("How many glasses of water today?", in: app, 60)
        XCTAssertTrue(app.staticTexts["1 of 6"].exists)
        press("Log 5 glasses", in: app)
        asks("Did you stretch today?", in: app)
        press("Yes", in: app)
        asks("How was today, overall?", in: app)
        press("4, Good", in: app)
        asks("How far did you run?", in: app)
        press("Log 5.9 km", in: app)
        asks("Did you train today?", in: app)
        press("Log the same again", in: app)
        asks("Anything from the garden today?", in: app)
        let note = field(in: app)
        note.tap()
        note.typeText("First frost on the beans")
        press("Log the note", in: app)
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
        press("Done", in: app)
        XCTAssertTrue(app.buttons["Done"].waitForNonExistence(timeout: 10))
    }

    /// A note, Undo, No, Later, a skip and Back.
    @MainActor func testTheWaysRoundAnAnswer() {
        let app = open(offline: true)
        asks("How many glasses of water today?", in: app, 60)
        press("Log 5 glasses", in: app)
        asks("Did you stretch today?", in: app)
        press("Undo Water", in: app)
        asks("How many glasses of water today?", in: app)

        press("Add a note", in: app)
        let note = field(in: app)
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        note.tap()
        note.typeText("Mostly tea")
        press("Keep the note", in: app)
        XCTAssertTrue(app.buttons["Keep the note"].waitForNonExistence(timeout: 10))
        press("Log 5 glasses", in: app)

        asks("Did you stretch today?", in: app)
        press("No, not today", in: app)
        asks("How was today, overall?", in: app)
        press("Later", in: app)
        asks("How far did you run?", in: app)
        press("No run today", in: app)
        asks("Did you train today?", in: app)
        press("Back", in: app)
        asks("How far did you run?", in: app)
        press("Log 5.9 km", in: app)
        asks("Did you train today?", in: app)
        press("Change it first", in: app)
        press("Log 2 rows", in: app)
        asks("Anything from the garden today?", in: app)
        press("Nothing today", in: app)
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", "one for later. Tap any to change it.")).firstMatch.exists)
    }

    /// A number pad has no Return: what logs the figure stands over it.
    @MainActor func testAFigureTypedIsLoggedWithoutPuttingTheKeyboardAway() {
        let app = open(fixture: "evening:3", offline: true)
        asks("How far did you run?", in: app, 60)
        app.descendants(matching: .any).matching(NSPredicate(format: "label == 'How far did you run?' AND value BEGINSWITH '5.9'")).firstMatch.tap()
        let figure = app.textFields.firstMatch
        XCTAssertTrue(figure.waitForExistence(timeout: 10))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        figure.typeText("7.5")
        let log = app.buttons["Log 7.5 km"]
        XCTAssertTrue(log.waitForExistence(timeout: 10))
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        XCTAssertLessThanOrEqual(log.frame.maxY, app.keyboards.firstMatch.frame.minY)
        log.tap()
        asks("Did you train today?", in: app)
    }

    /// Leaving writes nothing more, and the check-in carries on from there.
    @MainActor func testLeavingAndCarryingOn() {
        let app = open()
        asks("How many glasses of water today?", in: app, 60)
        press("Log 5 glasses", in: app)
        asks("Did you stretch today?", in: app)
        press("Leave the check-in. Answers so far are saved", in: app)
        XCTAssertTrue(app.staticTexts["Did you stretch today?"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 10))
    }

    /// An answer on the summary opens its card again, and Leave goes back to it.
    @MainActor func testASummaryRowChangesItsAnswer() {
        let app = open("/check-in/evening/done", fixture: "evening:done")
        let water = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Water'")).firstMatch
        XCTAssertTrue(water.waitForExistence(timeout: 60))
        water.tap()
        asks("How many glasses of water today?", in: app)
        press("Leave the check-in. Answers so far are saved", in: app)
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
        XCTAssertTrue(water.waitForExistence(timeout: 10))
    }

    /// Wide enough, an iPad has the evening's list and the week beside the card,
    /// and what is answered there opens again.
    @MainActor func testTheColumnsBesideTheCardOnIPad() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = open(fixture: "evening:2")
        asks("How was today, overall?", in: app, 60)
        XCTAssertTrue(app.staticTexts["Tonight"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["Mood, this week"].firstMatch.exists)
        let water = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Water'")).firstMatch
        XCTAssertTrue(water.exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        water.tap()
        asks("How many glasses of water today?", in: app)
    }

    @MainActor func testTheCardsPassTheSystemsAudit() throws {
        for (route, fixture, first) in [
            ("/check-in/evening", "default", "How many glasses of water today?"),
            ("/check-in/evening", "evening:2", "How was today, overall?"),
            ("/check-in/evening", "evening:4", "Did you train today?"),
            ("/check-in/evening/done", "evening:done", "Done"),
        ] {
            let app = open(route, fixture: fixture)
            XCTAssertTrue(app.descendants(matching: .any)[first].firstMatch.waitForExistence(timeout: 60))
            try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) { issue in
                XCTContext.runActivity(named: "\(fixture): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                // How far along it is: there is nothing there to press.
                return issue.auditType == .hitRegion && issue.element?.label == "Check-in progress"
            }
        }
    }
}
