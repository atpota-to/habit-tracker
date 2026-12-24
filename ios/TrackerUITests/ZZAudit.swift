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

    @MainActor private func scroll(_ app: XCUIApplication, _ times: Int) {
        for _ in 0..<times {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.985, dy: 0.72))
            from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.985, dy: 0.18)), withVelocity: .default, thenHoldForDuration: 0.1)
        }
        Thread.sleep(forTimeInterval: 0.8)
    }

    @MainActor func testLook() {
        var app = start("detail:Game night", "depth")
        shot("zz-night-1")
        scroll(app, 1)
        shot("zz-night-2")
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)
        Thread.sleep(forTimeInterval: 1)
        shot("zz-night-3")
        app = start("detail:Garden log", "journal", "-social")
        let photo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Open photo'")).firstMatch
        for _ in 0..<8 where !photo.exists || !photo.isHittable { app.swipeUp(velocity: .slow) }
        Thread.sleep(forTimeInterval: 2)
        shot("zz-photos")
        if photo.exists, photo.isHittable {
            photo.tap(); Thread.sleep(forTimeInterval: 2)
            shot("zz-viewer")
            let picture = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'The cleared bean'")).firstMatch
            if picture.exists { picture.doubleTap(); Thread.sleep(forTimeInterval: 1); shot("zz-viewer-zoom"); picture.swipeLeft(); Thread.sleep(forTimeInterval: 1); shot("zz-viewer-dragged"); picture.doubleTap(); Thread.sleep(forTimeInterval: 1); picture.swipeLeft(); Thread.sleep(forTimeInterval: 1); shot("zz-viewer-2") }
        }
    }

    /// Where on a page the audit finds words with no element.
    @MainActor func testFind() throws {
        var lines: [String] = []
        for (route, fixture) in [("detail:Game night", "depth"), ("detail:Kitchen reno", "depth"), ("detail:Garden log", "journal"), ("detail:Darts", "depth")] {
            let app = start(route, fixture)
            for step in 0..<6 {
                var found: [String] = []
                do {
                    try app.performAccessibilityAudit(for: .elementDetection) { issue in
                        found.append(issue.element.map { "\($0.label) \($0.frame)" } ?? "nameless")
                        return true
                    }
                } catch { found.append("\(error)") }
                lines.append("\(route) step \(step): \(found)")
                if !found.isEmpty { shot("zf-\(fixture)-\(route.suffix(5))-\(step)") }
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.985, dy: 0.6))
                from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -45)), withVelocity: .slow, thenHoldForDuration: 0.2)
            }
        }
        let kind = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        try lines.joined(separator: "\n").write(toFile: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/a58-parts/find-\(kind).txt", atomically: true, encoding: .utf8)
    }
}
