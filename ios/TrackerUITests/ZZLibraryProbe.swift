import XCTest

nonisolated final class ZZLibraryProbe: XCTestCase {
    @MainActor func testProbe() throws {
        continueAfterFailure = true
        let XX = "AccessibilityXXXL"
        for (n, sheet, route, size, button) in [
            ("home", "library:Books/Piranesi", nil, XX, "Save"),
            ("settings", "library:Books/Piranesi", "settings:Books/connection", XX, "Save"),
            ("want", "library:Books/The Overstory", nil, XX, "Save"),
            ("finished", "library:Books/Station Eleven", nil, XX, "Save"),
            ("film", "library:Films/Tokyo Story", nil, XX, "Log it"),
            ("usual", "library:Books/Piranesi", nil, "L", "Save"),
        ] as [(String, String, String?, String, String)] {
            let app = XCUIApplication()
            app.launchArguments = ["-fixture", "library", "-now", "2026-10-18T20:20", "-UIPreferredContentSizeCategoryName",
                                   "UICTContentSizeCategory\(size)", "-sheet", sheet] + (route.map { ["-route", $0] } ?? [])
            app.launch()
            XCTAssertTrue(app.buttons[button].waitForExistence(timeout: 60))
            Thread.sleep(forTimeInterval: 1)
            var said: [String] = []
            try app.performAccessibilityAudit(for: .elementDetection) { issue in
                said.append("\(issue.compactDescription) \(issue.element?.debugDescription ?? "no element")")
                return true
            }
            print("PROBE \(n): \(said)")
        }
    }
}
