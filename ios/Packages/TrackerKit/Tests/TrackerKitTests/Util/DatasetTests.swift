import Foundation
import Testing
import TrackerKit

private typealias F = JSAnalyticsFixture
private typealias X = JSLevelingDatasetFixture

/// utils/dataset.js (04 §2.17): the rows of 04 §5.16 (from
/// check-tracker-models and check-tracker-form), then every row of the
/// `js-dataset-*.json` files, which hold what the web's own dataset.js
/// answered.
@Suite struct DatasetTests {
    private static let cal = JSCoreFixture.london
    private static let schema = DatasetSchema(cal: cal, locale: JSCoreFixture.enUS)

    // MARK: - The bench's account

    /// check-tracker-models' `strength`: its fields, its rollups and its
    /// five rows, with the week of the bench's NOW (Saturday 19 September
    /// 2026).
    private struct Bench {
        var fields: [FieldDef]
        var rollups: [RollupDef]
        var rows: [EntryRef]
        var week: [String]

        init() throws {
            let models = try X.other("models-fixture")
            let (trackers, entries) = try X.account(models["trackers"], models["entriesByTracker"])
            let strength = try #require(trackers.first { $0.rkey == "strength" })
            fields = strength.tracker.fields ?? []
            rollups = strength.tracker.rollups ?? []
            rows = entries[strength.uri] ?? []
            week = try F.rows(try F.object(models["week"])["cols"]).map { try F.string($0["key"]) }
        }
    }

    private static func cells(_ values: [FieldValue]) -> JSONValue {
        .array(values.map { .object($0.raw) })
    }

    private static func defs(_ values: [FieldDef]) -> JSONValue {
        .array(values.map { .object($0.raw) })
    }

    private static func defs(_ values: [RollupDef]?) -> JSONValue {
        values.map { .array($0.map { .object($0.raw) }) } ?? .null
    }

    // MARK: - 04 §5.16: rows

    @Test func aRowWritesFieldsAndNoValue() throws {
        let bench = try Bench()
        let draft: RowDraft = ["lift": .text(" Squat "), "reps": .text("5"), "weight": .text("82.5"), "ok": .flag(true), "kind": .text("a"),
                               "mins": .text("")]
        let written = DatasetSchema.draftToFields(bench.fields, draft: draft)
        #expect(Self.cells(written) == [["key": "lift", "text": "Squat"], ["key": "reps", "value": 5], ["key": "weight", "value": 825]])
        // No top-level value (R15): a cell is all a row holds of a datum.
        #expect(!written.contains { $0.key == "value" })
        #expect(DatasetSchema.draftToFields(bench.fields, draft: ["lift": .text(""), "reps": .text("x"), "weight": .text("")]).isEmpty)
        #expect(DatasetSchema.draftToFields(bench.fields, draft: [:]).isEmpty)
    }

