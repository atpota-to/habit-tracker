// A form's columns and totals, and a game's score columns, as their cards
// edit them (docs/ios/port/12-screens-trackers.md §10.5.3;
// `src/screens/tracker/settings/FieldsEditor.jsx`): a new row, a rename that
// keeps a stored key, a change of type, the locks and the examples. The
// draft's own rules (a rename followed by totals, the goal and metrics) are
// `TrackerForm.setColumns` and `setTotals`.

import Foundation

public enum ColumnEditor {
    /// `MAX_FIELDS`, `MAX_ROLLUPS`, and the fields' `maxLength`s.
    public static let mostColumns = 32
    public static let mostTotals = 16
    public static let nameMax = 64
    public static let unitMax = 16
    public static let totalNameMax = 40
    public static let exprMax = 200

    /// `blankColumn()`.
    public static func blank(id: String) -> FieldDraftRow { DatasetSchema.newField(id: id) }

    // MARK: - A column

    /// "Exercise", else "Column 2" ("Score 1" in a game).
    public static func name(_ row: FieldDraftRow, index: Int, noun: Noun) -> String {
        let name = JSText.trim(row.label)
        return name.isEmpty ? "\(noun.rawValue) \(index + 1)" : name
    }

    public enum Noun: String, Sendable, Hashable {
        case column = "Column"
        case score = "Score"

        public var plural: String { "\(rawValue)s" }
        /// "Add a column".
        public var addLabel: String { "Add a \(GoalText.jsLowerCase(rawValue))" }
    }

    /// A new column's key is made from its name; a stored one keeps its key,
    /// which entries, totals and a goal already point at.
    public static func rename(_ row: FieldDraftRow, _ label: String, stored: Bool) -> FieldDraftRow {
        var out = row
        out.label = label
        if !stored { out.key = DatasetSchema.slug(label) }
        return out
    }

    /// Another type: only a number measures. A form's column made a duration
    /// counts minutes unless its unit already names a time; a game's is left
    /// as it was.
    public static func retype(_ row: FieldDraftRow, _ type: String, noun: Noun) -> FieldDraftRow {
        var out = row
        out.type = type
        if type != "number" {
            out.dimension = nil
            out.unitPick = nil
        }
        if noun == .column, type == "duration", TrackerMetrics.durationUnitSeconds(out.unit) == nil {
            out.unit = MeasureOptions.defaultDurationUnit
        }
        return out
    }

    /// The types a column can take.
    public static let types = DatasetSchema.fieldTypes.map { SelectOption($0.id.rawValue, $0.label) }

    public static func typeWord(_ row: FieldDraftRow) -> String {
        types.first { JSText.utf8Equal($0.value, row.type) }?.label ?? "Number"
    }

    /// Remove is offered while more than `least` columns are left and the
    /// column isn't the one a game's matches are scored by.
    public static func canRemove(_ row: FieldDraftRow, of count: Int, least: Int = 1, kept: String? = nil) -> Bool {
        count > least && !(!row.key.isEmpty && kept.map { JSText.utf8Equal($0, row.key) } == true)
    }

    /// Whether a column holds data (its key is among `keys`, and it has one).
    public static func holds(_ row: FieldDraftRow, _ keys: Set<String>) -> Bool { !row.key.isEmpty && keys.contains(row.key) }

    /// One lock line for a column that holds data: its type, and its range,
    /// precision, unit or what it measures where it has one.
    public static func lockNote(_ row: FieldDraftRow, noun: Noun, system: UnitSystem) -> String {
        if noun == .column {
            if TrackerForm.columnMeasure(row, system: system) != nil { return "Type and what it measures are fixed once you log" }
            if row.type == "duration", !JSText.trim(row.unit).isEmpty { return "Type, unit and precision are fixed once you log" }
        }
        let precise = row.type == "number" || row.type == "duration"
        return "\(precise ? "Type and precision are fixed" : "Fixed") once you \(noun == .score ? "play" : "log")"
    }

    /// A column's Name example, by place (a workout's, D2c).
    public static func nameExample(_ index: Int, noun: Noun) -> String? {
        if noun == .score { return "Points" }
        let names = ["Exercise", "Sets", "Reps", "Weight"]
        return names.indices.contains(index) ? names[index] : nil
    }

