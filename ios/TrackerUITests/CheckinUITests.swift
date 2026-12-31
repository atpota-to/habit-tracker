// A check-in as a finger meets it (docs/ios/port/11-screens-home-checkin.md §4
// and §5): each kind of card answered in turn, the ways round an answer, and
// the summary they come to. What each answer writes is CheckinFlowStoreTests';
// what each card says, CheckinFaceTests' and CheckinCardsTests'.

import XCTest

nonisolated final class CheckinUITests: XCTestCase {
    @MainActor private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// - Parameter offline: The network goes once the account has loaded.
    @MainActor private func open(
        _ route: String = "/check-in/evening", fixture: String = "default", offline: Bool = false, arguments: [String] = []
    ) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture, "-route", route] + (offline ? ["-offline"] : []) + arguments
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
        // By its name: the card's own number, under the sheet, is a field too.
        let note = app.textFields["Note"]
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
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", "one for later. \(isPad ? "Choose" : "Tap") any to change it.")).firstMatch.exists)
    }

    /// Leaving writes nothing more, and the check-in carries on from there.
    @MainActor func testLeavingAndCarryingOn() {
        let app = open()
        asks("How many glasses of water today?", in: app, 60)
        press("Log 5 glasses", in: app)
        asks("Did you stretch today?", in: app)
        press("Leave the check-in. Answers so far are saved", in: app)
        XCTAssertTrue(app.staticTexts["Did you stretch today?"].waitForNonExistence(timeout: 10))
        // Home, under it, says the rest is to do.
        let carryOn = app.buttons["Continue"].firstMatch
        XCTAssertTrue(carryOn.waitForExistence(timeout: 10))
        carryOn.tap()
        asks("Did you stretch today?", in: app)
        XCTAssertTrue(app.staticTexts["2 of 6"].exists)
    }

    /// The keyboard never stands over the card's own button, and a form's field
    /// is whole above it.
    @MainActor func testTypingKeepsTheButtonInReach() {
        var app = open(fixture: "evening:3")
        asks("How far did you run?", in: app, 60)
        app.descendants(matching: .any)["Run, in km"].firstMatch.tap()
        let figure = field(in: app)
        XCTAssertTrue(figure.waitForExistence(timeout: 10))
        figure.typeText("7.5")
        inReach(app.buttons["Log 7.5 km"], in: app)
        app.buttons["Log 7.5 km"].tap()
        // The next card starts at its question.
        asks("Did you train today?", in: app)
        XCTAssertTrue(app.staticTexts["Did you train today?"].isHittable)
        press("Change it first", in: app)
        press("Add a row", in: app)
        let exercise = app.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Exercise'")).element(boundBy: 2)
        XCTAssertTrue(exercise.waitForExistence(timeout: 10))
        if !exercise.isHittable { app.swipeUp(velocity: .slow) }
        exercise.tap()
        exercise.typeText("Deadlift")
        inReach(exercise, in: app, clearance: 10)

        app = open(fixture: "evening:5")
        asks("Anything from the garden today?", in: app, 60)
        field(in: app).tap()
        field(in: app).typeText("First frost")
        inReach(app.buttons["Log the note"], in: app)
    }

    /// Whole above the keyboard, where there is one on the screen.
    @MainActor private func inReach(_ element: XCUIElement, in app: XCUIApplication, clearance: CGFloat = 0) {
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        let keyboard = app.keyboards.firstMatch
        if keyboard.waitForExistence(timeout: 5) {
            let isClear = NSPredicate { _, _ in element.frame.maxY + clearance <= keyboard.frame.minY }
            let waited = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: isClear, object: nil)], timeout: 5)
            keep(app.screenshot(), "\(element.label) over the keyboard")
            XCTAssertEqual(waited, .completed, "\(element.frame) is over \(keyboard.frame)")
        }
        XCTAssertTrue(element.isHittable)
    }

    @MainActor private func keep(_ screenshot: XCUIScreenshot, _ name: String) {
        let shot = XCTAttachment(screenshot: screenshot)
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The single keys and the arrow, on a hardware keyboard.
    @MainActor func testTheKeysOnIPad() throws {
        try XCTSkipUnless(isPad)
        let app = open(fixture: "evening:2")
        asks("How was today, overall?", in: app, 60)
        app.typeKey("4", modifierFlags: [])
        asks("How far did you run?", in: app)
        app.typeKey(.leftArrow, modifierFlags: [])
        asks("How was today, overall?", in: app)
        app.typeKey("l", modifierFlags: [])
        asks("How far did you run?", in: app)
        app.typeKey("n", modifierFlags: [])
        XCTAssertTrue(app.buttons["Keep the note"].waitForExistence(timeout: 10))
        XCTAssertTrue(HardwareKey.escape.press())
        XCTAssertTrue(app.buttons["Keep the note"].waitForNonExistence(timeout: 10))
        // A figure written keeps the arrows; Esc puts it back before it leaves.
        let log = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log '")).firstMatch
        app.descendants(matching: .any)["Run, in km"].firstMatch.tap()
        app.typeText("7.5")
        XCTAssertTrue(HardwareKey.enter.press())
        XCTAssertTrue(app.textFields["Run, in km"].waitForNonExistence(timeout: 10))
        // Whatever would take the focus from it has had its turn.
        sleep(1)
        XCTAssertTrue(HardwareKey.leftArrow.press())
        XCTAssertTrue(log.wait(for: \.label, toEqual: "Log 7.4 km", timeout: 5), log.label)
        app.descendants(matching: .any)["Run, in km"].firstMatch.tap()
        app.typeText("9")
        XCTAssertTrue(HardwareKey.escape.press())
        XCTAssertTrue(app.textFields["Run, in km"].waitForNonExistence(timeout: 10))
        XCTAssertEqual(log.label, "Log 7.4 km")
        XCTAssertTrue(HardwareKey.escape.press())
        XCTAssertTrue(app.staticTexts["How far did you run?"].waitForNonExistence(timeout: 10))
    }

    /// A page opened from a check-in has it behind it.
    @MainActor func testBackFromAPageIsTheSummaryAgain() {
        let app = open("/check-in/evening/done", fixture: "evening:done")
        let race = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Autumn kilometres'")).firstMatch
        XCTAssertTrue(race.waitForExistence(timeout: 60))
        race.tap()
        XCTAssertTrue(app.buttons["Done"].waitForNonExistence(timeout: 10))
        let back = app.buttons["BackButton"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        back.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
        XCTAssertTrue(race.waitForExistence(timeout: 10))
    }

    /// Answers given after midnight are yesterday's.
    @MainActor func testLastNightIsFinishedInTheMorning() {
        let app = open(fixture: "evening:4", arguments: ["-clock", "2026-10-19T07:30"])
        asks("Did you train yesterday?", in: app, 60)
        press("Log the same again", in: app)
        asks("Anything from the garden yesterday?", in: app)
        press("Nothing yesterday", in: app)
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
        keep(app.screenshot(), "Last night, finished in the morning")
    }

    /// The cards are dark in both themes. The summary they come to is in the
    /// app's own, and so is the clock over it.
    @MainActor func testTheSummaryIsInTheAppsTheme() {
        XCUIDevice.shared.appearance = .light
        let app = open(fixture: "evening:5")
        asks("Anything from the garden today?", in: app, 60)
        XCTAssertLessThan(pageLight(), 0.3)
        press("Nothing today", in: app)
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
        let light = NSPredicate { [self] _, _ in MainActor.assumeIsolated { pageLight() > 0.9 } }
        let clock = NSPredicate { [self] _, _ in MainActor.assumeIsolated { darkestOfTheClock() < 0.3 } }
        wait(for: [XCTNSPredicateExpectation(predicate: light, object: nil), XCTNSPredicateExpectation(predicate: clock, object: nil)], timeout: 10)
    }

    /// How light the page is by its left edge, half way down, from 0 to 1.
    @MainActor private func pageLight() -> CGFloat {
        let height = XCUIScreen.main.screenshot().image.size.height
        return lights(in: CGRect(x: 4, y: height / 2, width: 1, height: 1)).first ?? 0
    }

    /// The darkest point where the status bar has the time.
    @MainActor private func darkestOfTheClock() -> CGFloat {
        lights(in: CGRect(x: 8, y: 4, width: 130, height: isPad ? 20 : 48)).min() ?? 1
    }

    /// How light each point of a part of the screen is, from 0 to 1.
    @MainActor private func lights(in part: CGRect) -> [CGFloat] {
        let image = XCUIScreen.main.screenshot().image
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let drawn = UIGraphicsImageRenderer(size: part.size, format: format).image { _ in image.draw(at: CGPoint(x: -part.minX, y: -part.minY)) }
        guard let cg = drawn.cgImage, let data = cg.dataProvider?.data as Data? else { return [] }
        return (0 ..< cg.height).flatMap { y in
            (0 ..< cg.width).map { x in
                let at = y * cg.bytesPerRow + x * 4
                return (CGFloat(data[at]) + CGFloat(data[at + 1]) + CGFloat(data[at + 2])) / (3 * 255)
            }
        }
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
        try XCTSkipUnless(isPad)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = open(fixture: "evening:2")
        asks("How was today, overall?", in: app, 60)
        XCTAssertTrue(app.staticTexts["Tonight"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["Mood, this week"].firstMatch.exists)
        let water = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Water'")).firstMatch
        XCTAssertTrue(water.exists)
        keep(app.screenshot(), "The columns beside the card")
        water.tap()
        asks("How many glasses of water today?", in: app)
    }

    @MainActor func testTheCardsPassTheSystemsAudit() throws {
        try audit("evening:1", "Did you stretch today?")
        try audit("evening:2", "How was today, overall?") { app in
            try self.assertReads(app, ["Stretch: done", "Undo Stretch", "Add a note to Stretch", "How was today, overall?"], "evening:2")
        }
        try audit("evening:3", "How far did you run?")
    }

    @MainActor func testTheFormsAndTheSummaryPassTheSystemsAudit() throws {
        try audit("evening:4", "Did you train today?")
        try audit("evening:5", "Anything from the garden today?")
        try audit("evening:done", "Done", route: "/check-in/evening/done")
    }

    @MainActor private func audit(
        _ fixture: String, _ first: String, route: String = "/check-in/evening", also: (XCUIApplication) throws -> Void = { _ in }
    ) throws {
        let app = open(route, fixture: fixture)
        XCTAssertTrue(app.descendants(matching: .any)[first].firstMatch.waitForExistence(timeout: 60))
        try also(app)
        try auditThemes(app, fixture)
    }
}
