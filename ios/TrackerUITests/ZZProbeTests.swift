import XCTest

nonisolated final class ZZProbeTests: XCTestCase {
    @MainActor private func open(_ fixture: String, _ region: String, _ more: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture, "-region", region, "-AppleLocale", region, "-AppleLanguages", "(en)"] + more
        app.launch()
        return app
    }
    @MainActor private func labels(_ app: XCUIApplication, _ words: String) -> [String] {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).allElementsBoundByIndex.map(\.label)
    }
    @MainActor private func press(_ b: XCUIElement) { sleep(2); b.tap() }

    @MainActor func testProbe() {
        for (region, typed, clock) in [("de_DE", "1.234,56", "52:10"), ("ar_EG", "١٬٢٣٤٫٥", "٥٢:١٠"), ("en_IN", "1,23,456.5", "52:10")] {
            let app = open("workouts", region, "-sheet", "log:Running")
            let d = app.textFields["Distance"]
            _ = d.waitForExistence(timeout: 60); d.tap(); d.typeText(typed)
            let m = app.textFields["Moving time"]; m.tap(); m.typeText(clock)
            press(app.buttons["Log the run"])
            _ = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Logged'")).firstMatch.waitForExistence(timeout: 6)
            print("ZZ run", region, labels(app, "Logged"), labels(app, "Moving time needs"), labels(app, "to log this run"))
            print("ZZ page", region, labels(app, "52:10").prefix(4))
        }
        for (region, typed) in [("de_DE", "1.500"), ("en_US", "1,500")] {
            let app = open("default", region, "-route", "settings:Run/goal")
            let g = app.textFields.matching(NSPredicate(format: "label CONTAINS 'km' OR label CONTAINS 'mount' OR label CONTAINS 'arget'")).firstMatch
            _ = g.waitForExistence(timeout: 60)
            print("ZZ goal field", region, g.label, g.value ?? "")
            g.tap(); g.typeText(typed + "\n")
            sleep(1)
            print("ZZ goal", region, g.value ?? "", labels(app, "a day"))
        }
        for (region, typed) in [("ar_EG", "١٣٠"), ("de_DE", "130")] {
            let app = open("library", region, "-now", "2026-10-18T20:20", "-route", "detail:Books", "-sheet", "library:Books/Piranesi")
            let page = app.textFields["On page, optional"]
            _ = page.waitForExistence(timeout: 60); page.tap()
            page.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + typed)
            print("ZZ page typed", region, page.value ?? "")
            press(app.buttons["Save"]); sleep(2)
            print("ZZ page kept", region, labels(app, "of 272"), labels(app, "past the last"))
        }
    }
}
