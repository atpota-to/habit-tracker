import Foundation

// utils/dataset.js (04 §1.15, §2.17): a dataset's schema (its fields and
// rollups) as it is edited and stored, and its rows as they are composed,
// read and summed. A game's round columns are the same rows.
//
// The rules the JS keeps, and this keeps:
// - a field's `key` is made from its name once and made unique, because
//   entries, rollups and a goal all point at it;
// - a rollup is arithmetic over numeric field keys, checked by the one
//   parser (`Rollup.parse`), never run as code;
// - a row never carries a top-level `value` (R15): every datum rides in
//   `fields`, and a yes or no always writes 0 or 1;
// - a rollup over a row that lacks one of its fields has no value (nil),
//   not 0. (`Analytics.rollupSeries` is the other reading: 04 fact 7.)
//
// How a record is read. Numbers as the JS reads them: a cell's `value`
// through `Number(x) || 0`, a `scale` through `Scale.clamp`, `required` and
// a yes or no by truthiness. What is printed (`label`, `unit`, a cell's
// `text` and `choice`) is the text JS would print for a truthy value.
// Narrower than the JS, on purpose, and met in no record this app writes:
// - a `key` is a string. A field, a rollup or a cell whose `key` is
//   missing or not a string has none: such a field reads no cell and such
//   a cell is read by no field. (The JS files a keyless cell under the
//   property `undefined` in some places and compares keys with `===` in
//   others.)
// - a field key that names a member of `Object.prototype` (`constructor`,
//   `toString`) is a key like any other. (The JS keeps a row's cells in a
//   plain object, so there such a key reads as present in every row.)
// - an entry's `date` and `createdAt` are strings, and a day key is exactly
//   `YYYY-MM-DD` (`JSCalendar.parseLocal(day:)`, 01 §3.6). The date after
//   a best is `Dates.shortDate`'s, which reads no other text as a day:
//   V8's older parser reads `2026/10/18` and `2026-1-5` as dates there;
// - a text that is trimmed before it is used (a row's name in `bestByName`)
//   is a string: the JS throws on any other truthy value there.
// And where the JS throws (an entry's `fields` that is no list, a `null`
// among the cells), the item is passed over.

// MARK: - The schema editor's rows

/// One of `FIELD_TYPES`: a field type with its label and a one-line note.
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

/// The `rating` of a draft field row. `min` and `max` are what the editor
/// holds, which may be a number or the text of one; `serializeFields`
/// reads them. A `.null` bound reads as the default in `detailOf` and as 0
/// in `serializeFields`, as a JS `null` does.
public struct FieldDraftRating: Sendable, Hashable {
    public var min: JSONValue
    public var max: JSONValue
    /// A word for each step from `min` up, by position.
    public var labels: [String]

    public init(min: JSONValue = 1, max: JSONValue = 5, labels: [String] = []) {
        self.min = min
        self.max = max
        self.labels = labels
    }
}

/// A field as the schema editor holds it: the JS draft row
/// `{ id, key, label, type, unit, scale, rating, vocabulary, required }`,
/// which `GamePresets` emits too.
///
/// `type` is the JS string. An empty one is written as `number` by
/// `serializeFields`, with none of a number's own keys, as in the JS.
/// `scale` is what the editor holds (`0`, `"0"`, `9`); `serializeFields`
/// cuts it to 0...6.
public struct FieldDraftRow: Sendable, Hashable, Identifiable {
    /// The row's id in the editor. Never stored.
    public var id: String
    public var key: String
    public var label: String
    public var type: String
    public var unit: String
    public var scale: JSONValue
    public var rating: FieldDraftRating
    public var vocabulary: [String]
    public var required: Bool

    public init(id: String, key: String = "", label: String = "", type: String = "number", unit: String = "", scale: JSONValue = 0,
                rating: FieldDraftRating = FieldDraftRating(), vocabulary: [String] = [], required: Bool = false) {
        self.id = id
        self.key = key
        self.label = label
        self.type = type
        self.unit = unit
        self.scale = scale
        self.rating = rating
        self.vocabulary = vocabulary
        self.required = required
    }
}

/// A rollup as the schema editor holds it. `unit` and `scale` are not
/// edited: a stored rollup's ride along, so that an edit keeps them.
public struct RollupDraftRow: Sendable, Hashable, Identifiable {
    /// The row's id in the editor. Never stored.
    public var id: String
    public var key: String
    public var label: String
    public var expr: String
    public var unit: String?
    public var scale: Int?

    public init(id: String, key: String = "", label: String = "", expr: String = "", unit: String? = nil, scale: Int? = nil) {
        self.id = id
        self.key = key
        self.label = label
        self.expr = expr
        self.unit = unit
        self.scale = scale
    }
}

/// One choice of a rating field: `id` is the number as text.
public struct FieldRatingOption: Sendable, Hashable, Identifiable {
    public var id: String
    public var label: String

    public init(id: String, label: String) {
        self.id = id
        self.label = label
    }
}

