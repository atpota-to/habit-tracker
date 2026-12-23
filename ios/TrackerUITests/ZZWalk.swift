// Temporary: pictures of every part, never committed.
import XCTest

nonisolated final class ZZWalk: XCTestCase {
    @MainActor private func start(_ route: String, _ fixture: String, dark: Bool = false, xl: Bool = false) -> XCUIApplication {
        continueAfterFailure = true
        XCUIDevice.shared.appearance = dark ? .dark : .light
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture, "-route", route, "-UIPreferredContentSizeCategoryName",
                               xl ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"]
        app.launch()
        _ = app.navigationBars.firstMatch.waitForExistence(timeout: 30)
        Thread.sleep(forTimeInterval: 2)
        return app
    }

    @MainActor private func shot(_ name: String) {
        let kind = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let dir = "/private/tmp/claude-501/s/285632413746/scratchpad/shots/a58-parts/walk"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let picture = XCUIScreen.main.screenshot()
        do { try picture.pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name)-\(kind).png")) } catch {
            let kept = XCTAttachment(screenshot: picture); kept.name = "\(name)-\(kind)"; kept.lifetime = .keepAlways; add(kept)
        }
    }

    @MainActor private func pages(_ name: String, _ app: XCUIApplication, _ count: Int) {
        for i in 0..<count {
            shot("\(name)-\(i + 1)")
            if i < count - 1 {
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.72)), to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.18))
                from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .default, thenHoldForDuration: 0.1)
                Thread.sleep(forTimeInterval: 0.6)
            }
        }
    }

    @MainActor private func tap(_ element: XCUIElement, _ app: XCUIApplication) -> Bool {
        for _ in 0..<8 where !element.exists || !element.isHittable { app.swipeUp(velocity: .slow) }
        guard element.exists, element.isHittable else { shot("lost-\(element)".replacingOccurrences(of: "/", with: "_").prefix(60).description); return false }
        element.tap()
        Thread.sleep(forTimeInterval: 1.2)
        return true
    }

    @MainActor func testWalkLight() {
        pages("clock", start("detail:Reading", "legacy-extra"), 3)
        pages("double", start("detail:Reading", "double-stop"), 2)
        pages("sky", start("detail:Sky", "journal"), 3)
        pages("start", start("detail:Reading", "depth"), 1)
        var app = start("detail:Garden log", "journal")
        pages("garden", app, 3)
        if tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Open photo'")).firstMatch, app) { shot("viewer"); app.buttons["Next"].tap(); Thread.sleep(forTimeInterval: 1); shot("viewer-2") }
        app = start("detail:Kitchen reno", "depth")
        pages("reno", app, 3)
        if tap(app.buttons["Add a step linked to a tracker"], app) { shot("link-add"); app.buttons["Cancel"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1) }
        app = start("detail:Kitchen reno", "depth")
        if tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit steps'")).firstMatch, app) { pages("edit", app, 4) }
        app = start("detail:Game night", "depth")
        pages("night", app, 4)
        app = start("detail:Game night", "depth")
        if tap(app.buttons["Change round 1"], app) { shot("round-menu"); app.buttons["Edit"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1.2); shot("round-sheet"); app.buttons["Cancel"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1) }
        if tap(app.buttons["Change who you are playing"], app) { shot("who-change"); app.buttons["Cancel"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1) }
        if tap(app.buttons["End as a draw"], app) {
            shot("ended")
            if tap(app.buttons["Start a match"], app) { shot("who-start"); app.buttons["Cancel"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1) }
            pages("night-ended", app, 3)
        }
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Change the entry from Fri 16'")).firstMatch
        if tap(row, app) { shot("match-menu"); app.buttons["Edit"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1.2); shot("match-sheet") }
        app = start("detail:Darts", "depth")
        pages("darts", app, 5)
        app = start("detail:Darts", "depth")
        let n = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '19: a mark for you'")).firstMatch
        if tap(n, app) { n.tap(); app.swipeUp(velocity: .slow); Thread.sleep(forTimeInterval: 1); shot("darts-pending") }
    }

    @MainActor func testWalkDark() {
        pages("dark-clock", start("detail:Reading", "legacy-extra", dark: true), 2)
        pages("dark-double", start("detail:Reading", "double-stop", dark: true), 1)
        pages("dark-garden", start("detail:Garden log", "journal", dark: true), 2)
        pages("dark-reno", start("detail:Kitchen reno", "depth", dark: true), 2)
        pages("dark-night", start("detail:Game night", "depth", dark: true), 2)
        pages("dark-darts", start("detail:Darts", "depth", dark: true), 3)
        XCUIDevice.shared.appearance = .light
    }

    @MainActor func testWalkPad() {
        pages("clock", start("detail:Reading", "legacy-extra"), 2)
        pages("double", start("detail:Reading", "double-stop"), 1)
        var app = start("detail:Garden log", "journal")
        pages("garden", app, 2)
        if tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Open photo'")).firstMatch, app) { shot("viewer") }
        app = start("detail:Kitchen reno", "depth")
        pages("reno", app, 2)
        if tap(app.buttons["Add a step linked to a tracker"], app) { shot("link-add") }
        app = start("detail:Game night", "depth")
        pages("night", app, 2)
        app = start("detail:Game night", "depth")
        if tap(app.buttons["Change who you are playing"], app) { shot("who-change") }
        pages("darts", start("detail:Darts", "depth"), 2)
        for name in ["Game night", "Darts", "Kitchen reno", "Reading"] {
            app = start("/trackers/board", "depth")
            let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            if tap(tile, app) { shot("panel-\(name.prefix(4))") }
        }
        pages("dark-night", start("detail:Game night", "depth", dark: true), 1)
        pages("dark-darts", start("detail:Darts", "depth", dark: true), 1)
        pages("dark-clock", start("detail:Reading", "legacy-extra", dark: true), 1)
        XCUIDevice.shared.appearance = .light
    }

    @MainActor func testWalkXL() {
        let darts = start("detail:Darts", "depth")
        let n = darts.buttons.matching(NSPredicate(format: "label BEGINSWITH '19: a mark for you'")).firstMatch
        if tap(n, darts) { n.tap(); pages("darts-pending", darts, 3) }
        pages("xl-clock", start("detail:Reading", "legacy-extra", xl: true), 5)
        pages("xl-double", start("detail:Reading", "double-stop", xl: true), 3)
        pages("xl-garden", start("detail:Garden log", "journal", xl: true), 5)
        pages("xl-reno", start("detail:Kitchen reno", "depth", xl: true), 4)
        var app = start("detail:Kitchen reno", "depth", xl: true)
        if tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit steps'")).firstMatch, app) { pages("xl-edit", app, 2) }
        app = start("detail:Game night", "depth", xl: true)
        pages("xl-night", app, 5)
        pages("xl-darts", start("detail:Darts", "depth", xl: true), 6)
    }
}
