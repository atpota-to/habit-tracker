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

    /// Scrolls until it is clear of the foot, and presses it.
    @MainActor private func press(_ element: XCUIElement, in app: XCUIApplication, line: UInt = #line) {
        for _ in 0..<12 where !element.exists || !element.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.isHittable, "\(element)", line: line)
        element.tap()
    }

    @MainActor func testTheFourStepsMakeATracker() {
        let app = open()
        XCTAssertTrue(app.staticTexts["What do you want to track?"].waitForExistence(timeout: 60))
        press(choice("A count", in: app), in: app)
        app.buttons["Next"].firstMatch.tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        // Return is Next, as the button is.
        name.typeText("Glasses\n")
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

    @MainActor func testNextSaysWhatIsMissing() {
        let app = open()
        let next = app.buttons["Next"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 60))
        next.tap()
        XCTAssertTrue(app.staticTexts["Pick a kind to continue"].waitForExistence(timeout: 10))
        press(choice("A workout", in: app), in: app)
        XCTAssertTrue(app.staticTexts["Pick a kind to continue"].waitForNonExistence(timeout: 10))
        // Its sports come into view by themselves.
        let run = app.buttons["Run"].firstMatch
        XCTAssertTrue(run.wait(for: \.isHittable, toEqual: true, timeout: 10))
        next.tap()
        XCTAssertTrue(app.staticTexts["Pick a sport to continue"].waitForExistence(timeout: 10))
        run.tap()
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
            let shot = XCTAttachment(screenshot: app.screenshot())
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
        try audit([("", "workout"), ("/details", "auto"), ("/goal", "amount:Run;goal"), ("/who", "count:Water"), ("/all", "form:Meals")])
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
            try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) { issue in
                XCTContext.runActivity(named: "\(step) \(draft): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                // How far along it is: there is nothing there to press.
                return issue.auditType == .hitRegion && issue.element?.label == "New tracker progress"
            }
        }
    }
    @MainActor func testTemporary() throws {
        for (flag, other, drafts) in [("-readlabels", "-readfields", ["count:Water", "amount:Run", "rating:Mood"]), ("-readlabels", "-nocard", ["count:Water", "amount:Run"])] {
            for draft in drafts {
                let app = open("/trackers/new/details", "-new-tracker", draft, flag, other)
                XCTAssertTrue(app.staticTexts.firstMatch.waitForExistence(timeout: 60))
                continueAfterFailure = true
                try app.performAccessibilityAudit(for: [.elementDetection]) { issue in
                    XCTContext.runActivity(named: "TEMP \(flag) \(other) \(draft): \(issue.compactDescription)") { _ in }
                    return true
                }
                XCTContext.runActivity(named: "TEMP done \(other) \(draft)") { _ in }
            }
        }
    }
}
