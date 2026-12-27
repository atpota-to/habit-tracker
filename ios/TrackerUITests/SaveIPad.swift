// TEMPORARY: never landed.
import ObjectiveC
import XCTest

nonisolated final class SaveIPad: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }
    private var delays: [Double] { (env["PROBE_D"] ?? "0 0.15 0.4 0.8 1.2 1.6 2.2").split(separator: " ").compactMap { Double($0) } }
    private func say(_ s: String) { print("CHECK \(Self.now()) \(s)") }
    private static func now() -> String { let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f.string(from: Date()) }
    private static let saved = "Saved tracker-data.json to this device."
    private static let failed = "Error: Couldn’t make the file. Try again."

    /// The event goes at once, not when the app is still.
    private func hurry(_ on: Bool) {
        guard let c = NSClassFromString("XCUIApplicationProcess") else { return say("no class") }
        for name in ["shouldSkipPreEventQuiescence", "shouldSkipPostEventQuiescence"] {
            guard let m = class_getInstanceMethod(c, NSSelectorFromString(name)) else { say("no \(name)"); continue }
            let b: @convention(block) (AnyObject) -> Bool = { _ in on }
            method_setImplementation(m, imp_implementationWithBlock(b))
        }
    }

    // MARK: The Mac's side of the simulator

    private var device: URL { URL(filePath: String(NSHomeDirectory().components(separatedBy: "/Containers/").first ?? "/nowhere")) }
    private var tmp: URL? {
        let all = (try? FileManager.default.contentsOfDirectory(at: device.appending(path: "Containers/Data/Application"), includingPropertiesForKeys: nil)) ?? []
        return all.first {
            let meta = $0.appending(path: ".com.apple.mobile_container_manager.metadata.plist")
            return (NSDictionary(contentsOf: meta)?["MCMMetadataIdentifier"] as? String) == "to.atpota.tracker"
        }?.appending(path: "tmp")
    }
    /// Everything in the app's temporary folder but the preview's own stores.
    private func left() -> Set<String> {
        guard let tmp else { return ["NO CONTAINER \(UUID())"] }
        var out: Set<String> = []
        for top in (try? FileManager.default.contentsOfDirectory(atPath: tmp.path)) ?? [] where !["preview-", "routes-", "health-", "gallery-"].contains(where: top.hasPrefix) {
            let at = tmp.appending(path: top)
            let below = FileManager.default.subpaths(atPath: at.path) ?? []
            if below.isEmpty { out.insert(top) }
            for b in below where (try? at.appending(path: b).resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == false { out.insert("\(top)/\(b)") }
            for b in below where top == "exports" && !b.contains("/") { out.insert("\(top)/\(b)/") }
        }
        return out
    }
    private var before: Set<String> = []
    private var fresh: [String] { left().subtracting(before).sorted() }
    private func size(_ p: String) -> Int { tmp.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.appending(path: p).path)[.size] as? Int } ?? -1 }
    private var kept: URL? {
        let groups = (try? FileManager.default.contentsOfDirectory(at: device.appending(path: "Containers/Shared/AppGroup"), includingPropertiesForKeys: nil)) ?? []
        return groups.first {
            (NSDictionary(contentsOf: $0.appending(path: ".com.apple.mobile_container_manager.metadata.plist"))?["MCMMetadataIdentifier"] as? String) == "group.com.apple.FileProvider.LocalStorage"
        }?.appending(path: "File Provider Storage")
    }
    private func shelf() -> String {
        guard let kept else { return "NO SHELF" }
        return ((try? FileManager.default.contentsOfDirectory(atPath: kept.path)) ?? []).sorted().map { n in
            let a = try? FileManager.default.attributesOfItem(atPath: kept.appending(path: n).path)
            let d = (a?[.modificationDate] as? Date).map { "\(Int($0.timeIntervalSince1970) % 100000)" } ?? "?"
            let words = (try? String(contentsOf: kept.appending(path: n), encoding: .utf8))?.prefix(48).replacingOccurrences(of: "\n", with: "") ?? "?"
            return "\(n)(\(a?[.size] as? Int ?? -1) @\(d) \(words))"
        }.joined(separator: ", ")
    }

    // MARK: The app

    @MainActor private func ours(_ more: String..., route: String = "/settings") -> XCUIApplication {
        continueAfterFailure = true
        hurry(false)
        before = left()
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-route", route, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"] + more
        app.launch()
        return app
    }
    @MainActor private func sheetUp(_ app: XCUIApplication, _ name: String = "Download") -> XCUIElement {
        let b = app.buttons[name].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 60)); _ = settled(b)
        return b
    }
    @MainActor private func save(_ app: XCUIApplication) -> XCUIElement { app.buttons["DOCPicker.actionButton"] }
    @MainActor private func toasts(_ app: XCUIApplication) -> String {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Saved ' OR label BEGINSWITH 'Error: '")).allElementsBoundByIndex.map(\.label).joined(separator: "+")
    }
    @MainActor private func state(_ app: XCUIApplication, _ button: String = "Download") -> String {
        let f = fresh
        return "picker=\(save(app).exists) ours=\(app.buttons[button].firstMatch.exists) toast=[\(toasts(app))] left=\(f.map { "\($0):\(size($0))" })"
    }
    @MainActor private func cancel(_ app: XCUIApplication) {
        guard save(app).exists else { return say("  no picker to cancel") }
        guard let x = app.button("Cancel", beside: save(app)) else {
            shoot(app, "no Cancel")
            say("  no Cancel among \(app.buttons.allElementsBoundByAccessibilityElement.compactMap { try? $0.snapshot() }.filter { !$0.frame.isEmpty }.map { "\($0.label)@\(Int($0.frame.midX)),\(Int($0.frame.midY))" })")
            return
        }
        x.tap()
        if !save(app).waitForNonExistence(timeout: 10) { say("  FAULT still there after Cancel") }
    }
    /// The button brings the picker, and Cancel leaves nothing: what every scenario ends with.
    @MainActor private func works(_ app: XCUIApplication, _ words: String, _ name: String = "Download") {
        let b = app.buttons[name].firstMatch
        guard b.waitForExistence(timeout: 5) else { return say("\(words) FAULT no button") }
        _ = settled(b)
        b.tap()
        let came = save(app).waitForExistence(timeout: 20)
        let during = fresh.filter { $0.hasSuffix("json") || $0.hasSuffix("md") }
        cancel(app)
        Thread.sleep(forTimeInterval: 0.5)
        let after = fresh, t = toasts(app)
        let ok = came && during.count == 1 && after.isEmpty && t.isEmpty
        say("\(words) then: \(ok ? "OK" : "FAULT") came=\(came) during=\(during) after=\(after) toast=[\(t)]")
        XCTAssertTrue(ok, words)
    }
    @MainActor private func spot(_ app: XCUIApplication, _ e: XCUIElement) -> XCUICoordinate {
        let f = e.frame
        return app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX, dy: f.midY))
    }

    @MainActor private func kept(_ app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Saved '")).firstMatch
    }


    @MainActor private func shoot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.lifetime = .keepAlways; shot.name = name; add(shot)
    }
    /// All the Cancels in one snapshot, as their middles.
    private func walk(_ s: any XCUIElementSnapshot, _ out: inout [String], _ n: inout Int) {
        n += 1
        if s.elementType == .button, s.label == "Cancel" || s.identifier == "DOCPicker.actionButton" { out.append("\(s.label)@\(Int(s.frame.midX)),\(Int(s.frame.midY))") }
        for c in s.children { walk(c, &out, &n) }
    }

    private static let agentName = "Download SKILL.md"
    @MainActor private var screen: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }
    /// Pictures and words of everything once, after a step.
    @MainActor private func look(_ app: XCUIApplication, _ words: String, _ button: String = "Download") {
        shoot(app, words)
        let w = app.windows.firstMatch.frame
        say("\(words): \(state(app, button)) window=\(Int(w.minX)),\(Int(w.minY)) \(Int(w.width))x\(Int(w.height))")
    }
    @MainActor private func raise(_ app: XCUIApplication, _ button: String = "Download") -> Bool {
        let b = app.buttons[button].firstMatch
        _ = settled(b); b.tap()
        guard save(app).waitForExistence(timeout: 60) else { say("NOTHING CAME"); return false }
        _ = settled(save(app))
        return true
    }

    /// Upright and on its side: a tap outside, Esc both ways, a pull down, letters.
    @MainActor func testBOut() {
        defer { XCUIDevice.shared.orientation = .portrait }
        for side in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = side
            let word = side == .portrait ? "upright" : "sideways"
            let app = ours("-sheet", "setting:data"); _ = sheetUp(app)
            shoot(app, "\(word) ours")
            for how in ["none", "n", "outside", "outside-top", "esc-hid", "esc-key", "pull", "cmd-w", "cmd-period"] {
                guard raise(app) else { continue }
                if how == "none" { print(app.debugDescription.prefix(60000)) }
                let w = app.windows.firstMatch.frame, root = app.coordinate(withNormalizedOffset: .zero)
                switch how {
                case "n": app.typeKey("n", modifierFlags: []); app.typeKey("/", modifierFlags: [])
                case "outside": root.withOffset(CGVector(dx: 4, dy: w.height / 2)).tap()
                case "outside-top": root.withOffset(CGVector(dx: w.width / 2, dy: 36)).tap()
                case "esc-hid": say("sent \(HardwareKey.escape.press())")
                case "esc-key": app.typeKey(.escape, modifierFlags: [])
                case "cmd-w": app.typeKey("w", modifierFlags: .command)
                case "cmd-period": app.typeKey(".", modifierFlags: .command)
                case "pull": let y = save(app).frame.midY; root.withOffset(CGVector(dx: w.width / 2 + 40, dy: y)).press(forDuration: 0.05, thenDragTo: root.withOffset(CGVector(dx: w.width / 2 + 40, dy: w.height - 20)))
                default: break
                }
                Thread.sleep(forTimeInterval: 2)
                look(app, "\(word) \(how)")
                if save(app).exists { cancel(app); Thread.sleep(forTimeInterval: 1); say("\(word) \(how), cancelled: \(state(app))") }
                guard app.buttons["Download"].firstMatch.exists else { say("\(word) \(how): FAULT ours has gone"); break }
                works(app, "\(word) \(how)")
            }
        }
    }

    /// Turned while it is up, and while it is coming.
    @MainActor func testCTurned() {
        defer { XCUIDevice.shared.orientation = .portrait }
        for (sheet, name) in [("data", "Download"), ("agent", Self.agentName)] {
            for d in [-1, 0.1, 0.5, 1.2] {
                XCUIDevice.shared.orientation = .portrait
                let app = ours("-sheet", "setting:\(sheet)"), b = sheetUp(app, name), was = b.frame
                if d < 0 { _ = raise(app, name) } else { hurry(true); spot(app, b).tap(); Thread.sleep(forTimeInterval: d) }
                XCUIDevice.shared.orientation = .landscapeLeft; hurry(false)
                _ = save(app).waitForExistence(timeout: 20); Thread.sleep(forTimeInterval: 2)
                look(app, "\(sheet) turned \(d)", name)
                XCUIDevice.shared.orientation = .portrait; Thread.sleep(forTimeInterval: 2)
                look(app, "\(sheet) turned back \(d)", name)
                XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 2)
                cancel(app); Thread.sleep(forTimeInterval: 1)
                look(app, "\(sheet) turned, cancelled \(d)", name)
                works(app, "\(sheet) turned \(d)", name)
                XCUIDevice.shared.orientation = .portrait; Thread.sleep(forTimeInterval: 2)
                say("\(sheet) turned \(d): the button was at \(was), is at \(b.frame)")
            }
        }
    }

    // MARK: The window

    @MainActor private func on(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate { screen.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)) }
    /// Its corner pulled to a place on the screen.
    @MainActor private func corner(_ app: XCUIApplication, to x: CGFloat, _ y: CGFloat) {
        let f = app.windows.firstMatch.frame
        on(f.maxX - 5, f.maxY - 5).press(forDuration: 0.2, thenDragTo: on(x, y), withVelocity: .default, thenHoldForDuration: 0.3)
        Thread.sleep(forTimeInterval: 2)
    }

    @MainActor func testDWindow() {
        continueAfterFailure = true
        let app = ours("-sheet", "setting:data"); _ = sheetUp(app)
        look(app, "window at first")
        if app.windows.firstMatch.frame.width < 800 { corner(app, to: 819, 1179); look(app, "window full") }
        corner(app, to: 560, 900); look(app, "window small")
        works(app, "window small")
        guard raise(app) else { return }
        look(app, "window small up")
        for (i, at) in [(700.0, 1000.0), (420.0, 760.0), (300.0, 500.0), (640.0, 900.0)].enumerated() {
            corner(app, to: at.0, at.1); look(app, "window up \(i)")
        }
        if save(app).exists { cancel(app); Thread.sleep(forTimeInterval: 1); look(app, "window cancelled") }
        works(app, "window")
        corner(app, to: 330, 560); look(app, "window least")
        guard raise(app) else { return }
        look(app, "window least up")
        print(app.debugDescription.prefix(60000))
        cancel(app); Thread.sleep(forTimeInterval: 1); look(app, "window least cancelled")
        corner(app, to: 819, 1179); look(app, "window restored")
        works(app, "window restored")
        shoot(app, "window end")
    }

    /// From the whole screen to a narrow window and back, with it up; kept while narrow.
    @MainActor func testDWindowNarrowed() {
        continueAfterFailure = true
        for (sheet, name) in [("data", "Download"), ("agent", Self.agentName)] {
            let app = ours("-sheet", "setting:\(sheet)"), b = sheetUp(app, name)
            if app.windows.firstMatch.frame.width < 800 { corner(app, to: 819, 1179) }
            let was = b.frame
            guard raise(app, name) else { continue }
            corner(app, to: 560, 900); look(app, "\(sheet) narrowed", name)
            corner(app, to: 819, 1179); look(app, "\(sheet) widened", name)
            corner(app, to: 560, 900)
            cancel(app); Thread.sleep(forTimeInterval: 1); look(app, "\(sheet) narrowed, cancelled", name)
            works(app, "\(sheet) narrowed", name)
            corner(app, to: 819, 1179); look(app, "\(sheet) wide again", name)
            say("\(sheet): the button was at \(was), is at \(b.frame)")
            guard raise(app, name) else { continue }
            corner(app, to: 560, 900)
            keep(app, "\(sheet) kept narrow", "narrow-\(stamp())", name)
            Thread.sleep(forTimeInterval: 1)
            look(app, "\(sheet) kept narrow, later", name)
            corner(app, to: 819, 1179); look(app, "\(sheet) end", name)
        }
    }

    private func notes() -> [String] {
        guard let at = tmp?.appending(path: "preview-sheet.log"), let all = try? String(contentsOf: at, encoding: .utf8) else { return [] }
        return all.split(separator: "\n").map(String.init)
    }
    /// Where the sheet of ours never stops: narrowed with the picker up or before, then a name typed.
    @MainActor func testKHang() {
        for how in (env["PROBE_H"] ?? "narrow,narrowed").split(separator: ",").map(String.init) {
            if let at = tmp?.appending(path: "preview-sheet.log") { try? FileManager.default.removeItem(at: at) }
            let app = ours("-sheet", "setting:data"); _ = sheetUp(app)
            let isNarrow = app.windows.firstMatch.frame.width < 800
            if how == "narrow", !isNarrow { corner(app, to: 560, 900) }
            if how == "narrowed", isNarrow { corner(app, to: 819, 1179) }
            guard raise(app) else { continue }
            if how == "narrowed" { corner(app, to: 560, 900) }
            let field = app.textFields["DOCPicker.filenameTextField"]
            guard field.waitForExistence(timeout: 8) else { say("no name"); continue }
            field.tap()
            if env["PROBE_TYPE"] != nil {
                Thread.sleep(forTimeInterval: 1)
                field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 24) + "hang-\(stamp())")
                say("typed, \(notes().count) notes")
                let at = spot(app, save(app))
                if env["PROBE_TYPE"] == "save" { hurry(true); say("Save at \(at.screenPoint)"); save(app).tap(); hurry(false); say("saved") }
            }
            Thread.sleep(forTimeInterval: 4)
            let one = notes().count; Thread.sleep(forTimeInterval: 3)
            let all = notes()
            say("hang \(how): \(one) then \(all.count) notes, \(all.count > one + 20 ? "NEVER STOPS" : "still")")
            print("NOTES \(how) first"); print(all.prefix(120).joined(separator: "\n")); print("NOTES \(how) last"); print(all.suffix(24).joined(separator: "\n"))
            app.terminate()
        }
    }

    // MARK: Away and back

    @MainActor func testEAway() {
        for (sheet, name) in [("data", "Download"), ("agent", Self.agentName)] {
            for d in [-1, 0.1, 0.5, 1.2] {
                let app = ours("-sheet", "setting:\(sheet)"), b = sheetUp(app, name)
                if d < 0 { _ = raise(app, name) } else { hurry(true); spot(app, b).tap(); Thread.sleep(forTimeInterval: d) }
                XCUIDevice.shared.press(.home); hurry(false); Thread.sleep(forTimeInterval: 5)
                let away = fresh
                app.activate(); Thread.sleep(forTimeInterval: 3)
                look(app, "\(sheet) away \(d)", name); say("  while away \(away)")
                if save(app).exists { cancel(app) }
                works(app, "\(sheet) away \(d)", name)
                guard d < 0 else { continue }
                _ = raise(app, name)
                XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 3); app.activate(); Thread.sleep(forTimeInterval: 2)
                keep(app, "\(sheet) away, then saved", "away-\(stamp())", name)
            }
        }
    }

    private func stamp() -> Int { Int(Date().timeIntervalSince1970) % 1_000_000 }
    /// Kept under a name of its own, or its first.
    @MainActor private func keep(_ app: XCUIApplication, _ words: String, _ called: String?, answer: String = "Keep Both", _ button: String = "Download") {
        guard save(app).exists else { return say("\(words): FAULT no picker") }
        let field = app.textFields["DOCPicker.filenameTextField"]
        if let called {
            guard field.waitForExistence(timeout: 8) else { say("\(words): no name this time"); cancel(app); return }
            field.tap(); Thread.sleep(forTimeInterval: 1)
            shoot(app, "\(words) typing")
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 24) + called)
            shoot(app, "\(words) named")
        }
        let was = shelf()
        save(app).tap()
        let ask = app.buttons[answer].firstMatch
        let asked = ask.waitForExistence(timeout: 3)
        if asked { shoot(app, "\(words) asked"); say("\(words): asked, toast=[\(toasts(app))]"); ask.tap() }
        let said = kept(app).waitForExistence(timeout: 6), it = said ? kept(app).label : ""
        shoot(app, "\(words) kept")
        let now = shelf()
        say("\(words): asked=\(asked) said=[\(it)] new=\(now != was) \(state(app, button)) shelf \(now)")
    }

    // MARK: Fingers

    @MainActor func testFTwice() {
        for (sheet, name) in [("data", "Download"), ("agent", Self.agentName)] {
            let app = ours("-sheet", "setting:\(sheet)"), b = sheetUp(app, name)
            b.doubleTap()
            say("\(sheet) double: came=\(save(app).waitForExistence(timeout: 20)) \(state(app, name))")
            cancel(app); Thread.sleep(forTimeInterval: 3)
            say("\(sheet) double, cancelled: \(state(app, name))")
            works(app, "\(sheet) double", name)
            for d in delays {
                let at = spot(app, b)
                hurry(true); at.tap(); Thread.sleep(forTimeInterval: d); at.tap(); hurry(false)
                let came = save(app).waitForExistence(timeout: 20)
                Thread.sleep(forTimeInterval: 2)
                say("\(sheet) twice \(d): came=\(came) \(state(app, name))")
                cancel(app); Thread.sleep(forTimeInterval: 3)
                say("\(sheet) twice \(d), cancelled: \(state(app, name))")
                works(app, "\(sheet) twice \(d)", name)
            }
        }
    }

    /// Ours closed as the system's is coming: its Cancel or Close, a tap outside, Esc.
    @MainActor func testGClosed() {
        for (sheet, name, out) in [("data", "Download", "Cancel"), ("agent", Self.agentName, "Close")] {
            for how in ["button", "outside", "esc"] {
                for d in delays {
                    let app = ours("-sheet", "setting:\(sheet)"), b = sheetUp(app, name)
                    let at = spot(app, b), x = spot(app, app.buttons[out].firstMatch), side = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 410, dy: 1100))
                    hurry(true); at.tap(); let from = Date(); if d > 0 { Thread.sleep(forTimeInterval: d) }
                    if how == "button" { x.tap() } else if how == "outside" { side.tap() } else { _ = HardwareKey.escape.press() }
                    let sent = Date().timeIntervalSince(from); hurry(false)
                    Thread.sleep(forTimeInterval: 6)
                    say("\(sheet) closed \(how) \(d) (\(String(format: "%.2f", sent))): \(state(app, name))")
                    if save(app).exists {
                        if app.buttons[name].firstMatch.exists { cancel(app) } else { shoot(app, "\(sheet) closed \(how) \(d)"); keep(app, "\(sheet) closed \(how) \(d)", nil, name) }
                        if save(app).exists { cancel(app) }
                    }
                    Thread.sleep(forTimeInterval: 1)
                    say("\(sheet) closed \(how) \(d), end: \(state(app, name))")
                    if app.buttons[name].firstMatch.exists { works(app, "\(sheet) closed \(how) \(d)", name) }
                }
            }
        }
    }

    /// A name of its own, then the same again: Keep Both, Replace, and Stop.
    @MainActor func testHNames() {
        let called = "kept-\(stamp())"
        for (i, answer) in ["Keep Both", "Keep Both", "Replace", "Stop"].enumerated() {
            for (sheet, name) in [("data", "Download"), ("agent", Self.agentName)] {
                let app = ours("-sheet", "setting:\(sheet)"); _ = sheetUp(app, name)
                guard raise(app, name) else { continue }
                keep(app, "\(sheet) name \(i) \(answer)", called, answer: answer, name)
                Thread.sleep(forTimeInterval: 1)
                say("\(sheet) name \(i) \(answer), later: \(state(app, name))")
                if save(app).exists { print(app.buttons.allElementsBoundByAccessibilityElement.map(\.label)); cancel(app); Thread.sleep(forTimeInterval: 1); say("\(sheet) name \(i) \(answer), cancelled: \(state(app, name))"); works(app, "\(sheet) name \(i)", name) }
            }
        }
    }

    /// The same in a small window.
    @MainActor func testMNamesNarrow() {
        let app = ours("-sheet", "setting:data"); _ = sheetUp(app)
        if app.windows.firstMatch.frame.width >= 800 { corner(app, to: 560, 900) }
        testHNames()
        let last = ours("-sheet", "setting:data"); _ = sheetUp(last); corner(last, to: 819, 1179); say("restored \(last.windows.firstMatch.frame)")
    }

    /// The offered name, there already: Replace, Keep Both and Stop, and Replace after a rename, with what it says answered.
    @MainActor func testLReplace() {
        for (sheet, name) in [("data", "Download"), ("agent", Self.agentName)] {
            func up() -> XCUIApplication? { let app = ours("-sheet", "setting:\(sheet)"); _ = sheetUp(app, name); return raise(app, name) ? app : nil }
            func end(_ app: XCUIApplication, _ words: String) {
                if save(app).exists { cancel(app); Thread.sleep(forTimeInterval: 1) }
                if app.buttons[name].firstMatch.exists { works(app, words, name) } else { say("\(words): ours has gone") }
            }
            let called = "same-\(stamp())"
            for answer in ["Replace", "Keep Both", "Stop"] {
                guard let app = up() else { continue }
                keep(app, "\(sheet) offered \(answer)", nil, answer: answer, name); Thread.sleep(forTimeInterval: 1)
                end(app, "\(sheet) offered \(answer)")
            }
            if let app = up() { keep(app, "\(sheet) same 1", called, name) }
            if let app = up() {
                keep(app, "\(sheet) same 2", called, answer: "Replace", name)
                let ok = app.buttons["OK"].firstMatch
                if ok.waitForExistence(timeout: 3) { say("\(sheet) said: \(app.alerts.staticTexts.allElementsBoundByAccessibilityElement.map(\.label))"); ok.tap(); Thread.sleep(forTimeInterval: 2); look(app, "\(sheet) error answered", name) }
                end(app, "\(sheet) same 2")
                say("\(sheet) same 2, end: \(state(app, name))")
            }
            // Return in the name's field.
            guard let app = up() else { continue }
            let field = app.textFields["DOCPicker.filenameTextField"]
            if field.waitForExistence(timeout: 8) {
                field.tap(); field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 24) + "return-\(stamp())\n"); Thread.sleep(forTimeInterval: 2)
                look(app, "\(sheet) return", name)
                if save(app).exists { keep(app, "\(sheet) return, then Save", nil, name) }
            }
            end(app, "\(sheet) return")
        }
    }

    /// A toast over an open sheet in a small window: under the window's own buttons.
    @MainActor func testNToast() {
        for theme in ["Light", "Dark"] {
            let app = ours(); let row = app.buttons["Theme"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 60))
            if app.windows.firstMatch.frame.width >= 800 { corner(app, to: 560, 900) }
            for _ in 0..<12 where !row.isHittable { app.swipeUp(velocity: .slow) }
            row.tap(); app.buttons[theme].firstMatch.tap(); app.buttons["Done"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1)
            let agent = app.buttons["Agent access"].firstMatch
            for _ in 0..<12 where !(agent.exists && agent.isHittable) { app.swipeUp(velocity: .slow) }
            agent.tap()
            let copy = app.buttons["Copy"].firstMatch
            guard copy.waitForExistence(timeout: 10) else { say("no Copy"); continue }
            Thread.sleep(forTimeInterval: 1); copy.tap()
            let toast = app.staticTexts["Copied the instructions."].firstMatch
            say("\(theme) toast \(toast.waitForExistence(timeout: 6)) at \(toast.exists ? toast.frame : .zero) window \(app.windows.firstMatch.frame)")
            shoot(app, "toast \(theme)")
        }
        let last = ours("-sheet", "setting:data"); _ = sheetUp(last); corner(last, to: 819, 1179); say("restored \(last.windows.firstMatch.frame)")
    }

    /// Delete account's page: both ways up, twice, outside, Esc, and a save that leaves it where it was.
    @MainActor func testIDelete() {
        defer { XCUIDevice.shared.orientation = .portrait }
        let name = "Download your data"
        for side in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = side
            let app = ours(route: "/settings/delete-account"), b = app.buttons[name].firstMatch
            XCTAssertTrue(b.waitForExistence(timeout: 60))
            for _ in 0..<8 where !b.isHittable { app.swipeUp(velocity: .slow) }
            let was = settled(b), word = "delete \(side == .portrait ? "upright" : "sideways")"
            b.doubleTap(); say("\(word) double: came=\(save(app).waitForExistence(timeout: 20))"); Thread.sleep(forTimeInterval: 2); look(app, "\(word) up", name)
            cancel(app); Thread.sleep(forTimeInterval: 2); works(app, word, name)
            if side != .portrait { _ = raise(app, name); app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 4, dy: 400)).tap(); Thread.sleep(forTimeInterval: 2); look(app, "\(word) outside", name) ; if save(app).exists { cancel(app) } }
            _ = raise(app, name); _ = HardwareKey.escape.press(); Thread.sleep(forTimeInterval: 2); look(app, "\(word) esc", name)
            if save(app).exists { cancel(app) }
            if raise(app, name) { keep(app, "\(word) saved", "mine-\(stamp())", name) }
            Thread.sleep(forTimeInterval: 1)
            say("\(word): button was \(was), is \(b.exists ? b.frame : .zero)")
            works(app, "\(word) after a save", name)
        }
    }

    /// As it looks: dark, on its side, at the largest text.
    @MainActor func testJLooks() {
        defer { XCUIDevice.shared.orientation = .portrait }
        for size in ["L", "AccessibilityXXXL"] {
            for theme in ["Light", "Dark"] {
                let app = XCUIApplication(); hurry(false)
                app.launchArguments = ["-fixture", "default", "-route", "/settings", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
                app.launch()
                let row = app.buttons["Theme"].firstMatch
                XCTAssertTrue(row.waitForExistence(timeout: 60))
                for _ in 0..<12 where !row.isHittable { app.swipeUp(velocity: .slow) }
                row.tap(); app.buttons[theme].firstMatch.tap(); app.buttons["Done"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1)
                let data = app.buttons["Your data"].firstMatch
                for _ in 0..<12 where !(data.exists && data.isHittable) { app.swipeUp(velocity: .slow) }
                data.tap(); _ = sheetUp(app); shoot(app, "look \(size) \(theme) ours")
                guard raise(app) else { continue }
                Thread.sleep(forTimeInterval: 1); shoot(app, "look \(size) \(theme) up")
                XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 2); shoot(app, "look \(size) \(theme) side"); XCUIDevice.shared.orientation = .portrait; Thread.sleep(forTimeInterval: 2)
                cancel(app)
                shoot(app, "look \(size) \(theme) back")
            }
        }
    }
}
