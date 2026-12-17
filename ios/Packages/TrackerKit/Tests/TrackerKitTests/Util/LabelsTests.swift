// Tracker labels (docs/ios/port/04-utils-core.md §2.13, §3.3, vectors §5.12;
// C-23; `src/utils/labels.js`, `src/ui/labels.js`,
// `src/utils/trackerGlyph.js#colorIdOf`; check-checkin.mjs and
// check-glyphs.mjs). The rows marked Node were computed by Node 22 at web
// ddecb23, the record forms (`labelOf({ value: { color } })`, `{}`) too.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LabelsTests {
    @Test func theSevenAndTheSix() {
        #expect(TrackerLabel.allCases.map(\.rawValue) == ["brick", "slate", "mustard", "moss", "plum", "kraft", "grey"])
        #expect(TrackerLabel.allCases.map(\.displayName) == ["Brick", "Slate", "Mustard", "Moss", "Plum", "Kraft", "Grey"])
        #expect(TrackerLabels.ids == [.brick, .slate, .mustard, .moss, .plum, .kraft])
        #expect(TrackerLabels.labels.map(\.name) == ["Brick", "Slate", "Mustard", "Moss", "Plum", "Kraft"])
        #expect(TrackerLabels.labels.map(\.hue) == [10, 212, 46, 78, 313, 35])
        // The views' order (Swatches) is the stored ids', then grey.
        #expect(Array(TrackerLabel.allCases.prefix(6)) == TrackerLabels.ids)
    }

    @Test func labelNames() {
        #expect(TrackerLabels.labelName(.plum) == "Plum")
        #expect(TrackerLabels.labelName(nil) == "None")
        #expect(TrackerLabels.labelName(.grey) == "None")
        for entry in TrackerLabels.labels { #expect(TrackerLabels.labelName(entry.id) == entry.name) }
    }

    @Test func labelOfSpecRows() {
        // 04 §5.12 (the raw forms; `{}` is a record).
        let rows: [(String?, TrackerLabel?)] = [
            ("brick", .brick), (" Slate ", .slate), ("#3E6CA0", .slate), ("#888888", nil), ("grey", nil), (nil, nil),
            ("moss", .moss),
            ("#c0392b", .brick), ("#e67e22", .kraft), ("#f1c40f", .mustard), ("#27ae60", .slate), ("#8e44ad", .plum),
            ("#fff", nil), ("#000", nil), ("#a0522d", .brick), ("#abc", .slate), ("#7fff00", .moss), ("#ff00ff", .plum),
            ("#00ffff", .slate), ("#0000ff", .slate), ("Brick", .brick), (" MOSS ", .moss), ("gray", nil), ("#12345", nil),
        ]
        for (raw, want) in rows {
            #expect(TrackerLabels.labelOf(raw) == want, "labelOf(\(String(describing: raw)))")
        }
        // Every id reads as itself (check-checkin).
        for id in TrackerLabels.ids { #expect(TrackerLabels.labelOf(id.rawValue) == id) }
    }

    @Test func labelOfNodeRows() {
        let rows: [(String, TrackerLabel?)] = [
            // Case, JS whitespace (not U+0085 or U+200B), and U+212A KELVIN SIGN, which JS lower-cases to "k".
            ("\u{212A}raft", .kraft), ("KRAFT", .kraft), ("\u{00A0}moss\u{3000}", .moss), ("\u{FEFF}plum", .plum),
            ("\u{0085}plum", nil), ("\u{200B}plum", nil), ("brick\n", .brick), ("gReY", nil), ("GRAY", nil), ("None", nil),
            (" none ", nil), ("teal", nil), ("", nil), ("   ", nil), ("brick\u{0301}", nil), ("\u{FF41}\u{FF42}\u{FF43}", nil),
            // Hex forms: one "#" is optional, 3 or 6 digits, trimmed.
            ("abc", .slate), ("##abc", nil), ("ABCDEF", .slate), (" #3e6ca0 ", .slate), ("#3E6CA", nil), ("#3E6CA0F", nil),
            ("#3E6CA0FF", nil), ("#ab", nil), ("#abcd", nil), ("#ggg", nil), ("#12345g", nil), ("x#abc", nil), ("#", nil),
            ("#ab\u{0301}c", nil), ("#a\u{1F600}", nil), ("#fff ", nil), ("#FFF", nil),
            // Hues.
            ("#ff0000", .brick), ("#ff8000", .kraft), ("#ffff00", .mustard), ("#00ff00", .moss), ("#800000", .brick),
            ("#808000", .mustard), ("#ff1a00", .brick), ("#ff9500", .kraft), ("#ffd500", .mustard), ("#d9ff00", .moss),
            ("#e0e0ff", .slate),
            // The labels' own solids are not their own hues.
            ("#c8432b", .brick), ("#2563c9", .slate), ("#f2b53a", .kraft), ("#1f7a50", .slate), ("#5b47d6", .slate),
            ("#8a6f4a", .kraft), ("#6b6a75", nil),
            // Saturation under 0.12, lightness under 0.08 or over 0.94: no label.
            ("#fefefe", nil), ("#f0f0f0", nil), ("#141414", nil), ("#f1eeee", nil), ("#f2eded", .brick), ("#0f0b0b", nil),
            ("#150a0a", nil), ("#efe6e6", .brick), ("#f5ecec", nil),
            // Hue 145 is 67° from moss and from slate: the first in LABELS order (slate) wins.
            ("#003c19", .slate), ("#00b44b", .slate), ("#05f569", .slate),
        ]
        for (raw, want) in rows {
            #expect(TrackerLabels.labelOf(raw) == want, "labelOf(\(raw.unicodeScalars.map { String($0.value, radix: 16) }))")
        }
    }

    @Test func recordFormsNodeRows() {
        // Node 22: labelOf(tracker) and colorIdOf(tracker) read value.color
        // through String(raw); 123 is "123", the hex #112233.
        func record(_ value: JSONObject) -> TrackerRef {
            RepoRecord(uri: "at://did:plc:x/to.atpota.tracker.number/3k", rkey: "3k",
                       collection: "to.atpota.tracker.number", value: value)
        }
        let rows: [(TrackerRef?, TrackerLabel?, TrackerLabel)] = [
            (record(["color": "brick"]), .brick, .brick),
            (record([:]), nil, .grey),
            (record(["color": .null]), nil, .grey),
            (record(["color": "  MOSS "]), .moss, .moss),
            (record(["color": ["plum"]]), .plum, .plum),
            (record(["color": 123]), .slate, .slate),
            (record(["color": "#c0392b"]), .brick, .brick),
            (record(["color": true]), nil, .grey),
            (record(["color": [:]]), nil, .grey),
            (nil, nil, .grey),
        ]
        for (tracker, label, color) in rows {
            #expect(TrackerLabels.labelOf(tracker) == label, "labelOf(\(String(describing: tracker?.value)))")
            #expect(TrackerLabels.colorIdOf(tracker) == color, "colorIdOf(\(String(describing: tracker?.value)))")
        }
    }

    @Test func colorIdOfRows() {
        // check-glyphs.mjs "colorIdOf: the label, else grey" (the raw forms).
        let rows: [(String?, TrackerLabel)] = [
            ("brick", .brick), (" Slate ", .slate), ("#3E6CA0", .slate), ("#888888", .grey), ("grey", .grey),
            ("teal", .grey), ("", .grey), (nil, .grey), ("moss", .moss),
        ]
        for (raw, want) in rows {
            #expect(TrackerLabels.colorIdOf(raw) == want, "colorIdOf(\(String(describing: raw)))")
        }
        for id in TrackerLabels.ids { #expect(TrackerLabels.colorIdOf(id.rawValue) == id) }
    }

    @Test func hueArithmetic() throws {
        // labels.js hexToHsl, the JS's own numbers (Node).
        let red = try #require(TrackerLabels.hsl(ofHex: "#ff0000"))
        #expect(red.h == 0 && red.s == 1 && red.l == 0.5)
        let tie = try #require(TrackerLabels.hsl(ofHex: "#003c19"))
        #expect(tie.h == 145)
        // max === r with g < b: JS % keeps the sign, then +360.
        let rose = try #require(TrackerLabels.hsl(ofHex: "#ff0080"))
        #expect(rose.h == 329.88235294117646)
        let grey = try #require(TrackerLabels.hsl(ofHex: "888"))
        #expect(grey.h == 0 && grey.s == 0)
        #expect(TrackerLabels.hsl(ofHex: "#12345") == nil)
    }

    @Test func codable() throws {
        let data = try JSONEncoder().encode([TrackerLabel.grey, .mustard])
        #expect(String(decoding: data, as: UTF8.self) == "[\"grey\",\"mustard\"]")
        #expect(try JSONDecoder().decode([TrackerLabel].self, from: data) == [.grey, .mustard])
    }
}
