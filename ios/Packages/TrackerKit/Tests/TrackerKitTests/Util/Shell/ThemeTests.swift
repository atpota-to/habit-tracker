import Foundation
import Testing
import TrackerKit

/// 11 §2.13 and `app/theme.js`, then `js-shell-words.json`'s `theme`.
@Suite struct ThemeTests {
    @Test func choices() {
        #expect(Theme.storageKey == "ui-theme")
        #expect(Theme.choices == [.system, .light, .dark])
        #expect(Theme.choice("system") == .system)
        #expect(Theme.choice("light") == .light)
        #expect(Theme.choice("dark") == .dark)
        // Anything else, and nothing, is System.
        for stored in ["Dark", "LIGHT", "", " dark", "sepia", "auto"] {
            #expect(Theme.choice(stored) == .system, "\(stored)")
        }
        #expect(Theme.choice(nil) == .system)
    }

    @Test func resolve() {
        #expect(Theme.resolve(.light, system: .dark) == .light)
        #expect(Theme.resolve(.dark, system: .light) == .dark)
        // System follows the device.
        #expect(Theme.resolve(.system, system: .light) == .light)
        #expect(Theme.resolve(.system, system: .dark) == .dark)
    }

    /// The page's colours for launch: white, and #131218 in dark.
    @Test func pageColors() {
        #expect(Theme.pageColor(.light) == RGBA(r: 255, g: 255, b: 255))
        #expect(Theme.pageColor(.dark) == RGBA(r: 19, g: 18, b: 24))
        #expect(Theme.pageColor(.light) == RGBA(hex: "#FFFFFF"))
        #expect(Theme.pageColor(.dark) == RGBA(hex: "#131218"))
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var theme: Values

        struct Values: Decodable {
            var key: String
            var choices: [String]
            var pageColors: [String: String]
            var resolve: [Row]
        }
        struct Row: Decodable { var choice: String?; var system: String; var r: String }
    }

    /// `rgb(19, 18, 24)` as a colour.
    private static func color(css: String) -> RGBA? {
        guard css.hasPrefix("rgb("), css.hasSuffix(")") else { return nil }
        let parts = css.dropFirst(4).dropLast().split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard parts.count == 3, let r = parts[0], let g = parts[1], let b = parts[2] else { return nil }
        return RGBA(r: r, g: g, b: b)
    }

    @Test func matchesJS() throws {
        let fixture: Fixture = try JSShellFixture.load("js-shell-words")
        let theme = fixture.theme
        #expect(Theme.storageKey == theme.key)
        #expect(Theme.choices.map(\.rawValue) == theme.choices)
        #expect(Set(theme.pageColors.keys) == Set(TokenTheme.allCases.map(\.rawValue)))
        for token in TokenTheme.allCases {
            let css = try #require(theme.pageColors[token.rawValue])
            #expect(Theme.pageColor(token) == Self.color(css: css), "PAGE_COLORS.\(token.rawValue) is \(css)")
        }
        var rows = Mismatches()
        for row in theme.resolve {
            let system = try #require(TokenTheme(rawValue: row.system))
            rows.check(Theme.resolve(Theme.choice(row.choice), system: system).rawValue, row.r, "resolveTheme(\(JSShellFixture.show(row.choice))) on a \(row.system) device")
        }
        rows.report("Theme.resolve")
        #expect(rows.checked >= 20)
    }
}
