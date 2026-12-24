import XCTest

nonisolated final class ZZReviewHome: XCTestCase {
    @MainActor private func open(_ route: String, _ fixture: String, _ more: [String] = []) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture, "-route", route] + more
        app.launchEnvironment["TZ"] = "Europe/London"
        app.launch()
        return app
    }

    @MainActor private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "zz-" + name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor private func tree(_ app: XCUIApplication, _ name: String) {
        let words = XCTAttachment(string: app.debugDescription)
        words.name = "zz-tree-" + name
        words.lifetime = .keepAlways
        add(words)
    }

    @MainActor func testNoteSheetAndAway() {
        let app = open("/check-in/evening", "evening:3")
        XCTAssertTrue(app.staticTexts["How far did you run?"].waitForExistence(timeout: 60))
        tree(app, "run")
        app.buttons["Add a note"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Keep the note"].waitForExistence(timeout: 10))
        app.typeText("Windy on the way back")
        keep("note")
        // Away and back: nothing typed is lost.
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        XCTAssertTrue(app.buttons["Keep the note"].waitForExistence(timeout: 10))
        keep("note-back")
        app.buttons["Keep the note"].tap()
        XCTAssertTrue(app.buttons["Keep the note"].waitForNonExistence(timeout: 10))
        keep("noted")
        app.descendants(matching: .any)["Run, in km"].firstMatch.tap()
        app.typeText("8.4")
        keep("typing")
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        XCTAssertTrue(app.staticTexts["How far did you run?"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Log 8.4 km"].waitForExistence(timeout: 5))
        keep("typing-back")
    }

    @MainActor func testShare() {
        let app = open("/check-in/evening/done", "evening:done")
        XCTAssertTrue(app.buttons["Share to Bluesky"].waitForExistence(timeout: 60))
        tree(app, "done")
        app.buttons["Share to Bluesky"].tap()
        sleep(3)
        keep("share")
    }

    /// The keys, on whichever device.
    @MainActor func testKeys() {
        let app = open("/check-in/evening", "evening:2")
        let mood = app.staticTexts["How was today, overall?"], run = app.staticTexts["How far did you run?"]
        XCTAssertTrue(mood.waitForExistence(timeout: 60))
        app.typeKey("4", modifierFlags: [])
        XCTAssertTrue(run.waitForExistence(timeout: 10), "4")
        app.typeKey(.leftArrow, modifierFlags: [])
        XCTAssertTrue(mood.waitForExistence(timeout: 10), "left")
        keep("keys-back")
        app.typeKey("l", modifierFlags: [])
        XCTAssertTrue(run.waitForExistence(timeout: 10), "l")
        // Writing a figure, the arrow is the caret's, and after it Back's again.
        app.descendants(matching: .any)["Run, in km"].firstMatch.tap()
        app.typeText("7.5")
        app.typeKey(.leftArrow, modifierFlags: [])
        app.typeText("2")
        XCTAssertTrue(app.buttons["Log 7.3 km"].waitForExistence(timeout: 5), "the caret's")
        let field = app.textFields["Run, in km"].firstMatch
        print("ZZKEY field at first \(field.exists)")
        app.typeKey(.return, modifierFlags: [])
        sleep(2)
        print("ZZKEY after typeKey return, field \(field.exists)")
        if field.exists {
            _ = HardwareKey.enter.press()
            sleep(2)
            print("ZZKEY after HID return, field \(field.exists)")
        }
        if field.exists {
            app.typeText("\n")
            sleep(2)
            print("ZZKEY after typed newline, field \(field.exists)")
        }
        keep("keys-kept")
        // The figure has the focus again: its own arrows.
        _ = HardwareKey.leftArrow.press()
        sleep(1)
        print("ZZKEY left on the figure: \(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log '")).firstMatch.label)")
        keep("keys-figure")
        app.descendants(matching: .any)["Run, in km"].firstMatch.tap()
        app.typeText("9")
        _ = HardwareKey.escape.press()
        sleep(2)
        print("ZZKEY after HID escape, field \(field.exists): \(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log '")).firstMatch.label)")
        keep("keys-esc")
        // Left without Return: the arrow is Back's again.
        app.descendants(matching: .any)["Run, in km"].firstMatch.tap()
        app.typeText("8")
        app.buttons["10 km"].firstMatch.tap()
        sleep(1)
        print("ZZKEY after a pick, field \(field.exists): \(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log '")).firstMatch.label)")
        _ = HardwareKey.leftArrow.press()
        sleep(2)
        print("ZZKEY left after a pick, mood \(mood.exists)")
        keep("keys-pick")
    }

    /// Two at once: one left half way, the other answered, and each is where it was left.
    @MainActor func testTwoAtOnce() {
        let app = open("/", "random-due")
        XCTAssertTrue(app.buttons["Answer now"].firstMatch.waitForExistence(timeout: 60))
        keep("two-home")
        tree(app, "two-home")
        app.buttons["Answer now"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Leave the check-in. Answers so far are saved"].waitForExistence(timeout: 10))
        sleep(1)
        keep("two-first")
        app.buttons["Leave the check-in. Answers so far are saved"].tap()
        XCTAssertTrue(app.buttons["Leave the check-in. Answers so far are saved"].waitForNonExistence(timeout: 10))
        let other = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Evening' OR label BEGINSWITH 'Continue Evening'")).firstMatch
        XCTAssertTrue(other.waitForExistence(timeout: 10))
        other.tap()
        XCTAssertTrue(app.buttons["Leave the check-in. Answers so far are saved"].waitForExistence(timeout: 10))
        sleep(1)
        keep("two-second")
    }

    /// Which words of /check-ins the audit cannot find: with the date as it is, given a value, and gone.
    @MainActor func testCheckinPagesWords() throws {
        for (name, more) in [("plain", []), ("value", ["-zzvalue"]), ("date", ["-zz-date"]), ("until", ["-zz-until"]), ("hint", ["-zz-hint"]),
                             ("rows", ["-zz-rows"]), ("privacy", ["-zz-privacy"]), ("actions", ["-zz-actions"]), ("pause", ["-zz-pause"]), ("paused", [])] as [(String, [String])] {
            let app = open("/check-ins", "default", more)
            _ = app.buttons["New check-in"].waitForExistence(timeout: 60)
            if name == "paused" {
                app.buttons["Pause all"].firstMatch.tap()
                XCTAssertTrue(app.buttons["Resume now"].waitForExistence(timeout: 10))
            }
            sleep(3)
            try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) { issue in
                XCTContext.runActivity(named: "ZZAUDIT \(name): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                return true
            }
            XCTContext.runActivity(named: "ZZAUDIT \(name) finished") { _ in }
        }
    }

    /// Held sideways, as DD1 and DD2 are drawn.
    @MainActor func testSideways() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let late = ["-clock", "2026-10-19T07:30"]
        let states: [(String, String, String, [String], String)] = [
            ("home", "/", "default", ["-social"], "This week"), ("late", "/", "evening:2", late, "This week"),
            ("nocheckins", "/", "no-checkins", ["-social"], "Still to log today"), ("random", "/", "random-due", [], "This week"),
            ("mood", "/check-in/evening", "evening:2", [], "How was today, overall?"),
            ("run", "/check-in/evening", "evening:3", [], "How far did you run?"),
            ("strength", "/check-in/evening", "evening:4", [], "Did you train today?"),
            ("garden", "/check-in/evening", "evening:5", [], "Anything from the garden today?"),
            ("lastnight", "/check-in/evening", "evening:3", late, "How far did you run?"),
            ("done", "/check-in/evening/done", "evening:done", [], "Check-in streak"),
        ]
        for (name, route, fixture, more, words) in states {
            let app = open(route, fixture, more)
            _ = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch.waitForExistence(timeout: 60)
            sleep(3)
            keep("side-" + name)
            if ["home", "run", "done"].contains(name) { tree(app, "side-" + name) }
        }
    }

    /// The connection goes, and comes back to what was answered.
    @MainActor func testOfflineInTheMiddle() {
        let app = open("/check-in/evening", "evening:1", ["-offline"])
        XCTAssertTrue(app.staticTexts["Did you stretch today?"].waitForExistence(timeout: 60))
        keep("offline-first")
        app.buttons["Yes"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["How was today, overall?"].waitForExistence(timeout: 10))
        sleep(2)
        keep("offline-second")
        app.buttons["Undo Stretch"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Did you stretch today?"].waitForExistence(timeout: 10))
        app.buttons["Leave the check-in. Answers so far are saved"].tap()
        XCTAssertTrue(app.buttons["Continue"].firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        keep("offline-home")
    }
}
