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


    @MainActor private func shoot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.lifetime = .keepAlways; shot.name = name; add(shot)
    }
    /// All the Cancels in one snapshot, as their middles.
    private func walk(_ s: any XCUIElementSnapshot, _ out: inout [String], _ n: inout Int) {
        n += 1
        if s.elementType == .button, s.label == "Cancel" || s.identifier == "DOCPicker.actionButton" { out.append("\(s.label)@\(Int(s.frame.midX)),\(Int(s.frame.midY))") }
        for c in s.children { walk(c, &out, &n) }
    }

    /// What a query answers with, by each way of asking, under a still sheet.
    @MainActor func testAQuery() {
        for round in 1...(Int(env["PROBE_N"] ?? "") ?? 4) {
            let app = ours("-sheet", "setting:data"), b = sheetUp(app)
            b.tap()
            guard save(app).waitForExistence(timeout: 60) else { say("query \(round): nothing came"); continue }
            for i in 0..<6 {
                let q = app.buttons.matching(identifier: "Cancel")
                func at(_ e: XCUIElement) -> String {
                    do { let s = try e.snapshot(); return "\(Int(s.frame.midX)),\(Int(s.frame.midY))" } catch { return "THROWS" }
                }
                let all = q.allElementsBoundByIndex
                say("query \(round).\(i): count=\(q.count) exist=\((0..<3).map { q.element(boundBy: $0).exists }) at=\((0..<2).map { at(q.element(boundBy: $0)) }) bound=\(all.map(at))")
                let acc = q.allElementsBoundByAccessibilityElement
                say("query \(round).\(i): byAccessibility exist=\(acc.map(\.exists)) at=\(acc.map(at))")
                let named = app.navigationBars["DOCSidebarView"].buttons["Cancel"].firstMatch, any = app.navigationBars.buttons["Cancel"].firstMatch
                say("query \(round).\(i): sidebar=\(named.exists) \(at(named)) bars=\(any.exists) \(at(any)) save=\(at(save(app))) bar=\(at(app.navigationBars.containing(.button, identifier: "Cancel").firstMatch))")
                if i == 0, let whole = try? app.snapshot() { var out: [String] = [], nodes = 0; walk(whole, &out, &nodes); say("whole \(nodes) \(out)") }
            }
            say("query \(round): hittable \(app.buttons.matching(identifier: "Cancel").allElementsBoundByAccessibilityElement.map { $0.exists && $0.isHittable })")
            app.navigationBars["DOCSidebarView"].buttons["Cancel"].firstMatch.tap()
            say("query \(round): gone=\(save(app).waitForNonExistence(timeout: 10)) \(state(app))")
        }
    }
}