    @Test func aRequiredFieldLeftEmptyIsNamed() throws {
        let bench = try Bench()
        #expect(DatasetSchema.missingRequired(bench.fields, draft: ["lift": .text("Chin-up"), "reps": .text("8"), "weight": .text("")])
            == [MissingField(key: "weight", label: "Weight")])
        #expect(DatasetSchema.missingRequired(bench.fields, draft: ["lift": .text(" Squat "), "reps": .text("5"), "weight": .text("82.5")]).isEmpty)
        // A yes or no always has an answer.
        let toggle = FieldDef(raw: ["key": "t", "label": "T", "type": "toggle", "required": true])
        #expect(DatasetSchema.missingRequired([toggle], draft: [:]).isEmpty)
    }

    @Test func aChinUpWithNoWeightHasNoVolume() throws {
        let bench = try Bench()
        let keys = bench.fields.compactMap(\.key)
        let exprs = [["key": "v", "expr": "reps * weight"], ["key": "bad", "expr": "reps *"], ["key": "x", "expr": "nope + 1"],
                     ["key": "n", "expr": "-(reps + 2) / 2"]].map { RollupDef(raw: $0) }
        let parsed = DatasetSchema.rollupAsts(exprs, fieldKeys: keys)
        #expect(parsed.map { $0.ast != nil } == [true, false, false, true])
        #expect(DatasetSchema.rowRollup(bench.rows[4], ast: parsed[0].ast, fieldScales: ["weight": 1]) == nil)
        // The row before it has both: 5 reps of 70 kg.
        #expect(DatasetSchema.rowRollup(bench.rows[3], ast: parsed[0].ast, fieldScales: ["weight": 1]) == 350)
        #expect(DatasetSchema.rowRollup(bench.rows[4], ast: parsed[3].ast, fieldScales: [:]) == -5)
        #expect(DatasetSchema.rowRollup(bench.rows[3], ast: nil, fieldScales: [:]) == nil)
        #expect(Rollup.vars(parsed[0].ast) == ["reps", "weight"])
    }

    @Test func theBestOfEachNamedRow() throws {
        let bench = try Bench()
        let best = Self.schema.bestByName(bench.fields, bench.rows)
        #expect(best.first?.hasPrefix("Squat 80 kg") == true, "bestByName: \(best)")
        #expect(best.count == 3)
        #expect(Self.schema.bestPerField(bench.fields, bench.rows) == ["Weight 80 kg"])
    }

    // MARK: - 04 §5.16: the schema editor's rows

    private static let benchRows: [FieldDraftRow] = [
        FieldDraftRow(id: "a", label: " Exercise ", type: "text"),
        FieldDraftRow(id: "b", label: "Sets", type: "number", unit: "", scale: "0"),
        FieldDraftRow(id: "c", label: "Weight", type: "number", unit: " kg ", scale: 9, required: true),
        FieldDraftRow(id: "d", label: "Feel", type: "rating", rating: FieldDraftRating(min: "0", max: "10", labels: [" ok ", ""])),
        FieldDraftRow(id: "e", label: "Where", type: "choice", vocabulary: [" Gym ", "", "Home"]),
        FieldDraftRow(id: "f", label: "", type: "number"),
        FieldDraftRow(id: "g", label: "Sets", type: "number"),
        FieldDraftRow(id: "h", label: "!!!", type: "toggle"),
    ]

    @Test func theEditorsRowsAsTheRecordsFields() {
        let ser = DatasetSchema.serializeFields(Self.benchRows)
        #expect(Self.defs(ser) == [
            ["key": "exercise", "label": "Exercise", "type": "text"],
            ["key": "sets", "label": "Sets", "type": "number", "scale": 0],
            ["key": "weight", "label": "Weight", "type": "number", "required": true, "unit": "kg", "scale": 6],
            ["key": "feel", "label": "Feel", "type": "rating", "min": 0, "max": 10, "labels": ["ok", ""]],
            ["key": "where", "label": "Where", "type": "choice", "vocabulary": ["Gym", "Home"]],
            ["key": "sets_2", "label": "Sets", "type": "number", "scale": 0],
            ["key": "f7", "label": "!!!", "type": "toggle"],
        ])
        #expect(DatasetSchema.numericFieldKeys(Self.benchRows) == ["sets", "weight", "feel", "sets_2", "f7"])

        var n = 0
        let back = DatasetSchema.fieldsToRows(ser) {
            n += 1
            return "id\(n)"
        }
        #expect(DatasetSchema.serializeFields(back) == ser)
        #expect(back[0].id == "id1")
        #expect(back[3].rating.min == 0)
        #expect(back.map(\.id) == (1...7).map { "id\($0)" })
    }

    @Test func rollupsRoundTrip() {
        var n = 0
        let ids = {
            n += 1
            return "id\(n)"
        }
        let rows = DatasetSchema.rollupsToRows([RollupDef(raw: ["key": "v", "label": "Volume", "expr": "sets * weight"])], makeId: ids)
        #expect(rows == [RollupDraftRow(id: "id1", key: "v", label: "Volume", expr: "sets * weight")])
        #expect(Self.defs(DatasetSchema.serializeRollups(rows, fieldKeys: ["sets", "weight"])) == [["key": "v", "expr": "sets * weight", "label": "Volume"]])
        // A rollup that does not parse is dropped, and none is nil.
        let bad = [RollupDraftRow(id: "1", label: "Bad", expr: "sets *"), RollupDraftRow(id: "2", label: "Nothing", expr: "")]
        #expect(DatasetSchema.serializeRollups(bad, fieldKeys: ["sets"]) == nil)
        #expect(DatasetSchema.serializeRollups([], fieldKeys: []) == nil)
        // A key from its name.
        let named = [RollupDraftRow(id: "1", label: "Total load", expr: " sets * weight ")]
        #expect(Self.defs(DatasetSchema.serializeRollups(named, fieldKeys: ["sets", "weight"]))
            == [["key": "total_load", "expr": "sets * weight", "label": "Total load"]])
    }

    @Test func aStoredTotalKeepsItsUnitAndScaleThroughAnEdit() {
        // check-tracker-form.
        let stored = [RollupDef(raw: ["key": "volume", "label": "Volume", "expr": "sets * reps", "unit": "kg", "scale": 0])]
        let back = DatasetSchema.serializeRollups(DatasetSchema.rollupsToRows(stored) { "id" }, fieldKeys: ["sets", "reps"])
        #expect(Self.defs(back) == [["key": "volume", "expr": "sets * reps", "label": "Volume", "unit": "kg", "scale": 0]])
    }

    @Test func isValidExpr() throws {
        let keys = try Bench().fields.compactMap(\.key)
        #expect(DatasetSchema.isValidExpr("reps * weight", fieldKeys: keys))
        #expect(!DatasetSchema.isValidExpr("", fieldKeys: keys))
        #expect(!DatasetSchema.isValidExpr("reps +", fieldKeys: keys))
        #expect(!DatasetSchema.isValidExpr(nil, fieldKeys: keys))
        #expect(!DatasetSchema.isValidExpr("   ", fieldKeys: []))
        // With no keys any name will do.
        #expect(DatasetSchema.isValidExpr("anything * 2"))
    }

    @Test func slug() {
        #expect(DatasetSchema.slug("  Rep Max (kg) ") == "rep_max_kg")
        #expect(DatasetSchema.slug(String(repeating: "x", count: 80)).count == 64)
        #expect(DatasetSchema.slug(nil) == "")
        #expect(DatasetSchema.slug("!!!") == "")
        // toLowerCase comes first: the Kelvin sign is a k, and a dotted
        // capital I is an i and a mark.
        #expect(DatasetSchema.slug("\u{212A}elvin") == "kelvin")
        #expect(DatasetSchema.slug("\u{130}stanbul") == "i_stanbul")
        #expect(DatasetSchema.slug("Gr\u{F6}\u{DF}e") == "gr_e")
    }

    @Test func newFieldIsTheGamePresetRowShape() {
        let row = DatasetSchema.newField(id: "z1")
        #expect(row.id == "z1")
        #expect(Mirror(reflecting: row).children.compactMap(\.label) == ["id", "key", "label", "type", "unit", "scale", "rating", "vocabulary", "required"])
        #expect(row == FieldDraftRow(id: "z1", key: "", label: "", type: "number", unit: "", scale: 0,
                                     rating: FieldDraftRating(min: 1, max: 5, labels: []), vocabulary: [], required: false))
    }

    @Test func detailOf() {
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "1", type: "number", unit: "kg", scale: 1, required: true)) == "kg \u{B7} step 0.1 \u{B7} required")
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "1", type: "choice", vocabulary: ["a", ""])) == "1 choice \u{B7} optional")
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "1", type: "text")) == "Free words, never charted \u{B7} optional")
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "1", type: "rating")) == "1 to 5 \u{B7} optional")
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "1", type: "choice")) == "no choices yet \u{B7} optional")
        #expect(DatasetSchema.detailOf(FieldDraftRow(id: "1", type: "duration", scale: 9)) == "step 0.000001 \u{B7} optional")
    }

    @Test func ratingOptions() {
        let options = DatasetSchema.ratingOptions(FieldDef(raw: ["min": 1, "max": 3, "labels": ["low"]]))
        #expect(options == [FieldRatingOption(id: "1", label: "low"), FieldRatingOption(id: "2", label: "2"), FieldRatingOption(id: "3", label: "3")])
        #expect(DatasetSchema.ratingOptions(FieldDef(raw: ["min": 0, "max": 100])).count == 20)
        #expect(DatasetSchema.ratingOptions(FieldDef(raw: [:])).map(\.id) == ["1", "2", "3", "4", "5"])
    }

    @Test func theConstants() {
        #expect(DatasetSchema.selectAt == 12)
        #expect(DatasetSchema.fieldTypes.count == 6)
        #expect(DatasetSchema.fieldTypes[5].label == "Yes or no")
        #expect(DatasetSchema.fieldTypes.map(\.id) == [.number, .text, .choice, .rating, .duration, .toggle])
        #expect(DatasetSchema.numericFieldTypes == ["number", "rating", "duration", "toggle"])
        #expect(DatasetSchema.measureFieldTypes == ["number", "rating", "duration"])
    }

    // MARK: - 04 §5.16: the dataset page

    @Test func theHeadlineMeasure() throws {
        let bench = try Bench()
        let measure = try #require(DatasetSchema.headlineMeasure(bench.fields, bench.rollups))
        guard case .rollup(let key, let label, let unit, _) = measure else {
            Issue.record("the headline measure is \(measure), not the first rollup")
            return
        }
        #expect(key == "volume")
        #expect(label == "Volume")
        #expect(unit == "")
        // Else the first measured field, and none for a yes or no alone.
        #expect(DatasetSchema.headlineMeasure(bench.fields, []) == .field(key: "reps", label: "Reps", unit: "", scale: 0))
        #expect(DatasetSchema.headlineMeasure([FieldDef(raw: ["key": "ok", "type": "toggle"])], []) == nil)
    }

    @Test func aWeeksVolume() throws {
        let bench = try Bench()
        let measure = DatasetSchema.headlineMeasure(bench.fields, bench.rollups)
        let scales = DatasetSchema.fieldScales(bench.fields)
        #expect(scales == ["lift": 0, "reps": 0, "weight": 1])
        let volume = try #require(Self.schema.weeklyVolume(bench.rows, weekKeys: bench.week, measure: measure, fieldScales: scales))
        // day(-4) and day(-2) of the bench's Saturday.
        #expect(volume.rows.map(\.date) == ["2026-09-15", "2026-09-17"])
        #expect(volume.rows.map(\.value) == [625, 350])
        #expect(volume.total == 975)
        #expect(volume.prev == 375)
        #expect(volume.rows[0].pct == 100)
        #expect(Self.schema.weeklyVolume([], weekKeys: bench.week, measure: measure, fieldScales: scales) == nil)
        #expect(Self.schema.weeklyVolume(bench.rows, weekKeys: [], measure: measure, fieldScales: scales) == nil)
        #expect(Self.schema.weeklyVolume(bench.rows, weekKeys: bench.week, measure: nil, fieldScales: scales) == nil)
    }

    @Test func theLastSessionInTheOrderItWasDone() throws {
        let bench = try Bench()
        let last = DatasetSchema.lastSession(bench.rows)
        #expect(last.date == "2026-09-17")
        #expect(last.rows.map { $0.entry.fields?.first?.text } == ["Bench", "Chin-up"])
        #expect(DatasetSchema.lastSession([]) == DatasetSession(date: nil, rows: []))
    }

    @Test func theTableLayout() throws {
        let bench = try Bench()
        let measure = DatasetSchema.headlineMeasure(bench.fields, bench.rollups)
        let layout = DatasetSchema.tableLayout(bench.fields, measure: measure)
        #expect(layout.namer?.key == "lift")
        #expect(layout.cols.count == 2)
        #expect(layout.asTable)
        // Past four columns it is a line.
        let five = [FieldDef(raw: ["key": "n", "type": "text"])] + ["a", "b", "c", "d"].map { FieldDef(raw: ["key": .string($0), "type": "number"]) }
        #expect(!DatasetSchema.tableLayout(five, measure: measure).asTable)
        #expect(DatasetSchema.tableLayout(five, measure: nil).asTable)
        #expect(!DatasetSchema.tableLayout([FieldDef(raw: ["key": "n", "type": "text"])], measure: nil).asTable)
    }

    // MARK: - Where the port is narrower than the JS, or cannot follow it

    @Test func aFigureJSONCannotHoldIsNotWritten() {
        let fields = [FieldDef(raw: ["key": "n", "type": "number", "scale": 2]), FieldDef(raw: ["key": "c", "type": "choice"])]
        // The JS writes Infinity, which JSON spells null; here the cell is left out.
        #expect(DatasetSchema.draftToFields(fields, draft: ["n": .text("Infinity")]).isEmpty)
        #expect(DatasetSchema.draftToFields(fields, draft: ["n": .text("1e400")]).isEmpty)
        #expect(DatasetSchema.draftToFields(fields, draft: ["n": .text("1e30")]).isEmpty)
        // A flag is no choice (the JS would write `choice: true`).
        #expect(DatasetSchema.draftToFields(fields, draft: ["c": .flag(true)]).isEmpty)
        // A figure is read as JS reads a number.
        #expect(Self.cells(DatasetSchema.draftToFields(fields, draft: ["n": .text(" 0x10 ")])) == [["key": "n", "value": 1600]])
        #expect(Self.cells(DatasetSchema.draftToFields(fields, draft: ["n": .text("-0")])) == [["key": "n", "value": 0]])
        #expect(DatasetSchema.draftToFields(fields, draft: ["n": .text("1,5")]).isEmpty)
    }

    @Test func ofTwoCellsWithOneKeyTheLaterIsRead() {
        let reps = FieldDef(raw: ["key": "reps", "type": "number"])
        let row = JSSmallFixture.record(.entry, rkey: "r", value: ["fields": [["key": "reps", "value": 3], ["key": "sets", "value": 1], ["key": "reps", "value": 8]]])
        #expect(DatasetSchema.cell(reps, in: row)?.value == 8)
        #expect(Self.schema.rowLine([reps], row) == "8")
        #expect(DatasetSchema.rowToDraft([reps], entry: row) == ["reps": .text("8")])
        #expect(DatasetSchema.cell(reps, in: nil) == nil)
        #expect(DatasetSchema.cell(FieldDef(raw: ["key": "gone"]), in: row) == nil)
        // The bests and the measure walk the cells: the first with a value is the measure's.
        #expect(DatasetSchema.measureValue(.field(key: "reps", label: "Reps", unit: "", scale: 0), row) == 3)
    }

    @Test func aFieldWithNoKeyReadsNoCell() {
        let keyless = FieldDef(raw: ["label": "Reps", "type": "number", "required": true])
        let numbered = FieldDef(raw: ["key": 5, "label": "Five", "type": "number"])
        let row = JSSmallFixture.record(.entry, rkey: "r", value: ["date": "2026-10-18", "fields": [["value": 3], ["key": 5, "value": 4]]])
        #expect(DatasetSchema.blankDraft([keyless, numbered]).isEmpty)
        #expect(DatasetSchema.rowToDraft([keyless, numbered], entry: row).isEmpty)
        #expect(DatasetSchema.missingRequired([keyless], draft: [:]).isEmpty)
        #expect(Self.schema.rowLine([keyless, numbered], row) == "")
        #expect(Self.schema.bestPerField([keyless, numbered], [row]).isEmpty)
        #expect(DatasetSchema.fieldScales([keyless, numbered]).isEmpty)
        // It is still named, as the JS names it.
        #expect(DatasetSchema.fieldHead(keyless) == "Reps")
        #expect(DatasetSchema.fieldHead(FieldDef(raw: [:])) == "undefined")
    }

    @Test func aKeyThatNamesAMemberOfObjectPrototypeIsAKeyLikeAnyOther() throws {
        // In the JS a row's cells sit in a plain object, so `constructor`
        // reads as present in every row and the rollup is worked out with 0
        // for it. Here the row lacks the field, and the rollup has no value.
        let ast = try Rollup.parse("constructor * 2")
        let row = JSSmallFixture.record(.entry, rkey: "r", value: ["fields": [["key": "reps", "value": 3]]])
        #expect(DatasetSchema.rowRollup(row, ast: ast) == nil)
        let with = JSSmallFixture.record(.entry, rkey: "r", value: ["fields": [["key": "constructor", "value": 3]]])
        #expect(DatasetSchema.rowRollup(with, ast: ast) == 6)
    }

    @Test func aUnitIsNeverCutInsideAPair() {
        // 31 units, then an emoji of two: `slice(0, 32)` leaves half of it,
        // which a Swift string cannot hold.
        let unit = String(repeating: "u", count: 31) + "\u{1F3CB}x"
        let out = DatasetSchema.serializeRollups([RollupDraftRow(id: "1", key: "v", expr: "2", unit: unit)])
        #expect(out?.first?.unit == String(repeating: "u", count: 31))
        let whole = String(repeating: "u", count: 30) + "\u{1F3CB}x"
        #expect(DatasetSchema.serializeRollups([RollupDraftRow(id: "1", key: "v", expr: "2", unit: whole)])?.first?.unit
            == String(repeating: "u", count: 30) + "\u{1F3CB}")
    }

    @Test func aWeekThatHoldsNaNIsEqualToItself() {
        let week = WeeklyVolume(rows: [WeeklyVolume.Row(date: "2026-10-18", value: .nan, pct: .nan)], total: .nan, prev: 0)
        #expect(week == week)
        #expect(Set([week, week]).count == 1)
        #expect(week != WeeklyVolume(rows: week.rows, total: 1, prev: 0))
        // An infinity and its opposite on one day: the JS's sum is NaN too.
        let fields = [FieldDef(raw: ["key": "n", "type": "number"])]
        let rows = ["Infinity", "-Infinity"].enumerated().map { index, value in
            JSSmallFixture.record(.entry, rkey: "r\(index)", value: ["date": "2026-10-18", "fields": [["key": "n", "value": .string(value)]]])
        }
        let measure = DatasetSchema.headlineMeasure(fields, [])
        let volume = Self.schema.weeklyVolume(rows, weekKeys: ["2026-10-18"], measure: measure)
        #expect(volume?.total.isNaN == true)
        #expect(volume == volume)
        // (byDay.get(d) || 0) + n: a sum that has become NaN starts again from 0.
        let third = JSSmallFixture.record(.entry, rkey: "r2", value: ["date": "2026-10-18", "fields": [["key": "n", "value": 7]]])
        #expect(Self.schema.weeklyVolume(rows + [third], weekKeys: ["2026-10-18"], measure: measure)?.total == 7)
    }

    @Test func theBestsTakeAnyLimit() throws {
        let bench = try Bench()
        let all = Self.schema.bestByName(bench.fields, bench.rows, limit: 10)
        #expect(all.count == 3)
        #expect(Self.schema.bestByName(bench.fields, bench.rows, limit: 0).isEmpty)
        // slice(0, -1): all but the last.
        #expect(Self.schema.bestByName(bench.fields, bench.rows, limit: -1) == Array(all.dropLast()))
        #expect(Self.schema.bestByName(bench.fields, bench.rows, limit: .min).isEmpty)
        #expect(Self.schema.bestByName(bench.fields, bench.rows, limit: .max) == all)
    }

    // MARK: - Reading the fixtures

    private static func draftRow(_ value: JSONValue) throws -> FieldDraftRow {
        let o = try F.object(value)
        func text(_ key: String) -> String { o[key]?.stringValue ?? "" }
        func texts(_ list: JSONValue?) -> [String] { (list?.arrayValue ?? []).map { $0.stringValue ?? "" } }
        let rating = o["rating"]?.objectValue
        return FieldDraftRow(
            id: text("id"), key: text("key"), label: text("label"), type: text("type"), unit: text("unit"),
            // A key the JS row lacks reads as the row's default does: Number(undefined) || 0 is 0, and `?? 1` is 1.
            scale: o["scale"] ?? 0,
            rating: FieldDraftRating(min: rating?["min"] ?? 1, max: rating?["max"] ?? 5, labels: texts(rating?["labels"])),
            vocabulary: texts(o["vocabulary"]), required: o["required"]?.boolValue ?? false)
    }

    private static func json(_ row: FieldDraftRow) -> JSONValue {
        [
            "id": .string(row.id), "key": .string(row.key), "label": .string(row.label), "type": .string(row.type), "unit": .string(row.unit),
            "scale": row.scale,
            "rating": ["min": row.rating.min, "max": row.rating.max, "labels": .array(row.rating.labels.map(JSONValue.string))],
            "vocabulary": .array(row.vocabulary.map(JSONValue.string)), "required": .bool(row.required),
        ]
    }

    private static func rollupRow(_ value: JSONValue) throws -> RollupDraftRow {
        let o = try F.object(value)
        func text(_ key: String) -> String { o[key]?.stringValue ?? "" }
        return RollupDraftRow(id: text("id"), key: text("key"), label: text("label"), expr: text("expr"), unit: o["unit"]?.stringValue,
                              scale: o["scale"]?.intValue)
    }

    private static func fieldDefs(_ value: JSONValue?) throws -> [FieldDef] {
        try F.rows(value).map(FieldDef.init(raw:))
    }

    private static func rollupDefs(_ value: JSONValue?) throws -> [RollupDef] {
        try F.rows(value).map(RollupDef.init(raw:))
    }

    private static func ids() -> () -> String {
        var n = 0
        return {
            n += 1
            return "id\(n)"
        }
    }

    private static func draft(_ value: JSONValue?) throws -> RowDraft {
        var out: RowDraft = [:]
        for (key, held) in try F.object(value) {
            switch held {
            case .bool(let flag): out[key] = .flag(flag)
            case .string(let text): out[key] = .text(text)
            default: throw JSAnalyticsFixture.Problem(description: "a draft holds \(held)")
            }
        }
        return out
    }

    private static func json(_ draft: RowDraft) -> JSONValue {
        .object(draft.mapValues { value in
            switch value {
            case .flag(let flag): .bool(flag)
            case .text(let text): .string(text)
            }
        })
    }

    private static func json(_ measure: HeadlineMeasure?) -> JSONValue {
        switch measure {
        case nil:
            .null
        case .rollup(let key, let label, let unit, _)?:
            ["kind": "rollup", "key": .string(key), "label": .string(label), "unit": .string(unit)]
        case .field(let key, let label, let unit, let scale)?:
            ["kind": "field", "key": .string(key), "label": .string(label), "unit": .string(unit), "million": X.num(fromStored(1_000_000, scale: scale))]
        }
    }

    private static func json(_ volume: WeeklyVolume?) -> JSONValue {
        guard let volume else { return .null }
        return [
            "rows": .array(volume.rows.map { [.string($0.date), X.num($0.value), X.num($0.pct)] }), "total": X.num(volume.total),
            "prev": X.num(volume.prev),
        ]
    }

    /// The row's last cell of that key, as the JS files a row's cells
    /// (`byKey[fv.key] = fv`) before it prints one.
    private static func cell(_ field: FieldDef, in entry: EntryRef) -> FieldValue? {
        guard let key = field.raw["key"]?.stringValue else { return nil }
        let cells = (entry.value["fields"]?.arrayValue ?? []).compactMap(\.objectValue)
        return cells.last { $0["key"]?.stringValue.map { $0.utf8.elementsEqual(key.utf8) } ?? false }.map(FieldValue.init(raw:))
    }

    /// `Squat 80 kg (Sep 15)` cut before its date: the head is compared as
    /// it is, and the date as date words are (04 §2.0.3), since ICU
    /// versions punctuate them differently. One word differs too: CLDR 42
    /// and later shorten September to `Sept` in en-GB (Node 22), where the
    /// ICU of swift-corelibs-foundation still writes `Sep`.
    private static func cutDate(_ line: String) -> [String] {
        guard line.hasSuffix(")"), let open = line.range(of: " (", options: .backwards) else { return [line] }
        let date = JSCoreFixture.loose(String(line[open.upperBound...])).replacingOccurrences(of: "Sept)", with: "Sep)")
        return [String(line[..<open.lowerBound]), date]
    }

    /// Everything the exporter's `datasetAnswers` holds for one schema and
    /// its rows.
    private static func check(_ m: inout Mismatches, _ what: String, _ schema: DatasetSchema, fields: [FieldDef], rollups: [RollupDef],
                              entries: [EntryRef], answers a: JSONObject, wordsOnly: Bool, otherZoneData: Bool = false) throws {
        let rows = try F.rows(a["rows"])
        try #require(rows.count == entries.count, "\(what): the fixture has \(rows.count) rows for \(entries.count) entries")
        for (entry, row) in zip(entries, rows) {
            let at = "\(what) row \(entry.rkey)"
            m.checkLines(fields.map { schema.fieldDisplay($0, cell($0, in: entry)) }, try F.list(row["display"]).map { try F.string($0) }, "\(at) fieldDisplay")
            m.check(fields.map { DatasetSchema.cell($0, in: entry) }, fields.map { cell($0, in: entry) }, "\(at) the cell of each field")
            m.checkLines(fields.map { schema.fieldFigure($0, cell($0, in: entry)) }, try F.list(row["figure"]).map { try F.string($0) }, "\(at) fieldFigure")
            m.checkText(schema.rowLine(fields, entry), try F.string(row["line"]), "\(at) rowLine")
            m.checkText(schema.rowLine(fields, entry, skipKey: fields.first?.key), try F.string(row["skip"]), "\(at) rowLine without the first")
        }
        m.checkLines(schema.bestPerField(fields, entries), try F.list(a["bestPerField"]).map { try F.string($0) }, "\(what) bestPerField")
        for (limit, want) in zip([3, 0, 1, 10, -1], try F.lists(a["bestByName"])) {
            m.checkLines(schema.bestByName(fields, entries, limit: limit).flatMap(cutDate), try want.flatMap { cutDate(try F.string($0)) },
                         "\(what) bestByName(limit: \(limit))", zoneDataDiffers: otherZoneData)
        }
        if wordsOnly { return }

        m.checkJSON(json(DatasetSchema.blankDraft(fields)), a["blank"], "\(what) blankDraft")
        m.checkLines(fields.map(DatasetSchema.fieldHead), try F.list(a["head"]).map { try F.string($0) }, "\(what) fieldHead")
        m.checkLines(fields.map(DatasetSchema.fieldKeyLine), try F.list(a["keyLine"]).map { try F.string($0) }, "\(what) fieldKeyLine")
        m.checkJSON(DatasetSchema.namingField(fields).map { JSONValue.object($0.raw) } ?? .null,
                    a["naming"]?.intValue.map { JSONValue.object(fields[$0].raw) } ?? .null, "\(what) namingField")
        let scales = DatasetSchema.fieldScales(fields)
        m.checkJSON(.object(scales.mapValues { X.num(fromStored(1_000_000, scale: $0)) }), a["scales"], "\(what) fieldScalesOf")
        let parsed = DatasetSchema.rollupAsts(rollups, fieldKeys: Array(scales.keys))
        m.checkJSON(.array(parsed.map { $0.ast.map { JSONValue.array(Rollup.vars($0).map(JSONValue.string)) } ?? .null }), a["vars"], "\(what) rollupAstsFor")
        let measure = DatasetSchema.headlineMeasure(fields, rollups)
        let fieldMeasure = DatasetSchema.headlineMeasure(fields, [])
        m.checkJSON(json(measure), a["measure"], "\(what) headlineMeasure")
        m.checkJSON(json(fieldMeasure), a["fieldMeasure"], "\(what) headlineMeasure without rollups")
        for (given, want) in zip([measure, nil], try F.lists(a["layout"])) {
            let layout = DatasetSchema.tableLayout(fields, measure: given)
            let got: JSONValue = [layout.namer.map { JSONValue.object($0.raw) } ?? .null, defs(layout.cols), .bool(layout.asTable)]
            let wanted: JSONValue = [want[0].intValue.map { JSONValue.object(fields[$0].raw) } ?? .null,
                                     .array(try F.list(want[1]).map { JSONValue.object(fields[try F.int($0)].raw) }), want[2]]
            m.checkJSON(got, wanted, "\(what) tableLayout\(given == nil ? " with no measure" : "")")
        }
        m.check(X.places(of: DatasetSchema.newestFirst(entries), in: entries), try F.list(a["newest"]).map { try F.int($0) }, "\(what) newestFirst")
        let last = DatasetSchema.lastSession(entries)
        let wantLast = try F.list(a["last"])
        m.checkText(last.date, wantLast[0].stringValue, "\(what) lastSession's date")
        m.check(X.places(of: last.rows, in: entries), try F.list(wantLast[1]).map { try F.int($0) }, "\(what) lastSession's rows")

        let more = try F.rows(a["more"])
        try #require(more.count == entries.count)
        for (entry, row) in zip(entries, more) {
            let at = "\(what) row \(entry.rkey)"
            m.checkJSON(json(DatasetSchema.rowToDraft(fields, entry: entry)), row["draft"], "\(at) rowToDraft")
            m.checkJSON(.array(parsed.map { X.num(DatasetSchema.rowRollup(entry, ast: $0.ast, fieldScales: scales)) }), row["rollup"], "\(at) rowRollup")
            m.checkJSON(X.num(DatasetSchema.measureValue(measure, entry, fieldScales: scales)), row["value"], "\(at) measureValue")
            m.checkJSON(X.num(DatasetSchema.measureValue(fieldMeasure, entry, fieldScales: scales)), row["fieldValue"], "\(at) measureValue of a field")
        }
    }

    // MARK: - The web's own answers: the schema

    @Test func everyRowOfTheSchemaFixture() throws {
        let fixture = try X.load("js-dataset-schema")
        var m = Mismatches()

        let constants = try F.object(fixture["constants"])
        m.checkJSON(.array(DatasetSchema.numericFieldTypes.map(JSONValue.string)), constants["numeric"], "NUMERIC_FIELD_TYPES")
        m.checkJSON(.array(DatasetSchema.measureFieldTypes.map(JSONValue.string)), constants["measure"], "MEASURE_FIELD_TYPES")
        m.checkJSON(.array(DatasetSchema.fieldTypes.map { [.string($0.id.rawValue), .string($0.label), .string($0.note)] }), constants["types"], "FIELD_TYPES")
        m.check(DatasetSchema.selectAt, try F.int(constants["selectAt"]), "SELECT_AT")

        for row in try F.lists(fixture["slug"]) {
            m.checkText(DatasetSchema.slug(row[0].stringValue), try F.string(row[1]), "slug(\(X.text(row[0])))")
        }
        let newField = try F.object(fixture["newField"])
        m.checkJSON(Self.json(DatasetSchema.newField(id: "z1")), newField["row"], "newField")
        m.check(Mirror(reflecting: DatasetSchema.newField(id: "z1")).children.compactMap(\.label),
                try F.list(newField["keys"]).map { try F.string($0) }, "newField's keys")

        for (index, table) in try F.rows(fixture["serialize"]).enumerated() {
            let rows = try F.list(table["rows"]).map(Self.draftRow)
            let fields = DatasetSchema.serializeFields(rows)
            m.checkJSON(Self.defs(fields), table["fields"], "serializeFields \(index)")
            m.check(DatasetSchema.numericFieldKeys(rows), try F.list(table["numeric"]).map { try F.string($0) }, "numericFieldKeys \(index)")
            let back = DatasetSchema.fieldsToRows(fields, makeId: Self.ids())
            m.checkJSON(.array(back.map(Self.json)), table["back"], "fieldsToRows of table \(index)")
            m.checkJSON(Self.defs(DatasetSchema.serializeFields(back)), table["again"], "serializeFields of those rows \(index)")
            // A null: a scale with a fraction, whose step is Math.pow's (the exporter says why).
            for (row, detail) in zip(rows, try F.list(table["detail"])) where !detail.isNull {
                m.checkText(DatasetSchema.detailOf(row), try F.string(detail), "detailOf \(index) \(row.id)")
            }
        }
        for (index, table) in try F.rows(fixture["toRows"]).enumerated() {
            let rows = DatasetSchema.fieldsToRows(try Self.fieldDefs(table["fields"]), makeId: Self.ids())
            m.checkJSON(.array(rows.map(Self.json)), table["rows"], "fieldsToRows \(index)")
        }
        for (index, table) in try F.rows(fixture["rollups"]).enumerated() {
            let rows = try F.list(table["rows"]).map(Self.rollupRow)
            let keys = try F.list(table["keys"]).map { try F.string($0) }
            m.checkJSON(Self.defs(DatasetSchema.serializeRollups(rows, fieldKeys: keys)), table["out"], "serializeRollups \(index)")
        }
        for (index, table) in try F.rows(fixture["rollupRows"]).enumerated() {
            let rows = DatasetSchema.rollupsToRows(try Self.rollupDefs(table["rollups"]), makeId: Self.ids())
            let want = try F.rows(table["rows"])
            try #require(rows.count == want.count)
            for (row, wanted) in zip(rows, want) {
                // The JS row keeps the record's `scale` as it is; the Swift
                // row holds it as serializeRollups would write it, so the
                // two are compared where the record holds a whole number.
                let got: JSONValue = [.string(row.id), .string(row.key), .string(row.label), .string(row.expr), row.unit.map(JSONValue.string) ?? .null]
                let js: JSONValue = [wanted["id"] ?? .null, wanted["key"] ?? .null, wanted["label"] ?? .null, wanted["expr"] ?? .null, wanted["unit"] ?? .null]
                m.checkJSON(got, js, "rollupsToRows \(index)")
                if case .int(let scale)? = wanted["scale"] { m.check(row.scale, Optional(scale), "rollupsToRows \(index): scale") }
            }
            let keys = try F.list(table["keys"]).map { try F.string($0) }
            m.checkJSON(Self.defs(DatasetSchema.serializeRollups(rows, fieldKeys: keys)), table["again"], "serializeRollups of rollupsToRows \(index)")
        }
        for row in try F.lists(fixture["valid"]) {
            let keys = try F.list(row[1]).map { try F.string($0) }
            m.check(DatasetSchema.isValidExpr(row[0].stringValue, fieldKeys: keys), try F.bool(row[2]), "isValidExpr(\(X.text(row[0])), \(keys))")
        }
        for row in try F.lists(fixture["rating"]) {
            let options = DatasetSchema.ratingOptions(FieldDef(raw: try F.object(row[0])))
            m.checkJSON(.array(options.map { [.string($0.id), .string($0.label)] }), row[1], "ratingOptions(\(X.text(row[0])))")
        }
        m.report("dataset.js: the schema")
        X.note("the schema fixture", m)
        #expect(m.checked > 500, "the schema fixture has lost rows (\(m.checked) checked)")
    }

    // MARK: - The web's own answers: rows

    @Test func everyRowOfTheRowsFixture() throws {
        let fixture = try X.load("js-dataset-rows")
        let (cal, locale, otherZoneData) = try X.setting(fixture)
        let schema = DatasetSchema(cal: cal, locale: locale)
        var m = Mismatches()
        for (index, row) in try F.rows(fixture["cases"]).enumerated() {
            let fields = try Self.fieldDefs(row["f"])
            try Self.check(&m, "case \(index)", schema, fields: fields, rollups: try Self.rollupDefs(row["r"]), entries: try X.entries(row["e"]),
                           answers: try F.object(row["a"]), wordsOnly: false, otherZoneData: otherZoneData)
            for (place, typed) in try F.rows(row["drafts"]).enumerated() {
                let draft = try Self.draft(typed["draft"])
                m.checkJSON(Self.cells(DatasetSchema.draftToFields(fields, draft: draft)), typed["cells"], "case \(index) draft \(place): draftToFields")
                m.checkJSON(.array(DatasetSchema.missingRequired(fields, draft: draft).map { [.string($0.key), .string($0.label)] }), typed["missing"],
                            "case \(index) draft \(place): missingRequired")
            }
        }
        m.report("dataset.js: rows")
        X.note("the rows fixture", m)
        #expect(m.checked > 2500, "the rows fixture has lost rows (\(m.checked) checked)")
    }

    @Test func theWordsInBritishEnglish() throws {
        let fixture = try X.load("js-dataset-rows-gb")
        let cases = try F.rows(try X.load("js-dataset-rows")["cases"])
        let (cal, locale, otherZoneData) = try X.setting(fixture)
        #expect(locale.identifier == "en_GB")
        let schema = DatasetSchema(cal: cal, locale: locale)
        var m = Mismatches()
        let answers = try F.rows(fixture["cases"])
        try #require(answers.count == cases.count, "the two rows files hold different cases")
        for (index, (row, answer)) in zip(cases, answers).enumerated() {
            try Self.check(&m, "case \(index)", schema, fields: try Self.fieldDefs(row["f"]), rollups: try Self.rollupDefs(row["r"]),
                           entries: try X.entries(row["e"]), answers: try F.object(answer["a"]), wordsOnly: true, otherZoneData: otherZoneData)
        }
        m.report("dataset.js: the words in en-GB")
        #expect(m.checked > 1500, "the en-GB file has lost rows (\(m.checked) checked)")
    }

    @Test(arguments: ["london", "santiago"])
    func aWeeksVolumeInAZone(zone: String) throws {
        let fixture = try X.load("js-dataset-volume-\(zone)")
        let (cal, locale, otherZoneData) = try X.setting(fixture)
        let schema = DatasetSchema(cal: cal, locale: locale)
        var m = Mismatches()
        var withAWeekBefore = 0
        for (index, row) in try F.rows(fixture["cases"]).enumerated() {
            let fields = try Self.fieldDefs(row["f"])
            let entries = try X.entries(row["e"])
            let measure = try F.bool(row["measured"]) ? DatasetSchema.headlineMeasure(fields, try Self.rollupDefs(row["r"])) : nil
            for week in try F.lists(row["weeks"]) {
                let keys = try F.list(week[0]).map { try F.string($0) }
                let got = schema.weeklyVolume(entries, weekKeys: keys, measure: measure, fieldScales: DatasetSchema.fieldScales(fields))
                m.checkJSON(Self.json(got), week[1], "\(zone) case \(index), the week \(keys)", zoneDataDiffers: otherZoneData)
                if (got?.prev ?? 0) != 0 { withAWeekBefore += 1 }
            }
        }
        m.report("weeklyVolume in \(zone)")
        X.note("weeklyVolume in \(zone)", m)
        #expect(m.checked >= 100, "the volume fixture has lost rows (\(m.checked) checked)")
        #expect(withAWeekBefore > 10, "no week has a week before it")
    }

    @Test func twoWholeAccounts() throws {
        let fixture = try X.load("js-dataset-accounts")
        var m = Mismatches()
        let models = try X.other("models-fixture")
        let previews = try F.object(try X.other("preview-london-2026-10-18T2020")["variants"])
        let snapshot = try F.object(try F.object(previews["artboard"])["snapshot"])
        let accounts = [("models", try X.account(models["trackers"], models["entriesByTracker"])),
                        ("preview", try X.account(snapshot["trackers"], snapshot["entriesByTracker"]))]
        var trackers = 0
        for (name, account) in accounts {
            let answers = try F.object(try F.object(fixture[name])["trackers"])
            let datasets = account.trackers.filter { $0.substrate == .dataset }
            #expect(answers.count == datasets.count, "\(name): the fixture and the account hold different datasets")
            for tracker in datasets {
                trackers += 1
                let a = try F.object(answers[tracker.uri])
                let fields = tracker.tracker.fields ?? []
                let rollups = tracker.tracker.rollups ?? []
                let entries = account.entries[tracker.uri] ?? []
                let what = "\(name) \(tracker.tracker.name)"
                try Self.check(&m, what, Self.schema, fields: fields, rollups: rollups, entries: entries, answers: a, wordsOnly: false)
                let week = try F.list(a["week"]).map { try F.string($0) }
                let volume = Self.schema.weeklyVolume(entries, weekKeys: week, measure: DatasetSchema.headlineMeasure(fields, rollups),
                                                      fieldScales: DatasetSchema.fieldScales(fields))
                m.checkJSON(Self.json(volume), a["volume"], "\(what) weeklyVolume")
                for (entry, typed) in zip(entries, try F.list(a["typed"])) {
                    let cells = DatasetSchema.draftToFields(fields, draft: DatasetSchema.rowToDraft(fields, entry: entry))
                    m.checkJSON(Self.cells(cells), typed, "\(what) row \(entry.rkey) typed back")
                }
            }
        }
        m.report("dataset.js over whole accounts")
        #expect(trackers == 2)
        #expect(m.checked > 400, "the accounts fixture has lost rows (\(m.checked) checked)")
    }
}
