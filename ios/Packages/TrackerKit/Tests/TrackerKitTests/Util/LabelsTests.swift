import Foundation
import Testing
import TrackerKit

/// utils/labels.js (04 §2.13, vectors §5.12; 10 §9.1; 00 C-23).
@Suite struct LabelsTests {
    // MARK: 04 §5.12

    /// `{}` in the spec's row is a record with no `color`, and its nil is
    /// no tracker at all.
    @Test func labelOfFirstRow() {
        let row: [(String, TrackerLabel?)] = [
            ("brick", .brick), (" Slate ", .slate), ("#3E6CA0", .slate), ("#888888", nil), ("grey", nil), ("moss", .moss),
        ]
        for (raw, expected) in row {
            #expect(TrackerLabels.labelOf(raw) == expected, "\(raw)")
            // The same through a tracker that holds it.
            #expect(TrackerLabels.labelOf(Self.tracker(["name": "Run", "color": .string(raw)])) == expected, "\(raw)")
        }
        #expect(TrackerLabels.labelOf(Self.tracker([:])) == nil)
        #expect(TrackerLabels.labelOf(nil as TrackerRef?) == nil)
        #expect(TrackerLabels.labelOf(nil as String?) == nil)
    }

    /// A bare `nil` compiles, though it could be no tracker or no `color`:
    /// it reads as no tracker, and both answer alike. So does every other
    /// way a call site spells its argument.
    @Test func aBareNilIsNoTracker() {
        #expect(TrackerLabels.labelOf(nil) == nil)
        #expect(TrackerLabels.colorIdOf(nil) == .grey)
        #expect(TrackerLabels.labelOf(.none) == nil)
        #expect(TrackerLabels.colorIdOf(.none) == .grey)
        // A literal, a string, an optional string and an optional chain are the raw `color`.
        let moss = "moss"
        let maybe: String? = "#3E6CA0"
        let none: String? = nil
        let record: TrackerRef? = Self.tracker(["color": "plum"])
        #expect(TrackerLabels.labelOf("brick") == .brick)
        #expect(TrackerLabels.colorIdOf("brick") == .brick)
        #expect(TrackerLabels.labelOf(moss) == .moss)
        #expect(TrackerLabels.colorIdOf(maybe) == .slate)
        #expect(TrackerLabels.colorIdOf(none) == .grey)
        #expect(TrackerLabels.colorIdOf(record?.tracker.color) == .plum)
        // A record, optional or not, is the tracker.
        #expect(TrackerLabels.colorIdOf(record) == .plum)
        #expect(TrackerLabels.labelOf(Self.tracker(["color": 123_456])) == .slate)
        // Either, handed over as a function.
        let raws = ["brick", "teal"]
        #expect(raws.map(TrackerLabels.colorIdOf) == [.brick, .grey])
        #expect([Self.tracker(["color": "moss"]), Self.tracker([:])].map(TrackerLabels.colorIdOf) == [.moss, .grey])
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

    // MARK: A tracker's colour (04 §3.3; trackerGlyph.js#colorIdOf)

    /// check-glyphs' `colorIdOf: the label, else grey`, row for row.
    @Test func colorIdOfATracker() {
        func color(_ value: JSONObject) -> TrackerLabel { TrackerLabels.colorIdOf(Self.tracker(value)) }
        #expect(color(["color": "brick"]) == .brick)
        #expect(color(["color": " Slate "]) == .slate)                 // case and spaces are forgiven
        #expect(color(["color": "#3E6CA0"]) == .slate)                 // a legacy hex maps by hue
        #expect(color(["color": "#888888"]) == .grey)                  // a grey hex
        #expect(color(["color": "grey"]) == .grey)
        #expect(color(["color": "teal"]) == .grey)                     // an unknown id
        #expect(color(["color": ""]) == .grey)
        #expect(color([:]) == .grey)                                   // no colour (Weight)
        #expect(TrackerLabels.colorIdOf(nil as TrackerRef?) == .grey)
        #expect(TrackerLabels.colorIdOf("moss") == .moss)              // the raw field reads too
        for label in TrackerLabels.labels {
            #expect(color(["color": .string(label.id.rawValue)]) == label.id)
        }
    }

    /// The JS reads `String(tracker.value.color)`, so a `color` that is not
    /// a string answers as its text does. The lexicon says string; this is
    /// what another writer's record reads as, on the web and here.
    @Test func aColorThatIsNotAStringReadsAsItsText() {
        func label(_ color: JSONValue) -> TrackerLabel? { TrackerLabels.labelOf(Self.tracker(["color": color])) }
        // String(123456) is "123456", six hex digits: #123456, a blue.
        #expect(label(123_456) == .slate)
        #expect(label(123) == .slate)                                   // "123": #112233
        #expect(label(808) == .plum)                                    // "808": #880088
        #expect(label(999_999) == nil)                                  // #999999, a grey
        #expect(label(100_000) == nil)                                  // #100000, near black
        #expect(label(0) == nil)                                        // "0" is no hex
        #expect(label(12.5) == nil)
        #expect(label(-12345) == nil)                                   // "-12345": six units, one of them no digit
        #expect(label(1e21) == nil)                                     // "1e+21"
        // A list is its items joined by commas.
        #expect(label(["brick"]) == .brick)
        #expect(label([" moss "]) == .moss)
        #expect(label([[["plum"]]]) == .plum)
        #expect(label(["brick", "moss"]) == nil)
        #expect(label([]) == nil)
        #expect(label([.null]) == nil)
        // "true", "false" and "[object Object]" spell no label; null is no colour.
        #expect(label(true) == nil)
        #expect(label(false) == nil)
        #expect(label([:]) == nil)
        #expect(label(["color": "brick"]) == nil)
        #expect(label(.null) == nil)
        // Where the JS throws (an object with a `toString` key of its own), no label.
        #expect(label(["toString": "x"]) == nil)
        // The typed lens reads no colour there; `labelOf` reads the record itself.
        #expect(Self.tracker(["color": 123_456]).tracker.color == nil)
        #expect(TrackerLabels.colorIdOf(Self.tracker(["color": 123_456])) == .slate)
    }

    /// `js-small-labels.json`: `labelOf` and `colorIdOf` of whole records
    /// and of things that are not one, as the JS answered.
    @Test func trackersAnswerAsTheJS() throws {
        struct Fixture: Decodable {
            var trackers: [Row]
            struct Row: Decodable { var tracker: JSONValue; var label: String?; var color: String?; var `throws`: Bool? }
        }
        let fixture: Fixture = try JSSmallFixture.load("js-small-labels")
        var rows = Mismatches()
        var threw = 0
        var notStrings = 0
        for row in fixture.trackers {
            // A record always has an object for a value here. Where the
            // JS was handed something else (`{}`, `{ value: 'brick' }`),
            // it found no `color`, as an empty value has none.
            let value = row.tracker.objectValue?["value"]?.objectValue ?? [:]
            let tracker = Self.tracker(value)
            if let color = value["color"], color.stringValue == nil { notStrings += 1 }
            if row.`throws` == true {
                // The JS throws a TypeError; here it is no label.
                threw += 1
                rows.check(TrackerLabels.labelOf(tracker), nil, "labelOf(\(row.tracker))")
                continue
            }
            rows.check(TrackerLabels.labelOf(tracker)?.rawValue, row.label, "labelOf(\(row.tracker))")
            rows.check(TrackerLabels.colorIdOf(tracker).rawValue, try #require(row.color), "colorIdOf(\(row.tracker))")
        }
        #expect(fixture.trackers.count >= 240)
        #expect(notStrings >= 150)
        #expect(threw == 2)
        rows.report("TrackerLabels of a tracker")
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

    /// The snapshots of 00 §3.16 and §3.17 are `Codable` and store a typed
    /// label, and a `String` raw enum is `Codable` only when it says so
    /// (00 §6.4 pitfall 32). It goes to JSON as its raw id.
    @Test func trackerLabelIsCodableAsItsRawID() throws {
        struct Snapshot: Codable, Hashable {
            var id: String
            var label: TrackerLabel?
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let worn = Snapshot(id: "run", label: .moss)
        let json = try encoder.encode(worn)
        #expect(String(decoding: json, as: UTF8.self) == #"{"id":"run","label":"moss"}"#)
        #expect(try JSONDecoder().decode(Snapshot.self, from: json) == worn)
        let bare = Snapshot(id: "run", label: nil)
        #expect(String(decoding: try encoder.encode(bare), as: UTF8.self) == #"{"id":"run"}"#)
        #expect(try JSONDecoder().decode(Snapshot.self, from: Data(#"{"id":"run"}"#.utf8)) == bare)
        let all = Data(#"["brick","slate","mustard","moss","plum","kraft","grey"]"#.utf8)
        #expect(try JSONDecoder().decode([TrackerLabel].self, from: all) == TrackerLabel.allCases)
        #expect(try encoder.encode(TrackerLabel.allCases) == all)
        // An id that is not a label does not decode: `labelOf` reads a raw `color`, not this.
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode([TrackerLabel].self, from: Data(#"["teal"]"#.utf8))
        }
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
        #expect(Self.ask(fixture.samples, of: fixture) == 1792)
    }

    /// `labelOf` drops a hex whose saturation is under 0.12, so one at
    /// exactly 0.12 keeps its label, and only such a hex tells `<` from
    /// `<=`. No `#rgb` and no hex of the walk above sits there; the fixture
    /// holds all 144 that do (the largest channel 0x70, the smallest 0x58).
    @Test func hexesOnTheSaturationCutOffAnswerAsTheJS() throws {
        let fixture = try Self.fixture()
        #expect(Self.ask(fixture.cutOff, of: fixture) == 144)
        #expect(fixture.cutOff.first?.hex.hasPrefix("#585870 ") == true)
        // On the cut-off the label stays; one step greyer and it goes.
        #expect(TrackerLabels.labelOf("#585870") == .slate)
        #expect(TrackerLabels.labelOf("#705858") == .brick)
        #expect(TrackerLabels.labelOf("#587058") == .moss)
        #expect(TrackerLabels.labelOf("#595970") == nil)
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

    /// A number tracker holding `value`.
    private static func tracker(_ value: JSONObject) -> TrackerRef {
        JSSmallFixture.record(.number, rkey: "t", value: value)
    }

    /// Holds `labelOf` to the JS's answer for every hex of the rows, and
    /// answers how many were asked.
    private static func ask(_ rows: [LabelFixture.Sample], of fixture: LabelFixture) -> Int {
        var asked = 0
        for (n, row) in rows.enumerated() {
            let hexes = row.hex.split(separator: " ").map(String.init)
            #expect(hexes.count == row.codes.count)
            let got = hexes.map { fixture.code(TrackerLabels.labelOf($0)) }.joined()
            #expect(got == row.codes, "row \(n)")
            asked += hexes.count
        }
        return asked
    }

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
    var cutOff: [Sample]
    var strings: [StringCase]

    /// The fixture's one letter for an answer: a label's, or the one for none.
    func code(_ label: TrackerLabel?) -> String {
        codes[label?.rawValue ?? "none"] ?? "?"
    }
}
