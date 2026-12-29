// New tracker, as a finger meets it (docs/ios/port/12-screens-trackers.md
// §11): the four steps and the one page over one draft, what stops Next, and
// the question on the way out. What Create writes is
// NewTrackerViewModelTests'; the words are TrackerKit's.

import XCTest

nonisolated final class NewTrackerTests: XCTestCase {
    private static let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    @MainActor private func open(_ route: String = "/trackers/new", size: [String] = large, _ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-route", route, "-fixture", "default"] + size + arguments
        app.launch()
        return app
    }

    /// A choice's name begins with its title and goes on with its line.
    @MainActor private func choice(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    /// Scrolls until it is clear of the foot, and presses it. Behind the foot
    /// it says it can be hit, and a tap there is lost.
    @MainActor private func press(_ element: XCUIElement, in app: XCUIApplication, line: UInt = #line) {
        let foot = app.buttons.matching(NSPredicate(format: "label == 'Next' OR label BEGINSWITH 'Next: ' OR label BEGINSWITH 'Create '")).firstMatch
        for _ in 0..<12 where !element.exists || !element.isHittable || (foot.exists && element.frame.maxY > foot.frame.minY) {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(element.isHittable, "\(element)", line: line)
        element.tap()
    }

    /// Picks an emoji in the sheet that is up (D-37): Return in its search
    /// takes the first answer, a glass of milk for "milk", and Use closes it.
    @MainActor private func pickEmoji(_ words: String = "milk", in app: XCUIApplication, line: UInt = #line) {
        let search = app.searchFields["Search every emoji"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), line: line)
        search.tap()
        search.typeText(words + "\n")
        let use = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Use '")).firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 10), line: line)
        use.tap()
        XCTAssertTrue(search.waitForNonExistence(timeout: 10), line: line)
    }

    /// The Details' own button once an emoji is picked: "Emoji 🥛, change it".
    @MainActor private func emojiButton(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Emoji ' AND label ENDSWITH ', change it'")).firstMatch
    }

    @MainActor func testTheFourStepsMakeATracker() {
        let app = open()
        XCTAssertTrue(app.staticTexts["What do you want to track?"].waitForExistence(timeout: 60))
        press(choice("A count", in: app), in: app)
        app.buttons["Next"].firstMatch.tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        // Return is Next, as the button is: named, it asks for its emoji (D-37).
        name.typeText("Glasses\n")
        pickEmoji(in: app)
        XCTAssertTrue(emojiButton(in: app).waitForExistence(timeout: 10))
        app.buttons["Next: goal"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Want a goal?"].waitForExistence(timeout: 10))
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertEqual(name.value as? String, "Glasses")
        app.buttons["Next: goal"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Want a goal?"].waitForExistence(timeout: 10))
        app.buttons["Next: when and who"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["When, and who sees it"].waitForExistence(timeout: 10))
        app.buttons["Create Glasses"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Glasses is ready."].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["When, and who sees it"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Glasses"].firstMatch.exists, "its page")
    }

    /// Named and with no emoji, the button says what it wants and opens the
    /// picker; one picked, it is Next again (D-37).
    @MainActor func testANamedOneAsksForItsEmoji() throws {
        let app = open("/trackers/new/details", "-new-tracker", "count:Glasses;emoji=")
        let ask = app.buttons.matching(NSPredicate(format: "label == 'Pick an emoji'"))
        XCTAssertTrue(ask.firstMatch.waitForExistence(timeout: 60))
        XCTAssertFalse(app.buttons["Next: goal"].exists)
        // The page's foot, after the Details' own button of the same name.
        ask.element(boundBy: ask.count - 1).tap()
        XCTAssertTrue(app.staticTexts["Suggested for Glasses"].waitForExistence(timeout: 10))
        try auditThemes(app, "Pick an emoji", isSheet: true)
        pickEmoji(in: app)
        XCTAssertTrue(app.buttons["Next: goal"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(emojiButton(in: app).exists)
        // Any colour, and the sheet it opens.
        let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Any colour'")).firstMatch
        press(more, in: app)
        XCTAssertTrue(app.staticTexts["Pick a colour"].waitForExistence(timeout: 10))
        try auditThemes(app, "Pick a colour", isSheet: true)
        let hex = app.textFields["Hex"].firstMatch
        XCTAssertTrue(hex.waitForExistence(timeout: 10))
        hex.tap()
        if let old = hex.value as? String { hex.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count)) }
        hex.typeText("c2267a")
        app.buttons["Use this colour"].firstMatch.tap()
        // The last circle wears the colour and says its hex.
        XCTAssertTrue(app.buttons["Any colour, #C2267A chosen"].firstMatch.waitForExistence(timeout: 10))
    }

    /// Its search and its groups are over the grid, not in it: from its far
    /// end a word typed is still in its field, with its answers under it, and
    /// a group opens at its first row (D-37).
    @MainActor func testTheEmojiSearchKeepsItsPlace() {
        let app = open("/trackers/new/details", size: Self.large, "-new-tracker", "count:Glasses;emoji=")
        let mark = app.buttons["Pick an emoji"].firstMatch
        XCTAssertTrue(mark.waitForExistence(timeout: 60))
        mark.tap()
        let search = app.searchFields["Search every emoji"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        let top = search.frame.minY
        app.buttons["Objects"].firstMatch.tap()
        for _ in 0..<3 { app.swipeUp(velocity: .fast) }
        XCTAssertEqual(search.frame.minY, top, accuracy: 1, "the search went with the grid")
        app.buttons["Food"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Food"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Food"].firstMatch.isHittable, "the group opens at its first row")
        for _ in 0..<3 { app.swipeUp(velocity: .fast) }
        search.tap()
        app.tapKeys("milk")
        XCTAssertEqual(search.value as? String, "milk")
        XCTAssertTrue(app.buttons["🥛"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["🥛"].firstMatch.isHittable)
        // Few answers are shorter than a group, and the sheet stays as it is.
        XCTAssertEqual(search.frame.minY, top, accuracy: 1, "the search moved as the answers came")
        for _ in 0..<4 { app.keyboards.keys["delete"].tap() }
        XCTAssertTrue(app.staticTexts["Food"].firstMatch.waitForExistence(timeout: 10), "the open group is back")
        XCTAssertEqual(search.frame.minY, top, accuracy: 1, "the search moved as it was emptied")
    }

    /// Return in a picker opened from the page is the picker's: it takes what is
    /// picked, and the page stays at its step.
    @MainActor func testReturnInAPickerIsThePickers() {
        let app = open("/trackers/new/details", "-new-tracker", "count:Glasses;emoji=🥛")
        XCTAssertTrue(emojiButton(in: app).waitForExistence(timeout: 60))
        emojiButton(in: app).tap()
        let search = app.searchFields["Search every emoji"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        // The first takes the search's answer, the second uses it.
        search.typeText("guitar\n")
        XCTAssertTrue(app.buttons["Use 🎸"].firstMatch.waitForExistence(timeout: 10))
        search.typeText("\n")
        XCTAssertTrue(search.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Emoji 🎸, change it"].firstMatch.waitForExistence(timeout: 10), "still at the details")
        press(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Any colour'")).firstMatch, in: app)
        let hex = app.textFields["Hex"].firstMatch
        XCTAssertTrue(hex.waitForExistence(timeout: 10))
        hex.tap()
        if let old = hex.value as? String { hex.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count)) }
        hex.typeText("c2267a\n")
        XCTAssertTrue(hex.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Any colour, #C2267A chosen"].firstMatch.waitForExistence(timeout: 10), "used, still at the details")
    }

    /// Told it needs a name, typing one and Return at once goes on with all of it.
    @MainActor func testANameTypedOnceItIsAskedFor() {
        let app = open("/trackers/new/details", "-new-tracker", "count:;emoji=🥛")
        let next = app.buttons["Next: goal"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 60))
        next.tap()
        XCTAssertTrue(app.staticTexts["Name it to continue"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Want a goal?"].exists)
        let name = app.textFields["Name"]
        name.tap()
        name.typeText("Winter miles\n")
        XCTAssertTrue(app.staticTexts["Want a goal?"].waitForExistence(timeout: 10))
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertEqual(name.value as? String, "Winter miles")
    }

    /// A target still being typed is the one Create makes it with.
    @MainActor func testAFigureBeingTypedIsMade() {
        let app = open("/trackers/new/all", "-new-tracker", "count:Glasses")
        let reach = choice("Reach an amount", in: app), figure = app.textFields["The amount to reach"]
        XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 60))
        press(reach, in: app)
        // The card opens on it; swiping before it has would go past it.
        XCTAssertTrue(figure.waitForExistence(timeout: 10))
        press(figure, in: app)
        figure.typeText("7")
        // The simulator takes its keyboard away and brings it back as a test types, and the foot moves with it.
        let create = app.buttons["Create Glasses"].firstMatch
        var place = CGRect.null
        for _ in 0..<10 where place != create.frame {
            place = create.frame
            Thread.sleep(forTimeInterval: 1)
        }
        create.tap()
        XCTAssertTrue(app.staticTexts["Glasses is ready."].waitForExistence(timeout: 10))
        let goal = app.buttons["Goal"].firstMatch
        press(goal, in: app)
        XCTAssertTrue(figure.waitForExistence(timeout: 10))
        XCTAssertEqual(figure.value as? String, "7")
    }

    @MainActor func testNextSaysWhatIsMissing() {
        let app = open()
        let next = app.buttons["Next"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 60))
        next.tap()
        XCTAssertTrue(app.staticTexts["Pick a kind to continue"].waitForExistence(timeout: 10))
        let workout = choice("A workout", in: app)
        press(workout, in: app)
        XCTAssertTrue(app.staticTexts["Pick a kind to continue"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(workout.isSelected)
        // Its sports come into view by themselves.
        let run = app.buttons["Run"].firstMatch
        XCTAssertTrue(run.wait(for: \.isHittable, toEqual: true, timeout: 10))
        next.tap()
        XCTAssertTrue(app.staticTexts["Pick a sport to continue"].waitForExistence(timeout: 10))
        run.tap()
        XCTAssertTrue(run.isSelected)
        next.tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertEqual(name.value as? String, "Running")
    }

    @MainActor func testAnIdeaStartsAWholeDraft() {
        let app = open()
        let search = app.searchFields["Search tracker ideas"]
        XCTAssertTrue(search.waitForExistence(timeout: 60))
        search.tap()
        search.typeText("sleep")
        XCTAssertTrue(app.staticTexts["Ideas"].waitForExistence(timeout: 10))
        search.typeText("\n")
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertEqual(name.value as? String, "Sleep")
    }

    /// Leaving asks once something is set up; moving between its steps, and to
    /// the one page and back, never does.
    /// Esc empties the search before it leaves the flow, as a browser's does.
    @MainActor func testEscEmptiesTheSearchFirst() {
        let app = open()
        let search = app.searchFields["Search tracker ideas"]
        XCTAssertTrue(search.waitForExistence(timeout: 60))
        search.tap()
        search.typeText("guitar")
        XCTAssertEqual(search.value as? String, "guitar")
        XCTAssertTrue(HardwareKey.escape.press())
        let isEmpty = NSPredicate { _, _ in search.exists && search.value as? String != "guitar" }
        wait(for: [XCTNSPredicateExpectation(predicate: isEmpty, object: nil)], timeout: 10)
        XCTAssertTrue(app.staticTexts["What do you want to track?"].exists)
    }

    @MainActor func testLeavingAsksOnceSomethingIsSetUp() {
        let app = open()
        let cancel = app.buttons["Cancel the new tracker"], title = app.staticTexts["Leave without making it?"]
        press(choice("Yes or no", in: app), in: app)
        press(app.buttons["Set everything on one page"].firstMatch, in: app)
        XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10))
        press(app.buttons["Go step by step"].firstMatch, in: app)
        XCTAssertTrue(app.staticTexts["What do you want to track?"].waitForExistence(timeout: 10))
        XCTAssertFalse(title.exists)
        cancel.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        app.buttons["Keep going"].firstMatch.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))
        XCTAssertTrue(cancel.exists)
        cancel.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        app.buttons["Leave"].firstMatch.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 10))
    }

    @MainActor func testAnEmptyOneIsLeftWithoutAsking() {
        let app = open()
        let cancel = app.buttons["Cancel the new tracker"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 60))
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 10))
    }

    /// Offline it is made here all the same, and opens on its page.
    @MainActor func testOneIsMadeOffline() {
        let app = open("/trackers/new/who", "-offline", "-new-tracker", "count:Glasses")
        let create = app.buttons["Create Glasses"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 60))
        create.tap()
        XCTAssertTrue(app.staticTexts["When, and who sees it"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Glasses"].firstMatch.waitForExistence(timeout: 10), "its page")
    }

    /// Wide enough, an iPad has the steps, the form and how it will look side by
    /// side, and the foot stays in the window however long the form is.
    @MainActor func testTheThreeColumnsOnAWideIPad() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        func keep(_ app: XCUIApplication, _ name: String) {
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            (shot.name, shot.lifetime) = (name, .keepAlways)
            add(shot)
        }
        for step in ["/details", "/goal"] {
            let app = open("/trackers/new" + step, "-new-tracker", "amount:Run;unit=km;color=brick;goal")
            let name = app.staticTexts["How it will look"].firstMatch, back = app.buttons["Back"].firstMatch
            XCTAssertTrue(name.waitForExistence(timeout: 60))
            XCTAssertGreaterThan(name.frame.minX, back.frame.maxX, "beside the form")
            XCTAssertLessThan(name.frame.maxY, app.frame.midY, "from its top")
            keep(app, step)
        }
        let kinds = open("/trackers/new", "-new-tracker", "workout")
        XCTAssertTrue(choice("Yes or no", in: kinds).waitForExistence(timeout: 60))
        XCTAssertEqual(choice("Yes or no", in: kinds).frame.minY, choice("An amount", in: kinds).frame.minY, accuracy: 1, "three across")
        // A workout's sports come into view clear of the foot.
        let last = kinds.buttons["Row"].firstMatch, next = kinds.buttons["Next"].firstMatch
        for _ in 0..<25 where last.frame.maxY > next.frame.minY { Thread.sleep(forTimeInterval: 0.2) }
        XCTAssertLessThanOrEqual(last.frame.maxY, next.frame.minY)
        keep(kinds, "/")
        let app = open("/trackers/new/all", "-new-tracker", "amount:Run;unit=km;color=brick;goal")
        let create = app.buttons["Create Run"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 60))
        for part in 1...4 {
            XCTAssertTrue(create.isHittable, "part \(part)")
            XCTAssertLessThanOrEqual(create.frame.maxY, app.frame.maxY)
            keep(app, "/all \(part)")
            app.scrollViews.firstMatch.swipeUp(velocity: .slow)
        }
    }

    /// At the largest text a page still scrolls one way: nothing is past its side.
    @MainActor func testNothingRunsOffTheSideAtTheLargestText() throws {
        for step in ["", "/details", "/goal", "/who", "/all"] {
            let app = open("/trackers/new" + step, size: Self.largest, "-new-tracker", "amount:Running with the club")
            let page = app.scrollViews.firstMatch
            XCTAssertTrue(page.waitForExistence(timeout: 60), step)
            let width = app.frame.width
            func check(_ element: any XCUIElementSnapshot) {
                if [.button, .textField, .staticText, .radioButton].contains(element.elementType), !element.frame.isEmpty {
                    XCTAssertLessThanOrEqual(element.frame.maxX, width, "\(step): \(element.label)")
                    XCTAssertGreaterThanOrEqual(element.frame.minX, 0, "\(step): \(element.label)")
                }
                element.children.forEach(check)
            }
            check(try page.snapshot())
        }
    }

    @MainActor func testEveryStepPassesTheSystemsAudit() throws {
        try audit([("", "workout"), ("/details", "auto"), ("/goal", "amount:Run;goal"), ("/goal", "time:Reading;goal"), ("/goal", "rating:Mood;goal"),
                   ("/who", "count:Water"), ("/all", "form:Meals")])
    }

    /// Each kind has details of its own.
    @MainActor func testEveryKindsDetailsPassTheSystemsAudit() throws {
        try audit([
            "yesno:Meditate", "count:Water", "amount:Run", "rating:Mood", "time:Reading", "notes:Garden", "form:Meals", "workout/run",
            "project:Shed", "game:Darts", "books",
        ].map { ("/details", $0) })
    }

    @MainActor private func audit(_ steps: [(step: String, draft: String)]) throws {
        for (step, draft) in steps {
            let app = open("/trackers/new" + step, "-new-tracker", draft)
            XCTAssertTrue(app.staticTexts.firstMatch.waitForExistence(timeout: 60))
            // Every one is heard from, whatever one of them has.
            continueAfterFailure = true
            // The foot stands over a long form, and is read after all of it.
            if step == "/all" { try assertReads(app, ["Everything on one page", "What it tracks", "Details", "Goal", "Create Meals"], step) }
            try auditThemes(app, "\(step) \(draft)")
        }
    }
}