/// A rollup with its parsed expression, nil where it does not parse.
public struct ParsedRollup: Sendable, Hashable {
    public var def: RollupDef
    public var ast: RollupAST?

    public init(def: RollupDef, ast: RollupAST?) {
        self.def = def
        self.ast = ast
    }
}

// MARK: - A row being composed

/// What the composer holds for one field: the typed text, or a yes or no.
public enum RowDraftValue: Sendable, Hashable {
    case text(String)
    case flag(Bool)
}

/// The composer's draft of one row, by field key.
public typealias RowDraft = [String: RowDraftValue]

/// A required field a draft leaves empty.
public struct MissingField: Sendable, Hashable {
    public var key: String
    /// The field's label, or its key.
    public var label: String

    public init(key: String, label: String) {
        self.key = key
        self.label = label
    }
}

// MARK: - The dataset page

/// What a dataset's rows add up to: its first rollup that parses, else its
/// first measured field.
public enum HeadlineMeasure: Sendable, Hashable {
    case rollup(key: String, label: String, unit: String, ast: RollupAST)
    case field(key: String, label: String, unit: String, scale: Int)

    public var key: String {
        switch self {
        case .rollup(let key, _, _, _), .field(let key, _, _, _): key
        }
    }

    /// The measure's label, or its key when it has none.
    public var label: String {
        switch self {
        case .rollup(_, let label, _, _), .field(_, let label, _, _): label
        }
    }

    /// `""` for none.
    public var unit: String {
        switch self {
        case .rollup(_, _, let unit, _), .field(_, _, let unit, _): unit
        }
    }
}

/// A week of the headline measure: a bar for each day with rows, the
/// week's total and the week before's.
///
/// The figures are the JS's, so one can be NaN (an infinity among a row's
/// values meeting its opposite). `==` and `hash(into:)` call NaN equal to
/// NaN, so that a week is equal to itself.
public struct WeeklyVolume: Sendable, Hashable {
    public struct Row: Sendable, Hashable {
        public var date: String
        public var value: Double
        /// The day's share of the week's largest day, 0...100.
        public var pct: Double

        public init(date: String, value: Double, pct: Double) {
            self.date = date
            self.value = value
            self.pct = pct
        }

        public static func == (a: Row, b: Row) -> Bool {
            a.date == b.date && FigureEquality.same(a.value, b.value) && FigureEquality.same(a.pct, b.pct)
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(date)
            FigureEquality.hash(value, into: &hasher)
            FigureEquality.hash(pct, into: &hasher)
        }
    }

    /// The days with rows, oldest first.
    public var rows: [Row]
    public var total: Double
    public var prev: Double

    public init(rows: [Row], total: Double, prev: Double) {
        self.rows = rows
        self.total = total
        self.prev = prev
    }

    public static func == (a: WeeklyVolume, b: WeeklyVolume) -> Bool {
        a.rows == b.rows && FigureEquality.same(a.total, b.total) && FigureEquality.same(a.prev, b.prev)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(rows)
        FigureEquality.hash(total, into: &hasher)
        FigureEquality.hash(prev, into: &hasher)
    }
}

/// The last day with rows, in the order they were written. `date` is nil,
/// and `rows` empty, when there is none.
public struct DatasetSession: Sendable, Hashable {
    public var date: String?
    public var rows: [EntryRef]

    public init(date: String?, rows: [EntryRef]) {
        self.date = date
        self.rows = rows
    }
}

/// How the last session's rows are laid out: the naming field at the left,
/// then a column for each other field and the measure, as a table while
/// that is at most four columns, else one joined line a row.
public struct TableLayout: Sendable, Hashable {
    public var namer: FieldDef?
    public var cols: [FieldDef]
    public var asTable: Bool

    public init(namer: FieldDef?, cols: [FieldDef], asTable: Bool) {
        self.namer = namer
        self.cols = cols
        self.asTable = asTable
    }
}

// MARK: - dataset.js

/// utils/dataset.js. The functions that word a number or a date are
/// instance methods, in one locale and time zone; the rest are static.
public struct DatasetSchema: Sendable {
    public let cal: JSCalendar
    public let locale: Locale
    /// The date words, in the same zone as `cal`.
    public let words: DateWords
    private let dates: Dates

    public init(cal: JSCalendar, locale: Locale) {
        self.cal = cal
        self.locale = locale
        let dates = Dates(cal: cal, locale: locale)
        self.dates = dates
        self.words = dates.words
    }

    /// `NUMERIC_FIELD_TYPES`: the field types a rollup or a goal can read
    /// as a number. A yes or no is one: it is stored as 1 or 0.
    public static let numericFieldTypes: [String] = ["number", "rating", "duration", "toggle"]
    /// `MEASURE_FIELD_TYPES`: the field types a "best" figure or a headline
    /// measure reads. Not a yes or no: a best of 1 says nothing.
    public static let measureFieldTypes: [String] = ["number", "rating", "duration"]
    /// `FIELD_TYPES`.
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

    private static let separator = " \u{B7} "

    // MARK: Keys and words

