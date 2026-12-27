// Datasets: `src/utils/dataset.js` (docs/ios/port/04-utils-core.md §1.17,
// §2.17, §3.8, vectors §5.16). A form's columns and totals as they are
// edited and stored, and its rows as they are typed, read and summed.
//
//   - A column's `key` comes from its name once and is made unique: entries,
//     totals and goals all point at it.
//   - A total is arithmetic over numeric columns, parsed by `Rollup` alone.
//   - A row never carries a top-level `value`: every datum rides `fields[]`,
//     and a yes or no always writes 0 or 1.
//   - A total over a row that lacks one of its columns has no value, not 0.
//
// `numericFieldTypes` has `toggle` (a goal or a total can read its 0 or 1);
// `measureFieldTypes`, what a best or a headline reads, has not.
//
// RAW READS. A record another client wrote may hold anything, so every
// column (`FieldDef.raw`), total and field value is read as the JS reads
// it: `||` is `jsTruthy`, `Number(x) || 0` is `Analytics.numberOr0`, `===`
// is by code unit, and a missing key prints "undefined" where the JS prints
// it. Names are looked up among own keys only (C-179): a column named
// `constructor` that the row lacks is missing, where the JS reads through
// the prototype. A `fields` that isn't a list, or an item that isn't an
// object, holds nothing (the JS throws on some of them).
//
// UNITS (D-24, D-25; C-138). A measured column prints and is typed in the
// reader's units, through 07's `Figures` and `FigureHelpers` with this
// schema's `viewer`; the functions that read one take the tracker that
// holds it. Without a tracker, and for a free-text column, the record's own
// figure and unit are printed. The JS reads the viewer from a module, and
// defaults `system` to it; here both are always given.
//
// PRIVATE COLUMNS (D-26). `serializeFields` writes a column's `visibility`
// only when asked (a form's settings and New tracker), and never `public`.
// The JS writes it as the column's last key; a `JSONObject` has no order.
//
// WORKOUTS (D-28). A workout's moving time is typed and read as a clock
// ("52:10"), and this file is its one chokepoint: drafts, displays, heads
// and bests all ask 09's `Workout.isMovingField`.

import Foundation

// MARK: - Draft rows

/// A rating column's range as it is edited: `rating: { min, max, labels }`.
/// The ends are what the editor holds (a number, or a typed string such as
/// "0"); `serializeFields` floors them.
public struct FieldRating: Sendable, Hashable {
    public var min: JSONValue
    public var max: JSONValue
    public var labels: [String]

    public init(min: JSONValue = 1, max: JSONValue = 5, labels: [String] = []) {
        self.min = min
        self.max = max
        self.labels = labels
    }
}

/// One column as the schema editors hold it (`newField`'s shape, which a
/// game's round columns share).
public struct FieldDraftRow: Sendable, Hashable, Identifiable {
    public var id: String
    /// The stored key; blank until the column is first saved.
    public var key: String
    public var label: String
    /// A `FieldType`'s raw value, or another client's. Blank stores `number`.
    public var type: String
    public var unit: String
    /// What the editor holds ("0", 9); `serializeFields` floors and clamps it.
    public var scale: JSONValue
    public var rating: FieldRating
    public var vocabulary: [String]
    public var required: Bool
    /// P8.1: a number column that measures. Its `unit` is blank and its
    /// `scale` hidden while it does.
    public var dimension: String?
    /// The unit its owner reads and types; set with `dimension`.
    public var unitPick: String?
    /// P8.3: `unlisted` or `private`; nil is public.
    public var visibility: String?
    /// A workout's heart rate column nobody has picked for yet (D-35,
    /// `HealthData.askHeart`). The editor's own mark, never written.
    public var undecided: Bool

    public init(id: String, key: String = "", label: String = "", type: String = "number", unit: String = "",
                scale: JSONValue = 0, rating: FieldRating = FieldRating(), vocabulary: [String] = [],
                required: Bool = false, dimension: String? = nil, unitPick: String? = nil, visibility: String? = nil,
                undecided: Bool = false) {
        self.id = id
        self.key = key
        self.label = label
        self.type = type
        self.unit = unit
        self.scale = scale
        self.rating = rating
        self.vocabulary = vocabulary
        self.required = required
        self.dimension = dimension
        self.unitPick = unitPick
        self.visibility = visibility
        self.undecided = undecided
    }
}

/// One total as the editors hold it. A stored `unit` and `scale` ride along
/// so an edit keeps them; a measured total's row has neither.
public struct RollupDraftRow: Sendable, Hashable, Identifiable {
    public var id: String
    public var key: String
    public var label: String
    public var expr: String
    public var unit: String?
    public var scale: Int?

    public init(id: String, key: String = "", label: String = "", expr: String = "", unit: String? = nil,
                scale: Int? = nil) {
        self.id = id
        self.key = key
        self.label = label
        self.expr = expr
        self.unit = unit
        self.scale = scale
    }
}

/// A row as it is composed: each column's typed text, or a yes or no.
public typealias RowDraft = [String: RowDraftValue]

public enum RowDraftValue: Sendable, Hashable {
    case text(String)
    case flag(Bool)

    /// The JS value: a string or a boolean.
    var json: JSONValue {
        switch self {
        case .text(let s): .string(s)
        case .flag(let b): .bool(b)
        }
    }
}

// MARK: - Readings

/// One of the six column types, its name and a line about it.
public struct FieldTypeInfo: Sendable, Hashable, Identifiable {
    public let id: FieldType
    public let label: String
    public let note: String

    public init(id: FieldType, label: String, note: String) {
        self.id = id
        self.label = label
        self.note = note
    }
}

/// One choice of a rating column: its number as text, and its word or number.
public struct FieldRatingOption: Sendable, Hashable, Identifiable {
    public let id: String
    public let label: String

    public init(id: String, label: String) {
        self.id = id
        self.label = label
    }
}

/// A required column a draft leaves empty.
public struct MissingField: Sendable, Hashable {
    public let key: String
    public let label: String

    public init(key: String, label: String) {
        self.key = key
        self.label = label
    }
}

/// A total and its tree; nil where its expression doesn't parse.
public struct ParsedRollup: Sendable, Hashable {
    public let def: RollupDef
    public let ast: RollupAST?

    public init(def: RollupDef, ast: RollupAST?) {
        self.def = def
        self.ast = ast
    }
}

/// What a form's rows add up to: its first total that parses, else its
/// first measured column. Its values are record numbers.
public enum HeadlineMeasure: Sendable, Hashable {
    case rollup(key: String, label: String, unit: String, ast: RollupAST)
    case field(key: String, label: String, unit: String, scale: Int)

    public var key: String {
        switch self {
        case .rollup(let key, _, _, _), .field(let key, _, _, _): key
        }
    }

    public var label: String {
        switch self {
        case .rollup(_, let label, _, _), .field(_, let label, _, _): label
        }
    }

