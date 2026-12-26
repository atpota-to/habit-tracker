// DatasetSchema: `src/utils/dataset.js` (docs/ios/port/04-utils-core.md
// §1.17, §2.17, §3.8, vectors §5.16, from check-tracker-models.mjs,
// check-checkin-flow.mjs and check-tracker-form.mjs). Europe/London, en_US;
// the reader is metric unless a row says otherwise. The rows marked Node
// were printed by Node 22 (TZ=Europe/London) from the web module as it is
// (K2.4's differential run).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct DatasetTests {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let en = Locale(identifier: "en_US")
    static let me = "did:plc:test"

    static func schema(_ system: UnitSystem = .metric, did: String? = nil) -> DatasetSchema {
        DatasetSchema(cal: london, locale: en, words: DateWords(locale: en, cal: london),
                      viewer: UnitsViewer(system: system, did: did))
    }

    static let metric = schema()
    static let imperial = schema(.imperial)

    static func dataset(_ value: JSONObject, did: String = me, rkey: String = "x") -> TrackerRef {
        TrackerRef(uri: "at://\(did)/to.atpota.tracker.dataset/\(rkey)", rkey: rkey,
                   collection: "to.atpota.tracker.dataset", value: value)
    }

    static func entry(_ date: String?, _ fields: [JSONValue], createdAt: String? = nil, rkey: String = "e") -> EntryRef {
        var v: JSONObject = ["trackerKind": "dataset", "fields": .array(fields)]
        if let date { v["date"] = .string(date) }
        if let at = createdAt ?? date.map({ "\($0)T12:00:00.000Z" }) { v["createdAt"] = .string(at) }
        return EntryRef(uri: "at://\(me)/to.atpota.tracker.entry/\(rkey)", rkey: rkey,
                        collection: "to.atpota.tracker.entry", value: v)
    }

    static func defs(_ raws: [JSONObject]) -> [FieldDef] { raws.map(FieldDef.init(raw:)) }
    static func rollups(_ raws: [JSONObject]) -> [RollupDef] { raws.map(RollupDef.init(raw:)) }
    static func values(_ raws: [JSONObject]) -> [FieldValue] { raws.map(FieldValue.init(raw:)) }
    static func texts(_ d: KeyValuePairs<String, String>) -> RowDraft {
        Dictionary(uniqueKeysWithValues: d.map { ($0.key, .text($0.value)) })
    }

    /// `(e.value.fields || []).map(…)`: an entry's field values.
    static func fields(of e: EntryRef) -> [FieldValue] {
        (e.value["fields"]?.arrayValue ?? []).compactMap(FieldValue.init(json:))
    }

    /// `id1`, `id2`, …
    static func ids(_ prefix: String = "id") -> () -> String {
        var n = 0
        return {
            n += 1
            return "\(prefix)\(n)"
        }
    }

    // MARK: check-tracker-models' strength log, NOW = 19 September 2026

    static let lifts: [JSONObject] = [
        ["key": "lift", "label": "Lift", "type": "text"],
        ["key": "reps", "label": "Reps", "type": "number", "scale": 0],
        ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 1, "required": true],
    ]
    static let strength = defs(lifts)
    static let volume = rollups([["key": "volume", "label": "Volume", "expr": "reps * weight"]])
    static let keys = ["lift", "reps", "weight"]

    static func lift(_ day: Int, _ at: String, _ name: String, _ reps: Int, _ weight: Int?) -> EntryRef {
        var fields: [JSONValue] = [["key": "lift", "text": .string(name)], ["key": "reps", "value": .int(reps)]]
        if let weight { fields.append(["key": "weight", "value": .int(weight)]) }
        let date = "2026-09-\(day < 10 ? "0" : "")\(day)"
        return entry(date, fields, createdAt: "\(date)T\(at):00.000Z", rkey: name)
    }

    static let rows = [
        lift(8, "19:15", "Squat", 5, 750), lift(15, "19:15", "Squat", 5, 800), lift(15, "19:25", "Press", 5, 450),
        lift(17, "19:15", "Bench", 5, 700), lift(17, "19:35", "Chin-up", 8, nil),
    ]
    static let weekKeys = (14 ... 20).map { "2026-09-\($0)" }

    // MARK: 04 §5.16, a row

    @Test func aRowWritesFieldsAndNoValue() {
        let draft = Self.texts(["lift": " Squat ", "reps": "5", "weight": "82.5"])
        #expect(Self.metric.draftToFields(Self.strength, draft: draft) == Self.values([
            ["key": "lift", "text": "Squat"], ["key": "reps", "value": 5], ["key": "weight", "value": 825],
        ]))
        #expect(Self.metric.draftToFields(Self.strength, draft: Self.texts(["lift": "", "reps": "x", "weight": ""])) == [])
        #expect(Self.metric.draftToFields(Self.strength, draft: [:]) == [])
    }

    @Test func requiredColumns() {
        #expect(Self.metric.missingRequired(Self.strength, draft: Self.texts(["lift": "Chin-up", "reps": "8", "weight": ""]))
            == [MissingField(key: "weight", label: "Weight")])
        #expect(Self.metric.missingRequired(Self.strength, draft: Self.texts(["lift": " Squat ", "reps": "5", "weight": "82.5"]))
            == [])
        let toggle = Self.defs([["key": "t", "label": "T", "type": "toggle", "required": true]])
        #expect(Self.metric.missingRequired(toggle, draft: [:]) == [])
        // A column with no name is named by its key.
        #expect(Self.metric.missingRequired(Self.defs([["key": "n", "type": "text", "required": true]]), draft: [:])
            == [MissingField(key: "n", label: "n")])
    }

    @Test func aRowsTotal() {
        let asts = DatasetSchema.rollupAsts(
            Self.rollups([["key": "v", "expr": "reps * weight"], ["key": "bad", "expr": "reps *"],
                          ["key": "x", "expr": "nope + 1"], ["key": "n", "expr": "-(reps + 2) / 2"]]),
            fieldKeys: Self.keys)
        #expect(asts.map { $0.ast == nil } == [false, true, true, false])
        let scales = DatasetSchema.fieldScales(Self.strength)
        #expect(scales == ["lift": 0, "reps": 0, "weight": 1])
        #expect(DatasetSchema.rowRollup(Self.rows[4], ast: asts[0].ast, fieldScales: scales) == nil)
        #expect(DatasetSchema.rowRollup(Self.rows[1], ast: asts[0].ast, fieldScales: scales) == 400)
        #expect(DatasetSchema.rowRollup(Self.rows[1], ast: asts[3].ast, fieldScales: scales) == -3.5)
        #expect(DatasetSchema.rowRollup(Self.rows[1], ast: nil, fieldScales: scales) == nil)
    }

    @Test func aTotalReadsOwnKeysOnly() throws {
        func total(_ expr: String, _ fields: [JSONValue]) throws -> Double? {
            DatasetSchema.rowRollup(Self.entry("2026-10-18", fields), ast: try Rollup.parse(expr), fieldScales: [:])
        }
        let x: JSONValue = ["key": "x", "value": 2]
        #expect(try total("y + x", [x]) == nil)
        // The JS reads these two off the prototype and prints 2 (C-179).
        #expect(try total("constructor + x", [x]) == nil)
        #expect(try total("__proto__ + x", [x, ["key": "__proto__", "value": 5]]) == nil)
        #expect(try total("toString + x", [x, ["key": "toString", "value": 3]]) == 5)
        // A null value is no value; a figure that isn't one is 0 (Node).
        #expect(try total("x + 1", [["key": "x", "value": .null]]) == nil)
        #expect(try total("x + 1", [["key": "x", "value": "far"]]) == 1)
        // The last of a key wins, and a KELVIN SIGN is no "K".
        #expect(try total("x", [x, ["key": "x", "value": 7]]) == 7)
        #expect(try total("K", [["key": "\u{212A}", "value": 7]]) == nil)
    }

    @Test func totalsParseOnce() {
        let asts = DatasetSchema.rollupAsts(
            Self.rollups([["key": "a", "expr": 5], ["key": "b", "expr": .null], ["key": "c", "expr": "x*2"]]),
            fieldKeys: ["x"])
        #expect(asts.map(\.ast) == [.num(5), nil, .op("*", .variable("x"), .num(2))])
        #expect(asts.map(\.def.key) == ["a", "b", "c"])
    }

    // MARK: 04 §5.16, the schema editor

    static let draftRows = [
        FieldDraftRow(id: "a", label: " Exercise ", type: "text"),
        FieldDraftRow(id: "b", label: "Sets", unit: "", scale: "0"),
        FieldDraftRow(id: "c", label: "Weight", unit: " kg ", scale: 9, required: true),
        FieldDraftRow(id: "d", label: "Feel", type: "rating", rating: FieldRating(min: "0", max: "10", labels: [" ok ", ""])),
        FieldDraftRow(id: "e", label: "Where", type: "choice", vocabulary: [" Gym ", "", "Home"]),
        FieldDraftRow(id: "f", label: ""),
        FieldDraftRow(id: "g", label: "Sets"),
        FieldDraftRow(id: "h", label: "!!!", type: "toggle"),
    ]
    static let serialized = defs([
        ["key": "exercise", "label": "Exercise", "type": "text"],
        ["key": "sets", "label": "Sets", "type": "number", "scale": 0],
        ["key": "weight", "label": "Weight", "type": "number", "required": true, "unit": "kg", "scale": 6],
        ["key": "feel", "label": "Feel", "type": "rating", "min": 0, "max": 10, "labels": ["ok", ""]],
        ["key": "where", "label": "Where", "type": "choice", "vocabulary": ["Gym", "Home"]],
        ["key": "sets_2", "label": "Sets", "type": "number", "scale": 0],
        ["key": "f7", "label": "!!!", "type": "toggle"],
    ])

    @Test func columnsSerialize() {
        #expect(DatasetSchema.serializeFields(Self.draftRows, system: .metric) == Self.serialized)
        #expect(DatasetSchema.serializeFields(Self.draftRows, system: .imperial, withVisibility: true) == Self.serialized)
        #expect(DatasetSchema.numericFieldKeys(Self.draftRows) == ["sets", "weight", "feel", "sets_2", "f7"])
    }

    @Test func columnsRoundTrip() {
        let back = DatasetSchema.fieldsToRows(Self.serialized, makeId: Self.ids(), system: .metric)
        #expect(DatasetSchema.serializeFields(back, system: .metric) == Self.serialized)
        #expect(back.map(\.id) == ["id1", "id2", "id3", "id4", "id5", "id6", "id7"])
        #expect(back[3].rating == FieldRating(min: 0, max: 10, labels: ["ok", ""]))
        #expect(back[0].rating == FieldRating(min: 1, max: 5, labels: []))
        #expect(back[2] == FieldDraftRow(id: "id3", key: "weight", label: "Weight", unit: "kg", scale: 6, required: true))
    }

    /// check-workouts: the editor reads every sport's columns back exactly, with no pin.
    @Test(arguments: UnitSystem.allCases) func aWorkoutsColumnsRoundTrip(_ system: UnitSystem) {
        for sport in Workout.sports {
            let keys = Workout.columnsOffered(sport).map(\.rawValue)
            let cols = Self.defs(Workout.workoutColumns(sport, keys: keys))
            #expect(cols.count == keys.count && !cols.isEmpty)
            let rows = DatasetSchema.fieldsToRows(cols, makeId: Self.ids(), system: system)
            #expect(DatasetSchema.serializeFields(rows, system: system, withVisibility: true) == cols)
        }
    }

    /// check-tracker-form: a ride's form made in the app.
    @Test func aFormMadeInTheApp() {
        let rows = [
            FieldDraftRow(id: "a", label: "Distance", dimension: "distance", unitPick: "km"),
            FieldDraftRow(id: "b", label: "Moving time", type: "duration", unit: "min"),
        ]
        #expect(DatasetSchema.serializeFields(rows, system: .metric) == Self.defs([
            ["key": "distance", "label": "Distance", "type": "number", "dimension": "distance", "unit": "m", "scale": 3],
            ["key": "moving_time", "label": "Moving time", "type": "duration", "unit": "min", "scale": 0],
        ]))
    }

    @Test func oddColumnsSerialize() {
        // Keys already taken count on; a blank type stores `number` and no scale (Node).
        let rows = [
            FieldDraftRow(id: "a", key: " sets ", label: "One"), FieldDraftRow(id: "b", key: "sets_2", label: "Two"),
            FieldDraftRow(id: "c", key: "sets", label: "Three", scale: -2), FieldDraftRow(id: "d", label: "日本", type: ""),
            FieldDraftRow(id: "e", label: "R", type: "rating", rating: FieldRating(min: "x", max: .null)),
            FieldDraftRow(id: "f", label: "S", type: "rating", rating: FieldRating(min: 1.9, max: "Infinity")),
            FieldDraftRow(id: "g", label: "T", type: "duration", unit: "min", scale: 2.7),
        ]
        #expect(DatasetSchema.serializeFields(rows, system: .metric) == Self.defs([
            ["key": "sets", "label": "One", "type": "number", "scale": 0],
            ["key": "sets_2", "label": "Two", "type": "number", "scale": 0],
            ["key": "sets_3", "label": "Three", "type": "number", "scale": 0],
            ["key": "f4", "label": "日本", "type": "number"],
            ["key": "r", "label": "R", "type": "rating", "min": 1, "max": 0],
            ["key": "s", "label": "S", "type": "rating", "min": 1, "max": 5],
            ["key": "t", "label": "T", "type": "duration", "unit": "min", "scale": 2],
        ]))
    }

    @Test func totalsSerialize() {
        let stored = Self.rollups([["key": "v", "label": "Volume", "expr": "sets * weight"]])
        let rows = DatasetSchema.rollupsToRows(stored, makeId: Self.ids())
        #expect(rows == [RollupDraftRow(id: "id1", key: "v", label: "Volume", expr: "sets * weight")])
        #expect(DatasetSchema.serializeRollups(rows, fieldKeys: ["sets", "weight"]) == stored)
        #expect(DatasetSchema.serializeRollups([RollupDraftRow(id: "a", label: "Bad", expr: "sets *"),
                                                RollupDraftRow(id: "b", label: "Nothing", expr: "")],
                                               fieldKeys: ["sets"]) == nil)
        #expect(DatasetSchema.serializeRollups([RollupDraftRow(id: "a", label: "Total load", expr: " sets * weight ")],
                                               fieldKeys: ["sets", "weight"])
            == Self.rollups([["key": "total_load", "expr": "sets * weight", "label": "Total load"]]))
    }

    /// check-tracker-form: a stored total keeps its unit and scale through an edit.
    @Test func aTotalKeepsItsUnitAndScale() {
        let stored = Self.rollups([["key": "volume", "label": "Volume", "expr": "sets * reps", "unit": "kg", "scale": 0]])
        let rows = DatasetSchema.rollupsToRows(stored, makeId: { "id" })
        #expect(rows == [RollupDraftRow(id: "id", key: "volume", label: "Volume", expr: "sets * reps", unit: "kg", scale: 0)])
        #expect(DatasetSchema.serializeRollups(rows, fieldKeys: ["sets", "reps"]) == stored)
        // At most 32 characters of a unit, and a scale held to 0...6 (Node).
        let long = RollupDraftRow(id: "a", label: "L", expr: "sets", unit: String(repeating: "u", count: 40), scale: 9)
        #expect(DatasetSchema.serializeRollups([long], fieldKeys: ["sets"])
            == Self.rollups([["key": "l", "expr": "sets", "label": "L", "unit": .string(String(repeating: "u", count: 32)),
                              "scale": 6]]))
    }

    @Test func expressions() {
        #expect(DatasetSchema.isValidExpr("reps * weight", fieldKeys: Self.keys))
        #expect(!DatasetSchema.isValidExpr("", fieldKeys: Self.keys))
        #expect(!DatasetSchema.isValidExpr("  ", fieldKeys: Self.keys))
        #expect(!DatasetSchema.isValidExpr(nil, fieldKeys: Self.keys))
        #expect(!DatasetSchema.isValidExpr("reps +", fieldKeys: Self.keys))
        #expect(!DatasetSchema.isValidExpr("nope", fieldKeys: Self.keys))
        #expect(DatasetSchema.isValidExpr("nope", fieldKeys: []))
    }

    @Test func slugs() {
        #expect(DatasetSchema.slug("  Rep Max (kg) ") == "rep_max_kg")
        #expect(DatasetSchema.slug(String(repeating: "x", count: 80)).count == 64)
        #expect(DatasetSchema.slug(nil) == "")
        #expect(DatasetSchema.slug("__a__b__") == "a_b")
        // Node: the case mapping comes before the letters are kept.
        #expect(DatasetSchema.slug("\u{212A}m \u{0130}ce") == "km_i_ce")
        #expect(DatasetSchema.slug("Café Ünit") == "caf_nit")
        // Node: the cut comes last, so an underscore can end the key.
        #expect(DatasetSchema.slug(String(repeating: "a", count: 63) + " b") == String(repeating: "a", count: 63) + "_")
    }

    @Test func aNewColumn() {
        let row = DatasetSchema.newField(id: "z1")
        #expect(row == FieldDraftRow(id: "z1", key: "", label: "", type: "number", unit: "", scale: 0,
                                     rating: FieldRating(min: 1, max: 5, labels: []), vocabulary: [], required: false))
        #expect(row.dimension == nil && row.unitPick == nil && row.visibility == nil)
    }

    @Test func details() {
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "a", unit: "kg", scale: 1, required: true))
            == "kg · step 0.1 · required")
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "a", type: "choice", vocabulary: ["a", ""])) == "1 choice · optional")
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "a", type: "choice", vocabulary: ["a", "b"])) == "2 choices · optional")
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "a", type: "choice")) == "no choices yet · optional")
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "a", type: "text")) == "Free words, never charted · optional")
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "a", type: "toggle", required: true)) == "Counts as 1 or 0 · required")
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "a", type: "rating")) == "1 to 5 · optional")
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "a", type: "duration", unit: " min ")) == "min · step 1 · optional")
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "a", scale: 6)) == "step 0.000001 · optional")
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "a", type: "shape")) == "optional")
        // Measured: its unit, no step.
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "a", required: true, dimension: "mass", unitPick: "lb"))
            == "lb · required")
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "a", dimension: "distance", unitPick: "km")) == "km · optional")
    }

    @Test func ratings() {
        func options(_ raw: JSONObject) -> [FieldRatingOption] { DatasetSchema.ratingOptions(FieldDef(raw: raw)) }
        #expect(options(["min": 1, "max": 3, "labels": ["low"]]) == [
            FieldRatingOption(id: "1", label: "low"), FieldRatingOption(id: "2", label: "2"),
            FieldRatingOption(id: "3", label: "3"),
        ])
        #expect(options(["min": 0, "max": 100]).count == 20)
        #expect(options([:]).map(\.id) == ["1", "2", "3", "4", "5"])
        // Node: `Number(null)` is 0, and a range the wrong way round is empty.
        #expect(options(["min": .null, "max": 2]).map(\.id) == ["0", "1", "2"])
        #expect(options(["min": 4, "max": 2]) == [])
        #expect(options(["min": -1, "max": 1, "labels": ["a", "", "c"]]).map(\.label) == ["a", "0", "c"])
    }

    @Test func constants() {
        #expect(DatasetSchema.selectAt == 12)
        #expect(DatasetSchema.fieldTypes.count == 6)
        #expect(DatasetSchema.fieldTypes[5].label == "Yes or no")
        #expect(DatasetSchema.fieldTypes.map(\.id) == [.number, .text, .choice, .rating, .duration, .toggle])
        #expect(DatasetSchema.numericFieldTypes == ["number", "rating", "duration", "toggle"])
        #expect(DatasetSchema.measureFieldTypes == ["number", "rating", "duration"])
        #expect(DatasetSchema.movingErrorText == "Moving time needs h:mm:ss, mm:ss or minutes.")
    }

    @Test func blankDrafts() {
        #expect(DatasetSchema.blankDraft(Self.serialized) == [
            "exercise": .text(""), "sets": .text(""), "weight": .text(""), "feel": .text(""), "where": .text(""),
            "sets_2": .text(""), "f7": .flag(false),
        ])
    }

    // MARK: Every type of column, drafted, written and read

    static let mixed = defs([
        ["key": "ok", "label": "Done", "type": "toggle"],
        ["key": "kind", "label": "Kind", "type": "choice", "vocabulary": ["a", "b"]],
        ["key": "note", "label": "Note", "type": "text"],
        ["key": "feel", "label": "Feel", "type": "rating", "min": 1, "max": 5],
        ["key": "mins", "label": "Mins", "type": "duration", "unit": "min", "scale": 1],
        ["key": "n", "type": "number", "scale": 2],
    ])

    @Test func everyType() {
        let row = Self.entry("2026-10-18", [
            ["key": "ok", "value": 1], ["key": "kind", "choice": "b"], ["key": "note", "text": "Hi"],
            ["key": "feel", "value": 4], ["key": "mins", "value": 12345], ["key": "n", "value": 5],
        ])
        let draft: RowDraft = ["ok": .flag(true), "kind": .text("b"), "note": .text("Hi"), "feel": .text("4"),
                               "mins": .text("1234.5"), "n": .text("0.05")]
        let s = Self.metric
        #expect(s.rowToDraft(Self.mixed, entry: row) == draft)
        #expect(s.draftToFields(Self.mixed, draft: draft) == Self.fields(of: row))
        let read = zip(Self.mixed, Self.fields(of: row)).map { s.fieldDisplay($0, $1) }
        #expect(read == ["Yes", "b", "Hi", "4", "1,234.5 min", "0.05"])
        #expect(zip(Self.mixed, Self.fields(of: row)).map { s.fieldFigure($0, $1) }
            == ["Yes", "b", "Hi", "4", "1,234.5", "0.05"])
        #expect(s.rowLine(Self.mixed, row, skipKey: "note") == "Yes · b · 4 · 1,234.5 min · 0.05")
        #expect(s.fieldHead(Self.mixed[4]) == "Mins (min)")
        #expect(s.fieldHead(Self.mixed[5]) == "n")
        #expect(Self.mixed.map { s.fieldDisplay($0, nil) } == ["", "", "", "", "", ""])
        // A blank row: a yes or no still writes 0.
        #expect(s.rowToDraft(Self.mixed, entry: nil) == DatasetSchema.blankDraft(Self.mixed))
        #expect(s.draftToFields(Self.mixed, draft: DatasetSchema.blankDraft(Self.mixed))
            == Self.values([["key": "ok", "value": 0]]))
        #expect(s.rowLine(Self.mixed, Self.entry("2026-10-18", [["key": "ok", "value": 0]])) == "No")
    }

    @Test func typedFigures() {
        let n = Self.defs([["key": "n", "type": "number", "scale": 2]])
        func stored(_ text: String) -> JSONValue? {
            Self.metric.draftToFields(n, draft: ["n": .text(text)]).first?.raw["value"]
        }
        // Node: `typedNumber(text)`, `Math.round(n * 10 ** scale)`.
        #expect(stored(" 1.005 ") == 100)
        #expect(stored("2.675") == 268)
        #expect(stored("-2.5") == -250)
        #expect(stored("1e3") == 100_000)
        #expect(stored("2,67") == 267 && stored(" 7,5 ") == 750 && stored("1,2,3") == nil, "a decimal comma")
        #expect(stored("2,675") == 267_500 && stored("1,234.5") == 123_450, "or thousands, as English groups them")
        #expect(stored("0x10") == 1600)
        #expect(stored("abc") == nil)
        #expect(stored("   ") == nil)
    }

    /// A record has only whole numbers, and safe ones: a figure past them is
    /// never written, and its column is named so the save is refused.
    @Test(arguments: ["1e400", "-1e400", "Infinity", "1e30", "9007199254740992"])
    func aFigureTooLarge(_ big: String) {
        let draft = Self.texts(["lift": "Squat", "reps": "5", "weight": big])
        #expect(Self.metric.draftToFields(Self.strength, draft: draft) == Self.values([["key": "lift", "text": "Squat"], ["key": "reps", "value": 5]]))
        #expect(Self.metric.missingRequired(Self.strength, draft: draft).map(\.label) == ["Weight"])
        // Named though it isn't required, and in a measured column too.
        let load = Self.defs([["key": "load", "label": "Load", "type": "number", "dimension": "mass", "unit": "g", "scale": 1]])
        let tracker = RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.dataset/load", rkey: "load", collection: "to.atpota.tracker.dataset",
                                 value: ["fields": .array(load.map { .object($0.raw) })])
        #expect(Self.metric.draftToFields(load, draft: Self.texts(["load": big]), tracker: tracker).isEmpty)
        #expect(Self.metric.missingRequired(load, draft: Self.texts(["load": big]), tracker: tracker).map(\.key) == ["load"])
        #expect(Self.metric.unheldFigures(Self.strength, draft: Self.texts(["weight": big])).map(\.key) == ["weight"])
    }

    /// Words no figure is read from are typed too: their column is named, so the
    /// save is refused, never left out without a word.
    @Test(arguments: ["5 km", "1.234,5", "1 500", "x", "-", "12,34,56"])
    func wordsNoFigureIsReadFrom(_ typed: String) {
        let draft = Self.texts(["lift": "Squat", "reps": typed, "weight": "82.5"])
        #expect(Self.metric.draftToFields(Self.strength, draft: draft).count == 2)
        #expect(Self.metric.missingRequired(Self.strength, draft: draft).map(\.key) == ["reps"])
        #expect(Self.metric.unheldFigures(Self.strength, draft: Self.texts(["reps": typed])).map(\.key) == ["reps"], "no blank row")
        let load = Self.defs([["key": "load", "label": "Load", "type": "number", "dimension": "mass", "unit": "g", "scale": 1]])
        let tracker = Self.dataset(["fields": .array(load.map { .object($0.raw) })])
        #expect(Self.metric.unheldFigures(load, draft: Self.texts(["load": typed]), tracker: tracker).map(\.key) == ["load"], "a measured column's too")
    }

    @Test func theLargestFigureKept() {
        let draft = Self.texts(["weight": "900719925474099.1"])
        #expect(Self.metric.draftToFields(Self.strength, draft: draft) == Self.values([["key": "weight", "value": 9_007_199_254_740_991]]))
        #expect(Self.metric.unheldFigures(Self.strength, draft: draft).isEmpty)
        #expect(Self.metric.unheldFigures(Self.strength, draft: Self.texts(["lift": "1e400", "weight": ""])).isEmpty, "words, and nothing typed")
    }

    // MARK: 04 §5.16, the page's summaries

    @Test func headlines() {
        guard case .rollup(let key, let label, let unit, _)? = DatasetSchema.headlineMeasure(Self.strength, Self.volume) else {
            Issue.record("the first total is the headline")
            return
        }
        #expect([key, label, unit] == ["volume", "Volume", ""])
        #expect(DatasetSchema.headlineMeasure(Self.strength, [])
            == .field(key: "reps", label: "Reps", unit: "", scale: 0))
        #expect(DatasetSchema.headlineMeasure(Self.defs([["key": "ok", "type": "toggle"]]), []) == nil)
        // A total that doesn't parse is passed over.
        let bad = Self.rollups([["key": "b", "expr": "nope * 2"], ["key": "ok", "expr": "reps"]])
        #expect(DatasetSchema.headlineMeasure(Self.strength, bad)?.key == "ok")
        #expect(DatasetSchema.headlineMeasure(Self.strength, bad)?.label == "ok")
    }

    @Test func weeksOfVolume() throws {
        let measure = DatasetSchema.headlineMeasure(Self.strength, Self.volume)
        let scales = DatasetSchema.fieldScales(Self.strength)
        let vol = try #require(Self.metric.weeklyVolume(Self.rows, weekKeys: Self.weekKeys, measure: measure,
                                                        fieldScales: scales))
        #expect(vol == WeeklyVolume(rows: [
            WeeklyVolume.Day(date: "2026-09-15", value: 625, pct: 100),
            WeeklyVolume.Day(date: "2026-09-17", value: 350, pct: 56.00000000000001),
        ], total: 975, prev: 375))
        #expect(Self.metric.weeklyVolume([], weekKeys: Self.weekKeys, measure: measure, fieldScales: scales) == nil)
        #expect(Self.metric.weeklyVolume(Self.rows, weekKeys: [], measure: measure, fieldScales: scales) == nil)
        #expect(Self.metric.weeklyVolume(Self.rows, weekKeys: Self.weekKeys, measure: nil, fieldScales: scales) == nil)
        #expect(DatasetSchema.measureValue(measure, Self.rows[4], fieldScales: scales) == nil)
        #expect(DatasetSchema.measureValue(.field(key: "weight", label: "", unit: "", scale: 1), Self.rows[0],
                                           fieldScales: scales) == 75)
    }

    /// Node: the week before is 168 hours, so after the clocks go forward (29
    /// March 2026) it holds an eighth day, and after they go back it doesn't.
    @Test func theWeekBeforeAcrossAClockChange() {
        let x = HeadlineMeasure.field(key: "x", label: "x", unit: "", scale: 0)
        func prev(_ days: [(String, Int)], _ week: [String]) -> Double? {
            let rows = days.map { Self.entry($0.0, [["key": "x", "value": .int($0.1)]]) }
            return Self.metric.weeklyVolume(rows, weekKeys: week, measure: x, fieldScales: [:])?.prev
        }
        #expect(prev([("2026-03-21", 1), ("2026-03-22", 10), ("2026-03-23", 100), ("2026-03-30", 5)],
                     ["2026-03-30", "2026-04-05"]) == 110)
        #expect(prev([("2026-10-18", 1), ("2026-10-19", 10), ("2026-10-20", 100), ("2026-10-26", 5)],
                     ["2026-10-26", "2026-11-01"]) == 110)
    }

    @Test func theLastSession() {
        let last = DatasetSchema.lastSession(Self.rows)
        #expect(last.date == "2026-09-17")
        #expect(last.rows.map { Self.fields(of: $0)[0].text } == ["Bench", "Chin-up"])
        #expect(DatasetSchema.lastSession([]) == LastSession(date: nil, rows: []))
        #expect(DatasetSchema.newestFirst(Self.rows).map(\.rkey) == ["Chin-up", "Bench", "Press", "Squat", "Squat"])
        // A row with no day sorts last and is no session.
        #expect(DatasetSchema.lastSession([Self.entry(nil, [])]) == LastSession(date: nil, rows: []))
    }

    /// The one pass finds what the JS finds in the whole sorted list, wherever
    /// the newest day's rows are, days that are no day keys included.
    @Test func theLastSessionInAnyOrder() {
        let days: [String?] = ["2026-09-15", "2026-09-16", "2026-09-17", "2026-9-17", "soon", "Soon", "", nil]
        for seed in 1 ... 400 {
            var state = seed
            func next(_ n: Int) -> Int {
                state = (state * 1_103_515_245 + 12_345) & 0x7FFF_FFFF
                return (state >> 16) % n
            }
            let known = seed.isMultiple(of: 2) ? 3 : days.count
            let rows = (0 ..< next(12)).map { i in
                Self.entry(days[next(known)], [], createdAt: "2026-09-17T1\(next(3)):00:00.000Z", rkey: "e\(i)")
            }
            let sorted = DatasetSchema.newestFirst(rows)
            let date = sorted.first?.value["date"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
            let last = DatasetSchema.lastSession(rows)
            #expect(last.date == date)
            #expect(last.rows.map(\.rkey) == (date == nil ? [] : sorted.filter { $0.value["date"]?.stringValue == date }.reversed().map(\.rkey)))
        }
    }

    @Test func tables() {
        let measure = DatasetSchema.headlineMeasure(Self.strength, Self.volume)
        let layout = DatasetSchema.tableLayout(Self.strength, measure: measure)
        #expect(layout.namer?.key == "lift")
        #expect(layout.cols.map(\.key) == ["reps", "weight"])
        #expect(layout.asTable)
        let five = Self.defs([["key": "n", "type": "text"], ["key": "a", "type": "number"], ["key": "b", "type": "number"],
                              ["key": "c", "type": "number"], ["key": "d", "type": "number"]])
        #expect(!DatasetSchema.tableLayout(five, measure: measure).asTable)
        #expect(DatasetSchema.tableLayout(five, measure: nil).asTable)
        #expect(!DatasetSchema.tableLayout(Self.defs([["key": "n", "type": "text"]]), measure: measure).asTable)
        #expect(DatasetSchema.tableLayout([], measure: nil) == TableLayout(namer: nil, cols: [], asTable: false))
    }

    @Test func bests() {
        let s = Self.metric
        #expect(s.bestByName(Self.strength, Self.rows) == ["Squat 80 kg (Sep 15)", "Bench 70 kg (Sep 17)", "Press 45 kg (Sep 15)"])
        #expect(s.bestByName(Self.strength, Self.rows, limit: 1) == ["Squat 80 kg (Sep 15)"])
        #expect(s.bestPerField(Self.strength, Self.rows) == ["Weight 80 kg"])
        // No unit anywhere: every measured column counts, and no name is ranked.
        let bare = Self.defs(Self.lifts.map { $0.filter { $0.key != "unit" } })
        #expect(s.bestPerField(bare, Self.rows) == ["Reps 8", "Weight 80"])
        #expect(s.bestByName(bare, Self.rows) == [])
        #expect(s.bestPerField(Self.strength, []) == [])
        // The first of a tie keeps its day.
        let tie = [Self.lift(16, "08:00", "Row", 5, 600), Self.lift(18, "08:00", " Row ", 5, 600)]
        #expect(s.bestByName(Self.strength, tie) == ["Row 60 kg (Sep 16)"])
    }

    // MARK: Phase 8: what a total measures

    static let measuring: [JSONObject] = [
        ["key": "lift", "type": "text"],
        ["key": "sets", "type": "number"],
        ["key": "reps", "type": "number", "scale": 0],
        ["key": "weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1],
        ["key": "dist", "type": "number", "dimension": "distance"],
        ["key": "temp", "dimension": "temperature"],
        ["key": "mins", "type": "duration", "dimension": "mass"],
    ]

    @Test(arguments: ["reps * weight", "sets * reps * weight", "weight", "2 * weight", "-weight", "weight / 2",
                      "(reps + 1) * weight"])
    func aMass(_ expr: String) {
        #expect(DatasetSchema.inferRollupDimension(expr, fields: Self.defs(Self.measuring)) == "mass")
    }

    @Test(arguments: ["weight / reps", "reps / weight", "weight + 5", "weight - reps", "weight * dist", "weight * weight",
                      "reps * sets", "temp * 2", "mins * 2", "reps *", "", "nope * weight"])
    func noOneFigure(_ expr: String) {
        #expect(DatasetSchema.inferRollupDimension(expr, fields: Self.defs(Self.measuring)) == nil)
    }

    @Test func draftColumnsMeasureByName() {
        #expect(DatasetSchema.inferRollupDimension("reps * weight", fields: [FieldDef]()) == nil)
        #expect(DatasetSchema.inferRollupDimension(nil, fields: Self.defs(Self.measuring)) == nil)
        let drafts = [FieldDraftRow(id: "a", label: "Reps"), FieldDraftRow(id: "b", label: "Weight", dimension: "mass")]
        #expect(DatasetSchema.inferRollupDimension("reps * weight", fields: drafts) == "mass")
    }

    /// The deepest tree the parser builds, on a 512 KB stack (04 §0 pitfall 80).
    @Test func theDeepestTotal() async {
        let expr = String(repeating: "-", count: Rollup.maxDepth - 1) + "w"
        let shared = String(repeating: "w/(", count: 200) + "2" + String(repeating: ")", count: 200)
        let fields = Self.defs([["key": "w", "type": "number", "dimension": "mass"]])
        let read = await withCheckedContinuation { (done: CheckedContinuation<[String?], Never>) in
            let thread = Thread {
                let row = Self.entry("2026-10-18", [["key": "w", "value": 3]])
                let ast = try? Rollup.parse(expr)
                let total = DatasetSchema.rowRollup(row, ast: ast, fieldScales: [:])
                done.resume(returning: [DatasetSchema.inferRollupDimension(expr, fields: fields),
                                        DatasetSchema.inferRollupDimension(shared, fields: fields),
                                        total.map { jsNumberString($0) }])
            }
            thread.stackSize = 512 * 1024
            thread.start()
        }
        #expect(read == ["mass", nil, "-3"])
    }

    // MARK: Phase 8: measured columns

    static func weightRow(_ body: (inout FieldDraftRow) -> Void) -> FieldDraftRow {
        var row = FieldDraftRow(id: "w", label: "Weight", scale: 1, required: true)
        body(&row)
        return row
    }

    @Test(arguments: [(UnitSystem.metric, "kg", nil), (.metric, "lb", "lb"), (.imperial, "lb", nil),
                      (.imperial, "kg", "kg"), (.metric, "oz", "oz")] as [(UnitSystem, String, String?)])
    func aMeasuredColumn(_ system: UnitSystem, _ pick: String, _ pin: String?) {
        let row = Self.weightRow { $0.dimension = "mass"; $0.unitPick = pick; $0.unit = "kg"; $0.scale = 3 }
        var want: JSONObject = ["key": "weight", "label": "Weight", "type": "number", "required": true,
                                "dimension": "mass", "unit": "g", "scale": 1]
        if let pin { want["unitOverride"] = .string(pin) }
        let ser = DatasetSchema.serializeFields([row], system: system)
        #expect(ser == Self.defs([want]))
        let back = DatasetSchema.fieldsToRows(ser, makeId: { "r" }, system: system)
        #expect(back[0].dimension == "mass" && back[0].unitPick == pick && back[0].unit == "")
        #expect(back[0].scale == .int(Units.decimalsFor(pick)))
        #expect(DatasetSchema.serializeFields(back, system: system) == ser)
    }

    @Test func freeTextColumns() {
        // `fieldsToRows` in the reader's system (the JS's default).
        let stored = Self.defs([["key": "w", "label": "W", "type": "number", "dimension": "mass", "unit": "g", "scale": 1]])
        #expect(DatasetSchema.fieldsToRows(stored, makeId: { "r" }, system: .imperial)[0].unitPick == "lb")
        #expect(DatasetSchema.fieldsToRows(stored, makeId: { "r" }, system: .metric)[0].unitPick == "kg")
        let free = DatasetSchema.fieldsToRows(Self.defs([["key": "w", "label": "W", "type": "number", "unit": "kg", "scale": 1]]),
                                              makeId: { "r" }, system: .metric)[0]
        #expect(free == FieldDraftRow(id: "r", key: "w", label: "W", unit: "kg", scale: 1))
        // An unknown dimension is free text; only a number column measures.
        let area = Self.weightRow { $0.dimension = "area"; $0.unit = "m2"; $0.scale = 0 }
        #expect(DatasetSchema.serializeFields([area], system: .metric) == Self.defs([
            ["key": "weight", "label": "Weight", "type": "number", "required": true, "unit": "m2", "scale": 0],
        ]))
        let duration = Self.weightRow { $0.type = "duration"; $0.dimension = "mass"; $0.unitPick = "kg"; $0.scale = 0 }
        #expect(DatasetSchema.serializeFields([duration], system: .metric) == Self.defs([
            ["key": "weight", "label": "Weight", "type": "duration", "required": true, "scale": 0],
        ]))
        let odd = DatasetSchema.fieldsToRows(Self.defs([["key": "m", "type": "duration", "dimension": "mass"]]),
                                             makeId: { "r" }, system: .metric)[0]
        #expect(odd.dimension == nil && odd.unitPick == nil)
        #expect(DatasetSchema.detailOf(Self.weightRow { $0.dimension = "mass"; $0.unitPick = "lb" }) == "lb · required")
    }

    // MARK: Phase 8: private columns

    static let visRows = [
        FieldDraftRow(id: "a", label: "Distance", unit: "km", scale: 1, visibility: "public"),
        FieldDraftRow(id: "b", label: "Heart rate", unit: "bpm", required: true, visibility: "private"),
        FieldDraftRow(id: "c", label: "Calories", unit: "kcal", visibility: "unlisted"),
        FieldDraftRow(id: "d", label: "Feel", type: "rating", visibility: "secret"),
        FieldDraftRow(id: "e", label: "Where", type: "choice", vocabulary: ["Road"], visibility: "private"),
    ]
    static let visFields = defs([
        ["key": "distance", "label": "Distance", "type": "number", "unit": "km", "scale": 1],
        ["key": "heart_rate", "label": "Heart rate", "type": "number", "required": true, "unit": "bpm", "scale": 0,
         "visibility": "private"],
        ["key": "calories", "label": "Calories", "type": "number", "unit": "kcal", "scale": 0, "visibility": "unlisted"],
        ["key": "feel", "label": "Feel", "type": "rating", "min": 1, "max": 5],
        ["key": "where", "label": "Where", "type": "choice", "vocabulary": ["Road"], "visibility": "private"],
    ])

    @Test func aColumnsVisibility() {
        let plain = DatasetSchema.serializeFields(Self.visRows, system: .metric)
        #expect(plain.allSatisfy { !$0.has("visibility") })
        #expect(DatasetSchema.serializeFields(Self.visRows, system: .metric, withVisibility: true) == Self.visFields)
        let measured = Self.weightRow { $0.dimension = "mass"; $0.unitPick = "kg"; $0.visibility = "private" }
        #expect(DatasetSchema.serializeFields([measured], system: .metric, withVisibility: true) == Self.defs([
            ["key": "weight", "label": "Weight", "type": "number", "required": true, "dimension": "mass", "unit": "g",
             "scale": 1, "visibility": "private"],
        ]))
        let rows = DatasetSchema.fieldsToRows(Self.visFields, makeId: Self.ids("v"), system: .metric)
        #expect(rows.map(\.visibility) == [nil, "private", "unlisted", nil, "private"])
        #expect(DatasetSchema.serializeFields(rows, system: .metric, withVisibility: true) == Self.visFields)
        #expect(DatasetSchema.serializeFields(rows, system: .metric) == plain)
        let odd = Self.defs([["key": "x", "label": "X", "type": "text", "visibility": "public"],
                             ["key": "y", "label": "Y", "type": "text", "visibility": "nope"]])
        #expect(DatasetSchema.fieldsToRows(odd, makeId: { "r" }, system: .metric).allSatisfy { $0.visibility == nil })
    }

    // MARK: Phase 8: measured totals

    @Test func measuredTotals() {
        let fields = Self.defs([
            ["key": "reps", "label": "Reps", "type": "number", "scale": 0],
            ["key": "weight", "label": "Weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1],
        ])
        let keys = ["reps", "weight"]
        let rolled = DatasetSchema.serializeRollups([
            RollupDraftRow(id: "a", label: "Volume", expr: "reps * weight", unit: "kg", scale: 2),
            RollupDraftRow(id: "b", label: "Odd", expr: "weight + 5", unit: "kg"),
        ], fieldKeys: keys, fields: fields)
        #expect(rolled == Self.rollups([
            ["key": "volume", "expr": "reps * weight", "label": "Volume", "dimension": "mass", "unit": "g"],
            ["key": "odd", "expr": "weight + 5", "label": "Odd", "unit": "kg"],
        ]))
        #expect(DatasetSchema.serializeRollups([RollupDraftRow(id: "a", label: "Volume", expr: "reps * weight")],
                                               fieldKeys: keys)
            == Self.rollups([["key": "volume", "expr": "reps * weight", "label": "Volume"]]))
        var rows = DatasetSchema.rollupsToRows(rolled ?? [], makeId: { "r" })
        #expect(rows[0] == RollupDraftRow(id: "r", key: "volume", label: "Volume", expr: "reps * weight"))
        #expect(rows[1].unit == "kg")
        #expect(DatasetSchema.serializeRollups(rows, fieldKeys: keys, fields: fields) == rolled)
        rows[0].expr = "weight + reps"
        #expect(DatasetSchema.serializeRollups([rows[0]], fieldKeys: keys, fields: fields)
            == Self.rollups([["key": "volume", "expr": "weight + reps", "label": "Volume"]]))
    }

    // MARK: Phase 8: a ride, 5230 m

    static let rides = dataset([
        "name": "Rides", "inputMethod": "form",
        "fields": [
            ["key": "route", "label": "Route", "type": "text"],
            ["key": "dist", "label": "Distance", "type": "number", "dimension": "distance", "unit": "m", "scale": 3,
             "required": true],
            ["key": "laps", "label": "Laps", "type": "number", "scale": 0],
        ],
        "rollups": [["key": "total", "label": "Total", "expr": "laps * dist", "dimension": "distance", "unit": "m"]],
    ], rkey: "rides")

    static func columns(of t: TrackerRef) -> [FieldDef] {
        (t.value["fields"]?.arrayValue ?? []).compactMap(FieldDef.init(json:))
    }

    static let F = columns(of: rides)
    static let e1 = entry("2026-09-14", [["key": "route", "text": "Hill loop"], ["key": "dist", "value": 5_230_000],
                                         ["key": "laps", "value": 2]])
    static let e2 = entry("2026-09-16", [["key": "route", "text": "Long way"], ["key": "dist", "value": 10_000_000]])

    @Test(arguments: [(UnitSystem.metric, "5.23", "km", "10.00 km"), (.imperial, "3.25", "mi", "6.21 mi")])
    func aRide(_ system: UnitSystem, _ fig: String, _ unit: String, _ best: String) {
        let s = Self.schema(system)
        let v1 = Self.fields(of: Self.e1)
        #expect(s.fieldDisplay(Self.F[1], v1[1], tracker: Self.rides) == "\(fig) \(unit)")
        #expect(s.fieldFigure(Self.F[1], v1[1], tracker: Self.rides) == fig)
        #expect(s.fieldHead(Self.F[1], tracker: Self.rides) == "Distance (\(unit))")
        #expect(s.fieldKeyLine(Self.F[1], tracker: Self.rides) == "Distance (\(unit)) *")
        #expect(s.rowLine(Self.F, Self.e1, tracker: Self.rides) == "Hill loop · \(fig) \(unit) · 2")
        #expect(s.fieldDisplay(Self.F[2], v1[2], tracker: Self.rides) == "2")
        #expect(s.fieldHead(Self.F[2], tracker: Self.rides) == "Laps")
        let d = s.rowToDraft(Self.F, entry: Self.e1, tracker: Self.rides)
        #expect(d == ["route": .text("Hill loop"), "dist": .text(fig), "laps": .text("2")])
        #expect(s.draftToFields(Self.F, draft: d, tracker: Self.rides, seed: Self.e1) == v1)
        #expect(s.missingRequired(Self.F, draft: Self.texts(["route": "x", "dist": ""]), tracker: Self.rides)
            == [MissingField(key: "dist", label: "Distance")])
        #expect(s.missingRequired(Self.F, draft: d, tracker: Self.rides) == [])
        #expect(s.bestPerField(Self.F, [Self.e1, Self.e2], tracker: Self.rides) == ["Distance \(best)"])
        #expect(s.bestByName(Self.F, [Self.e1, Self.e2], tracker: Self.rides)
            == ["Long way \(best) (Sep 16)", "Hill loop \(fig) \(unit) (Sep 14)"])
    }

    @Test func typedDistances() {
        func stored(_ s: DatasetSchema, _ text: String, tracker: TrackerRef? = Self.rides, seed: EntryRef? = nil) -> Int? {
            s.draftToFields(Self.F, draft: ["dist": .text(text)], tracker: tracker, seed: seed).first?.value
        }
        #expect(stored(Self.imperial, "3.3", seed: Self.e1) == 5_310_835)
        #expect(stored(Self.imperial, "3.25") == 5_230_368)
        #expect(stored(Self.imperial, "3.25", seed: Self.e1) == 5_230_000)
        #expect(stored(Self.metric, "5.23", seed: Self.e1) == 5_230_000)
        // No tracker: the record as it is.
        for s in [Self.metric, Self.imperial] {
            #expect(s.fieldDisplay(Self.F[1], Self.fields(of: Self.e1)[1]) == "5,230 m")
            #expect(s.fieldHead(Self.F[1]) == "Distance (m)")
            #expect(s.rowToDraft(Self.F, entry: Self.e1)["dist"] == .text("5230"))
            #expect(stored(s, "5230", tracker: nil) == 5_230_000)
        }
    }

    @Test func theOwnersPin() {
        let lifts = Self.dataset(["name": "Lifts", "inputMethod": "form", "fields": [
            ["key": "weight", "label": "Weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1,
             "unitOverride": "lb"],
        ]])
        let f = Self.columns(of: lifts)[0]
        let v = FieldValue(raw: ["key": "weight", "value": 800_000])
        let owner = Self.schema(.metric, did: "did:plc:test")
        #expect(owner.fieldDisplay(f, v, tracker: lifts) == "176.4 lb")
        #expect(owner.fieldHead(f, tracker: lifts) == "Weight (lb)")
        #expect(Self.schema(.metric, did: "did:plc:someone").fieldDisplay(f, v, tracker: lifts) == "80.0 kg")
        #expect(Self.schema(.imperial, did: "did:plc:someone").fieldDisplay(f, v, tracker: lifts) == "176.4 lb")
    }

    @Test func aHeadlinesFigures() {
        let rollups = (Self.rides.value["rollups"]?.arrayValue ?? []).compactMap(RollupDef.init(json:))
        #expect(DatasetSchema.headlineMeasure(Self.F, rollups)?.opts == FigureOpts(field: .rollup("total")))
        #expect(DatasetSchema.headlineMeasure(Self.F, rollups)?.unit == "m")
        #expect(DatasetSchema.headlineMeasure(Self.F, [])?.opts == FigureOpts(field: .column("dist")))
    }

    // MARK: Phase 8: a workout's moving time (check-checkin-flow)

    static let wRun = dataset([
        "name": "Running", "inputMethod": "form", "entryMode": "workout", "sport": "run", "visibility": "public",
        "fields": .array(Workout.workoutColumns(Workout.sportEntry("run")).map(JSONValue.object)),
    ], did: "did:plc:workout7check7owner7zz", rkey: "3mrun")
    static let cols = columns(of: wRun)
    static let moving = cols.first { $0.key == "moving" }!
    static let tenK = entry("2026-10-15", [["key": "distance", "value": 10_200_000], ["key": "moving", "value": 3130]])
    static let fiveK = entry("2026-10-15", [["key": "distance", "value": 5_000_000], ["key": "moving", "value": 1500]])

    @Test func aMovingTimeIsAClock() {
        let s = Self.metric
        let d = s.rowToDraft(Self.cols, entry: Self.tenK, tracker: Self.wRun)
        #expect(d == Self.texts(["distance": "10.2", "moving": "52:10", "elevation": "", "hr": ""]))
        #expect(s.draftToFields(Self.cols, draft: d, tracker: Self.wRun, seed: Self.tenK) == Self.fields(of: Self.tenK))
        var typed = DatasetSchema.blankDraft(Self.cols)
        typed["distance"] = .text("10.2")
        typed["moving"] = .text("52:10")
        #expect(s.draftToFields(Self.cols, draft: typed, tracker: Self.wRun)
            == Self.values([["key": "distance", "value": 10_200_000], ["key": "moving", "value": 3130]]))
        let hour = Self.entry("2026-10-18", [["key": "moving", "value": 3725]])
        #expect(s.rowToDraft(Self.cols, entry: hour, tracker: Self.wRun)["moving"] == .text("1:02:05"))
        let v = FieldValue(raw: ["key": "moving", "value": 3130])
        #expect(s.fieldDisplay(Self.moving, v, tracker: Self.wRun) == "52:10")
        #expect(s.fieldFigure(Self.moving, v, tracker: Self.wRun) == "52:10")
        #expect(s.fieldHead(Self.moving, tracker: Self.wRun) == "Moving time")
        #expect(s.fieldKeyLine(Self.moving, tracker: Self.wRun) == "Moving time")
        #expect(s.bestPerField(Self.cols, [Self.tenK, Self.fiveK], tracker: Self.wRun)
            == ["Distance 10.2 km", "Moving time 52:10"])
        #expect(s.missingRequired(Self.cols, draft: ["moving": .text("5:75")], tracker: Self.wRun) == [])
    }

    @Test(arguments: [("1:02:05", 3725, true), ("52", 3120, true), ("5:75", nil, false), ("0.004", nil, false),
                      ("0.008", nil, false), ("0", nil, false), ("0:00", nil, false), ("0.01", 1, true),
                      ("", nil, true), ("  ", nil, true), ("52:10", 3130, true)] as [(String, Int?, Bool)])
    func movingTyped(_ text: String, _ seconds: Int?, _ reads: Bool) {
        let draft: RowDraft = ["moving": .text(text)]
        #expect(Self.metric.draftToFields(Self.cols, draft: draft, tracker: Self.wRun).map(\.value)
            == (seconds.map { [$0] } ?? []))
        #expect(DatasetSchema.movingError(Self.cols, draft: draft, tracker: Self.wRun)
            == (reads ? "" : "Moving time needs h:mm:ss, mm:ss or minutes."))
        // Without the tracker nothing is a workout.
        #expect(DatasetSchema.movingError(Self.cols, draft: draft, tracker: nil) == "")
    }

    /// A clock in the viewer's own digits reads.
    @Test func movingInTheViewersDigits() {
        let cairo = Locale(identifier: "ar_EG")
        let s = DatasetSchema(cal: Self.london, locale: cairo, words: DateWords(locale: cairo, cal: Self.london), viewer: UnitsViewer(system: .metric, did: nil))
        #expect(s.draftToFields(Self.cols, draft: ["moving": .text("٥٢:١٠")], tracker: Self.wRun).map(\.value) == [3130])
        #expect(DatasetSchema.movingError(Self.cols, draft: ["moving": .text("٥٢:١٠")], tracker: Self.wRun, locale: cairo) == "")
        #expect(DatasetSchema.movingError(Self.cols, draft: ["moving": .text("٥:٧٥")], tracker: Self.wRun, locale: cairo) != "")
    }

    @Test func movingErrorWithoutTheKey() {
        #expect(DatasetSchema.movingError(Self.cols, draft: [:], tracker: Self.wRun) == "")
    }

    @Test func anotherClientsMinutes() {
        var minutes = Self.wRun
        minutes.value["fields"] = .array(Self.cols.map { f in
            f.key == "moving" ? .object(f.raw.merging(["unit": "min"]) { $1 }) : f.json
        })
        let col = Self.columns(of: minutes).filter { $0.key == "moving" }
        let row = Self.entry("2026-10-18", [["key": "moving", "value": 52]])
        #expect(Self.metric.rowToDraft(col, entry: row, tracker: minutes)["moving"] == .text("52:00"))
        #expect(Self.metric.draftToFields(col, draft: ["moving": .text("52:00")], tracker: minutes, seed: row)
            == Self.values([["key": "moving", "value": 52]]))
        // A new time is stored in the column's minutes at its scale (Node: 90 s is 2 min).
        #expect(Self.metric.draftToFields(col, draft: ["moving": .text("1:30")], tracker: minutes, seed: row)
            == Self.values([["key": "moving", "value": 2]]))
    }

    @Test func aPlainFormsDuration() {
        let s = Self.metric
        let col = Self.defs([["key": "moving", "label": "Moving time", "type": "duration", "unit": "s", "scale": 0]])
        let form = Self.dataset(["name": "Laps", "fields": .array(col.map(\.json))])
        let v = FieldValue(raw: ["key": "moving", "value": 3130])
        #expect(s.fieldDisplay(col[0], v, tracker: form) == "3,130 s")
        #expect(s.fieldHead(col[0], tracker: form) == "Moving time (s)")
        #expect(s.fieldKeyLine(col[0], tracker: form) == "Moving time (s)")
        let row = Self.entry("2026-10-18", [["key": "moving", "value": 3130]])
        #expect(s.rowToDraft(col, entry: row, tracker: form)["moving"] == .text("3130"))
        #expect(s.draftToFields(col, draft: ["moving": .text("52:10")], tracker: form) == [])
        #expect(DatasetSchema.movingError(col, draft: ["moving": .text("52:10")], tracker: form) == "")
        // The metrics variant's Ride, a plain form in minutes.
        let ride = Self.dataset(["name": "Ride", "inputMethod": "form", "fields": [
            ["key": "distance", "label": "Distance", "type": "number", "dimension": "distance", "unit": "m", "scale": 3],
            ["key": "moving", "label": "Moving time", "type": "duration", "unit": "min", "scale": 0],
        ]])
        #expect(s.fieldDisplay(Self.columns(of: ride)[1], FieldValue(raw: ["key": "moving", "value": 61]), tracker: ride)
            == "61 min")
    }
}
