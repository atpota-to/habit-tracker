// What a press and the keyboard do to the primitives, and what VoiceOver
// reads, over the design gallery's examples (docs/ios/port/
// 10-design-system.md §9). The audits are GalleryAuditTests'.

import XCTest

nonisolated final class PrimitivesTests: XCTestCase {
    @MainActor private func open(_ section: String, _ group: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-gallery", "\(section)/\(group)", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
        ]
        app.launch()
        return app
    }

    // MARK: Actions

    @MainActor func testABusyButtonKeepsItsNameAndIgnoresAPress() {
        let app = open("actions", "States")
        let save = app.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 30))
        XCTAssertEqual(save.value as? String ?? "", "")
        save.tap()
        XCTAssertTrue(app.staticTexts["Saves so far: 1"].waitForExistence(timeout: 5))
        XCTAssertEqual(save.value as? String, "Saving")
        save.tap()
        XCTAssertTrue(app.staticTexts["Saves so far: 1"].exists, "the second press did nothing")
        XCTAssertTrue(save.wait(for: \.valueText, toEqual: "", timeout: 10))
    }

    @MainActor func testATargetRunsAnActionOrOpensAPage() {
        let app = open("actions", "Where a press leads")
        XCTAssertTrue(app.buttons["Press"].waitForExistence(timeout: 30))
        app.buttons["Press"].tap()
        XCTAssertTrue(app.staticTexts["Presses so far: 1"].waitForExistence(timeout: 5))
        app.buttons["Open"].tap()
        XCTAssertTrue(app.staticTexts["A page further in"].waitForExistence(timeout: 5))
    }

    @MainActor func testAPickGroupChoosesOne() {
        let app = open("actions", "On a check-in card")
        let ten = app.buttons["10 km"].firstMatch
        XCTAssertTrue(ten.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["5.9 km, reaches 20"].firstMatch.isSelected)
        ten.tap()
        XCTAssertTrue(ten.isSelected)
        XCTAssertFalse(app.buttons["5.9 km, reaches 20"].firstMatch.isSelected)
    }

    // MARK: Fields

    @MainActor func testReturnGoesToTheNextFieldAndACapHolds() {
        let app = open("fields", "The details")
        let name = app.textFields["Name"].firstMatch
        let asks = app.textFields["What the check-in asks"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 30))
        // The box takes the tap, not only its words.
        name.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        name.typeText("ning now")
        XCTAssertEqual(name.value as? String, "Runni", "five at the most")
        name.typeText("\n")
        asks.typeText("!")
        XCTAssertTrue((asks.value as? String ?? "").contains("!"), "the screen's own focus reached the field")
    }

    @MainActor func testClearKeepsTheFocus() {
        let app = open("fields", "Search")
        let people = app.searchFields["Find people"].firstMatch
        XCTAssertTrue(people.waitForExistence(timeout: 30))
        XCTAssertEqual(people.value as? String, "mira")
        app.buttons["Clear search"].firstMatch.tap()
        XCTAssertFalse(app.buttons["Clear search"].exists)
        people.typeText("sam")
        XCTAssertEqual(people.value as? String, "sam")
    }

    // MARK: Data

    // XCTest lists the words inside an element that ignores them, and hidden
    // ones, so that nothing reads them alone can't be asserted here.

    // The page holds all of its groups at once, and Alex's trackers come up in
    // several, so a name is looked for in the board or the table it is on.
    @MainActor private func element(_ name: String, in place: XCUIElement) -> XCUIElement {
        place.descendants(matching: .any)[name].firstMatch
    }

    @MainActor func testAChartIsOneImageWithItsWords() {
        let app = open("data", "MiniBars")
        let water = "Monday 8 glasses, Tuesday 7 glasses, Wednesday 8 glasses, Thursday 6 glasses, Friday 8 glasses, Saturday 8 glasses, Today 5 glasses"
        // Too long to look up by name, which XCTest stops at 128 characters.
        XCTAssertTrue(app.images.matching(NSPredicate(format: "label == %@", water)).firstMatch.waitForExistence(timeout: 30))
    }

    @MainActor func testAProgressBarSaysHowFar() {
        let app = open("data", "ProgressBar")
        let bar = element("Run this week", in: app)
        XCTAssertTrue(bar.waitForExistence(timeout: 30))
        XCTAssertEqual(bar.value as? String, "14.1 of 20 km")
        app.buttons["Log 3 km"].tap()
        XCTAssertTrue(bar.wait(for: \.valueText, toEqual: "17.1 of 20 km", timeout: 5))
    }

    @MainActor func testAPartsRowIsOneElement() {
        let app = open("data", "HBar")
        let fiction = element("Fiction, 2h 25m", in: app)
        XCTAssertTrue(fiction.waitForExistence(timeout: 30))
        XCTAssertGreaterThan(fiction.frame.width, 200, "the whole row, not only its name")
    }

    @MainActor func testATileIsReadWholeAndItsActionApart() {
        let app = open("tiles", "Tile on a Board, phone")
        let board = app.otherElements["Board, this week"]
        let water = element("Water", in: board)
        XCTAssertTrue(water.waitForExistence(timeout: 30))
        XCTAssertEqual(water.value as? String, "5 of 8 glasses today")
        board.buttons["Add a glass of water"].tap()
        XCTAssertTrue(water.wait(for: \.valueText, toEqual: "6 of 8 glasses today", timeout: 5))
        XCTAssertEqual(
            element("Meditate", in: board).value as? String, "13 days, 13 days running", "its figure, then its chart")
        XCTAssertTrue(app.buttons["Run, 14.1 of 20 km this week, 5.9 to go. Open Run"].exists)
    }

    @MainActor func testAHeldActionStillRunsAndABusyOneWaits() {
        let app = open("tiles", "Tile actions: held and busy")
        let meditate = app.switches["Meditate done today"]
        XCTAssertTrue(meditate.waitForExistence(timeout: 30))
        XCTAssertFalse(meditate.isOn)
        meditate.tap()
        XCTAssertTrue(meditate.wait(for: \.isOn, toEqual: true, timeout: 5))
        let said = app.staticTexts["Pressed: 0"]
        XCTAssertTrue(said.exists)
        app.buttons["Track this too: Stretch (your trackers are still loading)"].tap()
        XCTAssertTrue(said.exists, "busy, a press does nothing")
        app.buttons["Track this too: Water (your trackers couldn’t be loaded)"].tap()
        XCTAssertTrue(app.staticTexts["Pressed: 1"].waitForExistence(timeout: 5), "held, it still reaches the screen")
    }

    @MainActor func testATileOpensAndIsTheSelectedOne() {
        let app = open("tiles", "Tile on a Board, desktop")
        let stretch = app.buttons["Stretch"]
        XCTAssertTrue(stretch.waitForExistence(timeout: 30))
        XCTAssertFalse(stretch.isSelected)
        XCTAssertEqual(stretch.value as? String, "5 days running, Done Tuesday to Saturday. Not yet today.")
        // On its chart: the drawing lets the press through.
        stretch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).tap()
        XCTAssertTrue(stretch.wait(for: \.isSelected, toEqual: true, timeout: 5))
        XCTAssertTrue(app.buttons["Mood, off your profile"].exists)
    }

    @MainActor func testALedgerRowIsOneElementAndOpens() {
        let app = open("tiles", "Ledger, in a Card")
        let table = app.otherElements["Every tracker, Monday to today, grouped by check-in"]
        let run = element("Run", in: table)
        XCTAssertTrue(run.waitForExistence(timeout: 30))
        XCTAssertEqual(
            run.value as? String,
            "Monday Nothing, Tuesday Nothing, Wednesday Nothing, Thursday 8.0, Friday Nothing, Saturday 6.1, "
                + "Today Still to come tonight. This week: 14.1 of 20 km")
        XCTAssertGreaterThan(run.frame.width, 500)
        XCTAssertEqual(element("Mood, off your profile", in: table).exists, true)
        run.tap()
        XCTAssertTrue(app.staticTexts["Run is a link. Presses so far: 1"].waitForExistence(timeout: 5))
    }

    @MainActor func testATrackersRowOpensAndLogs() {
        let app = open("tiles", "TrackerRow with its metrics")
        let run = app.buttons["Run, 14.1 of 20 km this week, This month 47.6 km, Longest day 12.1 km, at least 10 km"]
        XCTAssertTrue(run.waitForExistence(timeout: 30))
        run.tap()
        XCTAssertTrue(app.staticTexts["Run opened 1 times, logged 0"].waitForExistence(timeout: 5))
        // The last on the page: the board's inspector and the list have a Run too.
        let logs = app.buttons.matching(identifier: "Log a run")
        logs.element(boundBy: logs.count - 1).tap()
        XCTAssertTrue(app.staticTexts["Run opened 1 times, logged 1"].waitForExistence(timeout: 5))
        // Under the words, on a metric line.
        run.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(CGVector(dx: 0, dy: 20)).tap()
        XCTAssertTrue(app.staticTexts["Run opened 2 times, logged 1"].waitForExistence(timeout: 5))
    }

    @MainActor func testARowsToggleSaysWhetherItIsDone() {
        let app = open("tiles", "TrackerRow, Disclosure, SelectMenu")
        let stretch = app.switches["Stretch done today"].firstMatch
        XCTAssertTrue(stretch.waitForExistence(timeout: 30))
        XCTAssertFalse(stretch.isOn)
        stretch.tap()
        XCTAssertTrue(stretch.wait(for: \.isOn, toEqual: true, timeout: 5))
        XCTAssertTrue(element("Stretch, 6-day streak", in: app).exists)
    }

    // MARK: Lists

    /// A row is one element, its words read once: the title, then the rest.
    @MainActor func testARowIsOneElement() {
        let app = open("lists", "Settings rows")
        let row = app.buttons["Check-ins"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        XCTAssertEqual(row.valueText, "3")
        XCTAssertEqual(app.buttons["Who can like and reply"].firstMatch.valueText, "People you follow")
    }

    @MainActor func testADisclosureOpensInPlace() {
        let app = open("lists", "Disclosure")
        let metric = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "This week’s distance")).firstMatch
        XCTAssertTrue(metric.waitForExistence(timeout: 30))
        XCTAssertTrue(metric.valueText.contains("Collapsed"), metric.valueText)
        metric.tap()
        XCTAssertTrue(app.staticTexts["The metric’s settings, drawn by the screen."].waitForExistence(timeout: 5))
        XCTAssertTrue(metric.valueText.contains("Expanded"), metric.valueText)
    }

    // MARK: The check-in's inputs

    /// The figure and the field that takes its place, by the same name.
    @MainActor private func amount(_ app: XCUIApplication, _ name: String) -> (figure: XCUIElement, field: XCUIElement) {
        let figure = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ AND elementType != %d", name, XCUIElement.ElementType.textField.rawValue))
        return (figure.firstMatch, app.textFields[name].firstMatch)
    }

    /// A tap opens the figure with all of it chosen, so that typing takes its
    /// place; Return keeps it.
    @MainActor func testAFigureIsTyped() {
        let app = open("checkin", "Long figures")
        let (figure, field) = amount(app, "Distance in km")
        XCTAssertTrue(figure.waitForExistence(timeout: 30))
        for (typed, kept) in [("5.9", "5.90 km"), ("12", "12.00 km"), ("7.35", "7.35 km")] {
            figure.tap()
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.typeText(typed)
            XCTAssertEqual(field.valueText, typed)
            field.typeText("\n")
            XCTAssertTrue(figure.wait(for: \.valueText, toEqual: kept, timeout: 5), "\(typed): \(figure.valueText)")
        }
    }

    /// Sideways the figure moves and the page stays; up and down the page
    /// moves and the figure stays.
    @MainActor func testAFigureIsDragged() {
        let app = open("checkin", "The inputs on a page")
        let figure = amount(app, "The run in km").figure
        XCTAssertTrue(figure.waitForExistence(timeout: 30))
        XCTAssertEqual(figure.valueText, "5.9 km")
        let before = settled(figure)
        let middle = figure.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(
            forDuration: 0, thenDragTo: middle.withOffset(CGVector(dx: 80, dy: 6)), withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(app.staticTexts["Value: 6.9 km"].waitForExistence(timeout: 5), figure.valueText)
        XCTAssertEqual(figure.frame.minY, before.minY, accuracy: 1)

        middle.press(
            forDuration: 0, thenDragTo: middle.withOffset(CGVector(dx: 30, dy: -160)), withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertEqual(figure.valueText, "6.9 km")
        XCTAssertLessThan(figure.frame.minY, before.minY - 60, "the page scrolled")
    }

    @MainActor func testAnAnswerIsOneTap() {
        let app = open("checkin", "The inputs on a page")
        // The cards over it ask the same.
        let mood = app.otherElements["Mood today"].buttons, stretch = app.otherElements["Stretch today"].buttons
        let (good, great) = (mood["4, Good"], mood["5, Great"])
        XCTAssertTrue(great.waitForExistence(timeout: 30))
        XCTAssertTrue(good.isSelected)
        great.tap()
        XCTAssertTrue(great.isSelected)
        XCTAssertFalse(good.isSelected)
        XCTAssertTrue(stretch["Yes"].isSelected)
        stretch["No, not today"].tap()
        XCTAssertTrue(stretch["No, not today"].isSelected)
        XCTAssertFalse(stretch["Yes"].isSelected)
    }

    /// Where an element is once its page has stopped moving: the gallery is
    /// still finding its group when the first frame is up.
    @MainActor private func settled(_ element: XCUIElement) -> CGRect {
        var frame = element.frame
        for _ in 0..<20 {
            _ = element.waitForNonExistence(timeout: 1)
            let next = element.frame
            if next == frame { return frame }
            frame = next
        }
        XCTFail("the page is still moving")
        return frame
    }

    // MARK: Friends

    @MainActor func testALikeAndAReply() {
        let app = open("social", "FeedCard on iPad")
        // A toggle, so not among the buttons.
        func like(_ count: Int) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Like, \(count) likes")).firstMatch
        }
        XCTAssertTrue(like(3).waitForExistence(timeout: 30))
        XCTAssertTrue(like(3).isOn)
        like(3).tap()
        XCTAssertTrue(like(2).waitForExistence(timeout: 5))
        XCTAssertFalse(like(2).isOn)

        let field = app.textFields["Reply to Mira"]
        XCTAssertFalse(app.buttons["Reply"].isEnabled, "nothing to send yet")
        field.tap()
        field.typeText("Yes, at seven")
        app.buttons["Reply"].tap()
        let sent = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Yes, at seven")).firstMatch
        XCTAssertTrue(sent.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Replies, 2"].exists)
        // The thread folds away under its button.
        app.buttons["Replies, 2"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.buttons["Replies, 2"].valueText, "Collapsed")
    }
}

extension XCUIElement {
    fileprivate var valueText: String { value as? String ?? "" }
    /// A toggle says it is on by its value, and any other button by being selected.
    fileprivate var isOn: Bool { isSelected || valueText == "1" }
}
