import XCTest

/// Scratch, never committed: pages scrolled through and flows walked, a picture of each.
nonisolated final class F72TourUITests: XCTestCase {
    @MainActor private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private static let out = "/private/tmp/claude-501/s/285632413746/scratchpad/shots/f72-a/scroll/"

    @MainActor private func open(_ arguments: [String]) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launchEnvironment["TZ"] = "Europe/London"
        app.launch()
        return app
    }

    @MainActor private func snap(_ name: String) {
        let theme = XCUIDevice.shared.appearance == .dark ? "dark" : "light"
        let shot = XCUIScreen.main.screenshot().pngRepresentation
        try? shot.write(to: URL(fileURLWithPath: Self.out + name + (isPad ? "-ipad-" : "-iphone-") + theme + ".png"))
    }

    @MainActor private func down(_ app: XCUIApplication, by share: CGFloat = 0.55) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72 - share)), withVelocity: .default, thenHoldForDuration: 0.15)
    }

    @MainActor private func scroll(_ name: String, _ arguments: [String], waitFor: String? = nil, pages: Int) {
        let app = open(arguments)
        if let waitFor { _ = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", waitFor)).firstMatch.waitForExistence(timeout: 40) } else { sleep(4) }
        sleep(1)
        for page in 0 ..< pages {
            if page > 0 { down(app) }
            snap("\(name)-\(page)")
        }
    }

    @MainActor private func themes(_ body: () -> Void) {
        for theme in [XCUIDevice.Appearance.light, .dark] {
            XCUIDevice.shared.appearance = theme
            body()
        }
        XCUIDevice.shared.appearance = .light
    }

    @MainActor func testScrollPublic() {
        themes {
            scroll("landing", ["-fixture", "signed-out"], waitFor: "Track anything", pages: isPad ? 3 : 5)
            scroll("pubprof", ["-fixture", "signed-out", "-social", "-route", "person:Mira"], waitFor: "Mira", pages: 3)
            scroll("pubtracker", ["-fixture", "signed-out", "-social", "-route", "detail:Mira/Run"], waitFor: "Run", pages: 3)
            scroll("pubactivity", ["-fixture", "signed-out", "-social", "-route", "activity:Mira/Run"], waitFor: "Mira", pages: 2)
            scroll("pubchallenge", ["-fixture", "signed-out", "-social", "-route", "challenge:Autumn kilometres"], waitFor: "Autumn", pages: 2)
        }
    }

    @MainActor func testScrollSetups() {
        themes {
            scroll("setup-evening", ["-fixture", "default", "-route", "/check-ins/evening"], waitFor: "Ask about", pages: 5)
            scroll("setup-mood", ["-fixture", "default", "-route", "/check-ins/mood-sample"], waitFor: "Ask about", pages: 5)
            scroll("home-more", ["-fixture", "default", "-social", "-route", "/"], waitFor: "to go", pages: 2)
            scroll("home-doublestop", ["-fixture", "double-stop", "-route", "/"], waitFor: "to go", pages: 2)
        }
    }

    @MainActor private func press(_ app: XCUIApplication, _ label: String) {
        let exact = app.buttons[label].firstMatch
        if exact.waitForExistence(timeout: 8) { exact.tap(); return }
        let starts = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
        XCTAssertTrue(starts.exists, "no \(label)")
        if starts.exists { starts.tap() }
    }

    @MainActor private func wait(_ app: XCUIApplication, _ words: String) {
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch.waitForExistence(timeout: 12), "no \(words)")
        usleep(700_000)
    }

    @MainActor func testFlowCheckin() {
        themes {
            let app = open(["-fixture", "default", "-route", "/check-in/evening"])
            wait(app, "glasses of water"); snap("flow-1")
            press(app, "Add a note"); wait(app, "Keep the note"); snap("flow-2-note"); press(app, "Cancel")
            press(app, "Log 5 glasses"); wait(app, "stretch today"); snap("flow-3")
            press(app, "Yes"); wait(app, "How was today"); press(app, "4, Good"); wait(app, "far did you run"); snap("flow-4")
            press(app, "Log 5.9 km"); wait(app, "train today"); press(app, "Change it first"); wait(app, "Add a row"); snap("flow-5-form")
            press(app, "Log 2 rows"); wait(app, "garden today")
            let field = app.descendants(matching: .any).matching(NSPredicate(format: "elementType IN %@", [XCUIElement.ElementType.textView, .textField].map(\.rawValue))).firstMatch
            field.tap(); field.typeText("First frost on the beans"); usleep(800_000); snap("flow-6-note")
            press(app, "Log the note"); wait(app, "Done"); sleep(1); snap("flow-7-done"); down(app); snap("flow-8-done2")
            press(app, "Done"); wait(app, "Good evening"); sleep(1); snap("flow-9-home")
        }
    }

    @MainActor func testFlowFirstRun() {
        themes {
            let app = open(["-fixture", "first-run", "-bsky-profile", "-referral", "mira", "-social"])
            wait(app, "keep track of"); press(app, "Running"); press(app, "Water"); press(app, "Mood"); snap("first-1")
            press(app, "Next"); sleep(3); snap("first-2"); down(app); snap("first-2b")
            press(app, "Next"); sleep(2); snap("first-3"); down(app); snap("first-3b")
        }
    }

    @MainActor func testFlowLog() {
        themes {
            for (name, args) in [
                ("edit-garden", ["-fixture", "default", "-sheet", "log:Garden log/edit", "-route", "/trackers"]),
                ("edit-reading", ["-fixture", "default", "-sheet", "log:Reading/edit", "-route", "/trackers"]),
                ("past-run", ["-fixture", "default", "-sheet", "log:Run/2026-10-10", "-route", "/trackers"]),
                ("match", ["-fixture", "depth", "-sheet", "log:Game night", "-route", "/trackers"]),
                ("running", ["-fixture", "workouts", "-sheet", "log:Running", "-route", "/trackers"]),
                ("strength", ["-fixture", "default", "-sheet", "log:Strength", "-route", "/trackers"]),
            ] {
                let app = open(args)
                _ = app.buttons["Cancel"].firstMatch.waitForExistence(timeout: 30)
                sleep(1); snap("log-\(name)")
                down(app, by: 0.35); snap("log-\(name)-b")
            }
        }
    }

    @MainActor func testLegal() {
        let app = open(["-fixture", "signed-out"])
        wait(app, "Track anything")
        for _ in 0 ..< 8 where !app.links["Terms of use"].firstMatch.isHittable { down(app) }
        snap("legal-links")
        for word in ["Privacy policy", "Terms of use", "Contact"] where app.links[word].firstMatch.exists {
            app.links[word].firstMatch.tap(); sleep(3); snap("legal-\(word.prefix(5))")
            let done = app.buttons["Done"].firstMatch.exists ? app.buttons["Done"].firstMatch : app.buttons["Close"].firstMatch
            if done.waitForExistence(timeout: 5) { done.tap() }
            sleep(1)
        }
    }
}
