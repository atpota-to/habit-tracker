import XCTest

/// Scratch, never committed.
nonisolated final class F72PadUITests: XCTestCase {
    @MainActor func testSheetsWithTheKeyboardUp() {
        let out = "/private/tmp/claude-501/s/285632413746/scratchpad/shots/f72-a/scroll/"
        for step in [3, 5] {
            XCUIDevice.shared.orientation = .landscapeLeft
            let app = XCUIApplication(); app.launchArguments = ["-fixture", "evening:\(step)", "-route", "checkin:evening", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
            app.launchEnvironment["TZ"] = "Europe/London"; app.launch()
            _ = app.buttons["Later"].firstMatch.waitForExistence(timeout: 40); sleep(1)
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: out + "side-\(step).png"))
        }
        XCUIDevice.shared.orientation = .portrait
    }
}