    /// `slug`: a field's stored key from its name. Trimmed and lower-cased,
    /// each run of anything but `a`...`z` and `0`...`9` becomes one `_`,
    /// none at either end, at most 64 characters. A letter outside ASCII
    /// is not kept: `Rep Max (kg)` is `rep_max_kg` and `Größe` is `gr_e`.
    public static func slug(_ s: String?) -> String {
        var out = ""
        var gap = false
        for scalar in JSText.lowercased(JSText.trim(s ?? "")).unicodeScalars {
            switch scalar {
            case "a"..."z", "0"..."9":
                // A run between two kept characters is one underscore; one
                // at either end is none.
                if gap, !out.isEmpty { out.append("_") }
                gap = false
                out.unicodeScalars.append(scalar)
            default:
                gap = true
            }
        }
        // .slice(0, 64), after the ends are stripped: the cut can leave an underscore last.
        return String(out.prefix(64))
    }

    /// `newField`: a blank row for the schema editor. The JS makes the id
    /// itself (`generateRkey()`); here the caller hands one in.
    public static func newField(id: String) -> FieldDraftRow {
        FieldDraftRow(id: id)
    }

    /// `detailOf`: what a draft row holds, in words: `kg · step 0.5 ·
    /// required`, `3 choices · optional`.
    public static func detailOf(_ f: FieldDraftRow) -> String {
        var bits: [String] = []
        switch f.type {
        case "number", "duration":
            bits.append(JSText.trim(f.unit))
            bits.append("step " + stepWord(f.scale))
        case "rating":
            bits.append("\(bound(f.rating.min, else: "1")) to \(bound(f.rating.max, else: "5"))")
        case "choice":
            // .filter(Boolean): a choice of spaces alone still counts.
            let n = f.vocabulary.count { !$0.isEmpty }
            bits.append(n > 0 ? "\(n) choice\(n == 1 ? "" : "s")" : "no choices yet")
        default:
            bits.append(fieldTypes.first { $0.id.rawValue == f.type }?.note ?? "")
        }
        bits.append(f.required ? "required" : "optional")
        return bits.filter { !$0.isEmpty }.joined(separator: separator)
    }

    /// `String(1 / 10 ** clamp(Number(scale) || 0, 0, 6))`: `1`, `0.1`,
    /// down to `0.000001`. The scale is not cut to a whole number here, as
    /// it is not in the JS: a scale of 1.5 reads `0.03162277660168379`.
    private static func stepWord(_ scale: JSONValue) -> String {
        let places = max(0, min(6, jsNumberOrZero(scale)))
        let power = places == places.rounded() ? Scale.pow10[Int(places)] : pow(10, places)
        return jsNumberString(1 / power)
    }

    /// `` `${x ?? fallback}` ``.
    private static func bound(_ value: JSONValue, else fallback: String) -> String {
        value.isNull ? fallback : jsString(value)
    }

    // MARK: Fields ⇄ rows

    /// `serializeFields`: draft rows as the record's `fields`. A row with
    /// no name is dropped. A key is the row's own, else the slug of its
    /// name, else `f` and its place; one already taken gets `_2`, `_3`.
    /// Decimals are cut to 0...6, and a rating's words and a choice's
    /// vocabulary are trimmed.
    public static func serializeFields(_ rows: [FieldDraftRow]) -> [FieldDef] {
        var seen = JSStringMap<Bool>()
        var out: [FieldDef] = []
        for f in rows {
            let label = JSText.trim(f.label)
            if label.isEmpty { continue }
            var key = JSText.trim(f.key)
            if key.isEmpty { key = slug(label) }
            if key.isEmpty { key = "f\(out.count + 1)" }
            var uniq = key
            var n = 2
            while seen[uniq] != nil {
                uniq = "\(key)_\(n)"
                n += 1
            }
            seen.set(uniq, true)

            var field: JSONObject = ["key": .string(uniq), "label": .string(label), "type": .string(f.type.isEmpty ? "number" : f.type)]
            if f.required { field["required"] = true }
            if f.type == "number" || f.type == "duration" {
                let unit = JSText.trim(f.unit)
                if !unit.isEmpty { field["unit"] = .string(unit) }
                // Math.max(0, Math.min(6, Math.floor(Number(f.scale) || 0)))
                field["scale"] = .int(Int(max(0, min(6, jsNumberOrZero(f.scale).rounded(.down)))))
            }
            if f.type == "rating" {
                field["min"] = wholeBound(f.rating.min, else: 1)
                field["max"] = wholeBound(f.rating.max, else: 5)
                let labels = f.rating.labels.map(JSText.trim)
                // All of them once any has words: a word's place is its step.
                if labels.contains(where: { !$0.isEmpty }) { field["labels"] = .array(labels.map(JSONValue.string)) }
            }
            if f.type == "choice" {
                let vocabulary = f.vocabulary.map(JSText.trim).filter { !$0.isEmpty }
                if !vocabulary.isEmpty { field["vocabulary"] = .array(vocabulary.map(JSONValue.string)) }
            }
            out.append(FieldDef(raw: field))
        }
        return out
    }

