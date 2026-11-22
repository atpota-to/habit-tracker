import Foundation
import Testing
import TrackerKit

/// utils/labels.js (04 §2.13, vectors §5.12; 10 §9.1; 00 C-23).
@Suite struct LabelsTests {
    // MARK: 04 §5.12

    /// `{}` in the spec's row is a tracker with no `color`: a nil raw value,
    /// as the row's own nil is.
    @Test func labelOfFirstRow() {
        let row: [(String?, TrackerLabel?)] = [
            ("brick", .brick), (" Slate ", .slate), ("#3E6CA0", .slate), ("#888888", nil), (nil, nil),
            ("grey", nil), (nil, nil), ("moss", .moss),
        ]
        for (raw, expected) in row {
            #expect(TrackerLabels.labelOf(raw) == expected, "\(raw ?? "nil")")
        }
    }

    @Test func labelOfSecondRow() {
        let row: [(String, TrackerLabel?)] = [
            ("#c0392b", .brick), ("#e67e22", .kraft), ("#f1c40f", .mustard), ("#27ae60", .slate),
            ("#8e44ad", .plum), ("#fff", nil), ("#000", nil), ("#a0522d", .brick), ("#abc", .slate),
            ("#7fff00", .moss), ("#ff00ff", .plum), ("#00ffff", .slate), ("#0000ff", .slate), ("Brick", .brick),
            (" MOSS ", .moss), ("gray", nil), ("#12345", nil),
        ]
        for (raw, expected) in row {
            #expect(TrackerLabels.labelOf(raw) == expected, "\(raw)")
        }
    }

    @Test func labelIdsAndNames() {
        // LABEL_IDS: the six, in picker order. Grey is not one of them.
        #expect(TrackerLabels.labels.map(\.id) == [.brick, .slate, .mustard, .moss, .plum, .kraft])
        #expect(TrackerLabels.labels.map(\.name) == ["Brick", "Slate", "Mustard", "Moss", "Plum", "Kraft"])
        #expect(TrackerLabels.labels.map(\.hue) == [10, 212, 46, 78, 313, 35])
        #expect(TrackerLabels.labelName(.plum) == "Plum")
        #expect(TrackerLabels.labelName(nil) == "None")
    }

    // MARK: 10 §9.1

    @Test(arguments: [
        ("#3E6CA0", TrackerLabel.slate), ("#abc", .slate), ("#C8432B", .brick), ("#888888", .grey), ("#fff", .grey),
        ("#000", .grey), ("#c8432b80", .grey), ("teal", .grey), ("grey", .grey), ("gray", .grey), ("none", .grey),
        ("", .grey), (" MOSS ", .moss),
    ] as [(String, TrackerLabel)])
    func colorIdOfIsTheLabelOrGrey(raw: String, expected: TrackerLabel) {
        #expect(TrackerLabels.colorIdOf(raw) == expected)
        // labelOf never answers grey: it answers nil.
        #expect(TrackerLabels.labelOf(raw) == (expected == .grey ? nil : expected))
    }

    // MARK: 00 C-23

    @Test func trackerLabelIsTheSevenInSwatchesOrder() {
        #expect(TrackerLabel.allCases == [.brick, .slate, .mustard, .moss, .plum, .kraft, .grey])
        #expect(TrackerLabel.allCases.map(\.rawValue) == ["brick", "slate", "mustard", "moss", "plum", "kraft", "grey"])
        #expect(TrackerLabel.allCases.map(\.displayName) == ["Brick", "Slate", "Mustard", "Moss", "Plum", "Kraft", "Grey"])
        // The picker says "Grey"; the JS's labelName says "None" for it.
        #expect(TrackerLabel.grey.displayName == "Grey")
        #expect(TrackerLabels.labelName(.grey) == "None")
        for label in TrackerLabels.labels {
            #expect(TrackerLabels.labelName(label.id) == label.id.displayName)
            // An id names itself, and so does each hue.
            #expect(TrackerLabels.labelOf(label.id.rawValue) == label.id)
            #expect(TrackerLabels.colorIdOf(label.id.rawValue) == label.id)
        }
        #expect(TrackerLabels.colorIdOf(nil as String?) == .grey)
        #expect(TrackerLabels.labelOf(nil as String?) == nil)
    }