    /// The record's own unit, `""` for none.
    public var unit: String {
        switch self {
        case .rollup(_, _, let unit, _), .field(_, _, let unit, _): unit
        }
    }

    /// What 07's figures take to print one of its values in the reader's units.
    public var opts: FigureOpts {
        switch self {
        case .rollup(let key, _, _, _): FigureOpts(field: .rollup(key))
        case .field(let key, _, _, _): FigureOpts(field: .column(key))
        }
    }
}

/// A week of a headline measure.
public struct WeeklyVolume: Sendable, Hashable {
    /// One day with rows; `pct` is its share of the week's biggest day.
    public struct Day: Sendable, Hashable {
        public let date: String
        public let value: Double
        public let pct: Double

        public init(date: String, value: Double, pct: Double) {
            self.date = date
            self.value = value
            self.pct = pct
        }
    }

    public let rows: [Day]
    public let total: Double
    /// The week before's total.
    public let prev: Double

    public init(rows: [Day], total: Double, prev: Double) {
        self.rows = rows
        self.total = total
        self.prev = prev
    }
}

/// The last day with rows, and its rows in the order they were written.
public struct LastSession: Sendable, Hashable {
    public let date: String?
    public let rows: [EntryRef]

    public init(date: String?, rows: [EntryRef]) {
        self.date = date
        self.rows = rows
    }
}

/// How a session's rows are laid out: a table while there are at most four
/// columns beside the naming one, else a joined line per row.
public struct TableLayout: Sendable, Hashable {
    public let namer: FieldDef?
    public let cols: [FieldDef]
    public let asTable: Bool

    public init(namer: FieldDef?, cols: [FieldDef], asTable: Bool) {
        self.namer = namer
        self.cols = cols
        self.asTable = asTable
    }
}

// MARK: - DatasetSchema

/// `dataset.js` in one zone, one locale and for one reader. What reads no
/// day, figure or unit is static.
public struct DatasetSchema: Sendable {
    public let cal: JSCalendar
    public let locale: Locale
    public let words: DateWords
    /// P8.1: whose units a measured column is read and typed in (C-138).
    public let viewer: UnitsViewer
    private let dates: Dates

    public init(cal: JSCalendar, locale: Locale, words: DateWords, viewer: UnitsViewer) {
        self.cal = cal
        self.locale = locale
        self.words = words
        self.viewer = viewer
        self.dates = Dates(cal: cal, words: words)
    }

    /// `NUMERIC_FIELD_TYPES`: what a total or a goal can read as a number.
    public static let numericFieldTypes = ["number", "rating", "duration", "toggle"]
    /// `MEASURE_FIELD_TYPES`: what a best or a headline measure reads.
    public static let measureFieldTypes = ["number", "rating", "duration"]

    /// `FIELD_TYPES`, in order.
    public static let fieldTypes: [FieldTypeInfo] = [
        FieldTypeInfo(id: .number, label: "Number", note: "A figure you can chart and add up"),
        FieldTypeInfo(id: .text, label: "Text", note: "Free words, never charted"),
        FieldTypeInfo(id: .choice, label: "Choice", note: "One of a fixed set"),
        FieldTypeInfo(id: .rating, label: "Rating", note: "A number inside a range"),
        FieldTypeInfo(id: .duration, label: "Duration", note: "A length of time"),
        FieldTypeInfo(id: .toggle, label: "Yes or no", note: "Counts as 1 or 0"),
    ]

    /// `SELECT_AT`: past this many choices a row of words becomes a select.
    public static let selectAt = 12

    /// `MOVING_ERROR`: the words under a moving time that doesn't read.
    public static let movingErrorText = "Moving time needs h:mm:ss, mm:ss or minutes."

    // MARK: The schema editors (2.17.1, 2.17.2)

    /// `slug(s)`: a column's stored key from its name: trimmed, lower case,
    /// each run of anything but `a-z0-9` one underscore, none at the ends,
    /// at most 64 characters. The case mapping comes first, so a KELVIN SIGN
    /// is a `k`, as in JS.
    public static func slug(_ s: String?) -> String {
        var out: [UInt8] = []
        var gap = false
        for b in JSText.trim(s ?? "").lowercased().utf8 {
            let kept = (b >= UInt8(ascii: "a") && b <= UInt8(ascii: "z")) || (b >= UInt8(ascii: "0") && b <= UInt8(ascii: "9"))
            guard kept else {
                gap = true
                continue
            }
            if gap, !out.isEmpty { out.append(UInt8(ascii: "_")) }
            gap = false
            out.append(b)
        }
        return String(decoding: out.prefix(64), as: UTF8.self)
    }

    /// `newField(id)`: a blank column (the JS's default id is a fresh TID;
    /// here the caller gives one).
    public static func newField(id: String) -> FieldDraftRow {
        FieldDraftRow(id: id)
    }

