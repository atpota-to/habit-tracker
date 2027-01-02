// A form's and a scorecard's column defs (docs/ios/port/01-model.md §2.2,
// §4.6): `#field` (dataset `fields`, game `roundFields`, challenge
// `#template.fields`: one lens for the three copies), `#rollup` and the
// game's `scoring` rule. The Phase 8 keys (`dimension`, `unitOverride`,
// `visibility`) are declared on some copies only (§2.2); the lens reads them
// on any.

import Foundation

/// `#field`.
public struct FieldDef: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var key: String? { get { read("key") } set { write("key", newValue) } }
    public var label: String? { get { read("label") } set { write("label", newValue) } }
    public var type: FieldType? { get { read("type") } set { write("type", newValue) } }
    public var unit: String? { get { read("unit") } set { write("unit", newValue) } }
    public var scale: Int? { get { read("scale") } set { write("scale", newValue) } }
    /// Dataset and challenge copies (P8.1).
    public var dimension: MeasureDimension? { get { read("dimension") } set { write("dimension", newValue) } }
    /// Dataset and challenge copies; display only, the owner's pin (D-25).
    public var unitOverride: String? { get { read("unitOverride") } set { write("unitOverride", newValue) } }
    /// The dataset copy only (web D-54).
    public var precision: PrecisionDef? { get { read("precision") } set { write("precision", newValue) } }
    public var min: Int? { get { read("min") } set { write("min", newValue) } }
    public var max: Int? { get { read("max") } set { write("max", newValue) } }
    public var labels: [String]? { get { read("labels") } set { write("labels", newValue) } }
    public var vocabulary: [String]? { get { read("vocabulary") } set { write("vocabulary", newValue) } }
    public var required: Bool? { get { read("required") } set { write("required", newValue) } }
    /// The dataset copy only (P8.3).
    public var visibility: FieldVisibility? { get { read("visibility") } set { write("visibility", newValue) } }

    public var dimensionRaw: String? { read("dimension") }
    public var visibilityRaw: String? { read("visibility") }
    /// JS `f.type || 'number'`.
    public var effectiveType: FieldType { type ?? .number }
    /// 08 `fieldPrivacy.ownFieldVisibility`: absent or unknown is public.
    public var ownVisibility: FieldVisibility { visibility ?? .public }
}

/// `#rollup`: a computed total (`expr` over the columns, 04 `Rollup`).
public struct RollupDef: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var key: String? { get { read("key") } set { write("key", newValue) } }
    public var label: String? { get { read("label") } set { write("label", newValue) } }
    public var expr: String? { get { read("expr") } set { write("expr", newValue) } }
    public var unit: String? { get { read("unit") } set { write("unit", newValue) } }
    public var scale: Int? { get { read("scale") } set { write("scale", newValue) } }
    /// Dataset and challenge copies (P8.1).
    public var dimension: MeasureDimension? { get { read("dimension") } set { write("dimension", newValue) } }

    public var dimensionRaw: String? { read("dimension") }
}

/// A game's `scoring`: which column totals a match and who wins.
public struct ScoringRule: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var key: String? { get { read("key") } set { write("key", newValue) } }
    public var aggregation: ScoringAggregation? { get { read("aggregation") } set { write("aggregation", newValue) } }
    public var direction: ScoringDirection? { get { read("direction") } set { write("direction", newValue) } }

    public var effectiveAggregation: ScoringAggregation { aggregation ?? .sum }
    public var effectiveDirection: ScoringDirection { direction ?? .high }
}
