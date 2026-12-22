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

    @MainActor private func element(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[name].firstMatch
    }

    @MainActor func testAChartIsOneImageWithItsWords() {
        let app = open("data", "MiniBars")
        let water = "Monday 8 glasses, Tuesday 7 glasses, Wednesday 8 glasses, Thursday 6 glasses, Friday 8 glasses, Saturday 8 glasses, Today 5 glasses"
        // Too long to look up by name, which XCTest stops at 128 characters.
        XCTAssertTrue(app.images.matching(NSPredicate(format: "label == %@", water)).firstMatch.waitForExistence(timeout: 30))
        XCTAssertFalse(app.staticTexts["M"].exists, "its letters are not read alone")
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
        XCTAssertFalse(app.staticTexts["2h 25m"].exists)
    }

    @MainActor func testATileIsReadWholeAndItsActionApart() {
        let app = open("tiles", "Tile on a Board, phone")
        let water = element("Water", in: app)
        XCTAssertTrue(water.waitForExistence(timeout: 30))
        XCTAssertEqual(water.value as? String, "5 of 8 glasses today")
        app.buttons["Add a glass of water"].tap()
        XCTAssertTrue(water.wait(for: \.valueText, toEqual: "6 of 8 glasses today", timeout: 5))
        XCTAssertEqual(
            element("Meditate", in: app).value as? String, "13 days, 13 days running", "its figure, then its chart")
        XCTAssertTrue(app.buttons["Run, 14.1 of 20 km this week, 5.9 to go. Open Run"].exists)
    }

    @MainActor func testAHeldActionStillRunsAndABusyOneWaits() {
        let app = open("tiles", "Tile actions: held and busy")
        let meditate = app.buttons["Meditate done today"]
        XCTAssertTrue(meditate.waitForExistence(timeout: 30))
        XCTAssertFalse(meditate.isSelected)
        meditate.tap()
        XCTAssertTrue(meditate.wait(for: \.isSelected, toEqual: true, timeout: 5))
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
        let run = element("Run", in: app)
        XCTAssertTrue(run.waitForExistence(timeout: 30))
        XCTAssertEqual(
            run.value as? String,
            "Monday Nothing, Tuesday Nothing, Wednesday Nothing, Thursday 8.0, Friday Nothing, Saturday 6.1, "
                + "Today Still to come tonight. This week: 14.1 of 20 km")
        XCTAssertGreaterThan(run.frame.width, 500)
        XCTAssertEqual(element("Mood, off your profile", in: app).exists, true)
        XCTAssertFalse(app.staticTexts["14.1 of 20 km"].exists)
        run.tap()
        XCTAssertTrue(app.staticTexts["Run is a link. Presses so far: 1"].waitForExistence(timeout: 5))
    }

    @MainActor func testATrackersRowOpensAndLogs() {
        let app = open("tiles", "TrackerRow with its metrics")
        let run = app.buttons["Run, 14.1 of 20 km this week, This month 47.6 km, Longest day 12.1 km, at least 10 km"]
        XCTAssertTrue(run.waitForExistence(timeout: 30))
        run.tap()
        XCTAssertTrue(app.staticTexts["Run opened 1 times, logged 0"].waitForExistence(timeout: 5))
        app.buttons["Log a run"].tap()
        XCTAssertTrue(app.staticTexts["Run opened 1 times, logged 1"].waitForExistence(timeout: 5))
        // Under the words, on a metric line.
        run.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(CGVector(dx: 0, dy: 20)).tap()
        XCTAssertTrue(app.staticTexts["Run opened 2 times, logged 1"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Longest day 12.1 km · at least 10 km"].exists, "the row reads its lines")
    }

    @MainActor func testARowsToggleSaysWhetherItIsDone() {
        let app = open("tiles", "TrackerRow, Disclosure, SelectMenu")
        let stretch = app.buttons["Stretch done today"].firstMatch
        XCTAssertTrue(stretch.waitForExistence(timeout: 30))
        XCTAssertFalse(stretch.isSelected)
        stretch.tap()
        XCTAssertTrue(stretch.wait(for: \.isSelected, toEqual: true, timeout: 5))
        XCTAssertTrue(element("Stretch, 6-day streak", in: app).exists)
    }
}

extension XCUIElement {
    fileprivate var valueText: String { value as? String ?? "" }
}
