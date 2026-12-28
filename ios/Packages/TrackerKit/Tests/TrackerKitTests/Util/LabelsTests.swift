// Tracker colours (docs/ios/port/04-utils-core.md §2.13, §3.3, vectors §5.12;
// C-23 and C-283; `src/utils/labels.js`, `src/ui/labels.js`,
// `src/utils/trackerGlyph.js#colorIdOf`; check-checkin.mjs and
// check-glyphs.mjs). Every row was computed by Node 22 from the web's
// `labelOf` and `colorIdOf` after D-36 (a hex is itself, no longer its
// nearest label), the record forms (`labelOf({ value: { color } })`) too.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LabelsTests {
    /// A row's colour: a named id or a hex, as the JS answers it.
    static func colour(_ id: String?) -> TrackerLabel? { id.flatMap(TrackerLabel.init(rawValue:)) }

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
        // A hex is its own name (labels.js `labelName`).
        #expect(TrackerLabels.labelName(.custom("#12a594")) == "#12A594")
        for entry in TrackerLabels.labels { #expect(TrackerLabels.labelName(entry.id) == entry.name) }
    }

    @Test func labelOfSpecRows() {
        // 04 §5.12 (the raw forms; `{}` is a record).
        let rows: [(String?, String?)] = [
            ("brick", "brick"), (" Slate ", "slate"), ("#3E6CA0", "#3E6CA0"), ("#888888", "#888888"), ("grey", nil), (nil, nil),
            ("moss", "moss"),
            ("#c0392b", "#C0392B"), ("#e67e22", "#E67E22"), ("#f1c40f", "#F1C40F"), ("#27ae60", "#27AE60"), ("#8e44ad", "#8E44AD"),
            ("#fff", "#FFFFFF"), ("#000", "#000000"), ("#a0522d", "#A0522D"), ("#abc", "#AABBCC"), ("#7fff00", "#7FFF00"),
            ("#ff00ff", "#FF00FF"), ("#00ffff", "#00FFFF"), ("#0000ff", "#0000FF"), ("Brick", "brick"), (" MOSS ", "moss"),
            ("gray", nil), ("#12345", nil),
        ]
        for (raw, want) in rows {
            #expect(TrackerLabels.labelOf(raw)?.rawValue == want, "labelOf(\(String(describing: raw)))")
            #expect(TrackerLabels.labelOf(raw) == Self.colour(want), "labelOf(\(String(describing: raw)))")
        }
        // Every id reads as itself (check-checkin).
        for id in TrackerLabels.ids { #expect(TrackerLabels.labelOf(id.rawValue) == id) }
    }

    @Test func labelOfNodeRows() {
        let rows: [(String, String?)] = [
            // Case, JS whitespace (not U+0085 or U+200B), and U+212A KELVIN SIGN, which JS lower-cases to "k".
            ("\u{212A}raft", "kraft"), ("KRAFT", "kraft"), ("\u{00A0}moss\u{3000}", "moss"), ("\u{FEFF}plum", "plum"),
            ("\u{0085}plum", nil), ("\u{200B}plum", nil), ("brick\n", "brick"), ("gReY", nil), ("GRAY", nil), ("None", nil),
            (" none ", nil), ("teal", nil), ("", nil), ("   ", nil), ("brick\u{0301}", nil), ("\u{FF41}\u{FF42}\u{FF43}", nil),
            // A hex has its "#": without one it is no colour (`labelOf`, not `normalizeHex`).
            ("abc", nil), ("##abc", nil), ("ABCDEF", nil), ("x#abc", nil), ("#", nil), ("# abc", nil),
            // Three digits or six, trimmed (JS `trim`), upper case, three doubled.
            (" #3e6ca0 ", "#3E6CA0"), ("#fff ", "#FFFFFF"), ("#FFF", "#FFFFFF"), ("\u{00A0}#AbC\u{3000}", "#AABBCC"),
            ("#abc\n", "#AABBCC"), ("\t#0f0", "#00FF00"),
            // No other length, no alpha, ASCII digits only, UTF-16 units.
            ("#3E6CA", nil), ("#3E6CA0F", nil), ("#3E6CA0FF", nil), ("#ab", nil), ("#abcd", nil), ("#ggg", nil),
            ("#12345g", nil), ("#ab\u{0301}c", nil), ("#a\u{1F600}", nil), ("#\u{0661}\u{0662}\u{0663}", nil),
            ("#\u{FF41}\u{FF42}\u{FF43}", nil),
            // What once read as a label, or as none, by its hue: itself now.
            ("#ff0000", "#FF0000"), ("#6b6a75", "#6B6A75"), ("#fefefe", "#FEFEFE"), ("#003c19", "#003C19"),
        ]
        for (raw, want) in rows {
            #expect(TrackerLabels.labelOf(raw)?.rawValue == want, "labelOf(\(raw.unicodeScalars.map { String($0.value, radix: 16) }))")
        }
    }

    @Test func recordFormsNodeRows() {
        // Node 22: labelOf(tracker) and colorIdOf(tracker) read value.color
        // through String(raw); 123 is "123", which has no "#".
        func record(_ value: JSONObject) -> TrackerRef {
            RepoRecord(uri: "at://did:plc:x/app.ethogram.number/3k", rkey: "3k",
                       collection: "app.ethogram.number", value: value)
        }
        let rows: [(TrackerRef?, String?, String)] = [
            (record(["color": "brick"]), "brick", "brick"),
            (record([:]), nil, "grey"),
            (record(["color": .null]), nil, "grey"),
            (record(["color": "  MOSS "]), "moss", "moss"),
            (record(["color": ["plum"]]), "plum", "plum"),
            (record(["color": 123]), nil, "grey"),
            (record(["color": "#c0392b"]), "#C0392B", "#C0392B"),
            (record(["color": true]), nil, "grey"),
            (record(["color": [:]]), nil, "grey"),
            (record(["color": ["#abc"]]), "#AABBCC", "#AABBCC"),
            (record(["color": "#12A594"]), "#12A594", "#12A594"),
            (nil, nil, "grey"),
        ]
        for (tracker, label, color) in rows {
            #expect(TrackerLabels.labelOf(tracker)?.rawValue == label, "labelOf(\(String(describing: tracker?.value)))")
            #expect(TrackerLabels.colorIdOf(tracker).rawValue == color, "colorIdOf(\(String(describing: tracker?.value)))")
        }
    }

    @Test func colorIdOfRows() {
        // check-glyphs.mjs "colorIdOf: the label or the hex, else grey" (the raw forms).
        let rows: [(String?, String)] = [
            ("brick", "brick"), (" Slate ", "slate"), ("#3E6CA0", "#3E6CA0"), ("#888888", "#888888"), ("grey", "grey"),
            ("teal", "grey"), ("", "grey"), (nil, "grey"), ("moss", "moss"),
        ]
        for (raw, want) in rows {
            #expect(TrackerLabels.colorIdOf(raw).rawValue == want, "colorIdOf(\(String(describing: raw)))")
        }
        for id in TrackerLabels.ids { #expect(TrackerLabels.colorIdOf(id.rawValue) == id) }
    }

    @Test func codable() throws {
        let data = try JSONEncoder().encode([TrackerLabel.grey, .mustard])
        #expect(String(decoding: data, as: UTF8.self) == "[\"grey\",\"mustard\"]")
        #expect(try JSONDecoder().decode([TrackerLabel].self, from: data) == [.grey, .mustard])
    }
}
