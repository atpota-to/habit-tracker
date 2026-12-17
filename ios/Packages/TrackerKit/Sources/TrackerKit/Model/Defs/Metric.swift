// `#metric` (docs/ios/port/01-model.md §2.2, §4.6; P8.2, D-26): a figure a
// number, time or dataset tracker carries, byte-identical on the three
// lexicons. Derived, never stored: 07 `TrackerMetrics` works it out.
//
// No read defaults here: a missing or unknown basis, aggregation or period
// makes the metric broken (07 `trackerMetrics.js`: it computes nothing and a
// save keeps it), so the raw strings stay visible.

import Foundation

/// `#metric`.
public struct MetricDef: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var key: String? { get { read("key") } set { write("key", newValue) } }
    public var label: String? { get { read("label") } set { write("label", newValue) } }
    public var basis: MetricBasis? { get { read("basis") } set { write("basis", newValue) } }
    public var field: String? { get { read("field") } set { write("field", newValue) } }
    public var over: String? { get { read("over") } set { write("over", newValue) } }
    public var choice: String? { get { read("choice") } set { write("choice", newValue) } }
    public var aggregation: MetricAggregation? { get { read("aggregation") } set { write("aggregation", newValue) } }
    public var period: MetricPeriod? { get { read("period") } set { write("period", newValue) } }
    /// A full `#goal`, of which only `type: reach`, `targetValue` (at the
    /// metric's own scale) and `direction` mean anything (§2.11 item 12).
    /// Never fed to the main goal engine as a tracker goal.
    public var goal: Goal? { get { read("goal") } set { write("goal", newValue) } }

    public var basisRaw: String? { read("basis") }
    public var aggregationRaw: String? { read("aggregation") }
    public var periodRaw: String? { read("period") }
}
