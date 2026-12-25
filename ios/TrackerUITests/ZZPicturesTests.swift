// Scratch: pictures of what a finger opens, from a plan outside the repo. Never committed.
import XCTest

nonisolated final class ZZPicturesTests: XCTestCase {
    static let root = "/private/tmp/claude-501/s/285632413746/scratchpad"
    @MainActor func testPictures() throws {
        continueAfterFailure = true
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        let data = try Data(contentsOf: URL(filePath: "\(Self.root)/tmp/rv-trackers/plan.json"))
        let plans = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        defer { XCUIDevice.shared.appearance = .light; XCUIDevice.shared.orientation = .portrait }
        for plan in plans {
            let name = plan["name"] as! String
            if let on = plan["on"] as? String, on != (pad ? "ipad" : "iphone") { continue }
            XCUIDevice.shared.appearance = plan["theme"] as? String == "dark" ? .dark : .light
            XCUIDevice.shared.orientation = .portrait
            let app = XCUIApplication()
            let args = plan["args"] as? [String] ?? []
            let size = plan["size"] as? String ?? "L"
            app.launchArguments = (args.contains("-fixture") ? [] : ["-fixture", "default"]) + ["-route", plan["route"] as! String] + args
                + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
            app.launch()
            _ = app.buttons.firstMatch.waitForExistence(timeout: 60)
            for step in plan["steps"] as? [[String]] ?? [] { run(step, app, name, pad) }
            shot(name, pad)
            app.terminate()
        }
    }
    @MainActor private func shot(_ name: String, _ pad: Bool) {
        Thread.sleep(forTimeInterval: 1.2)
        let dir = "\(Self.root)/shots/rv-trackers/ui"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let png = XCUIScreen.main.screenshot().pngRepresentation
        do { try png.write(to: URL(filePath: "\(dir)/\(name)-\(pad ? "ipad" : "iphone").png")) } catch { XCTFail("\(error)") }
    }
    @MainActor private func find(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        let exact = NSPredicate(format: "label == %@", words), starts = NSPredicate(format: "label BEGINSWITH %@", words)
        for query in [app.buttons, app.switches, app.radioButtons, app.textFields, app.descendants(matching: .any)] {
            for p in [exact, starts] {
                let found = query.matching(p).firstMatch
                if found.exists { return found }
            }
        }
        return app.descendants(matching: .any).matching(starts).firstMatch
    }
    @MainActor private func run(_ step: [String], _ app: XCUIApplication, _ name: String, _ pad: Bool) {
        let what = step.count > 1 ? step[1] : ""
        func element() -> XCUIElement? {
            for _ in 0..<20 {
                let e = find(app, what)
                if e.exists { return e }
                Thread.sleep(forTimeInterval: 0.5)
            }
            XCTFail("\(name): no \(what)")
            return nil
        }
        switch step[0] {
        case "tap": element()?.tap()
        case "reach":
            for _ in 0..<14 {
                let e = find(app, what)
                if e.exists && e.isHittable { return }
                app.swipeUp(velocity: .slow)
            }
            XCTFail("\(name): can't reach \(what)")
        case "hold": element()?.press(forDuration: 1.2)
        case "left": element()?.swipeLeft()
        case "right": element()?.swipeRight()
        case "drag":
            if let e = element() {
                e.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
                    .press(forDuration: 0.05, thenDragTo: e.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0.1)
            }
        case "type": app.typeText(what)
        case "key": app.typeKey(XCUIKeyboardKey.escape, modifierFlags: [])
        case "at":
            let at = what.split(separator: ",").compactMap { Double($0) }
            app.coordinate(withNormalizedOffset: CGVector(dx: at[0], dy: at[1])).tap()
        case "up": app.swipeUp()
        case "down": app.swipeDown()
        case "wait": Thread.sleep(forTimeInterval: Double(what) ?? 1)
        case "rotate": XCUIDevice.shared.orientation = what == "left" ? .landscapeLeft : .portrait
        case "shot": shot(what, pad)
        case "tree": try? app.debugDescription.write(toFile: "\(Self.root)/tmp/rv-trackers/tree-\(what).txt", atomically: true, encoding: .utf8)
        default: XCTFail("step \(step)")
        }
    }
}
