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
        app.buttons["Choose files"].tap()
        XCTAssertTrue(app.buttons["Choose files"].waitForNonExistence(timeout: 20) || app.navigationBars.firstMatch.exists)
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
        try audit(for: [.hitRegion, .sufficientElementDescription, .trait])
    }

    /// Every word can be read at the largest text, where the sheet covers the
    /// page. On an iPad it never does, and the audit counts the page's own words
    /// round it, which nothing can reach while it is up.
    @MainActor func testEveryWordOnTheSheetIsRead() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "The page's words show round the dialog")
        try audit(for: .elementDetection, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
    }

    @MainActor private func audit(for kinds: XCUIAccessibilityAuditType, _ more: String...) throws {
        let app = try open("import:Running", files: "run-morning.gpx", "rides.fit", "broken.gpx", more: more)
        XCTAssertTrue(app.staticTexts["3 workouts found"].waitForExistence(timeout: 60))
        try app.performAccessibilityAudit(for: kinds) { issue in
            XCTContext.runActivity(named: "\(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
            // The system's own tab bar, under the sheet.
            return issue.element?.elementType == .tabBar
        }
    }
}
