import XCTest

nonisolated final class ZSheetShots: XCTestCase {
    @MainActor func testShots() throws {
        for size in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityXXXL"] {
            continueAfterFailure = true
            let app = XCUIApplication()
            app.launchArguments = ["-gallery", "overlays/Sheets", "-UIPreferredContentSizeCategoryName", size]
            app.launch()
            let kind = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
            func shot(_ name: String) throws {
                Thread.sleep(forTimeInterval: 1.5)
                try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/shots/a42-choose/sheet-\(name)-\(kind)-\(size.suffix(3)).png"))
            }
            func opened(_ button: String, _ name: String, _ way: String) throws {
                XCTAssertTrue(app.buttons[button].waitForExistence(timeout: 30))
                app.buttons[button].firstMatch.tap()
                try shot(name)
                app.swipeUp()
                try shot(name + "-end")
                app.buttons[way].firstMatch.tap()
                _ = app.buttons[way].waitForNonExistence(timeout: 10)
            }
            try opened("Log a run", "log", "Close")
            try opened("Join", "join", "Cancel")
            try opened("Leave the challenge", "leave", "Cancel")
            app.terminate()
            app.launchArguments = ["-gallery", "overlays/Menu", "-UIPreferredContentSizeCategoryName", size]
            app.launch()
            _ = app.buttons["More: block or report"].firstMatch.waitForExistence(timeout: 30)
            app.buttons["More: block or report"].firstMatch.tap()
            try shot("menu")
        }
    }
}
