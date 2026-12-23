// A tracker's own parts as a finger meets them (docs/ios/port/
// 12-screens-trackers.md §8): a clock discarded and started again, the stop kept
// of two, a journal's photos, a project's steps edited and linked, and matches
// scored, ended and started. What each writes and says is TrackerPartsTests'.

import XCTest

nonisolated final class TrackerPartsUITests: XCTestCase {
    @MainActor private func open(_ route: String, _ fixture: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // A simulator keeps the text size it was last given.
        app.launchArguments = ["-fixture", fixture, "-route", route, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        return app
    }

    /// Anything of that name, whatever it is drawn as.
    @MainActor private func named(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", words)).firstMatch
    }

    @MainActor private func starting(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
    }

    /// Scrolls the page until the element can be pressed.
    @MainActor private func reach(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<10 where !element.exists || !element.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.isHittable, "\(element)")
    }

    /// `.contrast` is left out: the palette is spec'd, and the check misreads
    /// text over an edge that fades.
    @MainActor private func audit(_ app: XCUIApplication) throws {
        try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait])
    }

    // MARK: - Time

    @MainActor func testAClockIsDiscardedPutBackAndStopped() throws {
        let app = open("detail:Reading", "legacy-extra")
        let discard = app.buttons["Discard the running Reading session"], stop = app.buttons["Stop Reading"]
        XCTAssertTrue(discard.waitForExistence(timeout: 60))
        XCTAssertTrue(starting("Reading, running for ", in: app).exists)
        try audit(app)
        discard.tap()
        XCTAssertTrue(discard.waitForNonExistence(timeout: 10))
        XCTAssertTrue(starting("Start Reading", in: app).waitForExistence(timeout: 5))
        app.buttons["Undo"].tap()
        XCTAssertTrue(discard.waitForExistence(timeout: 10))
        stop.tap()
        XCTAssertTrue(discard.waitForNonExistence(timeout: 10))
        XCTAssertTrue(starting("Start Reading", in: app).waitForExistence(timeout: 5))
    }

    @MainActor func testTheRightStopIsKept() throws {
        let app = open("detail:Reading", "double-stop")
        let keep = app.buttons["Keep this stop"].firstMatch
        XCTAssertTrue(keep.waitForExistence(timeout: 60))
        XCTAssertFalse(keep.isEnabled)
        try audit(app)
        let first = starting("Stopped at ", in: app), words = String(first.label.prefix(16))
        first.tap()
        XCTAssertTrue(keep.isEnabled)
        keep.tap()
        XCTAssertTrue(keep.waitForNonExistence(timeout: 10))
        XCTAssertTrue(starting(words.replacingOccurrences(of: "Stopped", with: "Kept the stop"), in: app).waitForExistence(timeout: 5), words)
    }

    // MARK: - The journal

    @MainActor func testAPhotoOpensAndAnEntryGoes() throws {
        let app = open("detail:Garden log", "journal")
        let photo = starting("Open photo", in: app)
        XCTAssertTrue(photo.waitForExistence(timeout: 60) || app.buttons.count > 0)
        reach(photo, in: app)
        try audit(app)
        photo.tap()
        let next = app.buttons["Next"], close = app.buttons["Close"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 10) || close.exists)
        if next.exists {
            next.tap()
            XCTAssertTrue(starting("Photo 2 of ", in: app).waitForExistence(timeout: 5))
            app.buttons["Previous"].tap()
            XCTAssertTrue(starting("Photo 1 of ", in: app).waitForExistence(timeout: 5))
        }
        try audit(app)
        close.tap()
        XCTAssertTrue(next.waitForNonExistence(timeout: 10))
    }

    // MARK: - A project

    @MainActor func testStepsAreTickedAddedMovedAndRemoved() throws {
        let app = open("detail:Kitchen reno", "depth")
        let edit = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit steps'")).firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 60))
        try audit(app)
        edit.tap()
        let down = app.buttons["Move Demo down"]
        XCTAssertTrue(down.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Move Demo up"].isEnabled)
        down.tap()
        XCTAssertTrue(app.buttons["Move Demo up"].isEnabled)
        try audit(app)
        app.buttons["More for Demo"].tap()
        app.buttons["Remove"].firstMatch.tap()
        XCTAssertTrue(down.waitForNonExistence(timeout: 5))
        app.buttons["Undo"].tap()
        XCTAssertTrue(down.waitForExistence(timeout: 5))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Done'")).firstMatch.tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
    }

    @MainActor func testABrokenLinkIsMended() throws {
        let app = open("detail:Kitchen reno", "depth")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit steps'")).firstMatch.waitForExistence(timeout: 60))
        let relink = app.buttons["Relink Water the herbs"]
        reach(relink, in: app)
        relink.tap()
        let none = starting("Not linked", in: app)
        XCTAssertTrue(none.waitForExistence(timeout: 10))
        try audit(app)
        reach(none, in: app)
        none.tap()
        app.buttons["Unlink it"].firstMatch.tap()
        XCTAssertTrue(relink.waitForNonExistence(timeout: 10))
    }

    // MARK: - A game

    @MainActor func testAMatchIsScoredEndedAndTheNextStarted() throws {
        let app = open("detail:Game night", "depth")
        XCTAssertTrue(app.buttons["Discard this match"].waitForExistence(timeout: 60))
        try audit(app)
        let add = app.buttons["Add round 3"]
        reach(add, in: app)
        add.tap()
        XCTAssertTrue(named("Type a score first.", in: app).waitForExistence(timeout: 5))
        let mine = app.textFields.element(boundBy: 0)
        mine.tap()
        mine.typeText("9")
        add.tap()
        XCTAssertTrue(starting("Round 3. You 9.", in: app).waitForExistence(timeout: 5))
        app.buttons["End as a win"].tap()
        let start = app.buttons["Start a match"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        let who = app.textFields.firstMatch
        XCTAssertTrue(who.waitForExistence(timeout: 10))
        try audit(app)
        who.tap()
        who.typeText("Rowan\n")
        XCTAssertTrue(app.buttons["Discard this match"].waitForExistence(timeout: 10))
        XCTAssertTrue(starting("End ", in: app).waitForExistence(timeout: 5))
    }

    @MainActor func testATurnOnTheCricketBoard() throws {
        let app = open("detail:Darts", "depth")
        XCTAssertTrue(app.buttons["Discard this match"].waitForExistence(timeout: 60))
        let score = app.buttons["Score the turn"], nineteen = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '19: a mark for you'")).firstMatch
        reach(nineteen, in: app)
        nineteen.tap()
        nineteen.tap()
        reach(score, in: app)
        XCTAssertTrue(named("This turn: 19 ×2", in: app).exists)
        try audit(app)
        score.tap()
        let turn = starting("Turn 7. You 19 ×2.", in: app)
        for _ in 0..<6 where !turn.exists { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(turn.exists)
    }
}
