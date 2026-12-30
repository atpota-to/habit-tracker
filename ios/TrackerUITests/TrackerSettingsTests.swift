// A tracker's settings, as a finger meets them (docs/ios/port/
// 12-screens-trackers.md §10): one draft and one Save, the questions on the
// way out, and a goal's checkpoints. What Save writes is
// TrackerSettingsViewModelTests'; the words are TrackerKit's.

import XCTest

nonisolated final class TrackerSettingsTests: XCTestCase {
    @MainActor private func open(_ route: String, _ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-route", route] + (arguments.contains("-fixture") ? [] : ["-fixture", "default"]) + arguments
        app.launch()
        return app
    }

    /// The screen's way back, which stands in for the system's while something
    /// is unsaved.
    @MainActor private func back(_ app: XCUIApplication) -> XCUIElement { app.navigationBars.buttons.firstMatch }

    @MainActor private func reach(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<12 where !element.exists || !element.isHittable { app.swipeUp(velocity: .slow) }
        // One whose middle is under the page's foot is hittable, and the press goes to the foot.
        for _ in 0..<4 where element.frame.midY > app.frame.height * 0.7 { drag(app, by: -160) }
        XCTAssertTrue(element.isHittable, "\(element)")
    }

    @MainActor func testAnEditWaitsForSaveAndDiscardPutsItBack() {
        let app = open("settings:Run")
        let name = app.textFields["Name"], save = app.buttons["Save changes"]
        XCTAssertTrue(name.waitForExistence(timeout: 60))
        XCTAssertFalse(save.exists, "nothing is unsaved yet")
        name.tap()
        name.typeText(" club")
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        app.buttons["Discard"].tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 10))
        XCTAssertEqual(name.value as? String, "Run")

        name.tap()
        name.typeText(" club")
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        save.tap()
        XCTAssertTrue(app.staticTexts["Saved"].waitForExistence(timeout: 10))
        XCTAssertTrue(save.waitForNonExistence(timeout: 10))
        XCTAssertEqual(name.value as? String, "Run club")
    }

    /// Categories and steps are put in order in the draft, like every edit here.
    @MainActor func testAnOrderWaitsForSave() {
        for (route, fixture, first, second, field) in [
            ("settings:Reading/how", "default", "Fiction", "Non-fiction", "Category"),
            ("settings:Kitchen reno/how", "depth", "Demo", "Electrics", "Step"),
        ] {
            let app = open(route, "-fixture", fixture)
            let change = app.buttons["Change the order"], down = app.buttons["Move \(first) down"], save = app.buttons["Save changes"]
            XCTAssertTrue(app.textFields["\(field) 1"].waitForExistence(timeout: 60))
            XCTAssertFalse(down.exists, "a field has the row")
            reach(change, in: app)
            change.tap()
            XCTAssertTrue(down.waitForExistence(timeout: 10))
            XCTAssertFalse(save.exists, "nothing has moved yet")
            for _ in 0..<8 where !down.isHittable { app.swipeDown(velocity: .slow) }
            down.tap()
            XCTAssertTrue(save.waitForExistence(timeout: 10))
            let done = app.buttons["Done"].firstMatch
            reach(done, in: app)
            done.tap()
            XCTAssertTrue(app.textFields["\(field) 1"].waitForExistence(timeout: 10))
            XCTAssertEqual(app.textFields["\(field) 1"].value as? String, second)
            XCTAssertEqual(app.textFields["\(field) 2"].value as? String, first)
            save.tap()
            XCTAssertTrue(app.staticTexts["Saved"].waitForExistence(timeout: 10))
            XCTAssertEqual(app.textFields["\(field) 1"].value as? String, second)
        }
    }

    /// ⌘S is Save, while a field is written in too.
    @MainActor func testTheKeyboardSaves() {
        let app = open("settings:Run/details")
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 60))
        name.tap()
        name.typeText(" club")
        app.typeKey("s", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Saved"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Save changes"].waitForNonExistence(timeout: 10))
    }

    /// A target still being typed is the one Save keeps and Discard drops: its
    /// pad has no key to end it with.
    @MainActor func testAFigureBeingTypedIsSaved() {
        let app = open("settings:Posts/goal", "-fixture", "connected")
        let reach = app.buttons["Reach an amount"], figure = app.textFields["The amount to reach"], save = app.buttons["Save changes"]
        XCTAssertTrue(reach.waitForExistence(timeout: 60))
        reach.tap()
        XCTAssertTrue(figure.waitForExistence(timeout: 10))
        figure.tap()
        figure.typeText("7")
        save.tap()
        XCTAssertTrue(app.staticTexts["Saved"].waitForExistence(timeout: 10))
        XCTAssertEqual(reach.value as? String, "7 posts a week, in total")

        app.buttons["1 post more"].tap()
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        figure.tap()
        figure.typeText("3")
        app.buttons["Discard"].tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 10))
        XCTAssertEqual(figure.value as? String, "7 posts")
    }

    /// A target is typed in its reader's own digits, however fast: none is lost.
    @MainActor func testAFigureIsTypedInItsReadersDigits() {
        let app = open("settings:Run/goal", "-region", "ar_EG")
        let figure = app.textFields["The amount to reach"]
        XCTAssertTrue(figure.waitForExistence(timeout: 60))
        for (typed, kept) in [("١٢٣٤٥", "١٢٬٣٤٥ km"), ("٩٨٧٦", "٩٬٨٧٦ km")] {
            figure.tap()
            figure.typeText(typed + "\n")
            XCTAssertTrue(figure.wait(for: \.stringValue, toEqual: kept, timeout: 5), "\(typed): \(figure.stringValue)")
        }
    }

    @MainActor func testLeavingAsksWhileSomethingIsUnsaved() {
        let app = open("settings:Run")
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 60))
        name.tap()
        name.typeText(" club")
        XCTAssertTrue(app.buttons["Save changes"].waitForExistence(timeout: 10))

        back(app).tap()
        let title = app.staticTexts["Save your changes?"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        app.buttons["Keep editing"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))
        XCTAssertTrue(name.exists)

        // The swipe back is off while the question stands.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        XCTAssertTrue(name.exists)

        back(app).tap()
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        app.buttons["Discard"].firstMatch.tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 10), "it left")
    }

    @MainActor func testOneThatIsAsItWasIsLeftWithoutAsking() {
        let app = open("settings:Run/goal")
        XCTAssertTrue(app.staticTexts["Goal"].firstMatch.waitForExistence(timeout: 60))
        back(app).tap()
        XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10), "a section goes back to the whole page")
    }

    /// One draft: a section's edit is on the whole page its Back opens, and
    /// going there asks nothing.
    @MainActor func testASectionsEditIsStillThereOnTheWholePage() {
        let app = open("settings:Run/details")
        let name = app.textFields["Name"], duplicate = app.buttons["Duplicate"]
        XCTAssertTrue(name.waitForExistence(timeout: 60))
        XCTAssertFalse(duplicate.exists, "only Details is here")
        name.tap()
        name.typeText(" club")
        XCTAssertTrue(app.buttons["Save changes"].waitForExistence(timeout: 10))
        back(app).tap()
        XCTAssertTrue(duplicate.waitForExistence(timeout: 10), "the whole page")
        XCTAssertFalse(app.staticTexts["Save your changes?"].exists)
        XCTAssertEqual(name.value as? String, "Run club")
        XCTAssertTrue(app.buttons["Save changes"].exists)
    }

    /// Typed at once with Return behind it, as fast hands on an iPad's keyboard
    /// do. A field that reads the row its page was last drawn with loses letters.
    @MainActor func testAFieldInARowKeepsAllThatIsTyped() {
        let words = " winter rest"
        let fields: [(route: String, arguments: [String], opens: [String], label: String, index: Int)] = [
            ("settings:Strength/input", ["-fixture", "default"], [], "Name", 0),
            ("settings:Mood/input", ["-fixture", "default"], [], "Answer 1", 0),
            ("settings:Books/goal", ["-fixture", "pace"], [], "Name, optional", 0),
            ("settings:Posts/connection", ["-fixture", "connected"], ["Change it", "Conditions and dates", "Add a condition"], "Value", 0),
            // Its own name comes before its columns'.
            ("/trackers/new/details", ["-fixture", "default", "-new-tracker", "game:Rummy"], [], "Name", 1),
        ]
        for (route, arguments, opens, label, index) in fields {
            continueAfterFailure = false
            let app = XCUIApplication()
            app.launchArguments = ["-route", route, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"] + arguments
            app.launch()
            let field = app.textFields.matching(NSPredicate(format: "label == %@", label)).element(boundBy: index)
            XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 60), route)
            for name in opens {
                let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
                _ = button.waitForExistence(timeout: 20)
                reach(button, in: app)
                button.tap()
            }
            _ = field.waitForExistence(timeout: 20)
            reach(field, in: app)
            field.tap()
            // Return in New tracker is its Next, as it is on the web.
            field.typeText(route.hasPrefix("/trackers/new") ? words : words + "\n")
            // Its placeholder may be the very name it has, so only the end is told apart.
            let kept = expectation(for: NSPredicate(format: "value ENDSWITH %@", words), evaluatedWith: field)
            XCTAssertEqual(XCTWaiter.wait(for: [kept], timeout: 10), .completed, "\(route): \(field.stringValue)")
        }
    }

    /// A column that has been logged in is taken out by the page's Save, which
    /// asks: a no leaves it unsaved.
    @MainActor func testAColumnIsTakenOutOnceItIsAsked() {
        let app = open("settings:Strength/input")
        let remove = app.buttons["Remove Exercise"], save = app.buttons["Save changes"]
        XCTAssertTrue(remove.waitForExistence(timeout: 60))
        reach(remove, in: app)
        remove.tap()
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        let question = app.staticTexts["Remove Exercise?"]
        for answer in ["Keep them", "Remove and save"] {
            save.tap()
            XCTAssertTrue(question.waitForExistence(timeout: 10), answer)
            app.buttons[answer].tap()
            XCTAssertTrue(question.waitForNonExistence(timeout: 10), answer)
        }
        XCTAssertTrue(app.staticTexts["Saved"].waitForExistence(timeout: 10))
        XCTAssertTrue(save.waitForNonExistence(timeout: 10))
        XCTAssertFalse(remove.exists)
        XCTAssertTrue(app.buttons["Remove Sets"].exists)
    }

    @MainActor func testDisconnectAsksThenStopsCounting() {
        let app = open("settings:Posts/connection", "-fixture", "connected")
        let disconnect = app.buttons["Disconnect"].firstMatch, keep = app.buttons["Keep it connected"]
        XCTAssertTrue(disconnect.waitForExistence(timeout: 60))
        disconnect.tap()
        XCTAssertTrue(app.staticTexts["Disconnect Posts?"].waitForExistence(timeout: 10))
        keep.tap()
        XCTAssertTrue(keep.waitForNonExistence(timeout: 10))
        disconnect.tap()
        XCTAssertTrue(keep.waitForExistence(timeout: 10))
        app.button("Disconnect", beside: keep)?.tap()
        XCTAssertTrue(app.staticTexts["Disconnected. What it counted stays."].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Connect it again"].waitForExistence(timeout: 10))
        XCTAssertFalse(disconnect.exists)
    }

    /// The system's share sheet comes up with the file, and no further.
    @MainActor func testExportOpensTheShareSheet() {
        let app = open("settings:Run/more")
        let export = app.buttons["Export CSV"]
        XCTAssertTrue(export.waitForExistence(timeout: 60))
        export.tap()
        XCTAssertTrue(app.cells["Save to Files"].waitForExistence(timeout: 60))
        XCTAssertTrue(app.navigationBars["Run, CSV"].exists)
    }

    @MainActor func testDeleteAsksThenLeavesForTrackers() {
        let app = open("settings:Water/more")
        let delete = app.buttons["Delete Water"]
        XCTAssertTrue(delete.waitForExistence(timeout: 60))
        delete.tap()
        let title = app.staticTexts["Delete Water?"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))
        // In a phone's tab bar, or an iPad's sidebar.
        let place = UIDevice.current.userInterfaceIdiom == .pad ? app.buttons["Trackers"].firstMatch : app.tabBars.buttons["Trackers"]
        XCTAssertTrue(place.wait(for: \.isSelected, toEqual: true, timeout: 10))
        XCTAssertTrue(delete.waitForNonExistence(timeout: 10))
    }

    /// At the largest text a page still scrolls one way: nothing is past its side.
    @MainActor func testNothingRunsOffTheSideAtTheLargestText() throws {
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        for (route, fixture) in [("settings:Books/goal", "pace"), ("settings:Strength/input", "default"), ("settings:Run", "default")] {
            continueAfterFailure = false
            let app = XCUIApplication()
            app.launchArguments = ["-route", route, "-fixture", fixture] + largest
            app.launch()
            XCTAssertTrue(app.buttons["BackButton"].waitForExistence(timeout: 60), route)
            let page = app.scrollViews.firstMatch
            XCTAssertTrue(page.waitForExistence(timeout: 10), route)
            let width = app.frame.width
            func check(_ element: any XCUIElementSnapshot) {
                if [.button, .textField, .staticText, .radioButton, .datePicker].contains(element.elementType), !element.frame.isEmpty {
                    XCTAssertLessThanOrEqual(element.frame.maxX, width, "\(route): \(element.label)")
                    XCTAssertGreaterThanOrEqual(element.frame.minX, 0, "\(route): \(element.label)")
                }
                element.children.forEach(check)
            }
            check(try page.snapshot())
        }
    }

    /// At the largest text Save's bar and the keyboard take a phone's whole page
    /// between them: the bar goes while something is typed, and comes back.
    @MainActor func testWhatIsTypedIsSeenAtTheLargestText() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "There is room for both")
        let app = XCUIApplication()
        app.launchArguments = [
            "-route", "settings:Run", "-fixture", "default", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()
        let name = app.textFields["Name"], save = app.buttons["Save changes"], keyboard = app.keyboards.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 60))
        name.tap()
        name.typeText("s")
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10))
        XCTAssertFalse(save.exists)
        XCTAssertLessThanOrEqual(name.frame.maxY, keyboard.frame.minY)
        // Moving the page puts the keyboard away.
        drag(app, by: -140)
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 10))
        XCTAssertTrue(save.waitForExistence(timeout: 10))
    }

    @MainActor func testEverySectionPassesTheSystemsAudit() throws {
        // What a card or a pick is called comes before the button that takes it
        // out, and a unit before how precise it is.
        let routes = [
            ("settings:Run", []), ("settings:Run/goal", ["a day", "in total"]),
            ("settings:Run/input", ["Unit", "How precise", "Quick picks", "5 km", "Remove 5 km"]),
            ("settings:Strength/input", ["Exercise", "Remove Exercise", "Name", "Sets", "Remove Sets"]),
            ("settings:Kitchen reno/input", []), ("settings:Run/sharing", []), ("settings:Water/connection", []), ("settings:Run/metrics", []),
        ]
        for (route, names) in routes {
            let app = open(route)
            XCTAssertTrue(app.staticTexts.firstMatch.waitForExistence(timeout: 60))
            try assertReads(app, names, route)
            try auditThemes(app, route)
        }
    }
}

private extension XCUIElement {
    var stringValue: String { value as? String ?? "" }
}
