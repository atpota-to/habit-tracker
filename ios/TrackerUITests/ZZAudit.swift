// Temporary: pictures, never committed.
import XCTest

nonisolated final class ZZAudit: XCTestCase {
    @MainActor private func start(_ route: String, _ fixture: String, _ more: String...) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture, "-route", route, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"] + more
        app.launch()
        _ = app.navigationBars.firstMatch.waitForExistence(timeout: 60)
        Thread.sleep(forTimeInterval: 2)
        return app
    }

    @MainActor private func shot(_ name: String) {
        let kind = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let dir = "/private/tmp/claude-501/s/285632413746/scratchpad/shots/a58-parts/walk"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name)-\(kind).png"))
    }

    @MainActor func testTyping() {
        for (name, more) in [("nil", "NO"), ("bottom", "YES")] {
            let app = start("detail:Game night", "depth", "-zzBottom", more)
            app.textFields.firstMatch.tap()
            Thread.sleep(forTimeInterval: 2)
            shot("zt-round-\(name)")
            app.textFields.firstMatch.typeText("9")
            let add = app.buttons["Add round 3"]
            if add.isHittable { add.tap(); Thread.sleep(forTimeInterval: 2); shot("zt-round-\(name)-added") }
        }
        var app = start("detail:Kitchen reno", "depth")
        let field = app.textFields.firstMatch
        for _ in 0..<8 where !field.exists || !field.isHittable { app.swipeUp(velocity: .slow) }
        field.tap()
        Thread.sleep(forTimeInterval: 2)
        shot("zt-step")
        field.typeText("Lights\n")
        Thread.sleep(forTimeInterval: 1)
        shot("zt-step-added")
        app = start("detail:Garden log", "journal", "-offline")
        let photo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Open photo'")).firstMatch
        for _ in 0..<8 where !photo.exists || !photo.isHittable { app.swipeUp(velocity: .slow) }
        shot("zt-offline")
        if photo.exists, photo.isHittable { photo.tap(); Thread.sleep(forTimeInterval: 2); shot("zt-offline-viewer") }
    }
}
