// Scratch (f71-b): never committed. Reads states from a file and writes pictures, trees and audits.
import XCTest

nonisolated final class ZProbeF71b: XCTestCase {
    static let root = "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/f71-b"
    @MainActor private var device: String { UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone" }

    @MainActor private func dump(_ s: XCUIElementSnapshot, _ depth: Int, _ out: inout String) {
        let f = s.frame
        let interesting = !s.label.isEmpty || !((s.value as? String) ?? "").isEmpty || !s.identifier.isEmpty || s.elementType != .other
        if interesting {
            var line = String(repeating: "  ", count: depth) + "\(name(s.elementType)) \"\(s.label.replacingOccurrences(of: "\n", with: " / "))\""
            if let v = s.value as? String, !v.isEmpty { line += " =\"\(v.replacingOccurrences(of: "\n", with: " / "))\"" }
            if let p = s.placeholderValue, !p.isEmpty { line += " ph=\"\(p)\"" }
            line += String(format: " [%.0f,%.0f %.0fx%.0f]", f.minX, f.minY, f.width, f.height)
            if s.isSelected { line += " SELECTED" }
            if !s.isEnabled { line += " DISABLED" }
            if !s.identifier.isEmpty { line += " id=\(s.identifier)" }
            out += line + "\n"
        }
        for c in s.children { dump(c, depth + (interesting ? 1 : 0), &out) }
    }

    private func name(_ t: XCUIElement.ElementType) -> String {
        switch t {
        case .button: "button"; case .staticText: "text"; case .other: "other"; case .image: "image"; case .switch: "switch"; case .textField: "textfield"
        case .textView: "textview"; case .searchField: "search"; case .link: "link"; case .slider: "slider"; case .scrollView: "scroll"; case .navigationBar: "navbar"
        case .tabBar: "tabbar"; case .datePicker: "datepicker"; case .popUpButton: "popup"; case .toggle: "toggle"; case .cell: "cell"; case .collectionView: "collection"
        case .window: "window"; case .keyboard: "keyboard"; case .key: "key"; case .toolbar: "toolbar"; case .progressIndicator: "progress"; case .segmentedControl: "segmented"
        case .application: "app"; case .stepper: "stepper"; case .sheet: "sheet"; case .group: "group"; case .menuItem: "menuitem"; case .menu: "menu"; case .activityIndicator: "spinner"
        default: "type\(t.rawValue)"
        }
    }

    @MainActor private func find(_ label: String, in app: XCUIApplication) -> XCUIElement {
        let format = label.hasSuffix("*") ? "label BEGINSWITH %@" : "label == %@"
        let p = NSPredicate(format: format, label.hasSuffix("*") ? String(label.dropLast()) : label)
        let buttons = app.descendants(matching: .any).matching(NSPredicate(format: "elementType IN %@", [XCUIElement.ElementType.button, .switch, .link, .textField, .textView, .slider, .searchField].map(\.rawValue))).matching(p)
        return buttons.firstMatch.exists ? buttons.firstMatch : app.descendants(matching: .any).matching(p).firstMatch
    }

    @MainActor func testKeys() throws {
        continueAfterFailure = true
        for turn in 1...6 {
            let app = XCUIApplication()
            app.launchArguments = ["-fixture", "default", "-route", "/trackers", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
            app.launch()
            _ = app.buttons["Add 1 to Water"].waitForExistence(timeout: 60)
            app.typeKey("/", modifierFlags: [])
            _ = app.searchFields["Search trackers"].waitForExistence(timeout: 10)
            for letter in ["m", "e", "d"] where app.state == .runningForeground { app.typeKey(letter, modifierFlags: []) }
            let found = app.staticTexts["1 match"].waitForExistence(timeout: 5)
            print("KEYS \(turn) found \(found) state \(app.state.rawValue) value \(found ? (app.searchFields["Search trackers"].value as? String ?? "") : "")")
            guard found else { continue }
            _ = HardwareKey.escape.press()
            Thread.sleep(forTimeInterval: 1.5)
            print("KEYS \(turn) after esc water \(app.buttons["Add 1 to Water"].exists) match \(app.staticTexts["1 match"].exists) state \(app.state.rawValue) value \(app.searchFields["Search trackers"].firstMatch.value as? String ?? "")")
        }
    }

    @MainActor func testStates() throws {
        continueAfterFailure = true
        let list = try String(contentsOfFile: "\(Self.root)/states-\(device).txt", encoding: .utf8)
        let out = "\(Self.root)/out/\(device)"
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        defer { XCUIDevice.shared.appearance = .light }
        for raw in list.split(separator: "\n") where !raw.hasPrefix("#") && !raw.trimmingCharacters(in: .whitespaces).isEmpty {
            let parts = raw.components(separatedBy: " :: ")
            let place = parts[0].trimmingCharacters(in: .whitespaces)
            let app = XCUIApplication()
            var arguments = parts.count > 1 ? parts[1].split(separator: " ").map { $0.replacingOccurrences(of: "_", with: " ") } : []
            XCUIDevice.shared.appearance = arguments.contains("DARK") ? .dark : .light
            if arguments.contains("AX5") { arguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
            arguments.removeAll { ["DARK", "AX5"].contains($0) }
            if arguments.contains("LAND") { XCUIDevice.shared.orientation = .landscapeLeft; arguments.removeAll { $0 == "LAND" } } else { XCUIDevice.shared.orientation = .portrait }
            app.launchArguments = arguments
            app.launchEnvironment["TZ"] = "Europe/London"
            app.launch()
            _ = app.staticTexts.firstMatch.waitForExistence(timeout: 40)
            var log = ""
            for step in (parts.count > 2 ? parts[2] : "sleep 2; shot; tree; audit").components(separatedBy: "; ") {
                let word = step.prefix { $0 != " " }, rest = String(step.dropFirst(word.count + 1))
                let started = Date()
                switch word {
                case "sleep": Thread.sleep(forTimeInterval: Double(rest) ?? 1)
                case "wait": if !find(rest, in: app).waitForExistence(timeout: 30) { log += "NO \(rest)\n" }
                case "tap":
                    let e = find(rest, in: app)
                    if e.waitForExistence(timeout: 10) { e.tap(); Thread.sleep(forTimeInterval: 0.8) } else { log += "NO \(rest) to tap\n" }
                case "tapid":
                    let e = app.descendants(matching: .any)[rest].firstMatch
                    if e.waitForExistence(timeout: 10) { e.tap(); Thread.sleep(forTimeInterval: 0.8) } else { log += "NO id \(rest) to tap\n" }
                case "type": app.typeText(rest.replacingOccurrences(of: "\\n", with: "\n")); Thread.sleep(forTimeInterval: 0.5)
                case "key": app.typeKey(rest == "space" ? " " : rest, modifierFlags: []); Thread.sleep(forTimeInterval: 0.5)
                case "up": app.swipeUp(velocity: .slow); Thread.sleep(forTimeInterval: 0.7)
                case "down": app.swipeDown(velocity: .slow); Thread.sleep(forTimeInterval: 0.7)
                case "by":
                    let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
                    from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -(Double(rest) ?? 60))), withVelocity: .slow, thenHoldForDuration: 0.4)
                    Thread.sleep(forTimeInterval: 0.6)
                case "end": for _ in 0..<(Int(rest) ?? 6) { app.swipeUp(velocity: .fast) }; Thread.sleep(forTimeInterval: 1)
                case "shot": try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(place)\(rest.isEmpty ? "" : "-" + rest).png"))
                case "tree":
                    var words = ""
                    if let s = try? app.snapshot() { dump(s, 0, &words) }
                    try? words.write(toFile: "\(out)/\(place)\(rest.isEmpty ? "" : "-" + rest).tree", atomically: true, encoding: .utf8)
                case "audit":
                    var kinds: XCUIAccessibilityAuditType = [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]
                    if rest.contains("all") { kinds.formUnion([.dynamicType, .textClipped]) }
                    if rest.contains("clip") { kinds = [.textClipped, .elementDetection] }
                    do {
                        try app.performAccessibilityAudit(for: kinds) { issue in
                            let e = issue.element
                            log += "AUDIT \(issue.auditType.rawValue) \(issue.compactDescription) | \(e.map { "\($0.elementType.rawValue) '\($0.label)' \($0.frame)" } ?? "no element")\n"
                            return true
                        }
                    } catch { log += "AUDIT THREW \(error)\n" }
                default: log += "? \(step)\n"
                }
                let took = Date().timeIntervalSince(started)
                if took > 15 { log += "SLOW \(step) \(took)\n" }
            }
            try? log.write(toFile: "\(out)/\(place).log", atomically: true, encoding: .utf8)
            if app.state != .runningForeground { try? "NOT RUNNING".write(toFile: "\(out)/\(place).dead", atomically: true, encoding: .utf8) }
        }
    }
}