    /// The trim is JS's, not Swift's: U+FEFF and U+00A0 go, U+0085 and U+200B
    /// stay and make the value unknown. Lower-casing is JS's too (the Kelvin
    /// sign is a "k").
    @Test func trimsAndFoldsAsJavaScriptDoes() {
        #expect(TrackerLabels.labelOf("\u{FEFF}moss\u{00A0}") == .moss)
        #expect(TrackerLabels.labelOf("\t\n\u{2028}plum\u{3000}\r") == .plum)
        #expect(TrackerLabels.labelOf("\u{0085}moss") == nil)
        #expect(TrackerLabels.labelOf("\u{200B}moss") == nil)
        #expect(TrackerLabels.labelOf("\u{212A}raft") == .kraft)
        #expect(TrackerLabels.labelOf("bri\u{0307}ck") == nil)
        #expect(TrackerLabels.labelOf("   ") == nil)
    }

    // MARK: The JS's own answers (Fixtures/labels-of-hex.json)

    @Test func everyThreeDigitHexAnswersAsTheJS() throws {
        let fixture = try Self.fixture()
        let digits = Array(fixture.digits)
        #expect(digits.count == 16)
        #expect(fixture.grid.count == 16)
        var asked = 0
        for (r, row) in zip(digits, fixture.grid) {
            var got = ""
            for g in digits {
                for b in digits {
                    got += fixture.code(TrackerLabels.labelOf("#\(r)\(g)\(b)"))
                    asked += 1
                }
            }
            #expect(got == row, "#\(r)__")
        }
        #expect(asked == 4096)
    }

    @Test func sixDigitHexesAnswerAsTheJS() throws {
        let fixture = try Self.fixture()
        var asked = 0
        for (n, row) in fixture.samples.enumerated() {
            let hexes = row.hex.split(separator: " ").map(String.init)
            #expect(hexes.count == row.codes.count)
            let got = hexes.map { fixture.code(TrackerLabels.labelOf($0)) }.joined()
            #expect(got == row.codes, "row \(n)")
            asked += hexes.count
        }
        #expect(asked == 1792)
    }

    @Test func stringsAnswerAsTheJS() throws {
        let fixture = try Self.fixture()
        #expect(fixture.ids == TrackerLabels.labels.map(\.id.rawValue))
        #expect(fixture.names == TrackerLabels.labels.map { TrackerLabels.labelName($0.id) })
        #expect(fixture.noneName == TrackerLabels.labelName(nil))
        #expect(fixture.strings.count > 50)
        for entry in fixture.strings {
            let raw = String(decoding: entry.units, as: UTF16.self)
            #expect(TrackerLabels.labelOf(raw)?.rawValue == entry.label, "\(entry.raw)")
            #expect(TrackerLabels.colorIdOf(raw).rawValue == (entry.label ?? "grey"), "\(entry.raw)")
        }
    }

    // MARK: Helpers

    private static func fixture() throws -> LabelFixture {
        let url = try #require(
            Bundle.module.url(forResource: "labels-of-hex", withExtension: "json", subdirectory: "Fixtures"),
            "Fixtures/labels-of-hex.json is not in the test bundle")
        return try JSONDecoder().decode(LabelFixture.self, from: Data(contentsOf: url))
    }
}

// Fixtures/labels-of-hex.json (ios/Tools/trackerkit-data/labels.mjs).
private struct LabelFixture: Decodable {
    struct Sample: Decodable {
        var hex: String
        var codes: String
    }
    struct StringCase: Decodable {
        var raw: String
        var units: [UInt16]
        var label: String?
    }
    var ids: [String]
    var names: [String]
    var noneName: String
    var codes: [String: String]
    var digits: String
    var grid: [String]
    var samples: [Sample]
    var strings: [StringCase]

    /// The fixture's one letter for an answer: a label's, or the one for none.
    func code(_ label: TrackerLabel?) -> String {
        codes[label?.rawValue ?? "none"] ?? "?"
    }
}