    /// `Math.floor(Number(x))` when that is finite, else `fallback`.
    private static func wholeBound(_ value: JSONValue, else fallback: Int) -> JSONValue {
        let whole = jsNumber(value).rounded(.down)
        return whole.isFinite ? whole.json : .int(fallback)
    }

    /// `numericFieldKeys`: the keys a rollup or a goal can bind to, from
    /// draft rows.
    public static func numericFieldKeys(_ rows: [FieldDraftRow]) -> [String] {
        serializeFields(rows).compactMap { field in
            guard let type = field.raw["type"]?.stringValue, numericFieldTypes.contains(type) else { return nil }
            return field.raw["key"]?.stringValue
        }
    }

    /// `fieldsToRows`: the record's `fields` as editable rows, each with a
    /// fresh id from `makeId`.
    ///
    /// A rating's words keep their places: an item that is not a string
    /// reads `""`.
    public static func fieldsToRows(_ f: [FieldDef], makeId: () -> String) -> [FieldDraftRow] {
        f.map { field in
            let raw = field.raw
            return FieldDraftRow(
                id: makeId(), key: text(raw["key"]), label: text(raw["label"]),
                type: raw["type"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? "number",
                unit: text(raw["unit"]),
                // f.scale || 0
                scale: raw["scale"].flatMap { jsTruthy($0) ? $0 : nil } ?? 0,
                // f.min ?? 1, f.max ?? 5
                rating: FieldDraftRating(min: raw["min"].flatMap { $0.isNull ? nil : $0 } ?? 1,
                                         max: raw["max"].flatMap { $0.isNull ? nil : $0 } ?? 5,
                                         labels: (raw["labels"]?.arrayValue ?? []).map { $0.stringValue ?? "" }),
                vocabulary: (raw["vocabulary"]?.arrayValue ?? []).map { $0.stringValue ?? "" },
                required: jsTruthy(raw["required"]))
        }
    }

    /// `rollupsToRows`: the record's `rollups` as editable rows. A stored
    /// unit and scale ride along.
    ///
    /// The scale is read as `serializeRollups` would have written it: a
    /// whole number, nil for a value that is no finite number. So the two
    /// in a row give what the JS gives.
    public static func rollupsToRows(_ r: [RollupDef], makeId: () -> String) -> [RollupDraftRow] {
        r.map { rollup in
            let raw = rollup.raw
            var row = RollupDraftRow(id: makeId(), key: text(raw["key"]), label: text(raw["label"]), expr: text(raw["expr"]))
            let unit = text(raw["unit"])
            if !unit.isEmpty { row.unit = unit }
            if let scale = raw["scale"], !scale.isNull {
                let whole = jsNumber(scale).rounded(.down)
                if whole.isFinite { row.scale = jsInt(saturating: whole) }
            }
            return row
        }
    }

    /// `isValidExpr`: whether an expression has anything in it and parses
    /// against these field keys (any name, when there are none).
    public static func isValidExpr(_ expr: String?, fieldKeys: [String] = []) -> Bool {
        guard let expr, !JSText.trim(expr).isEmpty else { return false }
        return (try? Rollup.parse(expr, fieldKeys: fieldKeys)) != nil
    }

    /// `serializeRollups`: draft rows as the record's `rollups`. A row with
    /// no key and no name, or whose expression does not parse, is dropped.
    /// nil when none remain: write no `rollups` key.
    ///
    /// A unit is cut to 32 UTF-16 units, as in the JS (and never inside a
    /// pair: `JSText.utf16Prefix`).
    public static func serializeRollups(_ rows: [RollupDraftRow], fieldKeys: [String] = []) -> [RollupDef]? {
        var out: [RollupDef] = []
        for r in rows {
            var key = JSText.trim(r.key)
            if key.isEmpty { key = slug(r.label) }
            let label = JSText.trim(r.label)
            let expr = JSText.trim(r.expr)
            let unit = JSText.trim(r.unit ?? "")
            guard !key.isEmpty, !expr.isEmpty, isValidExpr(expr, fieldKeys: fieldKeys) else { continue }
            var rollup: JSONObject = ["key": .string(key), "expr": .string(expr)]
            if !label.isEmpty { rollup["label"] = .string(label) }
            if !unit.isEmpty { rollup["unit"] = .string(JSText.utf16Prefix(unit, 32)) }
            if let scale = r.scale { rollup["scale"] = .int(max(0, min(6, scale))) }
            out.append(RollupDef(raw: rollup))
        }
        return out.isEmpty ? nil : out
    }

    /// `ratingOptions`: a rating field's choices from `min` to `max` (1 and
    /// 5 when the field has none), at most 20: each its word, else its
    /// number.
    public static func ratingOptions(_ f: FieldDef) -> [FieldRatingOption] {
        let low = jsNumber(f.raw["min"])
        let high = jsNumber(f.raw["max"])
        let lowest = low.isFinite ? low : 1
        let highest = high.isFinite ? high : 5
        let labels = f.raw["labels"]?.arrayValue ?? []
        var out: [FieldRatingOption] = []
        var n = lowest
        while n <= highest, out.count < 20 {
            let id = jsNumberString(n)
            // labels[n - min]
            let place = n - lowest
            let word = place >= 0 && place < Double(labels.count) && place == place.rounded() ? jsTruthyText(labels[Int(place)]) : nil
            out.append(FieldRatingOption(id: id, label: word ?? id))
            n += 1
        }
        return out
    }

    // MARK: Rows

    /// `blankDraft`: an empty draft for a schema: `false` for a yes or no,
    /// `""` for anything else.
    public static func blankDraft(_ fields: [FieldDef]) -> RowDraft {
        var draft: RowDraft = [:]
        for f in fields {
            guard let key = key(of: f.raw) else { continue }
            draft[key] = f.type == .toggle ? .flag(false) : .text("")
        }
        return draft
    }

    /// `rowToDraft`: a stored row as the composer's draft, figures as the
    /// text of their real values.
    public static func rowToDraft(_ fields: [FieldDef], entry: EntryRef?) -> RowDraft {
        let byKey = cellsByKey(entry)
        var draft: RowDraft = [:]
        for f in fields {
            guard let key = key(of: f.raw) else { continue }
            let cell = byKey[key]
            switch f.type {
            case .toggle?:
                draft[key] = .flag(jsTruthy(cell?["value"]))
            case .text?:
                draft[key] = .text(jsTruthyText(cell?["text"]) ?? "")
            case .choice?:
                draft[key] = .text(jsTruthyText(cell?["choice"]) ?? "")
            default:
                if let value = cell?["value"], !value.isNull {
                    draft[key] = .text(jsNumberString(fromStored(jsNumberOrZero(value), scale: f.effectiveScale)))
                } else {
                    draft[key] = .text("")
                }
            }
        }
        return draft
    }

    /// `draftToFields`: the composer's draft as one row's `fields`. Empty
    /// text, a choice not made and a blank figure are left out; a yes or no
    /// is always written, as 1 or 0. Never a top-level `value` (R15).
    ///
    /// A figure is read as JS reads a number (`" 5 "`, `1e3` and `0x10`
    /// are numbers; `1,5` is not). One that is not finite, or past what an
    /// `Int` holds once scaled, writes nothing: the JS writes it, and JSON
    /// has no such number. A flag in a choice field writes nothing either,
    /// where the JS would write `true`.
    public static func draftToFields(_ fields: [FieldDef], draft: RowDraft) -> [FieldValue] {
        var out: [FieldValue] = []
        for f in fields {
            guard let key = key(of: f.raw) else { continue }
            let value = draft[key]
            switch f.type {
            case .toggle?:
                out.append(FieldValue(raw: ["key": .string(key), "value": isTruthy(value) ? 1 : 0]))
            case .text?:
                let words = JSText.trim(string(value))
                if !words.isEmpty { out.append(FieldValue(raw: ["key": .string(key), "text": .string(words)])) }
            case .choice?:
                if case .text(let pick)? = value, !pick.isEmpty {
                    out.append(FieldValue(raw: ["key": .string(key), "choice": .string(pick)]))
                }
            default:
                guard !JSText.trim(string(value)).isEmpty else { continue }
                let number: Double
                switch value {
                case .flag(let flag)?: number = flag ? 1 : 0
                case .text(let typed)?: number = jsStringToNumber(typed)
                case nil: continue
                }
                guard !number.isNaN, let stored = toStored(number, scale: f.effectiveScale) else { continue }
                out.append(FieldValue(raw: ["key": .string(key), "value": .int(stored)]))
            }
        }
        return out
    }

    /// `missingRequired`: the required fields a draft leaves empty; none
    /// when the row can be saved. A yes or no always has an answer.
    public static func missingRequired(_ fields: [FieldDef], draft: RowDraft) -> [MissingField] {
        var written = JSStringMap<Bool>()
        for cell in draftToFields(fields, draft: draft) { written.set(cell.key, true) }
        return fields.compactMap { f in
            guard jsTruthy(f.raw["required"]), f.type != .toggle, let key = key(of: f.raw), written[key] == nil else { return nil }
            return MissingField(key: key, label: jsTruthyText(f.raw["label"]) ?? key)
        }
    }

    /// JS `!!x` of a draft value.
    private static func isTruthy(_ value: RowDraftValue?) -> Bool {
        switch value {
        case .flag(let flag)?: flag
        case .text(let text)?: !text.isEmpty
        case nil: false
        }
    }

    /// JS `String(x ?? '')` of a draft value.
    private static func string(_ value: RowDraftValue?) -> String {
        switch value {
        case .flag(let flag)?: flag ? "true" : "false"
        case .text(let text)?: text
        case nil: ""
        }
    }

    // MARK: Reading a row

    /// The row's cell for a field: the last one of the field's key, which
    /// is the one the JS reads once it has filed a row's cells by key
    /// (`byKey[fv.key] = fv`, in `rowLine`, `rowToDraft` and the readers
    /// of other modules that print a row). nil when the row has none, or
    /// the field has no key.
    public static func cell(_ field: FieldDef, in entry: EntryRef?) -> FieldValue? {
        guard let key = key(of: field.raw) else { return nil }
        return cells(entry).last { cell in self.key(of: cell).map { JSText.utf8Equal($0, key) } ?? false }.map(FieldValue.init(raw:))
    }

    /// `fieldDisplay`: one stored cell as text with its unit (`82.5 kg`,
    /// `Yes`); `""` when the row has no such cell or the cell is unset.
    public func fieldDisplay(_ f: FieldDef, _ fv: FieldValue?) -> String {
        display(f, fv, unit: true)
    }

    /// `fieldFigure`: the same without the unit, for a table column whose
    /// head names the unit once.
    public func fieldFigure(_ f: FieldDef, _ fv: FieldValue?) -> String {
        display(f, fv, unit: false)
    }

    private func display(_ f: FieldDef, _ fv: FieldValue?, unit: Bool) -> String {
        guard let cell = fv?.raw else { return "" }
        switch f.type {
        case .toggle?: return jsTruthy(cell["value"]) ? "Yes" : "No"
        case .text?: return jsTruthyText(cell["text"]) ?? ""
        case .choice?: return jsTruthyText(cell["choice"]) ?? ""
        default: break
        }
        guard let value = cell["value"], !value.isNull else { return "" }
        let figure = figure(fromStored(jsNumberOrZero(value), scale: f.effectiveScale))
        guard unit, let unit = jsTruthyText(f.raw["unit"]) else { return figure }
        return figure + " " + unit
    }

    /// `formatNum(round2(n))`.
    private func figure(_ n: Double) -> String {
        JSFormat.formatNum(jsRound(n * 100) / 100, locale: locale)
    }

    /// `fieldHead`: a column head, the name and the unit once: `Weight (kg)`.
    public static func fieldHead(_ f: FieldDef) -> String {
        name(of: f) + (jsTruthyText(f.raw["unit"]).map { " (\($0))" } ?? "")
    }

    /// `fieldKeyLine`: a composer field's label, with its unit and a mark
    /// when it is required: `Sets (3) *`.
    public static func fieldKeyLine(_ f: FieldDef) -> String {
        fieldHead(f) + (jsTruthy(f.raw["required"]) ? " *" : "")
    }

    /// `` `${f.label || f.key}` ``. A field with neither reads `undefined`,
    /// as in the JS.
    private static func name(of f: FieldDef) -> String {
        jsTruthyText(f.raw["label"]) ?? jsString(f.raw["key"])
    }

    /// `rollupAstsFor`: every rollup parsed once, with nil where the
    /// expression does not parse.
    public static func rollupAsts(_ r: [RollupDef], fieldKeys: [String] = []) -> [ParsedRollup] {
        r.map { def in
            ParsedRollup(def: def, ast: try? Rollup.parse(jsTruthyText(def.raw["expr"]) ?? "", fieldKeys: fieldKeys))
        }
    }

    /// `rowRollup`: one row's value for a parsed rollup. nil when the row
    /// lacks any field the expression reads (a bodyweight chin-up has no
    /// volume, not a volume of 0), and when there is no expression.
    public static func rowRollup(_ e: EntryRef, ast: RollupAST?, fieldScales: [String: Int] = [:]) -> Double? {
        guard let ast else { return nil }
        var values: [String: Double] = [:]
        for cell in cells(e) {
            guard let key = key(of: cell), let value = cell["value"], !value.isNull else { continue }
            values[key] = fromStored(jsNumberOrZero(value), scale: fieldScales[key] ?? 0)
        }
        for name in Rollup.vars(ast) where values[name] == nil { return nil }
        let n = Rollup.eval(ast, values)
        return n.isFinite ? n : nil
    }

    /// `rowLine`: a row as one line, `3 · 8 · 82.5 kg`: every cell that is
    /// set, but `skipKey`'s, in the fields' order.
    public func rowLine(_ fields: [FieldDef], _ e: EntryRef, skipKey: String? = nil) -> String {
        let byKey = Self.cellsByKey(e)
        var parts: [String] = []
        for f in fields {
            guard let key = Self.key(of: f.raw) else { continue }
            if let skipKey, JSText.utf8Equal(key, skipKey) { continue }
            let text = fieldDisplay(f, byKey[key].map(FieldValue.init(raw:)))
            if !text.isEmpty { parts.append(text) }
        }
        return parts.joined(separator: Self.separator)
    }

    // MARK: Summaries

    /// `namingField`: the first text field, the one that names a row
    /// (`Deadlift`), or nil.
    public static func namingField(_ fields: [FieldDef]) -> FieldDef? {
        fields.first { $0.type == .text }
    }

    /// `bestPerField`: `Weight 120 kg`, the best each measured field has
    /// held. When any measured field has a unit only those count (`Sets 3`
    /// is a fact about the schema).
    public func bestPerField(_ fields: [FieldDef], _ e: [EntryRef]) -> [String] {
        let measured = fields.filter(Self.isMeasure)
        let united = measured.filter { jsTruthy($0.raw["unit"]) }
        var out: [String] = []
        for f in united.isEmpty ? measured : united {
            guard let key = Self.key(of: f.raw) else { continue }
            var best: Double?
            for entry in e {
                for cell in Self.cells(entry) {
                    guard let name = Self.key(of: cell), JSText.utf8Equal(name, key), let value = cell["value"], !value.isNull else { continue }
                    let real = fromStored(jsNumberOrZero(value), scale: f.effectiveScale)
                    if best.map({ real > $0 }) ?? true { best = real }
                }
            }
            guard let best else { continue }
            out.append(Self.name(of: f) + " " + figure(best) + (jsTruthyText(f.raw["unit"]).map { " " + $0 } ?? ""))
        }
        return out
    }

    /// `bestByName`: `Squat 85 kg (Aug 28)`, the best each named row has
    /// reached on the first measured field with a unit, best first, at most
    /// `limit`. Empty when the schema has no naming field or no such
    /// measure (`bestPerField` is the other reading).
    ///
    /// Of two rows with one name and one value, the first keeps its date.
    public func bestByName(_ fields: [FieldDef], _ e: [EntryRef], limit: Int = 3) -> [String] {
        guard let namer = Self.namingField(fields), let nameKey = Self.key(of: namer.raw),
              let measure = fields.filter(Self.isMeasure).first(where: { jsTruthy($0.raw["unit"]) }),
              let measureKey = Self.key(of: measure.raw)
        else { return [] }
        struct Best {
            var name: String
            var value: Double
            var date: String
        }
        var byName = JSStringMap<Best>()
        for entry in e {
            var name: String?
            var real: Double?
            for cell in Self.cells(entry) {
                guard let key = Self.key(of: cell) else { continue }
                if JSText.utf8Equal(key, nameKey) {
                    name = JSText.trim(cell["text"]?.stringValue ?? "")
                } else if JSText.utf8Equal(key, measureKey), let value = cell["value"], !value.isNull {
                    real = fromStored(jsNumberOrZero(value), scale: measure.effectiveScale)
                }
            }
            guard let name, !name.isEmpty, let real else { continue }
            if byName[name].map({ real > $0.value }) ?? true {
                byName.set(name, Best(name: name, value: real, date: entry.entry.date ?? ""))
            }
        }
        let unit = jsTruthyText(measure.raw["unit"]).map { " " + $0 } ?? ""
        // .sort((a, b) => b.value - a.value).slice(0, limit)
        let ranked = byName.values.stableSorted { $0.value > $1.value }
        let kept = limit >= 0 ? ranked.prefix(limit) : ranked.dropLast(limit == .min ? .max : -limit)
        return kept.map { best in
            let day = dates.shortDate(best.date)
            return "\(best.name) \(figure(best.value))\(unit)" + (best.date.isEmpty ? "" : " (\(day))")
        }
    }

    /// `newestFirst`: entries newest first, by day and then by the time
    /// they were written.
    public static func newestFirst(_ e: [EntryRef]) -> [EntryRef] {
        e.stableSorted { a, b in
            let byDate = jsLocaleCompare(sortText(b.value["date"]), sortText(a.value["date"]))
            if byDate != 0 { return byDate < 0 }
            return jsLocaleCompare(sortText(b.value["createdAt"]), sortText(a.value["createdAt"])) < 0
        }
    }

    /// `fieldScalesOf`: each field's scale by its key, what `rowRollup` and
    /// `Analytics.rollupSeries` read. Of two fields with one key the later
    /// is kept.
    public static func fieldScales(_ fields: [FieldDef]) -> [String: Int] {
        var scales: [String: Int] = [:]
        for f in fields {
            guard let key = key(of: f.raw) else { continue }
            scales[key] = f.effectiveScale
        }
        return scales
    }

    /// `headlineMeasure`: what a dataset's rows add up to: its first rollup
    /// that parses (against the fields' keys), else its first measured
    /// field, else nil.
    public static func headlineMeasure(_ fields: [FieldDef], _ rollups: [RollupDef]) -> HeadlineMeasure? {
        let parsed = rollupAsts(rollups, fieldKeys: Array(fieldScales(fields).keys))
        for rollup in parsed {
            guard let ast = rollup.ast else { continue }
            let raw = rollup.def.raw
            let key = text(raw["key"])
            return .rollup(key: key, label: jsTruthyText(raw["label"]) ?? key, unit: jsTruthyText(raw["unit"]) ?? "", ast: ast)
        }
        guard let f = fields.first(where: isMeasure) else { return nil }
        let key = text(f.raw["key"])
        return .field(key: key, label: jsTruthyText(f.raw["label"]) ?? key, unit: jsTruthyText(f.raw["unit"]) ?? "", scale: f.effectiveScale)
    }

    /// `measureValue`: one row's value for a headline measure, nil when the
    /// row does not carry it.
    public static func measureValue(_ m: HeadlineMeasure?, _ e: EntryRef, fieldScales: [String: Int] = [:]) -> Double? {
        switch m {
        case nil:
            return nil
        case .rollup(_, _, _, let ast)?:
            return rowRollup(e, ast: ast, fieldScales: fieldScales)
        case .field(let key, _, _, let scale)?:
            for cell in cells(e) {
                guard let name = self.key(of: cell), JSText.utf8Equal(name, key), let value = cell["value"], !value.isNull else { continue }
                return fromStored(jsNumberOrZero(value), scale: scale)
            }
            return nil
        }
    }

    /// `weeklyVolume`: a week's volume of the headline measure. `weekKeys`
    /// are the week's day keys, oldest first. nil when there is no measure,
    /// no week, or nothing in the week to add up.
    ///
    /// The week before starts seven times 24 hours before the first day's
    /// midnight, as in the JS. In a week that follows the clocks going
    /// forward that is 23:00 the day before, so `prev` holds eight days
    /// (04 §2.0.1).
    public func weeklyVolume(_ e: [EntryRef], weekKeys: [String], measure: HeadlineMeasure?, fieldScales: [String: Int] = [:]) -> WeeklyVolume? {
        guard let measure, let first = weekKeys.first, let last = weekKeys.last else { return nil }
        let prevFrom = cal.parseLocal(day: first).map { cal.dayKey(JSTime.date(ms: JSTime.ms($0) - 7 * JSTime.msPerDay)) }
            ?? JSCalendar.invalidDayKey
        var byDay = JSStringMap<Double>()
        var prev = 0.0
        for entry in e {
            guard let date = entry.entry.date, !date.isEmpty,
                  let n = Self.measureValue(measure, entry, fieldScales: fieldScales)
            else { continue }
            if jsTextAtLeast(date, first), jsTextAtLeast(last, date) {
                // (byDay.get(d) || 0) + n
                byDay.update(date, default: 0) { $0 = jsNumberOrZero($0) + n }
            } else if jsTextAtLeast(date, prevFrom), jsTextAfter(first, date) {
                prev += n
            }
        }
        let days = zip(byDay.keys, byDay.values).map { (date: $0, value: $1) }
            .stableSorted { jsLocaleCompare($0.date, $1.date) < 0 }
        if days.isEmpty { return nil }
        // The week's largest day, or 1 when that is 0.
        let largest = jsNumberOrOne(days.reduce(0) { jsMathMax($0, $1.value) })
        let total = days.reduce(0) { $0 + $1.value }
        return WeeklyVolume(rows: days.map { WeeklyVolume.Row(date: $0.date, value: $0.value, pct: $0.value / largest * 100) },
                            total: total, prev: prev)
    }

    /// `lastSession`: the last day with rows, and its rows in the order
    /// they were written.
    public static func lastSession(_ e: [EntryRef]) -> DatasetSession {
        let ordered = newestFirst(e)
        guard let date = ordered.first?.entry.date, !date.isEmpty else { return DatasetSession(date: nil, rows: []) }
        let rows = ordered.filter { ($0.entry.date).map { JSText.utf8Equal($0, date) } ?? false }
        return DatasetSession(date: date, rows: rows.reversed())
    }

    /// `tableLayout`: the naming field, the other fields as columns, and
    /// whether they fit a table (at most four columns, the measure's
    /// included).
    public static func tableLayout(_ fields: [FieldDef], measure: HeadlineMeasure?) -> TableLayout {
        let namer = namingField(fields)
        // f.key !== namer?.key
        let cols = fields.filter { !jsStrictEquals($0.raw["key"], namer?.raw["key"]) }
        return TableLayout(namer: namer, cols: cols, asTable: !cols.isEmpty && cols.count + (measure == nil ? 0 : 1) <= 4)
    }

    // MARK: - Reading

    /// A field's, a rollup's or a cell's key: a string, or none.
    private static func key(of object: JSONObject) -> String? {
        object["key"]?.stringValue
    }

    /// JS `x || ''` of a value that is used as a string: `""` for one that
    /// is missing, empty or not a string.
    private static func text(_ value: JSONValue?) -> String {
        value?.stringValue ?? ""
    }

    /// JS `String(x || '')`.
    private static func sortText(_ value: JSONValue?) -> String {
        jsTruthyText(value) ?? ""
    }

    /// `MEASURE_FIELD_TYPES.includes(f.type)`.
    private static func isMeasure(_ f: FieldDef) -> Bool {
        switch f.type {
        case .number?, .rating?, .duration?: true
        default: false
        }
    }

    /// The cells of a row: the objects among the entry's `fields`.
    private static func cells(_ entry: EntryRef?) -> [JSONObject] {
        (entry?.value["fields"]?.arrayValue ?? []).compactMap(\.objectValue)
    }

    /// The cells of a row by key. Of two cells with one key the later is
    /// the one read, as in the JS.
    private static func cellsByKey(_ entry: EntryRef?) -> JSStringMap<JSONObject> {
        var byKey = JSStringMap<JSONObject>()
        for cell in cells(entry) {
            guard let key = key(of: cell) else { continue }
            byKey.set(key, cell)
        }
        return byKey
    }
}
