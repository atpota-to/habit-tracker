import XCTest

nonisolated final class ZZLibraryProbe: XCTestCase {
    @MainActor private func start(_ sheet: String?, _ route: String?, _ size: String, _ more: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "library", "-now", "2026-10-18T20:20", "-UIPreferredContentSizeCategoryName",
                               "UICTContentSizeCategory\(size)"] + (sheet.map { ["-sheet", $0] } ?? []) + (route.map { ["-route", $0] } ?? []) + more
        app.launch()
        return app
    }

    @MainActor private func keep(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor func testProbe() throws {
        continueAfterFailure = true
        let XX = "AccessibilityXXXL"
        for (n, sheet, more) in [
            ("piranesi A", "library:Books/Piranesi", []), ("piranesi dates", "library:Books/Piranesi", ["-probeDates"]),
            ("piranesi all", "library:Books/Piranesi", ["-probeAll"]), ("finished dates", "library:Books/Station Eleven", ["-probeDates"]),
            ("finished all", "library:Books/Station Eleven", ["-probeAll"]), ("want A", "library:Books/The Overstory", []),
            ("want all", "library:Books/The Overstory", ["-probeAll"]),
        ] as [(String, String, [String])] {
            let app = start(sheet, nil, XX, more)
            XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 60))
            Thread.sleep(forTimeInterval: 1)
            var said: [String] = []
            try app.performAccessibilityAudit(for: .elementDetection) { issue in
                said.append("\(issue.compactDescription) | \(issue.detailedDescription) | \(issue.element?.debugDescription ?? "no element")")
                return true
            }
            print("PROBE \(n): \(said.count) \(said)")
            keep(app, n)
        }
    }

    @MainActor func testPictures() throws {
        continueAfterFailure = true
        defer { XCUIDevice.shared.appearance = .light }
        for (look, tag) in [(XCUIDevice.Appearance.light, "light"), (.dark, "dark")] {
            XCUIDevice.shared.appearance = look
            for (n, sheet, wait) in [("search", "library:Books", "Cancel"), ("piranesi", "library:Books/Piranesi", "Save"),
                                     ("finished", "library:Books/Station Eleven", "Save"), ("film", "library:Films/Tokyo Story", "Log it")] {
                let app = start(sheet, sheet.contains("Films") ? "detail:Films" : "detail:Books", "L", [])
                XCTAssertTrue(app.buttons[wait].waitForExistence(timeout: 60))
                Thread.sleep(forTimeInterval: 1.5)
                keep(app, "\(n)-\(tag)")
            }
            for route in ["detail:Books", "detail:Films"] {
                let app = start(nil, route, "L", ["-offline"])
                XCTAssertTrue(app.staticTexts[route.hasSuffix("Books") ? "Books" : "Films"].firstMatch.waitForExistence(timeout: 60))
                Thread.sleep(forTimeInterval: 4)
                keep(app, "offline-\(route.dropFirst(7))-\(tag)")
            }
        }
    }
}
