// TEMPORARY: never landed.
import ObjectiveC
import XCTest

nonisolated final class SaveSheetProbe: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }
    private var count: Int { Int(env["PROBE_N"] ?? "") ?? 10 }
    private var delays: [Double] { (env["PROBE_D"] ?? "0.3 0.6 0.9 1.2 1.5 1.8 2.1").split(separator: " ").compactMap { Double($0) } }
    private static let plain = "test.savesheet.plain"
    private func say(_ s: String) { print("PROBE \(Self.now()) \(s)") }
    private static func now() -> String { let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f.string(from: Date()) }

    /// The event goes at once, not when the app is still.
    private func hurry(_ on: Bool) {
        guard let c = NSClassFromString("XCUIApplicationProcess") else { return say("no class") }
        for name in ["shouldSkipPreEventQuiescence", "shouldSkipPostEventQuiescence"] {
            guard let m = class_getInstanceMethod(c, NSSelectorFromString(name)) else { say("no \(name)"); continue }
            let b: @convention(block) (AnyObject) -> Bool = { _ in on }
            method_setImplementation(m, imp_implementationWithBlock(b))
        }
    }

    @MainActor private func ours(_ more: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-route", "/settings", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"] + more
        app.launch()
        return app
    }

    @MainActor private func other(_ more: String...) -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: Self.plain)
        app.launchArguments = more
        app.launch()
        return app
    }

    @MainActor private func settle(_ app: XCUIApplication, _ words: String, _ button: XCUIElement, file: String) {
        let save = app.buttons["DOCPicker.actionButton"], name = app.textFields["DOCPicker.filenameTextField"]
        var tries = 1
        while !save.waitForExistence(timeout: 12), tries < 3 {
            say("\(words) NOTHING after tap \(tries); button there=\(button.exists) enabled=\(button.exists && button.isEnabled)")
            tries += 1
            button.tap()
        }
        guard save.exists else { return say("\(words) RESULT dead after \(tries) taps") }
        let there = name.waitForExistence(timeout: 8)
        say("\(words) RESULT came at tap \(tries) name=\(there ? (name.value as? String ?? "?") : "MISSING")")
        if !there {
            let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; shot.name = "missing"; add(shot)
        }
    }

    /// As the test opens it: once the button is there.
    @MainActor func testOurs() {
        for i in 1...count {
            let (sheet, button, file) = i % 2 == 1 ? ("data", "Download", "tracker-data") : ("agent", "Download SKILL.md", "SKILL")
            let app = ours("-sheet", "setting:\(sheet)")
            let download = app.buttons[button].firstMatch
            guard download.waitForExistence(timeout: 60) else { say("ours \(i) \(sheet) no button"); continue }
            download.tap()
            settle(app, "ours \(i) \(sheet)", download, file: file)
        }
    }

    /// The plainest use, in an app of its own: `PROBE_MODE` root or sheet.
    @MainActor func testPlain() {
        let mode = env["PROBE_MODE"] ?? "root"
        for i in 1...count {
            let app = other("-mode", mode)
            if mode == "sheet" { app.buttons["Open"].tap() }
            let b = app.buttons["Save file"]
            guard b.waitForExistence(timeout: 30) else { say("plain \(i) no button"); continue }
            b.tap()
            settle(app, "plain-\(mode) \(i)", b, file: "plain")
        }
    }

    /// A tap `d` seconds after the sheet starts to rise.
    @MainActor func testEarly() {
        for which in ["ours", "plain"] {
            var spot = CGPoint.zero
            for d in [9] + delays {
                hurry(false)
                let app = which == "ours" ? ours() : other("-mode", "sheet")
                let row = app.buttons[which == "ours" ? "Your data" : "Open"].firstMatch
                let b = app.buttons[which == "ours" ? "Download" : "Save file"].firstMatch
                guard row.waitForExistence(timeout: 60) else { say("early \(which) no row"); continue }
                for _ in 0..<8 where !row.isHittable { app.swipeUp() }
                if d == 9 {
                    row.tap(); _ = b.waitForExistence(timeout: 20); Thread.sleep(forTimeInterval: 2)
                    spot = CGPoint(x: b.frame.midX, y: b.frame.midY)
                    b.tap()
                } else {
                    let root = app.coordinate(withNormalizedOffset: .zero)
                    let at = row.frame
                    let first = root.withOffset(CGVector(dx: at.midX, dy: at.midY)), second = root.withOffset(CGVector(dx: spot.x, dy: spot.y))
                    hurry(true)
                    first.tap()
                    Thread.sleep(forTimeInterval: d)
                    say("early \(which) \(d) tapping")
                    second.tap()
                }
                hurry(false)
                settle(app, "early \(which) \(d)", b, file: "")
            }
        }
    }

    /// The file made in code while the sheet rises, as VoiceOver or a key would.
    @MainActor func testInCode() {
        for which in ["ours", "plain"] {
            for d in delays {
                let app = which == "ours" ? ours("-sheet", "setting:data", "-saveAfter", "\(d)") : other("-mode", "sheet", "-openAtOnce", "1", "-saveAfter", "\(d)")
                let b = app.buttons[which == "ours" ? "Download" : "Save file"].firstMatch
                settle(app, "code \(which) \(d)", b, file: "")
            }
        }
    }

    /// Cancelled, and asked for again at once.
    @MainActor func testAgain() {
        for which in ["ours", "plain"] {
            let app = which == "ours" ? ours("-sheet", "setting:data") : other("-mode", "sheet", "-openAtOnce", "1")
            let b = app.buttons[which == "ours" ? "Download" : "Save file"].firstMatch
            guard b.waitForExistence(timeout: 60) else { say("again \(which) no button"); continue }
            Thread.sleep(forTimeInterval: 2)
            let at = b.frame, root = app.coordinate(withNormalizedOffset: .zero), spot = root.withOffset(CGVector(dx: at.midX, dy: at.midY))
            hurry(false)
            b.tap()
            settle(app, "again \(which) first", b, file: "")
            for d in delays {
                let cancel = app.buttons["DOCPicker.cancelButton"].exists ? app.buttons["DOCPicker.cancelButton"] : app.navigationBars.buttons.firstMatch
                if d == delays.first { say("again \(which) buttons \(app.buttons.allElementsBoundByIndex.map { $0.identifier + "/" + $0.label })") }
                let c = cancel.frame, out = root.withOffset(CGVector(dx: c.midX, dy: c.midY))
                hurry(true)
                out.tap()
                Thread.sleep(forTimeInterval: d)
                say("again \(which) \(d) tapping")
                spot.tap()
                hurry(false)
                settle(app, "again \(which) \(d)", b, file: "")
                guard app.buttons["DOCPicker.actionButton"].exists else { say("again \(which) \(d) gives up"); break }
            }
        }
    }
}
