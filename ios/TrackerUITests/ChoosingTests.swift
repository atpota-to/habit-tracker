// What a press, a key and VoiceOver do to the primitives that choose, open and
// frame (docs/ios/port/10-design-system.md §9.4, §9.7, §9.12), over the design
// gallery's examples. The audits are GalleryAuditTests'.

import XCTest

nonisolated final class ChoosingTests: XCTestCase {
    @MainActor private func open(_ section: String, _ group: String, _ more: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-gallery", "\(section)/\(group)", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
        ] + more
        app.launch()
        return app
    }

    // MARK: Star rating

    /// The one custom control: a slider of half stars, by keys, by a tap and by
    /// VoiceOver's swipes.
    @MainActor func testStarsTakeKeysTapsAndSwipes() {
        let app = open("choosing", "Star rating")
        let stars = app.descendants(matching: .any)["Your stars"].firstMatch
        XCTAssertTrue(stars.waitForExistence(timeout: 30))
        XCTAssertEqual(stars.valueText, "3\u{BD} stars")
        XCTAssertNotEqual(stars.elementType, .button, "it is adjusted, not pressed")

        // The second star's leading half, which also takes the keyboard.
        stars.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).tap()
        XCTAssertEqual(stars.valueText, "1\u{BD} stars")

        let keys: [(HardwareKey, String)] = [
            (.rightArrow, "2 stars"), (.upArrow, "2\u{BD} stars"), (.pageUp, "3\u{BD} stars"),
            (.leftArrow, "3 stars"), (.pageDown, "2 stars"), (.end, "5 stars"), (.home, "\u{BD} star"),
            (.four, "4 stars"), (.delete, "No stars"), (.four, "4 stars"), (.forwardDelete, "No stars"),
        ]
        for (key, words) in keys {
            XCTAssertTrue(key.press(), "\(key) could not be sent")
            XCTAssertTrue(stars.wait(for: \.valueText, toEqual: words, timeout: 5), "\(key): \(stars.valueText), not \(words)")
        }

        // A press on the rating shown takes it away.
        let third = stars.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5))
        third.tap()
        XCTAssertEqual(stars.valueText, "3 stars")
        third.tap()
        XCTAssertEqual(stars.valueText, "No stars")
    }

    @MainActor func testAReadOnlyRatingIsAPicture() {
        let app = open("choosing", "Star rating")
        XCTAssertTrue(app.images["4\u{BD} stars"].waitForExistence(timeout: 30))
    }

    // MARK: One of several

    @MainActor func testASegmentAndACardAreChosen() {
        let app = open("choosing", "Switching views")
        let board = app.buttons["Board"].firstMatch
        XCTAssertTrue(board.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["List"].firstMatch.isSelected)
        board.tap()
        XCTAssertTrue(board.isSelected)
        XCTAssertFalse(app.buttons["List"].firstMatch.isSelected)

        let who = open("choosing", "Who can see it")
        let open = who.buttons["Public"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 30))
        XCTAssertTrue(who.buttons["Off your profile, Default"].firstMatch.isSelected)
        XCTAssertEqual(
            open.valueText, "On your profile and in the feed. Like a Bluesky post, anyone can read it.",
            "a card says what choosing it does")
        open.tap()
        XCTAssertTrue(open.isSelected)
    }

    @MainActor func testAGoalsCardOpensItsSettings() {
        let app = open("choosing", "Want a goal?")
        let amount = app.textFields["Goal in km"].firstMatch
        XCTAssertTrue(amount.waitForExistence(timeout: 30))
        XCTAssertEqual(amount.valueText, "20 km")
        app.buttons["1 km more"].firstMatch.tap()
        XCTAssertEqual(amount.valueText, "21 km")
        app.buttons["No goal"].firstMatch.tap()
        XCTAssertTrue(amount.waitForNonExistence(timeout: 5))
    }

    @MainActor func testADayIsPicked() {
        let app = open("choosing", "Chip radios")
        let yesterday = app.buttons["Yesterday"].firstMatch
        XCTAssertTrue(yesterday.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["Today"].firstMatch.isSelected)
        yesterday.tap()
        XCTAssertTrue(yesterday.isSelected)
        let date = app.datePickers["Which day"].firstMatch
        XCTAssertFalse(date.exists)
        app.buttons["Pick a day"].firstMatch.tap()
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["steps"].firstMatch.isEnabled)
    }

    @MainActor func testAMenuShowsWhatIsChosen() {
        let app = open("choosing", "Select")
        let running = app.buttons["Running visibility"].firstMatch
        XCTAssertTrue(running.waitForExistence(timeout: 30))
        XCTAssertEqual(running.valueText, "Public")
        running.tap()
        app.buttons["Off your profile"].firstMatch.tap()
        XCTAssertTrue(running.wait(for: \.valueText, toEqual: "Off your profile", timeout: 5))
    }

    // MARK: Several

    @MainActor func testACheckboxIsASwitchWithItsTimeBesideIt() {
        let app = open("choosing", "Checkboxes")
        // A time to read is part of the switch's name; one to set is not.
        let morning = app.switches["Morning check-in, 07:00"].firstMatch
        XCTAssertTrue(morning.waitForExistence(timeout: 30))
        XCTAssertEqual(morning.valueText, "0")
        morning.tap()
        XCTAssertEqual(morning.valueText, "1")
        XCTAssertTrue(app.switches["At lunch"].firstMatch.exists)
        XCTAssertTrue(app.datePickers["Time at lunch"].firstMatch.exists)
        let remind = app.switches["Remind me at 20:30"].firstMatch
        remind.tap()
        XCTAssertEqual(remind.valueText, "1")
    }

    @MainActor func testIdeasAreTakenAndLeft() {
        let app = open("choosing", "Ideas")
        XCTAssertTrue(app.staticTexts["4 picked"].waitForExistence(timeout: 30))
        let posts = app.switches["Bluesky posts, counts itself"].firstMatch
        XCTAssertEqual(posts.valueText, "0")
        posts.tap()
        XCTAssertTrue(app.staticTexts["5 picked"].waitForExistence(timeout: 5))
        app.switches["Water"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["4 picked"].waitForExistence(timeout: 5))
    }

    // MARK: Stepper

    @MainActor func testAStepperStepsTypesAndStopsAtItsEnds() {
        let app = open("choosing", "Stepper")
        let goal = app.textFields["Weekly goal in km"].firstMatch
        XCTAssertTrue(goal.waitForExistence(timeout: 30))
        XCTAssertEqual(goal.valueText, "5.5 km")
        app.buttons["0.5 km less"].tap()
        XCTAssertEqual(goal.valueText, "5.0 km")

        // Typed over what was there, and held to its limit once left.
        goal.tap()
        goal.typeText("99\n")
        XCTAssertTrue(goal.wait(for: \.valueText, toEqual: "50.0 km", timeout: 5))
        XCTAssertFalse(app.buttons["0.5 km more"].isEnabled)

        let coffee = app.textFields["Coffee limit"].firstMatch
        app.buttons["1 cups more"].tap()
        XCTAssertEqual(coffee.valueText, "3 cups")
        XCTAssertFalse(app.buttons["1 cups more"].isEnabled)

        // The figure takes the keys of a slider while it is being typed in.
        goal.tap()
        let keys: [(HardwareKey, String)] = [
            (.downArrow, "49.5 km"), (.pageDown, "44.5 km"), (.upArrow, "45.0 km"), (.home, "0.5 km"),
            (.pageUp, "5.5 km"), (.end, "50.0 km"),
        ]
        for (key, words) in keys {
            XCTAssertTrue(key.press(), "\(key) could not be sent")
            XCTAssertTrue(goal.wait(for: \.valueText, toEqual: words, timeout: 5), "\(key): \(goal.valueText), not \(words)")
        }
    }

    /// Grouped at rest as every measured figure is, "1.250,5" on a phone set to
    /// German, where the plain "1250.5" it is typed over as has a point that
    /// parts no thousands: left alone it stays what it was.
    @MainActor func testAGroupedFigureIsTypedOverAsAPlainOne() {
        let app = open("choosing", "Stepper", ["-AppleLocale", "de_DE", "-AppleLanguages", "(en)"])
        let lifted = app.textFields["Lifted in kg"].firstMatch
        XCTAssertTrue(lifted.waitForExistence(timeout: 30))
        XCTAssertEqual(lifted.valueText, "1.250,5 kg")
        lifted.tap()
        lifted.typeText("\n")
        XCTAssertTrue(lifted.wait(for: \.valueText, toEqual: "1.250,5 kg", timeout: 5), lifted.valueText)
        for (typed, words) in [("1,5", "1,5 kg"), ("1.500", "1.500 kg")] {
            lifted.tap()
            lifted.typeText("\(typed)\n")
            XCTAssertTrue(lifted.wait(for: \.valueText, toEqual: words, timeout: 5), "\(typed): \(lifted.valueText), not \(words)")
        }
    }

    // MARK: Overlays

    @MainActor func testASheetIsAnsweredOrClosed() {
        let app = open("overlays", "Sheets")
        XCTAssertTrue(app.buttons["Log a run"].waitForExistence(timeout: 30))
        app.buttons["Log a run"].tap()
        let close = app.buttons["Close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["This week: 14.1 of 20 km"].exists)
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 10))

        app.buttons["Join"].tap()
        XCTAssertTrue(app.staticTexts["Join 100 km in November"].waitForExistence(timeout: 10))
        XCTAssertFalse(close.exists, "only Cancel, in the foot")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Join 100 km in November"].waitForNonExistence(timeout: 10))
    }

    @MainActor func testAMenusItemRuns() {
        let app = open("overlays", "Menu")
        let more = app.buttons["More: block or report"]
        XCTAssertTrue(more.waitForExistence(timeout: 30))
        more.tap()
        let block = app.buttons["Block"]
        XCTAssertTrue(block.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Mute"].isEnabled)
        block.tap()
        XCTAssertTrue(app.staticTexts["Chose Block."].waitForExistence(timeout: 5))
    }

    @MainActor func testAToastsActionAndItsWords() {
        let app = open("overlays", "Toasts")
        XCTAssertTrue(app.staticTexts["Mood: Good"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["Error: Couldn’t post to Bluesky."].exists)
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts["Mood: Good"].waitForNonExistence(timeout: 5))
        app.buttons["Show it again"].tap()
        app.buttons["Dismiss"].tap()
        XCTAssertTrue(app.staticTexts["Mood: Good"].waitForNonExistence(timeout: 5))
    }

    // MARK: Shell

    @MainActor func testTheSidebarSaysWhereYouAreAndWhatWaits() {
        let app = open("shell", "Sidebar")
        let friends = app.buttons["Friends"].firstMatch
        XCTAssertTrue(friends.waitForExistence(timeout: 30))
        XCTAssertEqual(friends.valueText, "3 new")
        XCTAssertTrue(app.buttons["Trackers"].firstMatch.isSelected)
        XCTAssertTrue(app.buttons["6 to go, Start Evening check-in"].exists)
        app.buttons["Home"].firstMatch.tap()
        XCTAssertTrue(app.buttons["6 to go, Start Evening check-in"].waitForNonExistence(timeout: 5))
    }

    @MainActor func testAFlowsStepsAreNamed() {
        let app = open("shell", "StepList")
        XCTAssertTrue(app.buttons["What kind: An amount. Change it"].waitForExistence(timeout: 30))
        let details = app.descendants(matching: .any)["Step 2: Details"].firstMatch
        XCTAssertTrue(details.isSelected)
        XCTAssertTrue(app.descendants(matching: .any)["Step 3: Goal"].firstMatch.exists)
    }
}

extension XCUIElement {
    fileprivate var valueText: String { value as? String ?? "" }
}
