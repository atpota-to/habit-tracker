// Import from a file as a finger meets it (docs/ios/port/
// 12-screens-trackers.md §7.13): the page's Import, the picker over it, and the
// sample files read, ticked and written. What is written is
// WorkoutImportViewModelTests'.

import XCTest

nonisolated final class ImportSheetTests: XCTestCase {
    /// The repo's sample files, which a simulator reads where they are.
    private static let samples = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "scripts/preview/fixtures")

    @MainActor private func open(_ sheet: String, files: String..., more: [String] = []) throws -> XCUIApplication {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: Self.samples.appending(path: "rides.fit").path), "The sample files aren't here")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "routes", "-sheet", sheet, "-upload",
                               files.map { Self.samples.appending(path: $0).path }.joined(separator: ",")] + more
        app.launch()
        return app
    }

    /// From the page: Import, then the system's own picker.
    @MainActor func testThePagesImportOpensThePicker() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "routes", "-route", "detail:Running"]
        app.launch()
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Import'")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 60))
        button.tap()
        XCTAssertTrue(app.staticTexts["Import runs"].waitForExistence(timeout: 10))
        let choose = app.buttons["Choose files"]
        // No sheet takes a press while it is still on its way up.
        _ = settled(choose)
        choose.tap()
        // The system's own name for it, which nothing of the app's has. Another
        // process draws it, and a busy Mac is slow to start that.
        XCTAssertTrue(app.otherElements["Browse View (Picker)"].waitForExistence(timeout: 60))
    }

    /// Read, one unticked, the rest written: the sheet closes and a toast says
    /// how many.
    @MainActor func testTheTickedOnesAreImported() throws {
        let app = try open("import:Running", files: "run-morning.gpx", "rides.fit", "broken.gpx")
        XCTAssertTrue(app.staticTexts["3 workouts found"].waitForExistence(timeout: 60))
        XCTAssertTrue(app.descendants(matching: .any)["Couldn’t read broken.gpx: it’s damaged or incomplete."].firstMatch.exists)
        XCTAssertTrue(app.buttons["Import 2 runs"].isEnabled)
        app.switches.element(boundBy: 0).tap()
        let button = app.buttons["Import 1 run"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
        XCTAssertTrue(app.staticTexts["Imported 1 run"].waitForExistence(timeout: 10))
        XCTAssertTrue(button.waitForNonExistence(timeout: 10))
    }

    @MainActor func testTheSheetPassesTheSystemsAudit() throws {
        let app = try sheet()
        try assertReads(app, ["Import runs", "GPX or FIT files", "Close", "Choose more files", "3 workouts found", "Yesterday, ",
                              "Route of the run yesterday, 5.1 km", "Cancel", "Import 2 runs"], "import")
        try auditThemes(app, "import", isSheet: true)
    }

    /// Every word can be read at the largest text, where the sheet covers the
    /// page. On an iPad it never does, and the audit counts the page's own words
    /// round it, which nothing can reach while it is up.
    @MainActor func testEveryWordOnTheSheetIsRead() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "The page's words show round the dialog")
        try auditSheet(sheet("-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"), "import", covers: true)
    }

    @MainActor private func sheet(_ more: String...) throws -> XCUIApplication {
        let app = try open("import:Running", files: "run-morning.gpx", "rides.fit", "broken.gpx", more: more)
        XCTAssertTrue(app.staticTexts["3 workouts found"].waitForExistence(timeout: 60))
        return app
    }
}
