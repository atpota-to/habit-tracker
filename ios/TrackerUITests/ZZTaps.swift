import XCTest

nonisolated final class ZZTaps: XCTestCase {
    @MainActor private func shots(_ name: String, _ fixture: String, _ presses: [String], _ more: [String] = []) {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture, "-route", "/check-in/evening"] + more
        app.launchEnvironment["TZ"] = "Europe/London"
        app.launch()
        for p in presses {
            let b = app.descendants(matching: .any)[p].firstMatch
            guard b.waitForExistence(timeout: 30) else { print("ZZ no", p, app.debugDescription.prefix(4000)); break }
            b.tap()
        }
        Thread.sleep(forTimeInterval: 1.5)
        if name == "edit" || name == "amount" { print("ZZTREE", name, app.debugDescription) }
        let dir = "/private/tmp/claude-501/s/285632413746/scratchpad/shots/a52-checkin/"
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir + "tap-\(name).png"))
    }

    @MainActor func testShots() {
        shots("edit", "evening:4", ["Change it first", "Add a row"])
        shots("note", "evening:0", ["Add a note"])
        shots("amount", "evening:3", ["How far did you run?"])
        let big = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        shots("editxl", "evening:4", ["Change it first"], big)
        shots("notexl", "evening:0", ["Add a note"], big)
        shots("share", "evening:done", ["Share to Bluesky"], ["-route", "/check-in/evening/done"])
    }
}