    /// A unit's example only where the column's name asks for one: no "kg"
    /// under Sets or Reps.
    public static func unitExample(_ row: FieldDraftRow, index: Int, noun: Noun) -> String? {
        if noun == .score { return "points" }
        let name = GoalText.jsLowerCase(row.label.isEmpty ? nameExample(index, noun: noun) ?? "" : row.label)
        func says(_ words: String...) -> Bool { words.contains { word in name.utf8.contains(sequence: word.utf8) } }
        if says("weight", "load", "lift") { return "kg" }
        if says("distance") { return "km" }
        return says("calorie") ? "kcal" : nil
    }

    public static let requiredNote = "A row can't be logged without it."

    // MARK: - A rating column

    /// From and To: From 0 to 9, To above it up to 10.
    public static func setLowest(_ row: FieldDraftRow, _ v: Double) -> FieldDraftRow {
        var out = row
        out.rating.min = number(v)
        out.rating.max = number(max(v + 1, rating(row).max))
        return out
    }

    public static func setHighest(_ row: FieldDraftRow, _ v: Double) -> FieldDraftRow {
        var out = row
        out.rating.max = number(v)
        return out
    }

    /// Its ends once it holds data: "1 to 5". nil for any other column.
    public static func rangeWords(_ row: FieldDraftRow) -> String? {
        guard row.type == "rating" else { return nil }
        let ends = rating(row)
        return "\(jsNumberString(ends.min)) to \(jsNumberString(ends.max))"
    }

    /// `Number(row.rating?.min ?? 1)`, and 5 for the highest. The web prints
    /// "NaN" for an end that is no number; here it is the fallback too, since
    /// a stepper can't run from NaN.
    public static func rating(_ row: FieldDraftRow) -> (min: Double, max: Double) {
        func read(_ v: JSONValue, _ fallback: Double) -> Double {
            let n = v.isNull ? fallback : jsNumber(v)
            return n.isFinite ? n : fallback
        }
        return (read(row.rating.min, 1), read(row.rating.max, 5))
    }

    private static func number(_ v: Double) -> JSONValue { Int(exactly: v).map(JSONValue.int) ?? .double(v) }

    // MARK: - Totals

    public static func newTotal(id: String) -> RollupDraftRow { RollupDraftRow(id: id) }

    public static func totalName(_ row: RollupDraftRow, index: Int) -> String {
        let name = JSText.trim(row.label)
        return name.isEmpty ? "Total \(index + 1)" : name
    }

    public static func rename(_ row: RollupDraftRow, _ label: String, stored: Bool) -> RollupDraftRow {
        var out = row
        out.label = label
        if !stored { out.key = DatasetSchema.slug(label) }
        return out
    }

    /// `""` for a total that reads, or isn't written yet. `keys`:
    /// `DatasetSchema.numericFieldKeys`.
    public static func totalError(_ row: RollupDraftRow, keys: [String]) -> String {
        let expr = JSText.trim(row.expr)
        guard !expr.isEmpty, !DatasetSchema.isValidExpr(expr, fieldKeys: keys) else { return "" }
        return "Use the number columns with + - * /, like \(keys.isEmpty ? exampleTotal : keys.prefix(3).joined(separator: " * "))."
    }

    /// "sets * reps", or the first two number columns.
    public static func totalExample(keys: [String]) -> String {
        keys.count >= 2 ? "\(keys[0]) * \(keys[1])" : exampleTotal
    }

    private static let exampleTotal = "sets * reps"

    /// The line under Totals.
    public static func totalsNote(_ fields: [FieldDraftRow]) -> String {
        let keys = DatasetSchema.numericFieldKeys(fields)
        return keys.isEmpty ? "Add a number column to work out a total, like sets times reps."
            : "Worked out for each row from the number columns: \(keys.joined(separator: ", "))."
    }

    /// Add a total is offered once there is a number to add up.
    public static func offersTotal(_ d: TrackerDraft) -> Bool {
        !DatasetSchema.numericFieldKeys(d.config.fields ?? []).isEmpty && (d.config.rollups ?? []).count < mostTotals
    }
}

private extension Sequence where Element == UInt8 {
    /// Whether the bytes of `other` are in here, in a row.
    func contains(sequence other: some Collection<UInt8>) -> Bool {
        let here = Array(self), word = Array(other)
        guard !word.isEmpty, here.count >= word.count else { return word.isEmpty }
        return (0 ... here.count - word.count).contains { here[$0 ..< $0 + word.count].elementsEqual(word) }
    }
}
