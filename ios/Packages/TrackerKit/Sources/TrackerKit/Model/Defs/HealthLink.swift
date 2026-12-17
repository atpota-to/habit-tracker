// The off-lexicon tracker key `health` (docs/ios/port/00-conventions.md §7
// C-8; 20-healthkit.md §10; 25-health-opt-in.md §9.3): a tracker linked to
// an Apple Health data type. Config only, never values.
//
// Written in K1.2 (b) only as far as `TrackerValue.health` needs: the lens
// and the two enums it reads. Spec 20 (with 25 §9.3's `publishFrom`) owns
// this file and finishes it: `HealthCategoryMap` (20 §10's `#healthCategory`,
// which no spec declares yet, so `categoryMap` reads its raw elements here)
// and the app-side `.statisticsOptions` (HealthKit, never in TrackerKit).

import Foundation

/// 20's `HealthSync.Direction` (00 §5: `HealthLinkDirection`).
public enum HealthLinkDirection: String, LexEnum { case read, write, both }

/// 20's `DailyAggregation` (00 §5: `HealthAggregation` in TrackerKit), as 20
/// declares it. 20 §10's JSON proposal also lists `count` and `any`: those
/// read nil here and stay in `raw` (`HealthLink.aggregationRaw`).
public enum HealthAggregation: String, LexEnum { case sum, mean, latest, min, max }

/// The `health` object on a tracker record.
public struct HealthLink: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// A stable `HealthMetric` id (`steps`, `water`, `mindfulSession`, …).
    public var metric: String? { get { read("metric") } set { write("metric", newValue) } }
    public var direction: HealthLinkDirection? { get { read("direction") } set { write("direction", newValue) } }
    public var aggregation: HealthAggregation? { get { read("aggregation") } set { write("aggregation", newValue) } }
    /// The `HKUnit` unit string fixed at link time.
    public var unit: String? { get { read("unit") } set { write("unit", newValue) } }
    /// Explicit consent to write derived values as `auto` entries.
    public var publish: Bool? { get { read("publish") } set { write("publish", newValue) } }
    /// The consent day (a local day key) of the device that last turned
    /// copying on (25 §9.3).
    public var publishFrom: String? { get { read("publishFrom") } set { write("publishFrom", newValue) } }
    /// Time trackers: category → workout activity or mindful. Raw elements
    /// until 20 declares `HealthCategoryMap`.
    public var categoryMap: [JSONValue]? { get { read("categoryMap") } set { write("categoryMap", newValue) } }
    public var linkedAt: String? { get { read("linkedAt") } set { write("linkedAt", newValue) } }
    public var backfilledAt: String? { get { read("backfilledAt") } set { write("backfilledAt", newValue) } }

    public var directionRaw: String? { read("direction") }
    public var aggregationRaw: String? { read("aggregation") }
}
