// `#field`, `#rollup` and `#scoring` (01 §2.2, §4.6): the columns of a
// dataset or of a game's rounds, the values computed from them, and how a
// game's rounds make a match's total.
//
// The dataset, game and challenge lexicons declare `#field` and `#rollup`
// with one shape. A challenge's template holds more of them (64 and 32,
// where a dataset holds 32 and 16): limits on the list, not on the items.

/// One column: an item of a dataset's `fields`, of a game's `roundFields`,
/// or of a challenge template's `fields`.
///
/// `key` is what entries, rollups and a goal name the column by. `unit`
/// and `scale` are for a number or a duration, `min`, `max` and `labels`
/// for a rating, `vocabulary` for a choice.
public struct FieldDef: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var key: String? { get { read("key") } set { write("key", newValue) } }
    public var label: String? { get { read("label") } set { write("label", newValue) } }
    public var type: FieldType? { get { read("type") } set { write("type", newValue) } }
    public var unit: String? { get { read("unit") } set { write("unit", newValue) } }
    public var scale: Int? { get { read("scale") } set { write("scale", newValue) } }
    public var min: Int? { get { read("min") } set { write("min", newValue) } }
    public var max: Int? { get { read("max") } set { write("max", newValue) } }
    public var labels: [String]? { get { read("labels") } set { write("labels", newValue) } }
    public var vocabulary: [String]? { get { read("vocabulary") } set { write("vocabulary", newValue) } }
    public var required: Bool? { get { read("required") } set { write("required", newValue) } }

    /// `type`, or `number`: JS `f.type || 'number'`. A type this app does
    /// not know reads as `number` here, where the JS keeps the string;
    /// `raw["type"]` has it.
    public var effectiveType: FieldType { type ?? .number }

    /// The number of decimal places, 0...6: `Scale.clamp` of the record's
    /// `scale`, so a missing key and a value that is not a number are 0,
    /// the lexicon's default.
    public var effectiveScale: Int { Scale.clamp(raw["scale"]) }

    /// `required`, or the lexicon's default: a row may leave the column
    /// empty.
    public var effectiveRequired: Bool { required ?? false }
}

/// An item of `rollups`: a value computed for each row. `expr` is
/// arithmetic over field keys (`reps * weight`), worked on real values,
/// not on stored ones.
public struct RollupDef: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var key: String? { get { read("key") } set { write("key", newValue) } }
    public var label: String? { get { read("label") } set { write("label", newValue) } }
    public var expr: String? { get { read("expr") } set { write("expr", newValue) } }
    public var unit: String? { get { read("unit") } set { write("unit", newValue) } }
    public var scale: Int? { get { read("scale") } set { write("scale", newValue) } }

    /// The number of decimal places, 0...6, as `FieldDef.effectiveScale`.
    public var effectiveScale: Int { Scale.clamp(raw["scale"]) }
}

/// A game's `scoring`: `key` names the round column or rollup that makes
/// a match's total, `aggregation` how, and `direction` which total wins.
public struct ScoringRule: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var key: String? { get { read("key") } set { write("key", newValue) } }
    public var aggregation: ScoringAggregation? { get { read("aggregation") } set { write("aggregation", newValue) } }
    public var direction: ScoringDirection? { get { read("direction") } set { write("direction", newValue) } }

    /// `aggregation`, or the lexicon's default: the rounds added up.
    public var effectiveAggregation: ScoringAggregation { aggregation ?? .sum }
    /// `direction`, or the lexicon's default: the higher total wins.
    public var effectiveDirection: ScoringDirection { direction ?? .high }
}
