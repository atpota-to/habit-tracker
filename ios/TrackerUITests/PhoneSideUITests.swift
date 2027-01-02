// A phone on its side (docs/ios/port/10-design-system.md §6.1): Home, a
// check-in to its summary, New tracker to its end and a log, both ways up. On
// a card and over a keyboard nothing is scrolled for: what there is to press,
// and what is being typed, is on screen.

import XCTest

nonisolated final class PhoneSideUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        try await MainActor.run {
            try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "an iPad's page is wide both ways up")
            XCUIDevice.shared.orientation = .landscapeLeft
        }
    }

    override func tearDown() async throws { await MainActor.run { XCUIDevice.shared.orientation = .portrait } }

    @MainActor func testADayOnItsSide() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-route", "/"]
        app.launchEnvironment["TZ"] = "Europe/London"
        app.launch()
        XCTAssertTrue(app.buttons["Start"].firstMatch.waitForExistence(timeout: 60))
        XCTAssertGreaterThan(app.frame.width, app.frame.height, "on its side")
        reach("Start", in: app).tap()

        press("Log 5 glasses", in: app)
        press("Yes", in: app)
        press("4, Good", in: app)
        // The figure written in, with Log beside the keyboard.
        let figure = app.descendants(matching: .any)["Run, in km"].firstMatch
        XCTAssertTrue(figure.waitForExistence(timeout: 10))
        figure.tap()
        let distance = app.textFields["Run, in km"]
        XCTAssertTrue(distance.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        distance.typeText("7.2")
        isInView(distance, in: app)
        press("Log 7.2 km", in: app)
        press("Log the same again", in: app)
        // Turned over with a note begun: it is still there, and still being typed.
        let note = app.descendants(matching: .any).matching(NSPredicate(
            format: "elementType IN %@ AND label == 'Anything from the garden today?'",
            [XCUIElement.ElementType.textView, .textField].map(\.rawValue))).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        note.tap()
        note.typeText("First frost")
        isInView(note, in: app)
        XCUIDevice.shared.orientation = .landscapeRight
        note.typeText(" on the beans")
        XCTAssertEqual(note.value as? String, "First frost on the beans")
        press("Log the note", in: app)
        press("Done", in: app)
        XCTAssertTrue(app.buttons["Done"].waitForNonExistence(timeout: 10))

        // New tracker, from the plus over Trackers.
        app.tabBars.buttons["Trackers"].firstMatch.tap()
        app.tabBars.buttons["Log or start something"].firstMatch.tap()
        reach("New tracker", in: app).tap()
        XCTAssertTrue(app.staticTexts["What do you want to track?"].waitForExistence(timeout: 10))
        reach("A count", beginning: true, in: app).tap()
        press("Next", in: app)
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText("Glasses")
        isInView(name, in: app)
        // Return is Next: named, it asks for its emoji (D-37).
        name.typeText("\n")
        let emoji = app.searchFields["Search every emoji"].firstMatch
        XCTAssertTrue(emoji.waitForExistence(timeout: 10))
        emoji.tap()
        // Return in its search takes the first answer.
        emoji.typeText("milk\n")
        let use = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Use '")).firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 10))
        use.tap()
        XCTAssertTrue(emoji.waitForNonExistence(timeout: 10))
        press("Next: goal", in: app)
        press("Next: when and who", in: app)
        press("Create Glasses", in: app)
        XCTAssertTrue(app.staticTexts["Glasses is ready."].waitForExistence(timeout: 10))

        // A log, from the plus over Home.
        app.navigationBars.buttons["Trackers"].firstMatch.tap()
        app.tabBars.buttons["Home"].firstMatch.tap()
        app.tabBars.buttons["Log or start something"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Log something"].waitForExistence(timeout: 10))
        reach("More trackers, or another day", in: app).tap()
        reach("Weight", in: app).tap()
        press("Set to 71.4 kg", in: app)
        XCTAssertTrue(app.staticTexts["Logged 71.4 kg of Weight"].waitForExistence(timeout: 10))
    }

    // MARK: Ways

    /// Presses what is on screen already. The other places keep their pages, and
    /// theirs may have a button of the same name.
    @MainActor private func press(_ label: String, in app: XCUIApplication, line: UInt = #line) {
        let named = app.buttons.matching(NSPredicate(format: "label == %@", label))
        XCTAssertTrue(named.firstMatch.waitForExistence(timeout: 10), "has \(label)", line: line)
        var button: XCUIElement?
        let end = Date(timeIntervalSinceNow: 15)
        repeat { button = named.allElementsBoundByIndex.last(where: \.isHittable) } while button == nil && Date() < end
        guard let button else { return XCTFail("\(label) at \(named.firstMatch.frame)", line: line) }
        isInView(button, in: app, line: line)
        button.tap()
    }

    /// Whole, clear of the camera, the home indicator and the keyboard.
    @MainActor private func isInView(_ element: XCUIElement, in app: XCUIApplication, line: UInt = #line) {
        let keyboard = app.keyboards.firstMatch, window = app.frame
        let end = keyboard.exists && keyboard.frame.height > 100 ? keyboard.frame.minY : window.maxY - 20
        let room = CGRect(x: 55, y: 0, width: window.width - 110, height: end)
        XCTAssertTrue(room.insetBy(dx: -1, dy: -1).contains(element.frame), "\(element) at \(element.frame), in \(room)", line: line)
    }

    /// Scrolls the page until the button is clear of its foot, under which it
    /// would call itself hittable. A swipe over the whole app would begin in that
    /// foot, and scroll nothing; one let go of as it moves would go on past what
    /// is looked for.
    @MainActor private func reach(_ label: String, beginning: Bool = false, in app: XCUIApplication, line: UInt = #line) -> XCUIElement {
        let button = app.buttons.matching(NSPredicate(format: beginning ? "label BEGINSWITH %@" : "label == %@", label)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "has \(label)", line: line)
        let room = 0...(app.frame.height - 100)
        for _ in 0..<12 where !(room.contains(button.frame.minY) && room.contains(button.frame.maxY)) {
            let isUnder = button.frame.maxY > room.upperBound
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: isUnder ? 0.6 : 0.35)).press(
                forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: isUnder ? 0.35 : 0.6)),
                withVelocity: .default, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(button.isHittable, "\(label) at \(button.frame)", line: line)
        return button
    }
}
