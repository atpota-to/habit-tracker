// Scratch: never committed.
import XCTest

nonisolated final class RvLogProbe: XCTestCase {
    static let dir = "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/rv-log/probe/"
    @MainActor private var kind: String { UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone" }

    @MainActor private func open(_ arguments: String...) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"] + arguments
        app.launch()
        return app
    }

    @MainActor private func snap(_ app: XCUIApplication, _ name: String, tree: Bool = true) {
        let shot = XCUIScreen.main.screenshot()
        try? shot.image.jpegData(compressionQuality: 0.7)?.write(to: URL(fileURLWithPath: Self.dir + "\(name)-\(kind).jpg"))
        guard tree else { return }
        try? app.debugDescription.write(toFile: Self.dir + "\(name)-\(kind).txt", atomically: true, encoding: .utf8)
    }

    @MainActor private func note(_ words: String) {
        let url = URL(fileURLWithPath: Self.dir + "notes-\(kind).txt")
        let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (old + words + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    @MainActor private func dump(_ rows: [(String, [String], String)]) {
        for (name, args, wait) in rows {
            let app = XCUIApplication()
            app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"] + args
            app.launch()
            let there = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", wait)).firstMatch.waitForExistence(timeout: 60)
            if !there { note("\(name): never saw \(wait)") }
            snap(app, name)
        }
    }

    @MainActor func testTreesOfLogs() {
        dump([
            ("log-picker", ["-fixture", "default", "-sheet", "log"], "Log something"),
            ("log-run", ["-fixture", "default", "-sheet", "log:Run"], "Log Run"),
            ("log-water", ["-fixture", "default", "-sheet", "log:Water"], "Log Water"),
            ("log-mood", ["-fixture", "default", "-sheet", "log:Mood"], "Log Mood"),
            ("log-meditate", ["-fixture", "default", "-sheet", "log:Meditate"], "Log Meditate"),
            ("log-reading", ["-fixture", "default", "-sheet", "log:Reading"], "Log Reading"),
            ("log-strength", ["-fixture", "default", "-sheet", "log:Strength"], "Log Strength"),
            ("log-garden-edit", ["-fixture", "default", "-sheet", "log:Garden log/edit"], "Edit"),
            ("log-running", ["-fixture", "workouts", "-sheet", "log:Running"], "Log a run"),
        ])
    }

    @MainActor func testTreesAX() {
        let big = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        dump([
            ("ax-home", ["-fixture", "default"] + big, "Good evening"),
            ("ax-log-picker", ["-fixture", "default", "-sheet", "log"] + big, "Log something"),
            ("ax-log-run", ["-fixture", "default", "-sheet", "log:Run"] + big, "Log Run"),
        ])
        for more in [[], ["-sheet", "log:Run"]] {
            let app = XCUIApplication()
            app.launchArguments = ["-fixture", "default"] + more + big
            app.launch()
            sleep(5)
            var n = 0
            try? app.performAccessibilityAudit(for: .elementDetection) { _ in n += 1; return true }
            note("ax audit \(more): \(n)")
        }
    }

    @MainActor func testTreesOfPages() {
        dump([
            ("ci-list", ["-fixture", "default", "-route", "/check-ins"], "Change the order"),
            ("ci-evening", ["-fixture", "default", "-route", "/check-ins/evening"], "Evening check-in"),
            ("ci-new", ["-fixture", "default", "-route", "/check-ins/new"], "New check-in"),
            ("fr-ideas", ["-fixture", "first-run", "-first-run", "picked"], "What would"),
            ("fr-you", ["-fixture", "first-run", "-first-run", "you", "-bsky-profile"], "How friends"),
            ("fr-setup", ["-fixture", "first-run", "-first-run", "areas"], "When should"),
        ])
    }

    /// A figure being typed: where the keyboard leaves the sheet's foot.
    @MainActor func testTyping() { typing("") }

    @MainActor func testTypingLandscape() {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        typing("-land")
    }

    @MainActor private func typing(_ suffix: String) {
        for (name, sheet, fixture, field, text, press) in [
            ("typing-run", "log:Run", "default", "Run in km", "7.5", "Log 7.5 km"),
            ("typing-water", "log:Water", "default", "Water, glasses for the day", "7", "Set to 7 glasses"),
            ("typing-running", "log:Running", "workouts", "Moving time", "45:10", "Log the run"),
            ("typing-strength", "log:Strength", "default", "Reps", "8", "Log the row"),
            ("typing-garden", "log:Garden log", "default", "Entry", "First frost", "Log it"),
            ("typing-note", "log:Strength", "default", "Note", "Easy day", "Log the row"),
        ] {
            let app = open("-fixture", fixture, "-sheet", sheet)
            let it = app.descendants(matching: .any)[field].firstMatch
            guard it.waitForExistence(timeout: 60) else { note("\(name)\(suffix): no field"); snap(app, name + suffix); continue }
            for _ in 0..<4 where !it.isHittable { app.swipeUp(velocity: 400) }
            it.tap()
            sleep(2)
            app.typeText(text)
            sleep(2)
            snap(app, name + suffix)
            let log = app.buttons[press].firstMatch
            guard log.exists else { note("\(name)\(suffix): no \(press)"); continue }
            note("\(name)\(suffix): \(log.label) frame \(log.frame) hittable \(log.isHittable) keyboard \(app.keyboards.firstMatch.exists ? "\(app.keyboards.firstMatch.frame)" : "none")")
            if log.isHittable {
                log.tap()
                sleep(1)
                snap(app, name + suffix + "-after", tree: false)
                note("   after: \(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Logged' OR label BEGINSWITH 'Added' OR label CONTAINS 'needs'")).allElementsBoundByIndex.map(\.label))")
            }
        }
    }

    @MainActor func testDays() {
        let app = open("-fixture", "default", "-sheet", "log:Run")
        let yesterday = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Yesterday'")).firstMatch
        guard yesterday.waitForExistence(timeout: 60) else { return note("days: none") }
        yesterday.tap(); sleep(1); snap(app, "days-yesterday")
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Pick'")).firstMatch.tap()
        sleep(1); snap(app, "days-pick")
    }

    @MainActor func testSetup() {
        let app = open("-fixture", "default", "-route", "/check-ins/new")
        guard app.buttons["Create check-in"].waitForExistence(timeout: 60) else { return note("setup: none") }
        let pick = { (words: String) in
            let it = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
            for _ in 0..<12 where !(it.exists && it.isHittable) { app.swipeUp(velocity: 900) }
            if it.exists { it.tap() } else { self.note("setup: no \(words)") }
            sleep(1)
        }
        for (name, words) in [("set", "At set times"), ("random", "At random"), ("count", "A number")] {
            pick(words)
            snap(app, "setup-\(name)")
        }
        pick("At set times")
        pick("Add a time")
        snap(app, "setup-two-times")
        app.buttons["Create check-in"].tap()
        sleep(1)
        snap(app, "setup-refused")
    }

    @MainActor func testPause() {
        let app = open("-fixture", "default", "-route", "/check-ins")
        let pause = app.buttons["Pause all"]
        guard app.staticTexts["Check-ins"].firstMatch.waitForExistence(timeout: 60) else { return note("pause: none") }
        for _ in 0..<8 where !(pause.exists && pause.isHittable) { app.swipeUp(velocity: 900) }
        pause.tap(); sleep(1); snap(app, "paused")
        app.buttons["Resume now"].tap(); sleep(1); snap(app, "resumed")
    }

    @MainActor func testRemind() {
        for push in ["default", "denied"] {
            let app = open("-fixture", "default", "-route", "/check-ins/evening", "-push", push)
            let it = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Remind me'")).firstMatch
            guard app.staticTexts["Evening check-in"].waitForExistence(timeout: 60) else { return note("remind: none") }
            for _ in 0..<12 where !(it.exists && it.isHittable) { app.swipeUp(velocity: 900) }
            snap(app, "remind-\(push)-0")
            if it.exists { it.tap() }
            sleep(2)
            snap(app, "remind-\(push)-1")
        }
    }
}
