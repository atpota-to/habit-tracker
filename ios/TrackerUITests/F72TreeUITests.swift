import XCTest

/// Scratch, never committed: what VoiceOver reads on each screen, in order, and what is under 44 points.
nonisolated final class F72TreeUITests: XCTestCase {
    private static let out = "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/f72-a/tree/"

    private static let words: [XCUIElement.ElementType: String] = [
        .button: "button", .link: "link", .staticText: "text", .image: "image", .textField: "field", .textView: "area", .switch: "switch",
        .secureTextField: "field", .searchField: "search", .slider: "slider", .datePicker: "date", .menuButton: "menu", .tab: "tab",
        .toggle: "toggle", .segmentedControl: "segments", .other: "other", .checkBox: "check", .stepper: "stepper", .popUpButton: "popup",
    ]

    @MainActor private func dump(_ name: String, _ arguments: [String], waitFor: String) throws {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launchEnvironment["TZ"] = "Europe/London"
        app.launch()
        _ = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", waitFor)).firstMatch.waitForExistence(timeout: 40)
        sleep(1)
        var lines: [String] = []
        func walk(_ e: any XCUIElementSnapshot, _ depth: Int) {
            let says = !e.label.isEmpty || (e.value as? String)?.isEmpty == false || !e.identifier.isEmpty
            let kind = Self.words[e.elementType] ?? "\(e.elementType.rawValue)"
            if says || [.button, .link, .textField, .textView, .switch].contains(e.elementType) {
                let f = e.frame, acts = [.button, .link, .textField, .textView, .switch, .slider].contains(e.elementType)
                let small = acts && (f.width < 43.5 || f.height < 43.5) ? "  <<< SMALL" : ""
                let value = (e.value as? String).map { $0.isEmpty ? "" : " = \($0)" } ?? ""
                lines.append(String(repeating: " ", count: min(depth, 30) / 3) + "\(kind) “\(e.label)”\(value)\(e.isSelected ? " [selected]" : "")\(e.isEnabled ? "" : " [off]")\(e.placeholderValue.map { $0.isEmpty ? "" : " ph:\($0)" } ?? "") (\(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height)))\(small)")
            }
            for child in e.children { walk(child, depth + 1) }
        }
        walk(try app.snapshot(), 0)
        let kind = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        try lines.joined(separator: "\n").write(toFile: Self.out + "\(name)-\(kind).txt", atomically: true, encoding: .utf8)
    }

    @MainActor func testTreesIn() throws {
        try dump("landing", ["-fixture", "signed-out"], waitFor: "Track anything")
        try dump("signin", ["-fixture", "signed-out", "-route", "/sign-in"], waitFor: "Your handle")
        try dump("create", ["-fixture", "signed-out", "-route", "/create-account"], waitFor: "Blacksky")
        try dump("fr-ideas", ["-fixture", "first-run", "-first-run", "picked"], waitFor: "keep track of")
        try dump("fr-you", ["-fixture", "first-run", "-first-run", "you"], waitFor: "How friends see you")
        try dump("fr-setup", ["-fixture", "first-run", "-first-run", "setup"], waitFor: "When should")
        try dump("home", ["-fixture", "default"], waitFor: "to go")
        try dump("home-done", ["-fixture", "evening:done"], waitFor: "Logged today")
        try dump("checkins", ["-fixture", "default", "-route", "/check-ins"], waitFor: "Pause all")
        try dump("setup", ["-fixture", "default", "-route", "/check-ins/evening"], waitFor: "Ask about")
    }

    @MainActor func testTreesLog() throws {
        for step in 0 ... 5 { try dump("card-\(step)", ["-fixture", "evening:\(step)", "-route", "checkin:evening"], waitFor: "\(step + 1) of 6") }
        try dump("done", ["-fixture", "evening:done", "-route", "/check-in/evening/done"], waitFor: "today.")
        for name in ["Run", "Garden log", "Strength", "Reading"] {
            try dump("log-\(name)", ["-fixture", "default", "-route", "/trackers", "-sheet", "log:\(name)"], waitFor: "Yesterday")
        }
        try dump("pub-challenge", ["-fixture", "signed-out", "-social", "-route", "challenge:Autumn kilometres"], waitFor: "Standings")
        try dump("pub-activity", ["-fixture", "signed-out", "-social", "-route", "activity:Mira/Run"], waitFor: "Canal")
    }
}
