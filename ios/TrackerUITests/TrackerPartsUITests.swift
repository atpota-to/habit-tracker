// A tracker's own parts as a finger meets them (docs/ios/port/
// 12-screens-trackers.md §8): a clock discarded and started again, the stop kept
// of two, a journal's photos, a project's steps edited and linked, and matches
// scored, ended and started. What each writes and says is TrackerPartsTests'.

import XCTest

nonisolated final class TrackerPartsUITests: XCTestCase {
    @MainActor private func open(_ route: String, _ fixture: String, size: String = "L", _ more: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // A simulator keeps the text size it was last given.
        app.launchArguments = ["-fixture", fixture, "-route", route, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"] + more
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

    /// A row of an order being changed, by where it stands: "2 of 12".
    @MainActor private func placed(_ name: String, _ place: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value BEGINSWITH %@", name, place)).firstMatch
    }

    /// Where the keys begin, which is 17 points over the frame they say, less
    /// the least room there has to be over them.
    @MainActor private func keysTop(in app: XCUIApplication) -> CGFloat { app.keyboards.firstMatch.frame.minY - 17 - 8 }

    /// Scrolls the page until the element can be pressed: by its middle, which
    /// one half under the page's foot can't, though it says that it is hittable.
    /// At the largest text the foot takes the last third of the screen.
    @MainActor private func reach(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<16 where !element.exists || !element.isHittable { app.swipeUp(velocity: .slow) }
        for _ in 0..<4 where element.frame.midY > app.frame.height * 0.6 {
            drag(app, by: -160)
        }
        XCTAssertTrue(element.isHittable, "\(element)")
    }

    /// Moves the page until the element's middle is within 20 points of `y`. A drag
    /// carries the page 10 less than it goes, and a short one can't be counted on.
    @MainActor private func stand(_ element: XCUIElement, at y: CGFloat, in app: XCUIApplication) {
        for _ in 0..<4 where abs(element.frame.midY - y) > 20 {
            let way = y - element.frame.midY
            drag(app, by: way + (way > 0 ? 10 : -10))
        }
        XCTAssertEqual(element.frame.midY, y, accuracy: 20, "\(element)")
    }

    // MARK: - Time

    @MainActor func testAClockIsDiscardedPutBackAndStopped() throws {
        let app = open("detail:Reading", "legacy-extra")
        let discard = app.buttons["Discard the running Reading session"], stop = app.buttons["Stop Reading"]
        XCTAssertTrue(discard.waitForExistence(timeout: 60))
        XCTAssertTrue(starting("Reading, running for ", in: app).exists)
        try auditThemes(app, "a running clock")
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
        try auditThemes(app, "a double stop")
        let first = starting("Stopped at ", in: app), words = String(first.label.prefix(16))
        first.tap()
        XCTAssertTrue(keep.isEnabled)
        keep.tap()
        // Its toast first: it is up for a few seconds only.
        XCTAssertTrue(starting(words.replacingOccurrences(of: "Stopped", with: "Kept the stop"), in: app).waitForExistence(timeout: 5), words)
        XCTAssertTrue(keep.waitForNonExistence(timeout: 10))
    }

    // MARK: - The journal

    @MainActor func testAPhotoOpensAndAnEntryGoes() throws {
        let app = open("detail:Garden log", "journal")
        let photo = starting("Open photo", in: app)
        XCTAssertTrue(app.buttons["Add a note"].waitForExistence(timeout: 60))
        reach(photo, in: app)
        try auditThemes(app, "a journal")
        photo.tap()
        let next = app.buttons["Next"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        next.tap()
        XCTAssertTrue(starting("Photo 2 of ", in: app).waitForExistence(timeout: 5))
        app.buttons["Previous"].tap()
        XCTAssertTrue(starting("Photo 1 of ", in: app).waitForExistence(timeout: 5))
        try auditThemes(app, "a photo", isSheet: true)
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(next.waitForNonExistence(timeout: 10))

        // Its photos go with it and there is no Undo, so it asks first: a no
        // leaves the entry there to be asked about again.
        let more = starting("Change “Bean rows”", in: app), question = app.staticTexts["Delete “Bean rows”?"]
        for answer in ["Cancel", "Delete the entry"] {
            more.tap()
            app.buttons["Delete"].firstMatch.tap()
            XCTAssertTrue(question.waitForExistence(timeout: 10), answer)
            app.buttons[answer].firstMatch.tap()
            XCTAssertTrue(question.waitForNonExistence(timeout: 10), answer)
        }
        XCTAssertTrue(more.waitForNonExistence(timeout: 10))
    }

    // MARK: - A project

    @MainActor func testStepsAreTickedAddedMovedAndRemoved() throws {
        let app = open("detail:Kitchen reno", "depth")
        let edit = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit steps'")).firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 60))
        // The heading, and the field, before the taller button beside them.
        try assertReads(app, ["Steps, 6 of 12", "Steps", "Edit steps", "Add a step", "Add"], "a project's steps")
        try auditThemes(app, "a project's steps")
        edit.tap()
        let demo = app.buttons["More for Demo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Move Demo down"].exists, "a step's name has the row")
        try assertReads(app, ["Steps", "Done", "More for Demo"], "the steps' editor")
        try auditThemes(app, "the steps' editor")

        let change = app.buttons["Change the order"]
        reach(change, in: app)
        change.tap()
        let down = app.buttons["Move Demo down"], up = app.buttons["Move Demo up"]
        XCTAssertTrue(down.waitForExistence(timeout: 5))
        XCTAssertFalse(demo.exists || app.textFields["Add a step"].exists, "a row only moves")
        for _ in 0..<6 where !up.isHittable { app.swipeDown(velocity: .slow) }
        try assertReads(app, ["Steps", "Demo", "Move Demo up", "Move Demo down", "Electrics"], "the steps' order")
        try auditThemes(app, "the steps' order")
        let first = placed("Demo", "1 of 12, Done", in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        // At its end the button stays where focus is, and does nothing.
        up.tap()
        XCTAssertTrue(first.exists)
        down.tap()
        XCTAssertTrue(placed("Demo", "2 of 12, Done", in: app).waitForExistence(timeout: 5))
        // Held by its name, one goes where it is dropped, past more than one.
        // Not by the top of the screen, where the page scrolls under a drag.
        stand(named("Electrics", in: app), at: app.frame.height * 0.35, in: app)
        named("Worktop", in: app).press(forDuration: 1.5, thenDragTo: named("Electrics", in: app), withVelocity: 100, thenHoldForDuration: 1.5)
        XCTAssertTrue(placed("Worktop", "1 of 12", in: app).waitForExistence(timeout: 5) || placed("Worktop", "2 of 12", in: app).exists)
        let done = app.buttons["Done"].firstMatch
        reach(done, in: app)
        done.tap()
        XCTAssertTrue(demo.waitForExistence(timeout: 5))
        for _ in 0..<6 where !demo.isHittable { app.swipeDown(velocity: .slow) }

        demo.tap()
        app.buttons["Remove"].firstMatch.tap()
        XCTAssertTrue(demo.waitForNonExistence(timeout: 5))
        // The next step's field takes focus only with a hardware keyboard. An
        // iPad can show its own keys beside one: the Undo is over them then.
        let keys = app.keyboards.firstMatch
        if keys.exists {
            XCTAssertTrue(app.staticTexts["N"].exists, "The keys came up without a hardware keyboard")
            let undo = app.buttons["Undo"].firstMatch
            let isOver = NSPredicate { _, _ in undo.frame.maxY < keys.frame.minY }
            wait(for: [XCTNSPredicateExpectation(predicate: isOver, object: nil)], timeout: 5)
        }
        app.buttons["Undo"].firstMatch.tap()
        XCTAssertTrue(demo.waitForExistence(timeout: 5))
        // One removed while a name is being typed: its Undo is over the keys.
        app.textFields["Step 3"].firstMatch.tap()
        if app.keyboards.firstMatch.waitForExistence(timeout: 5) {
            demo.tap()
            app.buttons["Remove"].firstMatch.tap()
            let undo = app.buttons["Undo"].firstMatch
            XCTAssertTrue(demo.waitForNonExistence(timeout: 5))
            if app.keyboards.firstMatch.exists { XCTAssertLessThan(undo.frame.maxY, app.keyboards.firstMatch.frame.minY) }
            undo.tap()
            XCTAssertTrue(demo.waitForExistence(timeout: 5))
        }
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Done'")).firstMatch.tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
    }

    /// Its field is away while the order is changed, and comes back with it.
    @MainActor func testAStepBeingTypedOutlastsTheOrder() {
        let app = open("detail:Kitchen reno", "depth")
        let edit = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit steps'")).firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 60))
        edit.tap()
        let next = app.textFields["Add a step"], change = app.buttons["Change the order"]
        reach(next, in: app)
        next.tap()
        next.typeText("Order the taps")
        for _ in 0..<4 where !change.isHittable { app.swipeDown(velocity: .slow) }
        change.tap()
        XCTAssertTrue(next.waitForNonExistence(timeout: 5))
        let done = app.buttons["Done"].firstMatch
        reach(done, in: app)
        done.tap()
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertEqual(next.value as? String, "Order the taps")
    }

    @MainActor func testABrokenLinkIsMended() throws {
        let app = open("detail:Kitchen reno", "depth")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit steps'")).firstMatch.waitForExistence(timeout: 60))
        let relink = app.buttons["Relink Water the herbs"]
        reach(relink, in: app)
        relink.tap()
        let none = starting("Not linked", in: app)
        XCTAssertTrue(none.waitForExistence(timeout: 10))
        try auditThemes(app, "a step's link", isSheet: true)
        reach(none, in: app)
        none.tap()
        app.buttons["Unlink it"].firstMatch.tap()
        XCTAssertTrue(relink.waitForNonExistence(timeout: 10))
    }

    // MARK: - A game

    @MainActor func testAMatchIsScoredEndedAndTheNextStarted() throws {
        let app = open("detail:Game night", "depth")
        XCTAssertTrue(app.buttons["More for this match"].waitForExistence(timeout: 60))
        try auditThemes(app, "a match")
        let add = app.buttons["Add round 3"]
        reach(add, in: app)
        add.tap()
        XCTAssertTrue(named("Type a score first.", in: app).waitForExistence(timeout: 5))
        let mine = app.textFields.element(boundBy: 0), end = app.buttons["End as a win"]
        mine.tap()
        if UIDevice.current.userInterfaceIdiom == .pad {
            // Its number pad is a popover, over whatever is under the field.
            mine.typeText("9\n")
            XCTAssertTrue(starting("Round 3. You 9.", in: app).waitForExistence(timeout: 5))
        } else {
            mine.typeText("9")
            // Over the number pad, where the foot's End was: it has gone.
            XCTAssertTrue(app.buttons["End as a draw"].waitForNonExistence(timeout: 5))
            XCTAssertTrue(add.isHittable)
            XCTAssertLessThan(add.frame.maxY, keysTop(in: app))
            add.tap()
            XCTAssertTrue(starting("Round 3. You 9.", in: app).waitForExistence(timeout: 5))
            // Ready for the next round, until the page is moved.
            XCTAssertFalse(end.exists)
            drag(app, by: 130, from: 0.3)
        }
        XCTAssertTrue(end.waitForExistence(timeout: 5))
        end.tap()
        // The first press outside a popover only closes it.
        if !app.buttons["Start a match"].waitForExistence(timeout: 3), end.exists { end.tap() }
        let start = app.buttons["Start a match"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        let who = app.textFields.firstMatch
        XCTAssertTrue(who.waitForExistence(timeout: 10))
        try auditThemes(app, "who a match is against", isSheet: true)
        who.tap()
        who.typeText("Rowan\n")
        XCTAssertTrue(app.buttons["More for this match"].waitForExistence(timeout: 10))
        if UIDevice.current.userInterfaceIdiom == .phone {
            // A match started goes straight to its first round: the keys come up
            // with the button that adds it over them, and the foot is away.
            let first = app.buttons["Add round 1"], keys = app.keyboards.firstMatch
            XCTAssertTrue(keys.waitForExistence(timeout: 5))
            XCTAssertTrue(starting("End ", in: app).waitForNonExistence(timeout: 5))
            XCTAssertTrue(first.isHittable)
            XCTAssertLessThan(first.frame.maxY, keysTop(in: app))
            drag(app, by: 130, from: 0.3)
        }
        XCTAssertTrue(starting("End ", in: app).waitForExistence(timeout: 5))
    }

    /// A match already played opens in a sheet of its own: a round put right
    /// turns its result round, and another can be picked.
    @MainActor func testAPastMatchIsCorrected() throws {
        let app = open("detail:Game night", "depth")
        /// The one a finger reaches: the match in play, under the sheets, has the same.
        func front(_ all: XCUIElementQuery, _ name: String) throws -> XCUIElement {
            try XCTUnwrap(all.matching(identifier: name).hittable, name)
        }
        XCTAssertTrue(app.buttons["More for this match"].waitForExistence(timeout: 60))
        let more = starting("Change the entry from Fri 16", in: app)
        reach(more, in: app)
        more.tap()
        app.buttons["Edit"].firstMatch.tap()
        let save = app.buttons["Save changes"], keep = app.buttons["Save the round"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        try front(app.buttons, "Change round 1").tap()
        app.buttons["Edit"].firstMatch.tap()
        XCTAssertTrue(keep.waitForExistence(timeout: 10))
        let mine = try front(app.textFields, "You, Points")
        mine.tap()
        // Its own keys: `typeText` puts an iPad's away, and the press after it
        // brings them back, so the sheet moves up from under that press, which
        // then falls outside it and closes it unsaved (OnScreenKeys.swift).
        let delete = app.keyboards.keys.matching(NSPredicate(format: "label ==[c] 'delete'")).firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        delete.tap()
        delete.tap()
        app.tapKeys("60")
        keep.tap()
        XCTAssertTrue(keep.waitForNonExistence(timeout: 10), "one press saves it")
        XCTAssertTrue(starting("Round 1. You 60", in: app).waitForExistence(timeout: 10))
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Fri 16'"))
        XCTAssertTrue(row.matching(NSPredicate(format: "label CONTAINS 'Won'")).firstMatch.waitForExistence(timeout: 10))
        app.buttons["Drew"].tap()
        save.tap()
        XCTAssertTrue(row.matching(NSPredicate(format: "label CONTAINS 'Drew'")).firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor func testATurnOnTheCricketBoard() throws {
        let app = open("detail:Darts", "depth")
        XCTAssertTrue(app.buttons["More for this match"].waitForExistence(timeout: 60))
        let score = app.buttons["Score the turn"], nineteen = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '19: a mark for you'")).firstMatch
        reach(nineteen, in: app)
        nineteen.tap()
        nineteen.tap()
        reach(score, in: app)
        XCTAssertTrue(named("This turn: 19 ×2", in: app).exists)
        try auditThemes(app, "the cricket board")
        score.tap()
        let turn = starting("Turn 7. You 19 ×2.", in: app)
        for _ in 0..<6 where !turn.exists { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(turn.exists)
    }

    // MARK: - The largest text

    /// Every word on the sheets can be read. At the largest text a phone's sheet
    /// covers the page, so none of the page's own words are taken for its.
    @MainActor func testEveryWordOnTheSheetsIsRead() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "The page shows round a sheet at every size.")
        let largest = "AccessibilityXXXL"
        var app = open("detail:Kitchen reno", "depth", size: largest)
        let relink = app.buttons["Relink Water the herbs"]
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit steps'")).firstMatch.waitForExistence(timeout: 60))
        reach(relink, in: app)
        // A strip of the page shows over the sheet. A line of it that stands there
        // whole is words with no element to the audit, and a swipe leaves the page a
        // little elsewhere each time: here the sheet's edge cuts that line.
        stand(relink, at: 206, in: app)
        relink.tap()
        XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitForExistence(timeout: 10))
        try auditSheet(app, "a step's link", covers: true)

        app = open("detail:Game night", "depth", size: largest)
        let match = app.buttons["More for this match"]
        XCTAssertTrue(match.waitForExistence(timeout: 60))
        reach(match, in: app)
        match.tap()
        app.buttons["Change who you're playing"].firstMatch.tap()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 10))
        try auditSheet(app, "who a match is against", covers: true)

        app = open("detail:Garden log", "journal", size: largest)
        let photo = starting("Open photo", in: app)
        XCTAssertTrue(app.buttons["Add a note"].waitForExistence(timeout: 60))
        reach(photo, in: app)
        // The entry's day, cut the same way.
        stand(photo, at: 555, in: app)
        photo.tap()
        XCTAssertTrue(app.buttons["Next"].waitForExistence(timeout: 10))
        try auditSheet(app, "a photo", covers: true)
    }
}
