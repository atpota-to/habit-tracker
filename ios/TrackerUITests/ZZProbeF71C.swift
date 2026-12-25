// Scratch: never committed (f71-c).
import XCTest

nonisolated final class ZZProbeF71C: XCTestCase {
    static let base = "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/f71-c/"

    @MainActor func testHalf0() throws { try run(0, of: 2) }
    @MainActor func testHalf1() throws { try run(1, of: 2) }
    @MainActor func testProbe0() throws { try run(0) }
    @MainActor func testProbe1() throws { try run(1) }
    @MainActor func testProbe2() throws { try run(2) }
    @MainActor func testProbe3() throws { try run(3) }

    @MainActor private func run(_ part: Int, of parts: Int = 4) throws {
        continueAfterFailure = true
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let plan = try String(contentsOfFile: Self.base + "plan.txt", encoding: .utf8).split(separator: "\n").map(String.init)
        let lines = plan.filter { !$0.hasPrefix("#") }
        let began = Date()
        for (index, line) in lines.enumerated() where index % parts == part {
            if Date().timeIntervalSince(began) > 400 { note("SKIPPED \(line)", device, "skipped-\(part)"); continue }
            let f = line.components(separatedBy: "|")
            let name = f[0], route = f[1], args = f.count > 2 ? f[2].split(separator: " ").map { $0.replacingOccurrences(of: "~", with: " ") } : []
            let steps = f.count > 3 ? f[3].split(separator: ";").map(String.init) : []
            let app = XCUIApplication()
            let ax = args.contains("AX")
            let hasFixture = args.contains("-fixture")
            app.launchArguments = (hasFixture ? [] : ["-fixture", "default"]) + ["-route", route, "-UIPreferredContentSizeCategoryName",
                "UICTContentSizeCategory" + (ax ? "AccessibilityXXXL" : "L")] + args.filter { $0 != "AX" && $0 != "AUD" }
            app.launch()
            var said = "== \(name) \(device) \(line)\n"
            _ = app.windows.firstMatch.waitForExistence(timeout: 30)
            Thread.sleep(forTimeInterval: 1)
            for step in steps {
                let p = step.split(separator: ":", maxSplits: 1).map(String.init), arg = p.count > 1 ? p[1] : ""
                func find(_ q: String) -> XCUIElement {
                    let anyOf = app.descendants(matching: .any)
                    let kinds = [XCUIElement.ElementType.button, .switch, .link, .textField, .textView, .searchField, .radioButton, .menuItem, .cell, .other, .staticText].map(\.rawValue)
                    let exact = anyOf.matching(NSPredicate(format: "label == %@ AND elementType IN %@ AND elementType != 48", q, kinds)).firstMatch
                    if exact.waitForExistence(timeout: 12) { return exact }
                    return anyOf.matching(NSPredicate(format: "label BEGINSWITH %@ AND elementType IN %@", q, kinds)).firstMatch
                }
                switch p[0] {
                case "wait": if !find(arg).waitForExistence(timeout: 30) { said += "!! never came: \(arg)\n" }
                case "tap":
                    let e = find(arg)
                    if e.waitForExistence(timeout: 20) {
                        for _ in 0 ..< 8 where !e.isHittable { app.swipeUp(velocity: .slow) }
                        if e.isHittable { e.tap() } else { said += "!! not hittable: \(arg) \(e.frame)\n"; e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
                    } else { said += "!! nothing to tap: \(arg)\n" }
                case "swipe": app.swipeUp()
                case "down": app.swipeDown()
                case "type": app.typeText(arg.replacingOccurrences(of: "\\n", with: "\n"))
                case "sleep": Thread.sleep(forTimeInterval: Double(arg) ?? 1)
                case "dump": try dump(app, name + "-" + arg, device, said, audits: true); said = ""
                case "snap": picture(name + "-" + arg, device)
                case "dark": XCUIDevice.shared.appearance = .dark
                case "light": XCUIDevice.shared.appearance = .light
                default: said += "!! no such step \(step)\n"
                }
            }
            Thread.sleep(forTimeInterval: 1)
            try dump(app, name, device, said, audits: ax || args.contains("AUD"))
        }
    }

    @MainActor private func picture(_ name: String, _ device: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: Self.base + "probe/\(name)-\(device).png"))
    }

    private func note(_ text: String, _ device: String, _ name: String) {
        try? text.write(toFile: Self.base + "probe/\(name)-\(device).txt", atomically: true, encoding: .utf8)
    }

    @MainActor private func dump(_ app: XCUIApplication, _ name: String, _ device: String, _ head: String, audits: Bool) throws {
        picture(name, device)
        var out = head
        let width = app.frame.width
        func walk(_ e: any XCUIElementSnapshot, _ depth: Int, _ keyboard: Bool) {
            let inKeyboard = keyboard || e.elementType == .keyboard
            let value = (e.value as? String) ?? (e.value.map { "\($0)" } ?? "")
            let kind = Self.names[e.elementType.rawValue] ?? "\(e.elementType.rawValue)"
            let pressable: Set<XCUIElement.ElementType> = [.button, .switch, .link, .textField, .textView, .searchField, .radioButton, .toggle, .slider, .menuItem]
            if !inKeyboard, !e.label.isEmpty || !value.isEmpty || pressable.contains(e.elementType) {
                let r = e.frame
                var flags = ""
                if e.isSelected { flags += " SEL" }
                if !e.isEnabled { flags += " OFF" }
                if pressable.contains(e.elementType), r.width < 43.5 || r.height < 43.5 { flags += " SMALL" }
                if r.minX < -0.5 || r.maxX > width + 0.5 { flags += " WIDE" }
                out += String(repeating: " ", count: depth) + "\(kind) \"\(e.label)\"" + (value.isEmpty ? "" : " =\"\(value)\"")
                    + (e.placeholderValue.map { $0.isEmpty ? "" : " ph=\"\($0)\"" } ?? "")
                    + " [\(Int(r.minX)),\(Int(r.minY)) \(Int(r.width))x\(Int(r.height))]" + flags + "\n"
            }
            for c in e.children { walk(c, depth + 1, inKeyboard) }
        }
        walk(try app.snapshot(), 0, false)
        if audits {
            for (kinds, what) in [(XCUIAccessibilityAuditType([.elementDetection, .hitRegion, .sufficientElementDescription, .trait]), "audit"),
                                  (XCUIAccessibilityAuditType([.textClipped]), "clipped")] {
                do {
                    try app.performAccessibilityAudit(for: kinds) { issue in
                        let e = issue.element
                        out += "@@ \(what): \(issue.compactDescription) | \(e.map { "\(Self.names[$0.elementType.rawValue] ?? "?") \"\($0.label)\" \($0.frame)" } ?? "no element")\n"
                        return true
                    }
                } catch { out += "@@ \(what) threw \(error.localizedDescription)\n" }
            }
        }
        note(out, device, name)
    }

    private static let names: [UInt: String] = [1: "other", 2: "app", 3: "group", 4: "window", 5: "sheet", 7: "alert", 9: "button", 10: "radio", 12: "checkbox", 19: "keyboard",
        20: "key", 21: "navbar", 22: "tabbar", 24: "toolbar", 25: "statusbar", 26: "table", 36: "spinner", 32: "collection", 33: "slider", 35: "progress", 38: "picker", 40: "switch",
        41: "toggle", 42: "link", 43: "image", 45: "search", 46: "scroll", 48: "text", 49: "field", 50: "secure", 51: "date", 52: "textview", 53: "menu", 54: "menuitem", 75: "cell"]
}