    /// `detailOf(f)`: what a draft column holds, in words: "kg · step 0.5 ·
    /// required", "3 choices · optional". A measured one reads its picked
    /// unit alone.
    public static func detailOf(_ f: FieldDraftRow) -> String {
        var bits: [String] = []
        switch f.type {
        case "number" where Units.isDimension(f.dimension):
            bits.append(f.unitPick ?? "")
        case "number", "duration":
            bits.append(JSText.trim(f.unit))
            bits.append("step \(stepWord(f.scale))")
        case "rating":
            let lo = f.rating.min.isNull ? "1" : jsString(f.rating.min)
            let hi = f.rating.max.isNull ? "5" : jsString(f.rating.max)
            bits.append("\(lo) to \(hi)")
        case "choice":
            let n = f.vocabulary.count { !$0.isEmpty }
            bits.append(n == 0 ? "no choices yet" : "\(n) choice\(n == 1 ? "" : "s")")
        default:
            bits.append(fieldTypes.first { $0.id.rawValue == f.type }?.note ?? "")
        }
        bits.append(f.required ? "required" : "optional")
        return bits.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// `String(1 / 10 ** clamp(Number(scale) || 0, 0, 6))`: not floored, as in the JS.
    private static func stepWord(_ scale: JSONValue) -> String {
        let s = max(0, min(6, Analytics.numberOr0(scale)))
        let power = s.rounded(.towardZero) == s ? Scale.pow10[Int(s)] : pow(10, s)
        return jsNumberString(1 / power)
    }

    /// `Math.max(0, Math.min(6, Math.floor(Number(x) || 0)))`.
    private static func flooredScale(_ x: JSONValue) -> Int {
        Int(max(0, min(6, Analytics.numberOr0(x).rounded(.down))))
    }

    /// A computed figure as the JSON holds it: a whole one up to 2^53 as an
    /// `.int`, anything else a `.double` (±∞ writes `null`, as
    /// `JSON.stringify` does).
    private static func number(_ d: Double) -> JSONValue {
        JSONValue.safeInt(d).map(JSONValue.int) ?? .double(d)
    }

    /// `toStored(value, scale)` as a JSON number, kept as the JS's where an
    /// `Int` can't hold it.
    private static func storedNumber(_ value: Double, scale: Int) -> JSONValue {
        if let i = toStored(value, scale: scale) { return number(Double(i)) }
        return .double(jsRound(value * Scale.pow10[scale]))
    }

    /// The visibilities a record writes; absent means public.
    private static func hiddenVisibility(_ v: String?) -> String? {
        v == "unlisted" || v == "private" ? v : nil
    }

    /// `serializeFields(rows, { system, withVisibility })`: draft columns as
    /// the lexicon's `#field[]`. Unnamed ones are dropped; a key is the
    /// row's own, else its name's slug, else `f3`, and a taken one becomes
    /// `sets_2`; decimals clamp to 0…6; a rating's labels and a choice's
    /// words are trimmed. A measured number column writes 07's
    /// `measureFields` (the dimension, its base unit and scale, and the
    /// owner's pin when `system` wouldn't give them the unit they picked) in
    /// place of a typed unit and step. `withVisibility` (a form outside a
    /// space, P8.3) writes `unlisted` and `private`, never anything else; a
    /// heart rate column nobody has picked for is written `unlisted` (D-35).
    public static func serializeFields(_ rows: [FieldDraftRow], system: UnitSystem,
                                       withVisibility: Bool = false) -> [FieldDef] {
        var seen = Set<[UInt8]>()
        var out: [FieldDef] = []
        for f in rows {
            let label = JSText.trim(f.label)
            if label.isEmpty { continue }
            var key = JSText.trim(f.key)
            if key.isEmpty { key = slug(label) }
            if key.isEmpty { key = "f\(out.count + 1)" }
            var unique = key
            var n = 2
            while !seen.insert(Array(unique.utf8)).inserted {
                unique = "\(key)_\(n)"
                n += 1
            }
            var field: JSONObject = ["key": .string(unique), "label": .string(label),
                                     "type": .string(f.type.isEmpty ? "number" : f.type)]
            if f.required { field["required"] = true }
            if f.type == "number", Units.isDimension(f.dimension) {
                let picked = Units.isUnitOf(f.unitPick, f.dimension) ? f.unitPick : nil
                field.merge(Units.measureFields(f.dimension, picked: picked, system: system) ?? [:]) { $1 }
            } else if f.type == "number" || f.type == "duration" {
                let unit = JSText.trim(f.unit)
                if !unit.isEmpty { field["unit"] = .string(unit) }
                field["scale"] = .int(flooredScale(f.scale))
            }
            if f.type == "rating" {
                let min = jsNumber(f.rating.min).rounded(.down)
                let max = jsNumber(f.rating.max).rounded(.down)
                field["min"] = min.isFinite ? number(min) : 1
                field["max"] = max.isFinite ? number(max) : 5
                let labels = f.rating.labels.map(JSText.trim)
                if labels.contains(where: { !$0.isEmpty }) { field["labels"] = .array(labels.map(JSONValue.string)) }
            }
            if f.type == "choice" {
                let vocabulary = f.vocabulary.map(JSText.trim).filter { !$0.isEmpty }
                if !vocabulary.isEmpty { field["vocabulary"] = .array(vocabulary.map(JSONValue.string)) }
            }
            if withVisibility, let v = hiddenVisibility(f.visibility) ?? (f.undecided ? "unlisted" : nil) {
                field["visibility"] = .string(v)
            }
            out.append(FieldDef(raw: field))
        }
        return out
    }

    /// `numericFieldKeys(rows)`: the keys a total or a goal can bind to. The
    /// system a measure is written in changes no key.
    public static func numericFieldKeys(_ rows: [FieldDraftRow]) -> [String] {
        serializeFields(rows, system: .metric)
            .filter { hasType($0, in: numericFieldTypes) }
            .map(keyText)
    }

    /// `fieldsToRows(fields, makeId, { system })`: stored columns as editable
    /// rows, each with a fresh id. A measured number column comes back with
    /// its `dimension` and the unit its owner reads (their pin, else
    /// `system`'s), a blank unit and that unit's places.
    public static func fieldsToRows(_ f: [FieldDef], makeId: () -> String, system: UnitSystem) -> [FieldDraftRow] {
        f.map { def in
            let raw = def.raw
            func text(_ key: String) -> String { Analytics.truthyString(raw[key]) ?? "" }
            func texts(_ key: String) -> [String] {
                (raw[key]?.arrayValue ?? []).map { Analytics.truthyString($0) ?? "" }
            }
            func or(_ key: String, _ fallback: JSONValue) -> JSONValue {
                guard let v = raw[key], !v.isNull else { return fallback }
                return v
            }
            var row = FieldDraftRow(
                id: makeId(), key: text("key"), label: text("label"),
                type: Analytics.truthyString(raw["type"]) ?? "number", unit: text("unit"),
                scale: jsTruthy(raw["scale"]) ? or("scale", 0) : 0,
                rating: FieldRating(min: or("min", 1), max: or("max", 5), labels: texts("labels")),
                vocabulary: texts("vocabulary"), required: jsTruthy(raw["required"]),
                visibility: hiddenVisibility(raw["visibility"]?.stringValue))
            if let dimension = measuredDimension(raw) {
                let picked = Units.pickedUnit(raw, system: system)?.rawValue
                row.dimension = dimension.rawValue
                row.unitPick = picked
                row.unit = ""
                row.scale = .int(Units.decimalsFor(picked))
            }
            return row
        }
    }

    /// `rollupsToRows(rollups, makeId)`: stored totals as editable rows. A
    /// measured total's base unit stays out: its dimension is inferred again
    /// on save, and an expression that no longer measures must not write
    /// "g" back as a typed unit.
    public static func rollupsToRows(_ r: [RollupDef], makeId: () -> String) -> [RollupDraftRow] {
        r.map { def in
            let raw = def.raw
            func text(_ key: String) -> String { Analytics.truthyString(raw[key]) ?? "" }
            var row = RollupDraftRow(id: makeId(), key: text("key"), label: text("label"), expr: text("expr"))
            if Units.isDimension(raw["dimension"]?.stringValue) { return row }
            row.unit = Analytics.truthyString(raw["unit"])
            row.scale = storedScale(raw["scale"])
            return row
        }
    }

    /// A stored total's `scale` as an `Int`: any other finite number floored
    /// and clamped, as saving would; what isn't one is left out, as saving
    /// leaves it.
    private static func storedScale(_ v: JSONValue?) -> Int? {
        guard let v, !v.isNull else { return nil }
        if case .int(let i) = v { return i }
        return jsNumber(v).isFinite ? flooredScale(v) : nil
    }

    // MARK: Totals (2.17.2)

    /// `isValidExpr(expr, fieldKeys)`: does it parse against these columns?
    public static func isValidExpr(_ expr: String?, fieldKeys: [String]) -> Bool {
        guard let expr, !JSText.trim(expr).isEmpty else { return false }
        return (try? Rollup.parse(expr, fieldKeys: fieldKeys)) != nil
    }

    /// A column as a total's expression reads it: its key (else its name's
    /// slug) and what it measures.
    private struct Column {
        let key: String
        let measure: MeasureDimension?
    }

    private static func columns(_ rows: [FieldDraftRow]) -> [Column] {
        rows.map { f in
            let key = JSText.trim(f.key)
            return Column(key: key.isEmpty ? slug(f.label) : key,
                          measure: f.type.isEmpty || f.type == "number" ? MeasureDimension.named(f.dimension) : nil)
        }
    }

    private static func columns(_ defs: [FieldDef]) -> [Column] {
        defs.map { f in
            let key = JSText.trim(Analytics.truthyString(f.raw["key"]) ?? "")
            return Column(key: key.isEmpty ? slug(Analytics.truthyString(f.raw["label"])) : key,
                          measure: measuredDimension(f.raw))
        }
    }

    /// A stored column's dimension when it measures: a number column (the
    /// type absent or `number`) naming one the app knows.
    private static func measuredDimension(_ raw: JSONObject) -> MeasureDimension? {
        guard !jsTruthy(raw["type"]) || Units.isString(raw["type"], "number") else { return nil }
        return MeasureDimension.named(raw["dimension"]?.stringValue)
    }

    /// `inferRollupDimension(expr, fields)`: what a total measures, or nil.
    /// It measures when it multiplies one measured column by unmeasured
    /// columns and numbers ("reps * weight" is a mass). Two measured columns
    /// multiplied, a division by a column or by the measure, a `+` or `-`
    /// touching the measure, and temperature (its units are affine) are none.
    public static func inferRollupDimension(_ expr: String?, fields: [FieldDraftRow]) -> String? {
        inferDimension(expr, columns(fields))?.rawValue
    }

    /// The same over stored columns.
    public static func inferRollupDimension(_ expr: String?, fields: [FieldDef]) -> String? {
        inferDimension(expr, columns(fields))?.rawValue
    }

    private static func inferDimension(_ expr: String?, _ columns: [Column]) -> MeasureDimension? {
        let named = columns.filter { !$0.key.isEmpty }
        guard named.contains(where: { $0.measure != nil }), let expr, !JSText.trim(expr).isEmpty,
              let ast = try? Rollup.parse(expr, fieldKeys: named.map(\.key))
        else { return nil }
        /// What a node reads: the measure it still is (nil for a plain
        /// number), and whether any column is in it. nil: no one figure.
        struct Reading {
            var measure: MeasureDimension?
            var readsColumn: Bool
        }
        // Recurses on the tree, which `Rollup.maxDepth` caps.
        func walk(_ node: RollupAST) -> Reading? {
            switch node {
            case .num:
                return Reading(measure: nil, readsColumn: false)
            case .variable(let name):
                // A Map: the last measured column of that key.
                let column = named.last { $0.measure != nil && JSText.utf8Equal($0.key, name) }
                return Reading(measure: column?.measure, readsColumn: true)
            case .neg(let operand):
                return walk(operand)
            case .op(let op, let left, let right):
                guard let a = walk(left), let b = walk(right) else { return nil }
                let reads = a.readsColumn || b.readsColumn
                switch op {
                case "*":
                    if a.measure != nil, b.measure != nil { return nil }
                    return Reading(measure: a.measure ?? b.measure, readsColumn: reads)
                case "/":
                    if b.measure != nil || (a.measure != nil && b.readsColumn) { return nil }
                    return Reading(measure: a.measure, readsColumn: reads)
                default:
                    if a.measure != nil || b.measure != nil { return nil }
                    return Reading(measure: nil, readsColumn: reads)
                }
            }
        }
        guard let measure = walk(ast)?.measure, measure != .temperature else { return nil }
        return measure
    }

    /// `serializeRollups(rows, fieldKeys, fields)`: draft totals as the
    /// lexicon's `#rollup[]`; one that doesn't parse is dropped, and nil when
    /// none remain. One that measures its `fields` writes its dimension and
    /// the base unit, never what was typed; any other keeps its unit (at
    /// most 32 characters) and scale.
    public static func serializeRollups(_ rows: [RollupDraftRow], fieldKeys: [String],
                                        fields: [FieldDraftRow] = []) -> [RollupDef]? {
        serializeRollups(rows, fieldKeys, columns(fields))
    }

    /// The same over stored columns.
    public static func serializeRollups(_ rows: [RollupDraftRow], fieldKeys: [String],
                                        fields: [FieldDef]) -> [RollupDef]? {
        serializeRollups(rows, fieldKeys, columns(fields))
    }

    private static func serializeRollups(_ rows: [RollupDraftRow], _ fieldKeys: [String],
                                         _ columns: [Column]) -> [RollupDef]? {
        var out: [RollupDef] = []
        for r in rows {
            var key = JSText.trim(r.key)
            if key.isEmpty { key = slug(r.label) }
            let expr = JSText.trim(r.expr)
            guard !key.isEmpty, !expr.isEmpty, isValidExpr(expr, fieldKeys: fieldKeys) else { continue }
            var o: JSONObject = ["key": .string(key), "expr": .string(expr)]
            let label = JSText.trim(r.label)
            if !label.isEmpty { o["label"] = .string(label) }
            if let dimension = inferDimension(expr, columns) {
                o["dimension"] = .string(dimension.rawValue)
                o["unit"] = .string(dimension.base)
            } else {
                let unit = JSText.trim(r.unit ?? "")
                if !unit.isEmpty { o["unit"] = .string(JSText.utf16Prefix(unit, 32)) }
                if let scale = r.scale { o["scale"] = .int(Scale.clamp(scale)) }
            }
            out.append(RollupDef(raw: o))
        }
        return out.isEmpty ? nil : out
    }

    /// `ratingOptions(f)`: a rating column's choices from `min` to `max`, its
    /// labels else its numbers, at most 20. An end that isn't a number is 1
    /// or 5; a `null` one is 0, as `Number(null)` is.
    public static func ratingOptions(_ f: FieldDef) -> [FieldRatingOption] {
        let lo = jsNumber(f.raw["min"]), hi = jsNumber(f.raw["max"])
        let min = lo.isFinite ? lo : 1, max = hi.isFinite ? hi : 5
        let labels = f.raw["labels"]?.arrayValue ?? []
        var out: [FieldRatingOption] = []
        var n = min
        while n <= max, out.count < 20 {
            let id = jsNumberString(n)
            let label = JSONValue.safeInt(n - min).flatMap { labels.indices.contains($0) ? labels[$0] : nil }
            out.append(FieldRatingOption(id: id, label: Analytics.truthyString(label) ?? id))
            n += 1
        }
        return out
    }

    // MARK: Raw reads

    static func hasType(_ f: FieldDef, _ type: String) -> Bool {
        Units.isString(f.raw["type"], type)
    }

    static func hasType(_ f: FieldDef, in types: [String]) -> Bool {
        types.contains { hasType(f, $0) }
    }

    /// A column's key as the JS uses it to name a property.
    public static func keyText(_ f: FieldDef) -> String {
        jsString(f.raw["key"])
    }

    /// `f.label || f.key`.
    public static func nameText(_ f: FieldDef) -> String {
        Analytics.truthyString(f.raw["label"]) ?? keyText(f)
    }

    private static func scale(_ f: FieldDef) -> Int {
        Scale.clamp(f.raw["scale"])
    }

    /// An entry's `fields || []`, the objects among them.
    private static func fieldValues(_ e: EntryRef?) -> [JSONObject] {
        (e?.value["fields"]?.arrayValue ?? []).compactMap(\.objectValue)
    }

    /// An entry's field values by key (code units); the last of a key wins.
    static func valuesByKey(_ e: EntryRef?) -> [CodeUnits: FieldValue] {
        var out: [CodeUnits: FieldValue] = [:]
        for fv in fieldValues(e) { out[CodeUnits(jsString(fv["key"]))] = FieldValue(raw: fv) }
        return out
    }

    /// `(entry.fields || []).find((x) => x && x.key === f.key)`.
    private static func seedValue(_ seed: EntryRef?, _ f: FieldDef) -> JSONValue? {
        let fv = fieldValues(seed).first { Units.jsSame($0["key"], f.raw["key"]) }
        guard let value = fv?["value"], !value.isNull else { return nil }
        return value
    }

    /// The tracker a column is read on, as 07 and 09 take it.
    private struct Holder {
        let figures: FigureHolder?
        let workout: WorkoutSubject?

        init(_ tracker: TrackerRef?) {
            figures = tracker.map { FigureHolder($0) }
            workout = tracker.map { WorkoutSubject($0) }
        }

        func isMoving(_ f: FieldDef) -> Bool { Workout.isMovingField(workout, f.raw) }

        func opts(_ f: FieldDef, bare: Bool = false) -> FigureOpts {
            FigureOpts(field: .column(DatasetSchema.keyText(f)), bare: bare)
        }

        func isMeasured(_ f: FieldDef) -> Bool { Figures.isMeasured(figures, opts(f)) }
    }

    /// A stored moving time in seconds: whole seconds in a workout this app
    /// made, another client's minutes or hours made seconds.
    private static func movingSeconds(_ f: FieldDef, _ stored: JSONValue?) -> Double {
        fromStored(Analytics.numberOr0(stored), scale: scale(f)) * Double(Workout.movingUnitSeconds(f.raw))
    }

    /// `Math.round(n * 100) / 100`.
    private static func round2(_ n: Double) -> Double {
        jsRound(n * 100) / 100
    }

    // MARK: Composing a row (2.17.3)

    /// `blankDraft(fields)`: off for a yes or no, `""` for anything else.
    public static func blankDraft(_ fields: [FieldDef]) -> RowDraft {
        var d: RowDraft = [:]
        for f in fields { d[keyText(f)] = hasType(f, "toggle") ? .flag(false) : .text("") }
        return d
    }

    /// `rowToDraft(fields, entry, { tracker })`: a stored row as the composer
    /// types it, figures ungrouped so they read back as numbers. A measured
    /// column is in the reader's unit at its places; a workout's moving time
    /// is its clock text.
    public func rowToDraft(_ fields: [FieldDef], entry: EntryRef?, tracker: TrackerRef? = nil) -> RowDraft {
        let holder = Holder(tracker)
        let byKey = Self.valuesByKey(entry)
        var d: RowDraft = [:]
        for f in fields {
            let key = Self.keyText(f)
            let fv = byKey[CodeUnits(key)]?.raw
            let value = fv?["value"]
            if Self.hasType(f, "toggle") {
                d[key] = .flag(jsTruthy(value))
            } else if Self.hasType(f, "text") {
                d[key] = .text(Analytics.truthyString(fv?["text"]) ?? "")
            } else if Self.hasType(f, "choice") {
                d[key] = .text(Analytics.truthyString(fv?["choice"]) ?? "")
            } else if Units.isNullish(value) {
                d[key] = .text("")
            } else if holder.isMoving(f) {
                d[key] = .text(Workout.movingText(Self.movingSeconds(f, value)))
            } else if holder.isMeasured(f) {
                let shown = Figures.storedToDisplayNumber(holder.figures, value, holder.opts(f), viewer: viewer)
                d[key] = .text(FigureHelpers.inputText(holder.figures, shown.map(JSONValue.double), holder.opts(f),
                                                       viewer: viewer))
            } else {
                d[key] = .text(jsNumberString(fromStored(Analytics.numberOr0(value), scale: Self.scale(f))))
            }
        }
        return d
    }

    /// `draftToFields(fields, draft, { tracker, seed })`: the draft as one
    /// row's `fields[]`. Empty text, an unset choice and a blank figure are
    /// left out; a yes or no is always 0 or 1.
    /// A measured column is typed in the reader's unit and stored in the
    /// base unit. `seed` is the entry the draft came from: a figure or a
    /// moving time left as it read keeps its exact stored value. A figure that
    /// doesn't read, or is too large for a record to hold, is left out too
    /// (`unheldFigures` names it).
    public func draftToFields(_ fields: [FieldDef], draft: RowDraft, tracker: TrackerRef? = nil,
                              seed: EntryRef? = nil) -> [FieldValue] {
        let holder = Holder(tracker)
        var out: [FieldValue] = []
        for f in fields {
            let val = Analytics.codeUnitLookup(draft, Self.keyText(f))?.json
            // `String(val ?? '')`, trimmed.
            let typed = val.map { JSText.trim(jsString($0)) } ?? ""
            func push(_ member: String, _ value: JSONValue) {
                var raw: JSONObject = [member: value]
                raw["key"] = f.raw["key"]
                out.append(FieldValue(raw: raw))
            }
            if holder.isMoving(f) {
                guard let secs = Workout.parseMoving(TypedNumber.latinDigits(typed, locale: locale)) else { continue }
                // A time left as it read keeps its exact stored figure (another client's minutes).
                if let kept = Self.seedValue(seed, f),
                   JSText.utf8Equal(Workout.movingText(Self.movingSeconds(f, kept)), typed) {
                    push("value", Self.number(jsNumber(kept)))
                } else {
                    let stored = Double(secs) / Double(Workout.movingUnitSeconds(f.raw))
                    push("value", Self.storedNumber(stored, scale: Self.scale(f)))
                }
            } else if Self.hasType(f, "toggle") {
                push("value", jsTruthy(val) ? 1 : 0)
            } else if Self.hasType(f, "text") {
                if !typed.isEmpty { push("text", .string(typed)) }
            } else if Self.hasType(f, "choice") {
                if let val, jsTruthy(val) { push("choice", val) }
            } else if let n = typedFigure(tracker, f, val) {
                var stored: Int?
                if holder.isMeasured(f) {
                    let seeds = Self.seedValue(seed, f).map { [FigureSeed(stored: .double(jsNumber($0)))] } ?? []
                    stored = FigureHelpers.typedToStored(holder.figures, n, seeds: seeds, holder.opts(f), viewer: viewer)
                } else {
                    stored = toStored(n, scale: Self.scale(f))
                }
                if let stored, stored.magnitude < 1 << 53 { push("value", .int(stored)) }
            }
        }
        return out
    }

    /// What is typed in a column, as a number of any size; nil where it is
    /// none. `system` reads a measured one typed under another system's unit.
    func typedFigure(_ tracker: TrackerRef?, _ f: FieldDef, _ val: JSONValue?, system: UnitSystem? = nil) -> Double? {
        guard let val, !JSText.trim(jsString(val)).isEmpty else { return nil }
        guard case .string(let typed) = val else {
            let n = jsNumber(val)
            return n.isNaN ? nil : n
        }
        let holder = tracker.map { FigureHolder($0) }, opts = FigureOpts(field: .column(Self.keyText(f)), system: system)
        let places = Figures.isMeasured(holder, opts) ? Figures.figureDecimals(holder, opts, viewer: viewer) : Self.scale(f)
        let n = typedNumber(typed, locale: locale, places: places)
        return n.isNaN ? nil : n
    }

    /// `unheldFigures(fields, draft, opts)`: the columns typed with what no
    /// record can hold: words no figure is read from ("5 km"), or one too large
    /// ("1e400", past 2^53 once stored). A row holding only one isn't a blank row.
    public func unheldFigures(_ fields: [FieldDef], draft: RowDraft, tracker: TrackerRef? = nil,
                              seed: EntryRef? = nil) -> [MissingField] {
        let written = writtenKeys(fields, draft, tracker, seed)
        return fields.filter { isUnheld($0, draft, tracker, written) }.map(Self.missing)
    }

    /// `missingRequired(fields, draft, opts)`: the columns to fill in before
    /// the row can be saved, none when it can: the required ones the draft
    /// leaves empty, and any typed with what can't be kept. A yes or no
    /// always has an answer.
    public func missingRequired(_ fields: [FieldDef], draft: RowDraft, tracker: TrackerRef? = nil,
                                seed: EntryRef? = nil) -> [MissingField] {
        let written = writtenKeys(fields, draft, tracker, seed)
        return fields
            .filter { f in
                jsTruthy(f.raw["required"]) && !Self.hasType(f, "toggle") && !Self.holds(written, f)
                    || isUnheld(f, draft, tracker, written)
            }
            .map(Self.missing)
    }

    /// `unheldWords(unheld)`: "Reps and Weight need a number, like 12 or 7.5.",
    /// what columns filled in with what can't be kept are asked for; `""` for
    /// none.
    public func unheldWords(_ unheld: [MissingField]) -> String {
        if unheld.isEmpty { return "" }
        return "\(unheld.map(\.label).joined(separator: " and ")) \(unheld.count == 1 ? "needs" : "need") a number, like 12 or \(JSFormat.formatNum(7.5, locale: locale))."
    }

    /// `rowNeeds(missing, unheld, noun)`: why a row can't be logged yet: "Fill
    /// in Reps to log this row." of what is empty, `unheldWords` of what is
    /// there and can't be read, or both; `""` when it can.
    public func rowNeeds(_ missing: [MissingField], unheld: [MissingField], noun: String = "row") -> String {
        let empty = missing.filter { !unheld.contains($0) }.map(\.label)
        let fill = empty.isEmpty ? "" : "Fill in \(empty.joined(separator: " and ")) to log this \(noun)."
        return [fill, unheldWords(unheld)].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private func writtenKeys(_ fields: [FieldDef], _ draft: RowDraft, _ tracker: TrackerRef?, _ seed: EntryRef?) -> [JSONValue?] {
        draftToFields(fields, draft: draft, tracker: tracker, seed: seed).map { $0.raw["key"] }
    }

    private static func holds(_ written: [JSONValue?], _ f: FieldDef) -> Bool {
        written.contains { Units.jsSame($0, f.raw["key"]) }
    }

    private static func missing(_ f: FieldDef) -> MissingField { MissingField(key: keyText(f), label: nameText(f)) }

    private func isUnheld(_ f: FieldDef, _ draft: RowDraft, _ tracker: TrackerRef?, _ written: [JSONValue?]) -> Bool {
        guard !["toggle", "text", "choice"].contains(where: { Self.hasType(f, $0) }), !Holder(tracker).isMoving(f) else { return false }
        let typed = Analytics.codeUnitLookup(draft, Self.keyText(f)).map { JSText.trim(jsString($0.json)) } ?? ""
        return !typed.isEmpty && !Self.holds(written, f)
    }

    /// `movingError(fields, draft, { tracker })`: `movingErrorText` for a
    /// workout's moving time that doesn't read ("5:75"); `""` when it reads,
    /// is blank, or the tracker isn't a workout. `locale` is the viewer's.
    public static func movingError(_ fields: [FieldDef], draft: RowDraft, tracker: TrackerRef?, locale: Locale? = nil) -> String {
        let holder = Holder(tracker)
        for f in fields where holder.isMoving(f) {
            let text = Analytics.codeUnitLookup(draft, keyText(f)).map { JSText.trim(jsString($0.json)) } ?? ""
            if !text.isEmpty, Workout.parseMoving(TypedNumber.latinDigits(text, locale: locale)) == nil { return movingErrorText }
        }
        return ""
    }

    // MARK: Reading a row (2.17.4)

    /// `fieldDisplay(field, fv, tracker)`: one stored value as text with its
    /// unit ("82.5 kg", "Yes"); `""` when unset.
    public func fieldDisplay(_ f: FieldDef, _ fv: FieldValue?, tracker: TrackerRef? = nil) -> String {
        reading(f, fv, Holder(tracker), bare: false)
    }

    /// `fieldFigure(field, fv, tracker)`: the same without its unit, for a
    /// table whose head names it once.
    public func fieldFigure(_ f: FieldDef, _ fv: FieldValue?, tracker: TrackerRef? = nil) -> String {
        reading(f, fv, Holder(tracker), bare: true)
    }

    private func reading(_ f: FieldDef, _ fv: FieldValue?, _ holder: Holder, bare: Bool) -> String {
        guard let raw = fv?.raw else { return "" }
        let value = raw["value"]
        if Self.hasType(f, "toggle") { return jsTruthy(value) ? "Yes" : "No" }
        if Self.hasType(f, "text") { return Analytics.truthyString(raw["text"]) ?? "" }
        if Self.hasType(f, "choice") { return Analytics.truthyString(raw["choice"]) ?? "" }
        if Units.isNullish(value) { return "" }
        if holder.isMoving(f) { return Workout.movingText(Self.movingSeconds(f, value)) }
        if let measured = Figures.measuredFigureStored(holder.figures, value, holder.opts(f, bare: bare), viewer: viewer) {
            return measured
        }
        return plain(fromStored(Analytics.numberOr0(value), scale: Self.scale(f)), bare ? nil : f)
    }

    /// A real figure at two places at most, then the column's own unit.
    private func plain(_ real: Double, _ f: FieldDef?) -> String {
        let figure = JSFormat.formatNum(Self.round2(real), locale: locale)
        guard let unit = Analytics.truthyString(f?.raw["unit"]) else { return figure }
        return "\(figure) \(unit)"
    }

    /// " (km)": the unit a column's head names: the reader's for a measured
    /// column, none for a moving time (it reads as a clock), else its own.
    private func unitNote(_ f: FieldDef, _ tracker: TrackerRef?) -> String {
        let holder = Holder(tracker)
        if holder.isMoving(f) { return "" }
        let unit = holder.isMeasured(f)
            ? Figures.figureUnit(holder.figures, holder.opts(f), viewer: viewer)
            : Analytics.truthyString(f.raw["unit"]) ?? ""
        return unit.isEmpty ? "" : " (\(unit))"
    }

    /// `fieldHead(field, tracker)`: "Weight (kg)", a column's head.
    public func fieldHead(_ f: FieldDef, tracker: TrackerRef? = nil) -> String {
        Self.nameText(f) + unitNote(f, tracker)
    }

    /// `fieldKeyLine(field, tracker)`: "Sets (3) *", a composer field's label,
    /// marked when required.
    public func fieldKeyLine(_ f: FieldDef, tracker: TrackerRef? = nil) -> String {
        fieldHead(f, tracker: tracker) + (jsTruthy(f.raw["required"]) ? " *" : "")
    }

    /// `rowLine(fields, entry, { skipKey, tracker })`: "3 · 8 · 82.5 kg",
    /// every set column but `skipKey`.
    public func rowLine(_ fields: [FieldDef], _ e: EntryRef, skipKey: String? = nil,
                        tracker: TrackerRef? = nil) -> String {
        let holder = Holder(tracker)
        let byKey = Self.valuesByKey(e)
        return fields
            .filter { f in skipKey.map { !Units.isString(f.raw["key"], $0) } ?? true }
            .map { reading($0, byKey[CodeUnits(Self.keyText($0))], holder, bare: false) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    // MARK: Totals of a row (2.17.4)

    /// `rollupAstsFor(rollups, fieldKeys)`: every total parsed once.
    public static func rollupAsts(_ r: [RollupDef], fieldKeys: [String]) -> [ParsedRollup] {
        r.map { def in
            let expr = Analytics.truthyString(def.raw["expr"]) ?? ""
            return ParsedRollup(def: def, ast: try? Rollup.parse(expr, fieldKeys: fieldKeys))
        }
    }

    /// `rowRollup(entry, ast, fieldScales)`: one row's total; nil when the
    /// row lacks a column the expression reads (a chin-up with no weight did
    /// volume nobody recorded, not 0), or the result isn't finite. A field
    /// keyed `__proto__` sets nothing, and one whose key isn't ASCII is never
    /// read, as `Analytics.rollupSeries` has it.
    public static func rowRollup(_ e: EntryRef, ast: RollupAST?, fieldScales: [String: Int]) -> Double? {
        guard let ast else { return nil }
        var values: [String: Double] = [:]
        for fv in fieldValues(e) where !Units.isNullish(fv["key"]) && !Units.isNullish(fv["value"]) {
            let name = jsString(fv["key"])
            guard name.utf8.allSatisfy({ $0 < 0x80 }), name != "__proto__" else { continue }
            values[name] = fromStored(Analytics.numberOr0(fv["value"]),
                                      scale: Analytics.codeUnitLookup(fieldScales, name) ?? 0)
        }
        for name in Rollup.vars(ast) where values[name] == nil { return nil }
        let n = Rollup.eval(ast, values)
        return n.isFinite ? n : nil
    }

    /// `fieldScalesOf(fields)`: each column's scale by its key, clamped to
    /// 0…6 as every reader of it clamps. A column keyed `__proto__` sets
    /// nothing, as the JS's assignment sets nothing. (Here and in a
    /// `RowDraft`, two keys that are canonically equal, a `K` and a KELVIN
    /// SIGN, are one: a Swift dictionary can't tell them apart.)
    public static func fieldScales(_ fields: [FieldDef]) -> [String: Int] {
        var out: [String: Int] = [:]
        for f in fields where keyText(f) != "__proto__" { out[keyText(f)] = scale(f) }
        return out
    }

    /// `headlineMeasure(fields, rollups)`.
    public static func headlineMeasure(_ fields: [FieldDef], _ rollups: [RollupDef]) -> HeadlineMeasure? {
        func text(_ raw: JSONObject, _ key: String) -> String { Analytics.truthyString(raw[key]) ?? "" }
        func label(_ raw: JSONObject) -> String { Analytics.truthyString(raw["label"]) ?? text(raw, "key") }
        // `Object.keys(fieldScalesOf(fields))`, which holds no `__proto__`.
        for r in rollupAsts(rollups, fieldKeys: fields.map(keyText).filter { $0 != "__proto__" }) {
            guard let ast = r.ast else { continue }
            return .rollup(key: text(r.def.raw, "key"), label: label(r.def.raw), unit: text(r.def.raw, "unit"), ast: ast)
        }
        guard let f = fields.first(where: { hasType($0, in: measureFieldTypes) }) else { return nil }
        return .field(key: text(f.raw, "key"), label: label(f.raw), unit: text(f.raw, "unit"), scale: scale(f))
    }

    /// `measureValue(measure, entry, fieldScales)`: one row's value for a
    /// headline measure; nil when the row doesn't carry it.
    public static func measureValue(_ m: HeadlineMeasure?, _ e: EntryRef, fieldScales: [String: Int]) -> Double? {
        switch m {
        case nil:
            return nil
        case .rollup(_, _, _, let ast)?:
            return rowRollup(e, ast: ast, fieldScales: fieldScales)
        case .field(let key, _, _, let scale)?:
            let fv = fieldValues(e).first { Units.isString($0["key"], key) && !Units.isNullish($0["value"]) }
            return fv.map { fromStored(Analytics.numberOr0($0["value"]), scale: scale) }
        }
    }

    // MARK: Summaries (2.17.4, 2.17.5)

    /// `namingField(fields)`: the first text column, the one that names a row.
    public static func namingField(_ fields: [FieldDef]) -> FieldDef? {
        fields.first { hasType($0, "text") }
    }

    /// A stored figure (already real) in the reader's unit, else as it is.
    private func bestText(_ real: Double, _ f: FieldDef, _ holder: Holder) -> String {
        Figures.measuredFigure(holder.figures, real, holder.opts(f), viewer: viewer) ?? plain(real, f)
    }

    /// `bestPerField(fields, entries, tracker)`: "Weight 120 kg", the most
    /// each measured column has held. When any has a unit only those count
    /// ("Sets 3" is a fact about the schema). Found on the stored figures.
    public func bestPerField(_ fields: [FieldDef], _ e: [EntryRef], tracker: TrackerRef? = nil) -> [String] {
        let holder = Holder(tracker)
        let numeric = fields.filter { Self.hasType($0, in: Self.measureFieldTypes) }
        let united = numeric.filter { jsTruthy($0.raw["unit"]) }
        let rows = e.map(Self.fieldValues)
        var out: [String] = []
        for f in united.isEmpty ? numeric : united {
            var best: Double?
            for fv in rows.joined() where Units.jsSame(fv["key"], f.raw["key"]) && !Units.isNullish(fv["value"]) {
                let real = fromStored(Analytics.numberOr0(fv["value"]), scale: Self.scale(f))
                if best.map({ real > $0 }) ?? true { best = real }
            }
            guard let best else { continue }
            // A workout's moving time: its longest, as a clock.
            let text = holder.isMoving(f)
                ? Workout.movingText(best * Double(Workout.movingUnitSeconds(f.raw)))
                : bestText(best, f, holder)
            out.append("\(Self.nameText(f)) \(text)")
        }
        return out
    }

    /// `bestByName(fields, entries, { limit, tracker })`: "Squat 85 kg (Aug
    /// 28)", the best each named row has reached on the first measured
    /// column with a unit, best first; the earliest row of a tie keeps it.
    /// None when the form has no naming column or no such measure.
    public func bestByName(_ fields: [FieldDef], _ e: [EntryRef], limit: Int = 3,
                           tracker: TrackerRef? = nil) -> [String] {
        guard let namer = Self.namingField(fields),
              let measure = fields.first(where: { Self.hasType($0, in: Self.measureFieldTypes) && jsTruthy($0.raw["unit"]) })
        else { return [] }
        let holder = Holder(tracker)
        var byName = OrderedTally<(value: Double, date: String)>()
        for entry in e {
            var name = ""
            var real: Double?
            for fv in Self.fieldValues(entry) {
                if Units.jsSame(fv["key"], namer.raw["key"]) {
                    name = JSText.trim(Analytics.truthyString(fv["text"]) ?? "")
                } else if Units.jsSame(fv["key"], measure.raw["key"]), !Units.isNullish(fv["value"]) {
                    real = fromStored(Analytics.numberOr0(fv["value"]), scale: Self.scale(measure))
                }
            }
            guard !name.isEmpty, let real else { continue }
            byName.update(name) { seen in
                if let seen, !(real > seen.value) { return seen }
                return (real, Analytics.truthyString(entry.value["date"]) ?? "")
            }
        }
        return byName.items
            .stableSorted { $0.value.value > $1.value.value }
            .prefix(max(0, limit))
            .map { item in
                let day = item.value.date.isEmpty ? "" : " (\(dates.shortDate(item.value.date)))"
                return "\(item.key) \(bestText(item.value.value, measure, holder))\(day)"
            }
    }

    /// `newestFirst(entries)`: by day, then by when they were written.
    public static func newestFirst(_ e: [EntryRef]) -> [EntryRef] {
        e.map { entry in
            (date: Analytics.truthyString(entry.value["date"]) ?? "",
             written: Analytics.truthyString(entry.value["createdAt"]) ?? "", entry: entry)
        }
        .stableSorted { a, b in
            let d = Analytics.keyOrder(b.date, a.date)
            return d != 0 ? d < 0 : jsLocaleCompare(b.written, a.written) < 0
        }
        .map(\.entry)
    }

    /// `weeklyVolume(entries, weekKeys, measure, fieldScales)`: a week of the
    /// headline measure: a bar per day with rows, the week's total and the
    /// week before's; nil when the week has nothing to sum. `weekKeys` are
    /// the week's days, oldest first. The week before starts 7 × 24 hours
    /// before the first day's midnight, as the JS has it (04 §2.0.1), so in
    /// the week after the clocks go forward it starts a day early and holds
    /// eight days.
    public func weeklyVolume(_ e: [EntryRef], weekKeys: [String], measure: HeadlineMeasure?,
                             fieldScales: [String: Int]) -> WeeklyVolume? {
        guard let measure, let first = weekKeys.first, let last = weekKeys.last else { return nil }
        let prevFrom = dates.parseDayKey(first).map {
            cal.dayKey(JSEpoch.date(ms: JSEpoch.ms($0) - 7 * JSEpoch.msPerDay))
        } ?? Analytics.invalidKey
        var byDay = OrderedTally<Double>()
        var prev = 0.0
        for entry in e {
            guard case .string(let day)? = entry.value["date"], !day.isEmpty,
                  let n = Self.measureValue(measure, entry, fieldScales: fieldScales)
            else { continue }
            if !Analytics.precedes(day, first), !Analytics.precedes(last, day) {
                byDay.update(day) { Analytics.numberOr0($0) + n }
            } else if !Analytics.precedes(day, prevFrom), Analytics.precedes(day, first) {
                prev += n
            }
        }
        let rows = byDay.sortedByKey()
        guard !rows.isEmpty else { return nil }
        let top = rows.reduce(0) { max($0, $1.value) }
        let most = top == 0 ? 1 : top
        return WeeklyVolume(
            rows: rows.map { WeeklyVolume.Day(date: $0.key, value: $0.value, pct: ($0.value / most) * 100) },
            total: rows.reduce(0) { $0 + $1.value }, prev: prev)
    }

    /// `lastSession(entries)`. The JS sorts every row to read the newest day;
    /// this finds that day in one pass and sorts only its rows, since the log
    /// sheet asks again whenever the store changes.
    public static func lastSession(_ e: [EntryRef]) -> LastSession {
        var newest: (date: String, rows: [EntryRef]) = ("", [])
        for entry in e {
            guard let date = Analytics.truthyString(entry.value["date"]) else { continue }
            let order = newest.rows.isEmpty ? 1 : Analytics.keyOrder(date, newest.date)
            if order > 0 { newest = (date, [entry]) } else if order == 0 { newest.rows.append(entry) }
        }
        let ordered = newestFirst(newest.rows)
        guard let day = ordered.first?.value["date"], let date = Analytics.truthyString(day) else {
            return LastSession(date: nil, rows: [])
        }
        return LastSession(date: date, rows: ordered.filter { Units.jsSame($0.value["date"], day) }.reversed())
    }

    /// `tableLayout(fields, measure)`.
    public static func tableLayout(_ fields: [FieldDef], measure: HeadlineMeasure?) -> TableLayout {
        let namer = namingField(fields)
        let cols = fields.filter { !Units.jsSame($0.raw["key"], namer?.raw["key"]) }
        return TableLayout(namer: namer, cols: cols,
                           asTable: !cols.isEmpty && cols.count + (measure == nil ? 0 : 1) <= 4)
    }
}
