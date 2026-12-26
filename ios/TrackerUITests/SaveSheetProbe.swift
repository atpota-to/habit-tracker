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
            say("ours \(i) \(sheet) tapping")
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

    @MainActor private func opened(_ which: String) -> (XCUIApplication, XCUIElement) {
        let app = which == "ours" ? ours("-sheet", "setting:data") : other("-mode", "sheet", "-openAtOnce", "1")
        let b = app.buttons[which == "ours" ? "Download" : "Save file"].firstMatch
        _ = b.waitForExistence(timeout: 60)
        Thread.sleep(forTimeInterval: 2)
        return (app, b)
    }

    /// Cancelled, and asked for again at once.
    @MainActor func testAgain() {
        for which in ["ours", "plain"] {
            hurry(false)
            let (app, b) = opened(which)
            let at = b.frame, root = app.coordinate(withNormalizedOffset: .zero), spot = root.withOffset(CGVector(dx: at.midX, dy: at.midY))
            b.tap()
            settle(app, "again \(which) first", b, file: "")
            print(app.debugDescription)
            var c = CGRect.zero
            for name in ["DOCPicker.cancelButton", "Cancel", "Close", "close", "xmark"] where c == .zero && app.buttons[name].firstMatch.exists { c = app.buttons[name].firstMatch.frame; say("cancel is \(name) \(c)") }
            guard c != .zero else { say("again \(which) no cancel"); continue }
            for d in delays {
                let out = root.withOffset(CGVector(dx: c.midX, dy: c.midY))
                hurry(true)
                out.tap()
                if d > 0 { Thread.sleep(forTimeInterval: d) }
                say("again \(which) \(d) tapping")
                spot.tap()
                hurry(false)
                settle(app, "again \(which) \(d)", b, file: "")
                guard app.buttons["DOCPicker.actionButton"].exists else { say("again \(which) \(d) gives up"); break }
            }
        }
    }

    /// Put away with a finger, or left with the app in the background.
    @MainActor func testOtherWaysOut() {
        for which in ["ours", "plain"] {
            hurry(false)
            let (app, b) = opened(which)
            let root = app.coordinate(withNormalizedOffset: .zero)
            b.tap()
            settle(app, "out \(which) first", b, file: "")
            let bar = app.buttons["DOCPicker.actionButton"].frame
            root.withOffset(CGVector(dx: 201, dy: bar.midY)).press(forDuration: 0.1, thenDragTo: root.withOffset(CGVector(dx: 201, dy: 860)))
            say("out \(which) dragged: gone=\(app.buttons["DOCPicker.actionButton"].waitForNonExistence(timeout: 5))")
            b.tap()
            settle(app, "out \(which) after a drag", b, file: "")
            XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 3); app.activate(); Thread.sleep(forTimeInterval: 3)
            say("out \(which) back: still there=\(app.buttons["DOCPicker.actionButton"].exists)")
            app.terminate()
            let (again, c) = opened(which)
            c.tap(); Thread.sleep(forTimeInterval: 0.3)
            XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 3); again.activate(); Thread.sleep(forTimeInterval: 5)
            say("out \(which) left as it came: there=\(again.buttons["DOCPicker.actionButton"].exists)")
            if !again.buttons["DOCPicker.actionButton"].exists { c.tap(); settle(again, "out \(which) after leaving", c, file: "") }
        }
    }

    /// The picker taken away by UIKit, unknown to SwiftUI: `-dropAfter` seconds after it is asked for.
    @MainActor func testDropped() {
        for which in ["ours", "plain"] {
            for d in delays {
                let app = which == "ours" ? ours("-sheet", "setting:data", "-dropAfter", "\(d)") : other("-mode", "sheet", "-openAtOnce", "1", "-dropAfter", "\(d)")
                let b = app.buttons[which == "ours" ? "Download" : "Save file"].firstMatch
                _ = b.waitForExistence(timeout: 60); Thread.sleep(forTimeInterval: 2)
                b.tap(); Thread.sleep(forTimeInterval: d + 4)
                say("dropped \(which) \(d): sheet=\(app.buttons["DOCPicker.actionButton"].exists) button=\(b.exists && b.isHittable)")
                if !app.buttons["DOCPicker.actionButton"].exists, b.exists { b.tap(); settle(app, "dropped \(which) \(d) again", b, file: "") }
            }
        }
    }

    /// Another sheet asked for in the seconds before the picker comes.
    @MainActor func testCollide() {
        for which in (env["PROBE_APPS"] ?? "ours root own").split(separator: " ").map(String.init) {
            for d in delays {
                hurry(false)
                let app: XCUIApplication, b: XCUIElement, other: XCUIElement, close: XCUIElement
                if which == "ours" {
                    app = XCUIApplication()
                    app.launchArguments = ["-fixture", "default", "-route", "/settings/delete-account", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
                    app.launch()
                    b = app.buttons["Download your data"].firstMatch; other = app.buttons["Delete my data"].firstMatch; close = app.buttons["Keep it"].firstMatch
                } else {
                    app = self.other("-mode", which)
                    b = app.buttons["Save file"].firstMatch; other = app.buttons["Other"].firstMatch; close = app.buttons["Close"].firstMatch
                }
                guard b.waitForExistence(timeout: 60) else { say("collide \(which) no button"); continue }
                Thread.sleep(forTimeInterval: 2)
                for _ in 0..<8 where !(b.isHittable && other.isHittable) { app.swipeUp(velocity: .slow) }
                let root = app.coordinate(withNormalizedOffset: .zero), x = b.frame, y = other.frame
                let one = root.withOffset(CGVector(dx: x.midX, dy: x.midY)), two = root.withOffset(CGVector(dx: y.midX, dy: y.midY))
                hurry(true)
                one.tap(); if d > 0 { Thread.sleep(forTimeInterval: d) }; two.tap()
                hurry(false)
                Thread.sleep(forTimeInterval: 7)
                say("collide \(which) \(d): picker=\(app.buttons["DOCPicker.actionButton"].exists) other=\(close.exists)")
                let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; shot.name = "collide \(which) \(d)"; add(shot)
                if app.buttons["DOCPicker.actionButton"].exists { app.buttons["Cancel"].firstMatch.tap(); Thread.sleep(forTimeInterval: 2) }
                if close.exists { close.tap(); Thread.sleep(forTimeInterval: 2) }
                guard b.isHittable else { say("collide \(which) \(d) can't reach the button"); continue }
                b.tap()
                settle(app, "collide \(which) \(d) after", b, file: "")
            }
        }
    }

    /// Kept for good, in the app of our own.
    @MainActor func testSave() {
        for mode in ["root", "own"] {
            let app = other("-mode", mode)
            let b = app.buttons["Save file"]
            _ = b.waitForExistence(timeout: 30)
            b.tap()
            settle(app, "save \(mode)", b, file: "")
            app.buttons["DOCPicker.actionButton"].tap()
            Thread.sleep(forTimeInterval: 3)
            print(app.debugDescription.suffix(1500))
            for name in ["Replace", "Keep Both"] where app.buttons[name].exists { app.buttons[name].tap(); say("\(name)"); break }
            say("save \(mode) gone=\(app.buttons["DOCPicker.actionButton"].waitForNonExistence(timeout: 8))")
        }
    }

    /// One picker shown twice, or two, before the first is up.
    @MainActor func testTwice() {
        for fresh in ["0", "1"] {
            for d in delays {
                hurry(false)
                let app = other("-mode", "own", "-twice", "\(d)", "-fresh", fresh)
                let b = app.buttons["Save file"]
                _ = b.waitForExistence(timeout: 30)
                b.tap()
                Thread.sleep(forTimeInterval: 6)
                let up = app.buttons["DOCPicker.actionButton"].waitForExistence(timeout: 10)
                say("twice fresh=\(fresh) \(d): up=\(up)")
                guard up else { continue }
                app.buttons["Cancel"].firstMatch.tap(); Thread.sleep(forTimeInterval: 2)
                say("twice fresh=\(fresh) \(d): after cancel up=\(app.buttons["DOCPicker.actionButton"].exists) button=\(b.isHittable)")
            }
        }
    }

    /// The importer, dropped by UIKit, and asked for again.
    @MainActor func testImporter() {
        for reask in ["0", "1"] {
            hurry(false)
            let app = other("-mode", "import", "-dropAfter", "6", "-reask", reask)
            let b = app.buttons["Choose"], up = app.buttons["Cancel"].firstMatch
            _ = b.waitForExistence(timeout: 30)
            b.tap()
            say("import reask=\(reask): first up=\(up.waitForExistence(timeout: 12))")
            _ = up.waitForNonExistence(timeout: 12); Thread.sleep(forTimeInterval: 2)
            for i in 1...3 {
                b.tap()
                let came = up.waitForExistence(timeout: 12)
                say("import reask=\(reask): tap \(i) after it went: up=\(came)")
                if came { up.tap(); Thread.sleep(forTimeInterval: 2) }
            }
        }
    }

    /// Ways out of a picker of our own.
    @MainActor func testOwnWaysOut() {
        let app = other("-mode", "own")
        let b = app.buttons["Save file"], save = app.buttons["DOCPicker.actionButton"]
        _ = b.waitForExistence(timeout: 30)
        let root = app.coordinate(withNormalizedOffset: .zero)
        b.tap(); settle(app, "own", b, file: "")
        root.withOffset(CGVector(dx: 201, dy: save.frame.midY)).press(forDuration: 0.1, thenDragTo: root.withOffset(CGVector(dx: 201, dy: 860)))
        say("own dragged: gone=\(save.waitForNonExistence(timeout: 5))")
        b.tap(); settle(app, "own after a drag", b, file: "")
        XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 3); app.activate(); Thread.sleep(forTimeInterval: 3)
        say("own back: there=\(save.exists)")
    }

    /// Choose pressed twice, quickly: does the picker still come?
    @MainActor func testImporterTwice() {
        for d in delays {
            let app = other("-mode", "import", "-reask", "1")
            let b = app.buttons["Choose"], up = app.buttons["Cancel"].firstMatch
            _ = b.waitForExistence(timeout: 30); Thread.sleep(forTimeInterval: 1)
            let at = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: b.frame.midX, dy: b.frame.midY))
            hurry(true)
            at.tap(); Thread.sleep(forTimeInterval: d); at.tap()
            hurry(false)
            say("importer twice \(d): up=\(up.waitForExistence(timeout: 15))")
        }
    }

    /// Download pressed twice, quickly.
    @MainActor func testDownloadTwice() {
        for d in delays {
            let (app, b) = opened("ours"), save = app.buttons["DOCPicker.actionButton"]
            let at = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: b.frame.midX, dy: b.frame.midY))
            hurry(true)
            at.tap(); Thread.sleep(forTimeInterval: d); at.tap()
            hurry(false)
            say("download twice \(d): up=\(save.waitForExistence(timeout: 15))")
            app.buttons["Cancel"].firstMatch.tap(); Thread.sleep(forTimeInterval: 3)
            say("download twice \(d): after cancel up=\(save.exists) button=\(b.isHittable)")
            b.tap(); settle(app, "download twice \(d) and again", b, file: "")
        }
    }

    /// A real save, and one from a picker shown again after it went by itself.
    @MainActor func testSaveOurs() {
        for drop in [false, true] {
            hurry(false)
            let app = drop ? ours("-sheet", "setting:data", "-dropAfter", "6") : ours("-sheet", "setting:data")
            let b = app.buttons["Download"].firstMatch, save = app.buttons["DOCPicker.actionButton"]
            _ = b.waitForExistence(timeout: 60); Thread.sleep(forTimeInterval: 2)
            b.tap()
            if drop { Thread.sleep(forTimeInterval: 10); say("saves drop: sheet=\(save.exists)"); b.tap() }
            settle(app, "saves drop=\(drop)", b, file: "")
            save.tap()
            let said = app.staticTexts["Saved tracker-data.json to this device."].waitForExistence(timeout: 6)
            say("saves drop=\(drop) said=\(said) sheet=\(save.exists) buttons=\(app.buttons.allElementsBoundByIndex.prefix(12).map(\.label))")
            for name in ["Keep Both", "Replace"] where app.buttons[name].exists { app.buttons[name].tap(); say("\(name)"); break }
            say("saves drop=\(drop) gone=\(save.waitForNonExistence(timeout: 8)) said=\(app.staticTexts["Saved tracker-data.json to this device."].waitForExistence(timeout: 3))")
        }
    }

    /// The import sheet's picker, dropped by UIKit, without the mend and with it.
    @MainActor func testImportOurs() {
        for no in ["1", "0"] {
            hurry(false)
            let app = XCUIApplication()
            app.launchArguments = ["-fixture", "routes", "-sheet", "import:Running", "-dropAfter", "6", "-noReask", no]
            app.launch()
            let b = app.buttons["Choose files"], up = app.otherElements["Browse View (Picker)"]
            _ = b.waitForExistence(timeout: 60); Thread.sleep(forTimeInterval: 2)
            b.tap()
            say("import ours noReask=\(no): first up=\(up.waitForExistence(timeout: 12))")
            _ = up.waitForNonExistence(timeout: 12); Thread.sleep(forTimeInterval: 2)
            for i in 1...2 {
                b.tap()
                let came = up.waitForExistence(timeout: 12)
                say("import ours noReask=\(no): tap \(i) after it went: up=\(came)")
                if came { app.buttons["Cancel"].firstMatch.tap(); Thread.sleep(forTimeInterval: 2) }
            }
        }
    }
}
