// A colour of the owner's own (web D-37; docs/ios/port/10-design-system.md
// §3.3.1; `src/utils/customColor.js`). `custom-colours.json` is what
// `ios/Tools/export-tokens.mjs` wrote from the web's `customRoles` over the
// colours `scripts/design/check-tokens.mjs` sweeps: every colour's roles are
// compared through one digest, one colour in twenty line by line, and each
// swept colour is then held to the contrast pairs the seven labels are.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CustomColorTests {
    struct Fixture {
        let roles: [String]
        let colours: [String]
        let nudged: Int
        let digest: String
        let sample: [String]
        let read: [JSONObject]
        let tintShows: JSONObject

        static let shared: Fixture? = try? {
            let json = try TrackerJSON.decode(Fixtures.data("custom-colours.json")).objectValue ?? [:]
            func strings(_ key: String) -> [String] { (json[key]?.arrayValue ?? []).compactMap(\.stringValue) }
            return Fixture(
                roles: strings("roles"), colours: strings("colours"), nudged: json["nudged"]?.intValue ?? -1,
                digest: json["digest"]?.stringValue ?? "", sample: strings("sample"),
                read: (json["read"]?.arrayValue ?? []).compactMap(\.objectValue), tintShows: json["tintShows"]?.objectValue ?? [:])
        }()
    }

    /// A colour's line, as the exporter writes one.
    static func line(_ r: CustomColorRoles) -> String {
        func roles(_ theme: ThemedColor.Theme) -> String {
            LabelRole.allCases.map { r.colors[$0][theme].hexString }.joined(separator: ",")
        }
        return [r.hex, r.solid, r.nudged ? "1" : "0", r.onDark ? "1" : "0", roles(.light), roles(.dark)].joined(separator: "|")
    }

    @Test func rolesAreTheWebsInItsOrder() throws {
        let fixture = try #require(Fixture.shared)
        #expect(fixture.roles == LabelRole.allCases.map(\.rawValue))
        #expect(fixture.tintShows["light"]?.doubleValue == CustomColor.tintShows(.light))
        #expect(fixture.tintShows["dark"]?.doubleValue == CustomColor.tintShows(.dark))
    }

    /// One colour in twenty, each role beside the web's.
    @Test func sampledColoursLineByLine() throws {
        let fixture = try #require(Fixture.shared)
        #expect(fixture.sample.count == 356)
        for expected in fixture.sample {
            let hex = String(expected.prefix(7))
            let roles = try #require(CustomColor.roles(hex), "\(hex)")
            #expect(Self.line(roles) == expected, "\(hex)")
        }
    }

    /// Every swept colour: the same roles as the web's, by one digest, and
    /// as many drawn a shade off the pick.
    @Test func everySweptColourMatchesTheWeb() throws {
        let fixture = try #require(Fixture.shared)
        #expect(fixture.colours.count == 7102)
        var lines: [String] = []
        var nudged = 0
        for hex in fixture.colours {
            let roles = try #require(CustomColor.roles(hex), "\(hex)")
            if roles.nudged { nudged += 1 }
            lines.append(Self.line(roles))
        }
        #expect(nudged == fixture.nudged)
        let digest = SHA256.hash(Array(lines.joined(separator: "\n").utf8)).map { byte in
            let text = String(byte, radix: 16)
            return text.count < 2 ? "0" + text : text
        }.joined()
        #expect(digest == fixture.digest)
    }

    /// check-tokens' sweep, here: every pair it asserts for a label holds for
    /// every swept colour in both themes, and a tile of its tint shows.
    @Test func everySweptColourKeepsTheLabelsContrast() throws {
        let fixture = try #require(Fixture.shared)
        let pairs = ContrastPairs.all.filter(\.labels)
        var checks = 0
        var failures: [String] = []
        for hex in fixture.colours {
            let label = try #require(TrackerLabel.custom(hex), "\(hex)")
            for theme in ThemedColor.Theme.allCases {
                let tint = LabelTokens.color(.tint, label)[theme]
                checks += 1
                if Contrast.ratio(tint, NeutralTokens.page[theme]) < CustomColor.tintShows(theme) {
                    failures.append("\(hex) \(theme): its tint \(tint.hexString) does not show on the page")
                }
                for pair in pairs {
                    let check = try #require(ContrastPairs.evaluate(pair, theme: theme, label: label), "\(hex) \(pair.fg) on \(pair.bg)")
                    checks += 1
                    if check.ratio < pair.min { failures.append("\(hex) \(theme): \(pair.fg) on \(pair.bg) is \(jsToFixed(check.ratio, 2))") }
                }
            }
        }
        // check-tokens prints "340896 more over 7102 custom colours".
        #expect(checks == 340_896)
        #expect(failures.isEmpty, "\(failures.prefix(10))")
    }

    /// The pairs iOS draws that check-tokens doesn't list (C-191: a route's
    /// line on `--sunken`), for a colour of the owner's own. `--sunken` is
    /// not one of the surfaces `customColor.js` works a mark out against, so
    /// this is measured here, not inherited: over the sweep, none is under.
    @Test func aRouteOnSunken() throws {
        let fixture = try #require(Fixture.shared)
        var under: [String] = []
        for hex in fixture.colours {
            let label = try #require(TrackerLabel.custom(hex))
            for theme in ThemedColor.Theme.allCases {
                for pair in ContrastPairs.iosOnly {
                    let check = try #require(ContrastPairs.evaluate(pair, theme: theme, label: label))
                    if check.ratio < pair.min { under.append("\(hex) \(theme): \(pair.fg) on \(pair.bg) is \(jsToFixed(check.ratio, 2))") }
                }
            }
        }
        #expect(under.isEmpty, "\(under.prefix(10))")
    }

    // MARK: Reading a hex

    @Test func normalizeHexAndIsCustomColor() throws {
        let fixture = try #require(Fixture.shared)
        #expect(fixture.read.count == 17)
        for row in fixture.read {
            let value = try #require(row["value"]?.stringValue)
            #expect(CustomColor.normalizeHex(value) == row["hex"]?.stringValue, "normalizeHex(\(value))")
            #expect(CustomColor.isCustomColor(value) == (row["isCustom"]?.boolValue ?? false), "isCustomColor(\(value))")
            #expect(TrackerLabels.labelOf(value)?.rawValue == row["label"]?.stringValue, "labelOf(\(value))")
        }
        #expect(CustomColor.normalizeHex(nil) == nil)
        #expect(!CustomColor.isCustomColor(nil))
        #expect(CustomColor.roles("brick") == nil)
        #expect(CustomColor.roles(nil) == nil)
    }

    @Test func aPickedColourAndADrawnOne() throws {
        // A colour white reads on is drawn as picked.
        let plain = try #require(CustomColor.roles("#C2267A"))
        #expect(plain.hex == "#C2267A")
        #expect(plain.solid == "#C2267A")
        #expect(!plain.nudged)
        #expect(plain.onDark)
        // The record's form, any way it is written.
        #expect(CustomColor.roles(" #c2267a ") == plain)
        // A second ask answers the same roles.
        #expect(CustomColor.roles("#C2267A") == plain)
    }

    @Test func theCacheIsEmptiedNotOutgrown() throws {
        // More colours than it keeps, then one of the first again.
        let first = try #require(CustomColor.roles("#010203"))
        for n in 0 ..< 900 {
            let text = String(n * 7919 % 0xFFFFFF, radix: 16, uppercase: true)
            #expect(CustomColor.roles("#" + String(repeating: "0", count: 6 - text.count) + text) != nil)
        }
        #expect(CustomColor.roles("#010203") == first)
    }

    // MARK: A label that is a hex

    @Test func aLabelCanBeAHex() throws {
        let label = try #require(TrackerLabel(rawValue: "#c2267a"))
        #expect(label.rawValue == "#C2267A")
        #expect(label.isCustom)
        #expect(label.hex == "#C2267A")
        #expect(label.displayName == "#C2267A")
        #expect(TrackerLabels.labelName(label) == "#C2267A")
        #expect(label == TrackerLabel.custom("#C2267A"))
        #expect(!TrackerLabel.allCases.contains(label))
        #expect(TrackerLabel(rawValue: "C2267A") == nil)
        #expect(TrackerLabel(rawValue: "Brick") == nil)
        #expect(TrackerLabel.custom("brick") == nil)
        for named in TrackerLabel.allCases {
            #expect(!named.isCustom)
            #expect(named.hex == nil)
            #expect(TrackerLabel(rawValue: named.rawValue) == named)
        }
        // Its roles are the ones worked out for it; a named one's are written out.
        #expect(LabelTokens.colors(label) == CustomColor.roles("#C2267A")?.colors)
        #expect(LabelTokens.colors(.brick) == LabelTokens.brick)
        #expect(LabelTokens.color(.solid, label).light == RGBA(0xC2267A))
    }

    @Test func aHexLabelIsOneStringInJSON() throws {
        let label = try #require(TrackerLabel.custom("#12a594"))
        let data = try JSONEncoder().encode([label, .moss])
        #expect(String(decoding: data, as: UTF8.self) == "[\"#12A594\",\"moss\"]")
        #expect(try JSONDecoder().decode([TrackerLabel].self, from: data) == [label, .moss])
        #expect(throws: DecodingError.self) { try JSONDecoder().decode([TrackerLabel].self, from: Data("[\"teal\"]".utf8)) }
    }
}
