// The book and the film sheets as a finger meets them (docs/ios/port/
// 14-books-and-films.md §6 to §9): found, chosen, back to the search and
// added; a row that opens its own; a delete that asks first; and what the
// system's audit makes of each. What a press writes is
// LibrarySheetViewModelTests'.

import XCTest

nonisolated final class LibraryUITests: XCTestCase {
    /// At a text size of its own: the simulator may have been left at another.
    @MainActor private func open(_ route: String?, sheet: String? = nil, size: String = "L", region: String? = nil) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-fixture", "library", "-now", "2026-10-18T20:20", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)",
        ]
        if let route { app.launchArguments += ["-route", route] }
        if let sheet { app.launchArguments += ["-sheet", sheet] }
        if let region { app.launchArguments += ["-region", region] }
        app.launch()
        return app
    }

    /// Presses it once it stays where it is: a keyboard on its way up takes the
    /// sheet's foot with it.
    @MainActor private func press(_ button: XCUIElement) {
        var last = CGRect.null
        for _ in 0 ..< 20 where button.frame != last {
            last = button.frame
            Thread.sleep(forTimeInterval: 0.3)
        }
        button.tap()
    }

    /// Found, chosen, back with the words and the keyboard where they were,
    /// then added: the sheet goes, a toast says so and the book is on the
    /// shelf.
    @MainActor func testABookIsFoundAndAdded() {
        let app = open("detail:Books", sheet: "library:Books")
        let search = app.searchFields["Find a book"]
        XCTAssertTrue(search.waitForExistence(timeout: 60))
        search.tap()
        search.typeText("ishiguro")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Never Let Me Go'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
        XCTAssertTrue(app.staticTexts["Never Let Me Go"].waitForExistence(timeout: 10))
        app.buttons["Back"].tap()
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        XCTAssertEqual(search.value as? String, "ishiguro")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
        let add = app.buttons["Add to your shelf"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        XCTAssertTrue(app.staticTexts["Never Let Me Go is on your shelf."].waitForExistence(timeout: 15))
        XCTAssertTrue(add.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Never Let Me Go'")).firstMatch.waitForExistence(timeout: 10))
    }

    /// At the largest text the keyboard leaves little room: the field gives up
    /// its prompt's lines once there are words in it, and what was found can be
    /// reached and chosen.
    @MainActor func testABookIsFoundAtTheLargestText() {
        let app = open("detail:Books", sheet: "library:Books", size: "AccessibilityXXXL")
        let search = app.searchFields["Find a book"]
        XCTAssertTrue(search.waitForExistence(timeout: 60))
        let empty = search.frame.height
        search.tap()
        search.typeText("ishiguro")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Never Let Me Go'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        XCTAssertLessThanOrEqual(search.frame.height, empty)
        row.tap()
        XCTAssertTrue(app.buttons["Add to your shelf"].waitForExistence(timeout: 10))
    }

    /// A row on the shelf opens its own book; removing it asks first.
    @MainActor func testABookOnTheShelfIsRemoved() {
        let app = open("detail:Books")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Piranesi'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        row.tap()
        let remove = app.buttons["Remove"]
        XCTAssertTrue(remove.waitForExistence(timeout: 15))
        remove.tap()
        XCTAssertTrue(app.staticTexts["Remove Piranesi from your shelf?"].waitForExistence(timeout: 10))
        app.buttons["Keep it"].tap()
        XCTAssertTrue(app.buttons["Keep it"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Save"].exists)
        remove.tap()
        XCTAssertTrue(app.buttons["Keep it"].waitForExistence(timeout: 10))
        // The sheet's own Remove stands under the question.
        app.buttons.matching(identifier: "Remove").allElementsBoundByIndex.last { $0.isHittable }?.tap()
        XCTAssertTrue(app.staticTexts["Removed from your shelf."].waitForExistence(timeout: 15))
        XCTAssertTrue(row.waitForNonExistence(timeout: 10))
    }

    /// From the watchlist to the diary, and off the watchlist.
    @MainActor func testAFilmOnTheWatchlistIsLogged() {
        let app = open("detail:Films")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tokyo Story'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        row.tap()
        XCTAssertTrue(app.buttons["Take it off your watchlist"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["Back"].exists)
        app.buttons["Watched"].tap()
        let log = app.buttons["Log it"]
        XCTAssertTrue(log.waitForExistence(timeout: 10))
        log.tap()
        XCTAssertTrue(app.staticTexts["Tokyo Story is in your diary."].waitForExistence(timeout: 15))
        XCTAssertTrue(log.waitForNonExistence(timeout: 10))
    }

    /// A film in the diary opens as it was logged; deleting it asks first.
    @MainActor func testAFilmInTheDiaryIsDeleted() {
        let app = open("detail:Films")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Perfect Days'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        row.tap()
        let delete = app.buttons["Delete"].firstMatch, keep = app.buttons["Keep it"]
        XCTAssertTrue(delete.waitForExistence(timeout: 15))
        delete.tap()
        XCTAssertTrue(app.staticTexts["Delete Perfect Days from your diary?"].waitForExistence(timeout: 10))
        keep.tap()
        XCTAssertTrue(keep.waitForNonExistence(timeout: 10))
        XCTAssertTrue(row.exists)
        delete.tap()
        XCTAssertTrue(keep.waitForExistence(timeout: 10))
        app.button("Delete", beside: keep)?.tap()
        XCTAssertTrue(app.staticTexts["Deleted from your diary."].waitForExistence(timeout: 15))
        XCTAssertTrue(row.waitForNonExistence(timeout: 10))
    }

    /// A page past the last one is said under the form, in view, and the sheet
    /// stays.
    @MainActor func testAWrongPageIsSaid() {
        let app = open("detail:Books", sheet: "library:Books/Piranesi")
        let page = app.textFields["On page, optional"]
        XCTAssertTrue(page.waitForExistence(timeout: 60))
        page.tap()
        page.typeText("9")
        press(app.buttons["Save"])
        let said = app.staticTexts["The page is past the last one, 272."]
        XCTAssertTrue(said.waitForExistence(timeout: 10))
        XCTAssertTrue(said.isHittable)
        XCTAssertTrue(app.buttons["Save"].exists)
    }

    /// A number pad in Cairo has no digits but its own: each one typed is kept.
    @MainActor func testAPageIsTypedInItsReadersDigits() {
        let app = open("detail:Books", sheet: "library:Books/Piranesi", region: "ar_EG")
        let page = app.textFields["On page, optional"]
        XCTAssertTrue(page.waitForExistence(timeout: 60))
        page.tap()
        page.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "١٣٠")
        press(app.buttons["Save"])
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Page 130 of 272'")).firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor func testTheSheetsPassTheSystemsAudit() throws {
        for (sheet, names) in [
            ("library:Books", ["Add a book", "Close"]),
            ("library:Books/Piranesi", ["Piranesi", "Susanna Clarke", "Close", "Shelf", "Reading", "On page, optional", "Your stars", "Remove", "Save"]),
            ("library:Films/Tokyo Story", ["Tokyo Story", "1953", "Close", "Log it"]),
        ] {
            let app = open(nil, sheet: sheet)
            XCTAssertTrue(app.buttons["Close"].firstMatch.waitForExistence(timeout: 60))
            if sheet.hasPrefix("library:Films/") { app.buttons["Watched"].tap() }
            try assertReads(app, names, sheet)
            try auditThemes(app, sheet, isSheet: true)
        }
    }

    /// The shelves and the pages behind them.
    @MainActor func testThePagesPassTheSystemsAudit() throws {
        for (route, head, add, shelves) in [
            ("detail:Books", ["Books", "This year, 5 books"], "Add a book", ["Reading now", "Piranesi", "Want to read, 3", "Finished, 6"]),
            ("detail:Films", ["Films", "This year, 9 films"], "Log a film", ["Want to watch, 3", "Tokyo Story", "October, 3"]),
        ] {
            // What an iPad adds with stands under the head, before the shelves.
            let names = UIDevice.current.userInterfaceIdiom == .pad ? head + [add] + shelves : head + shelves + [add]
            let app = open(route)
            XCTAssertTrue(app.staticTexts["This year"].firstMatch.waitForExistence(timeout: 60))
            try assertReads(app, names, route)
            try auditThemes(app, route)
        }
    }

    /// Every word can be read, at the largest text. An iPad's sheet leaves the
    /// dimmed page showing round it, and the audit takes its words for ones
    /// nobody can reach: those issues name no element, and only they are left
    /// out, only there.
    @MainActor func testEveryWordOnTheSheetsIsRead() throws {
        try audit(for: .elementDetection, size: "AccessibilityXXXL")
    }

    @MainActor private func audit(for kinds: XCUIAccessibilityAuditType, size: String) throws {
        for (sheet, button) in [("library:Books", "Cancel"), ("library:Books/Piranesi", "Save"), ("library:Films/Tokyo Story", "Log it")] {
            let app = open(nil, sheet: sheet, size: size)
            if sheet.hasPrefix("library:Films/") {
                XCTAssertTrue(app.buttons["Watched"].waitForExistence(timeout: 60))
                app.buttons["Watched"].tap()
            }
            XCTAssertTrue(app.buttons[button].waitForExistence(timeout: 60))
            try app.performAccessibilityAudit(for: kinds) { issue in
                XCTContext.runActivity(named: "\(sheet): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                guard let element = issue.element else { return kinds == .elementDetection && UIDevice.current.userInterfaceIdiom == .pad }
                return self.isSystems(element, in: app)
            }
        }
    }
}
