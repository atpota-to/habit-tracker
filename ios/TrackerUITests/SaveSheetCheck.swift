// TEMPORARY: never landed.
import ObjectiveC
import XCTest

nonisolated final class SaveSheetCheck: XCTestCase {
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
        guard let x = app.button("Cancel", beside: save(app)) else { return say("  no Cancel") }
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

    @MainActor func testADoubleTap() {
        let app = ours("-sheet", "setting:data"), b = sheetUp(app)
        b.doubleTap()
        say("double tap: came=\(save(app).waitForExistence(timeout: 20)) \(state(app))")
        cancel(app); Thread.sleep(forTimeInterval: 3)
        say("double tap, cancelled: \(state(app))")
        works(app, "double tap")
        for d in delays {
            let at = spot(app, b)
            hurry(true); at.tap(); Thread.sleep(forTimeInterval: d); at.tap(); hurry(false)
            let came = save(app).waitForExistence(timeout: 20)
            Thread.sleep(forTimeInterval: 2)
            say("twice \(d): came=\(came) \(state(app))")
            cancel(app); Thread.sleep(forTimeInterval: 3)
            say("twice \(d), cancelled: \(state(app))")
            works(app, "twice \(d)")
        }
    }

    @MainActor func testBTenTimes() {
        let app = ours("-sheet", "setting:data")
        _ = sheetUp(app)
        for i in 1...10 { works(app, "ten \(i)") }
    }

    /// Pulled down by its bar, to the foot of the screen.
    @MainActor private func pull(_ app: XCUIApplication) {
        let y = save(app).frame.midY, root = app.coordinate(withNormalizedOffset: .zero)
        root.withOffset(CGVector(dx: 150, dy: y)).press(forDuration: 0.05, thenDragTo: root.withOffset(CGVector(dx: 150, dy: 860)))
    }

    @MainActor func testCPulledDown() {
        let app = ours("-sheet", "setting:data"), b = sheetUp(app)
        for i in 1...4 {
            _ = settled(b); b.tap()
            _ = save(app).waitForExistence(timeout: 20)
            _ = settled(save(app))
            pull(app)
            let gone = save(app).waitForNonExistence(timeout: 5)
            Thread.sleep(forTimeInterval: 1)
            say("pulled \(i): gone=\(gone) \(state(app))")
            if save(app).exists { cancel(app) }
            works(app, "pulled \(i)")
        }
    }

    /// Kept over one of the same name, each answer; then without one.
    @MainActor func testDSameName() {
        say("shelf \(shelf())")
        for answer in (env["PROBE_A"] ?? "none,Keep Both,Replace,Stop,Replace").split(separator: ",").map(String.init) {
            let app = ours("-sheet", "setting:data"), b = sheetUp(app)
            b.tap()
            guard save(app).waitForExistence(timeout: 20) else { say("same \(answer): FAULT nothing came"); continue }
            _ = settled(save(app))
            save(app).tap()
            let ask = app.buttons[answer].firstMatch
            if answer != "none" {
                say("same \(answer): asked=\(ask.waitForExistence(timeout: 8)) \(state(app))")
                if ask.exists { ask.tap() }
            }
            let word = kept(app).waitForExistence(timeout: 5)
            Thread.sleep(forTimeInterval: 1)
            say("same \(answer): said=\(word) \(state(app)) shelf \(shelf())")
            if answer == "Stop" {
                Thread.sleep(forTimeInterval: 2)
                say("same Stop, later: \(state(app))")
                if save(app).exists { cancel(app); Thread.sleep(forTimeInterval: 1); say("same Stop, cancelled: \(state(app))") }
                works(app, "same Stop")
                b.tap()
                _ = save(app).waitForExistence(timeout: 20); _ = settled(save(app)); save(app).tap()
                if app.buttons["Keep Both"].firstMatch.waitForExistence(timeout: 8) { app.buttons["Keep Both"].firstMatch.tap() }
                say("same Stop, then kept: said=\(kept(app).waitForExistence(timeout: 5)) \(state(app)) shelf \(shelf())")
            } else {
                // Ours has gone with the save; asked for again.
                let row = app.buttons["Your data"].firstMatch
                for _ in 0..<8 where !(row.exists && row.isHittable) { app.swipeUp() }
                row.tap(); _ = sheetUp(app)
                Thread.sleep(forTimeInterval: 4)
                works(app, "same \(answer)")
            }
        }
    }

    /// Ours put away while the system's is coming.
    @MainActor func testEOursClosed() {
        for how in ["Cancel", "pull"] {
            for d in delays {
                let app = ours("-sheet", "setting:data"), b = sheetUp(app)
                let at = spot(app, b), out = spot(app, app.button("Cancel", beside: b)!)
                let top = app.staticTexts.matching(identifier: "Your data").allElementsBoundByIndex.map(\.frame).max { $0.minY < $1.minY } ?? .zero
                let root = app.coordinate(withNormalizedOffset: .zero)
                hurry(true); at.tap(); Thread.sleep(forTimeInterval: d)
                if how == "Cancel" { out.tap() } else { root.withOffset(CGVector(dx: 200, dy: top.midY)).press(forDuration: 0.02, thenDragTo: root.withOffset(CGVector(dx: 200, dy: 870)), withVelocity: .fast, thenHoldForDuration: 0) }
                hurry(false)
                Thread.sleep(forTimeInterval: 6)
                say("closed by \(how) \(d): \(state(app))")
                if save(app).exists {
                    if !app.buttons["Download"].firstMatch.exists || fresh.isEmpty {
                        // Without its screen, or without its file: does Save keep anything?
                        let was = shelf()
                        save(app).tap()
                        if app.buttons["Keep Both"].firstMatch.waitForExistence(timeout: 3) { app.buttons["Keep Both"].firstMatch.tap() }
                        Thread.sleep(forTimeInterval: 2)
                        say("closed by \(how) \(d): FAULT? orphan saved: new on shelf=\(was != shelf()) alerts=\(app.alerts.allElementsBoundByIndex.map(\.label)) \(state(app)) shelf \(shelf())")
                        let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; shot.name = "closed \(how) \(d)"; add(shot)
                    }
                    if save(app).exists { cancel(app) }
                }
                if !app.buttons["Download"].firstMatch.exists {
                    let row = app.buttons["Your data"].firstMatch
                    for _ in 0..<8 where !(row.exists && row.isHittable) { app.swipeUp() }
                    guard row.exists, row.isHittable else { say("closed by \(how) \(d): FAULT the page is dead"); continue }
                    row.tap(); _ = sheetUp(app)
                }
                works(app, "closed by \(how) \(d)")
            }
        }
    }

    /// Left and come back to, with it up and while it is coming.
    @MainActor func testFAway() {
        for d in [-1, 0.2, 0.8, 1.6] {
            let app = ours("-sheet", "setting:data"), b = sheetUp(app)
            if d < 0 { b.tap(); _ = save(app).waitForExistence(timeout: 20); _ = settled(save(app)) } else { hurry(true); spot(app, b).tap(); Thread.sleep(forTimeInterval: d) }
            XCUIDevice.shared.press(.home); hurry(false); Thread.sleep(forTimeInterval: 5)
            let away = fresh
            app.activate(); Thread.sleep(forTimeInterval: 4)
            say("away \(d): while away \(away), back: \(state(app))")
            if save(app).exists { cancel(app) }
            works(app, "away \(d)")
            b.tap(); _ = save(app).waitForExistence(timeout: 20)
            XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 3); app.activate(); Thread.sleep(forTimeInterval: 2)
            guard save(app).exists else { say("away \(d): FAULT gone on return"); continue }
            save(app).tap()
            if app.buttons["Keep Both"].firstMatch.waitForExistence(timeout: 3) { app.buttons["Keep Both"].firstMatch.tap() }
            say("away \(d), then saved: said=\(kept(app).waitForExistence(timeout: 5)) \(state(app))")
        }
    }

    /// Cancelled and asked for again at once, then kept: is the file still there to keep?
    @MainActor func testGAgainThenSaved() {
        for d in delays {
            let app = ours("-sheet", "setting:data"), b = sheetUp(app), at = spot(app, b)
            b.tap(); _ = save(app).waitForExistence(timeout: 20); _ = settled(save(app))
            guard let x = app.button("Cancel", beside: save(app)) else { say("again \(d): no Cancel"); continue }
            let out = spot(app, x), was = shelf()
            hurry(true); out.tap(); if d > 0 { Thread.sleep(forTimeInterval: d) }
            // A finger that keeps at it until something takes it.
            at.tap(); hurry(false)
            Thread.sleep(forTimeInterval: 1)
            let came = save(app).waitForExistence(timeout: 8)
            Thread.sleep(forTimeInterval: 1.5)
            say("again \(d): came=\(came) \(state(app))")
            guard save(app).exists else { works(app, "again \(d)"); continue }
            save(app).tap()
            if app.buttons["Keep Both"].firstMatch.waitForExistence(timeout: 3) { app.buttons["Keep Both"].firstMatch.tap() }
            let said = kept(app).waitForExistence(timeout: 5)
            Thread.sleep(forTimeInterval: 1)
            say("again \(d), kept: said=\(said) new on shelf=\(was != shelf()) \(state(app))")
            XCTAssertTrue(said && was != shelf(), "again \(d)")
        }
    }

    /// Its file taken away while it is up (the account changed), and Save pressed.
    @MainActor func testHFileGone() {
        let app = ours("-sheet", "setting:data"), b = sheetUp(app)
        b.tap(); _ = save(app).waitForExistence(timeout: 20); _ = settled(save(app))
        let was = shelf()
        if let tmp { try? FileManager.default.removeItem(at: tmp.appending(path: "exports")) }
        say("file gone: \(state(app))")
        save(app).tap()
        if app.buttons["Keep Both"].firstMatch.waitForExistence(timeout: 3) { app.buttons["Keep Both"].firstMatch.tap() }
        Thread.sleep(forTimeInterval: 2)
        say("file gone, Save: new on shelf=\(was != shelf()) alerts=\(app.alerts.allElementsBoundByIndex.map(\.label)) \(state(app))")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; shot.name = "file gone"; add(shot)
        for name in ["OK", "Close"] where app.buttons[name].exists { app.buttons[name].firstMatch.tap() }
        if save(app).exists { cancel(app) }
        if app.buttons["Download"].firstMatch.exists { works(app, "file gone") }
    }

    /// Agent access: twice, and closed while the file is made or the picker is coming.
    @MainActor func testIAgent() {
        let name = "Download SKILL.md"
        do {
            let app = ours("-sheet", "setting:agent"), b = sheetUp(app, name)
            b.doubleTap()
            say("agent double: came=\(save(app).waitForExistence(timeout: 20)) \(state(app, name))")
            cancel(app); Thread.sleep(forTimeInterval: 3)
            say("agent double, cancelled: \(state(app, name))")
            works(app, "agent double", name)
        }
        for d in delays {
            let app = ours("-sheet", "setting:agent"), b = sheetUp(app, name)
            let close = app.buttons["Close"].firstMatch
            let at = spot(app, b), out = spot(app, close)
            hurry(true); at.tap(); Thread.sleep(forTimeInterval: d); out.tap(); hurry(false)
            Thread.sleep(forTimeInterval: 7)
            say("agent closed \(d): \(state(app, name))")
            if save(app).exists, fresh.isEmpty { say("agent closed \(d): FAULT an orphan") }
            if save(app).exists { cancel(app) }
        }
    }

    /// The same from Delete account's page.
    @MainActor func testJDeleteAccount() {
        let name = "Download your data"
        let app = ours(route: "/settings/delete-account"), b = app.buttons[name].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 60))
        for _ in 0..<8 where !b.isHittable { app.swipeUp(velocity: .slow) }
        _ = settled(b)
        b.doubleTap()
        say("delete account double: came=\(save(app).waitForExistence(timeout: 20)) \(state(app, name))")
        cancel(app); Thread.sleep(forTimeInterval: 3)
        works(app, "delete account", name)
        // Back off the page while it is coming.
        let back = app.navigationBars.buttons.firstMatch
        say("back is \(back.exists ? back.label : "none")")
        guard back.exists else { return }
        for d in [0.2, 1.0] {
            let at = spot(app, b), out = spot(app, back)
            hurry(true); at.tap(); Thread.sleep(forTimeInterval: d); out.tap(); hurry(false)
            Thread.sleep(forTimeInterval: 6)
            say("delete account left \(d): \(state(app, name))")
            if save(app).exists, fresh.isEmpty { say("delete account left \(d): FAULT an orphan") }
            if save(app).exists { cancel(app) }
            Thread.sleep(forTimeInterval: 1)
            say("delete account left \(d), cancelled: \(state(app, name))")
            if !b.exists { break }
        }
    }

    /// A tracker's Export: the spreadsheet, put away, then the raw records at once.
    @MainActor func testKExport() {
        let app = ours("-spaces", "off", route: env["PROBE_ROUTE"] ?? "/settings")
        let csv = app.buttons["Export CSV"].firstMatch, json = app.buttons["Export JSON"].firstMatch
        XCTAssertTrue(csv.waitForExistence(timeout: 60))
        for _ in 0..<14 where !(csv.isHittable && json.isHittable) { app.swipeUp(velocity: .slow) }
        _ = settled(csv)
        for (i, b) in [csv, json, csv, json].enumerated() {
            b.tap()
            let sheet = app.otherElements["ActivityListView"].firstMatch
            let came = sheet.waitForExistence(timeout: 20)
            Thread.sleep(forTimeInterval: 2)
            let copy = app.cells["Copy"].firstMatch, files = app.cells["Save to Files"].firstMatch
            say("export \(i) \(b.label): came=\(came) copy=\(copy.exists) files=\(files.exists) left=\(fresh.map { "\($0):\(size($0))" })")
            if i == 0 { print(app.debugDescription.prefix(9000)) }
            if i >= 2, files.exists {
                files.tap()
                let there = save(app).waitForExistence(timeout: 15)
                say("export \(i): Save to Files up=\(there) name=\(app.textFields["DOCPicker.filenameTextField"].exists ? app.textFields["DOCPicker.filenameTextField"].valueWords : "none") left=\(fresh)")
                if there {
                    save(app).tap()
                    for n in ["Keep Both"] where app.buttons[n].firstMatch.waitForExistence(timeout: 3) { app.buttons[n].firstMatch.tap() }
                    Thread.sleep(forTimeInterval: 2)
                    say("export \(i) kept: shelf \(shelf()) left=\(fresh)")
                }
            } else {
                let close = app.buttons["header.closeButton"].firstMatch
                if close.exists { close.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap() }
            }
            say("export \(i): gone=\(sheet.waitForNonExistence(timeout: 10)) left=\(fresh)")
            _ = settled(b)
        }
    }

    /// Without its name's bar: what is the file called, once kept? `PROBE_N` openings at most.
    @MainActor func testLNoName() {
        var missed = 0
        for i in 1...(Int(env["PROBE_N"] ?? "") ?? 40) where missed < 2 {
            let app = ours("-sheet", "setting:data"), b = sheetUp(app), name = app.textFields["DOCPicker.filenameTextField"]
            b.tap()
            guard save(app).waitForExistence(timeout: 20) else { say("name \(i): NOTHING"); continue }
            if name.waitForExistence(timeout: 8) { say("name \(i): there"); continue }
            missed += 1
            say("name \(i): MISSING at 8 s, there at 38 s=\(name.waitForExistence(timeout: 30))")
            let was = shelf()
            save(app).tap()
            if app.buttons["Keep Both"].firstMatch.waitForExistence(timeout: 3) { app.buttons["Keep Both"].firstMatch.tap() }
            say("name \(i): kept without it: said=\(kept(app).waitForExistence(timeout: 5)) new=\(was != shelf()) shelf \(shelf())")
        }
    }

    /// Choose files pressed twice, and closed while it is coming.
    @MainActor func testMImport() {
        for d in delays {
            let app = XCUIApplication(); hurry(false)
            app.launchArguments = ["-fixture", "routes", "-sheet", "import:Running"]
            app.launch()
            let b = app.buttons["Choose files"].firstMatch, up = app.otherElements["Browse View (Picker)"]
            XCTAssertTrue(b.waitForExistence(timeout: 60)); _ = settled(b)
            let at = spot(app, b)
            hurry(true); at.tap(); Thread.sleep(forTimeInterval: d); at.tap(); hurry(false)
            let came = up.waitForExistence(timeout: 20)
            Thread.sleep(forTimeInterval: 3)
            say("import twice \(d): came=\(came) there after 3 s=\(up.exists)")
            if up.exists { app.buttons["Cancel"].firstMatch.tap(); say("import twice \(d): gone=\(up.waitForNonExistence(timeout: 8))"); Thread.sleep(forTimeInterval: 2); say("import twice \(d): came back=\(up.exists)") }
            if up.exists { app.buttons["Cancel"].firstMatch.tap(); _ = up.waitForNonExistence(timeout: 8) }
            _ = settled(b); b.tap()
            say("import twice \(d) then: \(up.waitForExistence(timeout: 20) ? "OK" : "FAULT")")
        }
    }

    /// No room to write it: said, and the next press works once there is.
    @MainActor func testNCantWrite() {
        let app = ours("-sheet", "setting:data"), b = sheetUp(app)
        guard let at = tmp?.appending(path: "exports") else { return say("cant write: no tmp") }
        try? FileManager.default.removeItem(at: at)
        try? Data("in the way".utf8).write(to: at)
        b.tap()
        let words = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'make the file'")).firstMatch
        say("cant write: said=\(words.waitForExistence(timeout: 5)) as \(words.exists ? words.label : "") \(state(app))")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; shot.name = "cant write"; add(shot)
        try? FileManager.default.removeItem(at: at)
        Thread.sleep(forTimeInterval: 6)
        works(app, "cant write")
    }

    /// Some megabytes, padded: how long it takes to come, kept and cancelled. Needs the padded build.
    @MainActor func testOLarge() {
        for mb in ["0", "8", "60"] {
            let app = ours("-sheet", "setting:data", "-padFile", mb), b = sheetUp(app)
            let from = Date()
            b.tap()
            let came = save(app).waitForExistence(timeout: 60)
            say("large \(mb): came=\(came) after \(String(format: "%.1f", Date().timeIntervalSince(from))) s \(state(app))")
            cancel(app); Thread.sleep(forTimeInterval: 1)
            say("large \(mb), cancelled: \(state(app))")
            _ = settled(b); b.tap(); _ = save(app).waitForExistence(timeout: 60); _ = settled(save(app)); save(app).tap()
            if app.buttons["Keep Both"].firstMatch.waitForExistence(timeout: 5) { app.buttons["Keep Both"].firstMatch.tap() }
            say("large \(mb), kept: said=\(kept(app).waitForExistence(timeout: 20)) \(state(app))")
            Thread.sleep(forTimeInterval: 1)
            say("large \(mb), after: \(state(app)) shelf \(shelf())")
        }
    }

    @MainActor private func shoot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.lifetime = .keepAlways; shot.name = name; add(shot)
    }

    /// Delete account's page left by Back while the picker is coming.
    @MainActor func testPLeft() {
        let name = "Download your data"
        for d in delays {
            let app = ours(route: "/settings/delete-account"), b = app.buttons[name].firstMatch
            XCTAssertTrue(b.waitForExistence(timeout: 60))
            for _ in 0..<8 where !b.isHittable { app.swipeUp(velocity: .slow) }
            _ = settled(b)
            if env["PROBE_WARM"] != nil { works(app, "left \(d) warm", name); Thread.sleep(forTimeInterval: 1) }
            let back = app.navigationBars.buttons.firstMatch
            let at = spot(app, b), out = spot(app, back), f = back.frame
            hurry(true); at.tap(); let from = Date(); Thread.sleep(forTimeInterval: d); out.tap()
            let sent = Date().timeIntervalSince(from)
            for k in 0..<4 { shoot(app, "left \(d) \(k)"); Thread.sleep(forTimeInterval: 0.4) }
            hurry(false)
            Thread.sleep(forTimeInterval: 5)
            shoot(app, "left \(d) end")
            let settings = app.buttons["Pause check-ins"].exists
            say("left \(d) (\(String(format: "%.2f", sent))) back at \(f): on Settings=\(settings) \(state(app, name))")
            if save(app).exists { cancel(app); say("left \(d), cancelled: on Settings=\(app.buttons["Pause check-ins"].exists) \(state(app, name))") }
            Thread.sleep(forTimeInterval: 2)
            if b.exists, b.isHittable { works(app, "left \(d)", name) }
            say("left \(d), end: \(state(app, name))")
        }
    }

    /// The import's picker, asked for once and twice, and what Cancel does.
    @MainActor func testQImport() {
        for d in [-1] + delays {
            let app = XCUIApplication(); hurry(false)
            app.launchArguments = ["-fixture", "routes", "-sheet", "import:Running"]
            app.launch()
            let b = app.buttons["Choose files"].firstMatch, up = app.otherElements["Browse View (Picker)"]
            XCTAssertTrue(b.waitForExistence(timeout: 60)); _ = settled(b)
            let at = spot(app, b)
            hurry(true); at.tap(); if d >= 0 { Thread.sleep(forTimeInterval: d); at.tap() }; hurry(false)
            let came = up.waitForExistence(timeout: 20)
            Thread.sleep(forTimeInterval: 3)
            shoot(app, "import \(d) up")
            say("import \(d): came=\(came) still=\(up.exists)")
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 361, dy: 110)).tap()
            let gone = up.waitForNonExistence(timeout: 8)
            Thread.sleep(forTimeInterval: 2)
            shoot(app, "import \(d) cancelled")
            let again = b.exists && b.isHittable
            if again { b.tap(); say("import \(d), again: \(up.waitForExistence(timeout: 20) ? "OK" : "FAULT")") }
            say("import \(d), cancelled: gone=\(gone) up=\(up.exists) ours=\(b.exists) hittable=\(b.exists && b.isHittable)")
        }
    }

    /// Save, and Download pressed again as soon as the system's sheet is on its way out. Needs a shelf where the name is free or asked for.
    @MainActor func testRSavedThenAgain() {
        for d in delays {
            let app = ours("-sheet", "setting:data"), b = sheetUp(app), at = spot(app, b)
            b.tap(); _ = save(app).waitForExistence(timeout: 20)
            let name = app.textFields["DOCPicker.filenameTextField"]
            guard name.waitForExistence(timeout: 8) else { say("saved then \(d): no name this time"); continue }
            // A name of its own, so that nothing is asked.
            name.tap(); Thread.sleep(forTimeInterval: 1)
            name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 14) + "check-\(Int(Date().timeIntervalSince1970) % 1000000)")
            _ = settled(save(app))
            let out = spot(app, save(app))
            hurry(true); out.tap(); if d > 0 { Thread.sleep(forTimeInterval: d) }; at.tap()
            hurry(false); say("saved \(d): said=\(kept(app).waitForExistence(timeout: 5)) \(state(app))")
            Thread.sleep(forTimeInterval: 5)
            say("saved then \(d), named: \(state(app))"); shoot(app, "saved \(d) end")
            say("saved then \(d): \(state(app))")
            if save(app).exists {
                let was = shelf()
                save(app).tap()
                if app.buttons["Keep Both"].firstMatch.waitForExistence(timeout: 3) { app.buttons["Keep Both"].firstMatch.tap() }
                let said = kept(app).waitForExistence(timeout: 5)
                Thread.sleep(forTimeInterval: 1)
                say("saved then \(d), second kept: \(was != shelf() ? "OK" : "FAULT, nothing kept") said=\(said) \(state(app))")
                if save(app).exists { cancel(app) }
            }
        }
    }

    /// Closed while the instructions are still being made (`-slowSkill`).
    @MainActor func testSAgentSlow() {
        let name = "Download SKILL.md"
        for d in delays {
            let app = ours("-sheet", "setting:agent", "-slowSkill", "3"), b = sheetUp(app, name)
            let at = spot(app, b), out = spot(app, app.buttons["Close"].firstMatch)
            hurry(true); at.tap(); Thread.sleep(forTimeInterval: d); out.tap(); hurry(false)
            for k in 0..<4 { shoot(app, "slow \(d) \(k)"); Thread.sleep(forTimeInterval: 0.5) }
            Thread.sleep(forTimeInterval: 6)
            shoot(app, "slow \(d) end")
            let sheet = app.buttons[name].firstMatch.exists
            say("agent slow, closed \(d): \(state(app, name))\(save(app).exists && fresh.isEmpty ? " FAULT an orphan" : "")")
            if save(app).exists { let was = shelf(); save(app).tap(); if app.buttons["Keep Both"].firstMatch.waitForExistence(timeout: 3) { app.buttons["Keep Both"].firstMatch.tap() }; say("agent slow \(d) said=\(kept(app).waitForExistence(timeout: 5) ? kept(app).label : "")"); say("agent slow, closed \(d), Save pressed: kept=\(was != shelf()) \(state(app, name))") }
            if save(app).exists { cancel(app); Thread.sleep(forTimeInterval: 1); say("agent slow, closed \(d), cancelled: \(state(app, name)) \(sheet)") }
        }
    }

    /// The app dark on a light phone.
    @MainActor func testTDark() {
        let app = ours(), row = app.buttons["Theme"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60)); row.tap()
        app.buttons["Dark"].firstMatch.tap(); app.buttons["Done"].tap(); Thread.sleep(forTimeInterval: 1)
        let data = app.buttons["Your data"].firstMatch
        for _ in 0..<8 where !(data.exists && data.isHittable) { app.swipeUp() }
        data.tap(); let b = sheetUp(app); shoot(app, "dark ours"); b.tap()
        _ = save(app).waitForExistence(timeout: 20); _ = settled(save(app)); shoot(app, "dark picker")
        cancel(app)
    }

    /// Esc on a keyboard, which no sheet on its way swallows, before the picker is there.
    @MainActor func testUEsc() {
        for d in delays {
            let app = ours("-sheet", "setting:data"), b = sheetUp(app), at = spot(app, b)
            hurry(true); at.tap(); let from = Date(); if d > 0 { Thread.sleep(forTimeInterval: d) }
            app.typeKey(.escape, modifierFlags: []); let sent = Date().timeIntervalSince(from); hurry(false)
            Thread.sleep(forTimeInterval: 6)
            shoot(app, "esc \(d)")
            say("esc \(d) (\(String(format: "%.2f", sent))): \(state(app))\(save(app).exists && fresh.isEmpty ? " FAULT an orphan" : "")")
            guard save(app).exists else { continue }
            let was = shelf(); save(app).tap()
            if app.buttons["Keep Both"].firstMatch.waitForExistence(timeout: 3) { app.buttons["Keep Both"].firstMatch.tap() }
            let said = kept(app).waitForExistence(timeout: 5), words = said ? kept(app).label : ""
            Thread.sleep(forTimeInterval: 1)
            say("esc \(d), Save: kept=\(was != shelf()) said=\(words) \(state(app))")
            if save(app).exists { cancel(app); say("esc \(d), cancelled: \(state(app))") }
        }
    }
}
