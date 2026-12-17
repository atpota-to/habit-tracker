// The off-lexicon tracker key `health` (docs/ios/port/00-conventions.md §7
// C-8; 20-healthkit.md §10; 25-health-opt-in.md §9.3): a tracker linked to
// an Apple Health data type. Config only, never values.
//
// Spec 20 owns this file (with 25 §9.3's `publishFrom`). K1.2 (b) wrote the
// lens and the two enums `TrackerValue.health` reads; the K1.2 follow-up
// (20 §10, reconcile 2026-12-17) added `HealthAggregation`'s `count` and
// `any` and `HealthCategoryMap` (20 §10's `#healthCategory`). The app-side
// `statisticsOptions` and `quantity(in:)` (HealthKit, never in TrackerKit)
// are an app extension of `HealthAggregation`, nil for `count` and `any`.

import Foundation

/// 20's `HealthSync.Direction` (00 §5: `HealthLinkDirection`).
public enum HealthLinkDirection: String, LexEnum { case read, write, both }

/// 20's `DailyAggregation` (00 §5: `HealthAggregation` in TrackerKit), the
/// seven of 20 §10's proposal. `count` and `any` are §9's daily values for
/// category and sample types, which no statistics query computes (20 §5.2).
/// An unknown value reads nil and stays in `raw` (`HealthLink.aggregationRaw`).
public enum HealthAggregation: String, LexEnum { case sum, mean, latest, min, max, count, any }

/// 20 §10's `#healthCategory`: one time-tracker category mapped to Apple
/// Health, its sessions saved as a workout of that activity or as a mindful
/// session.
public struct HealthCategoryMap: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// One of the time tracker's categories, as a session's `choice` stores it.
    public var category: String? { get { read("category") } set { write("category", newValue) } }
    /// `mindful`, or a workout sport id (09's `Workout.sports`); never an
    /// `HKWorkoutActivityType` raw value.
    public var activity: String? { get { read("activity") } set { write("activity", newValue) } }
    /// The sport `activity` names; nil for `mindful` and for an activity this
    /// build doesn't know, which saves nothing (20 §10).
    public var sport: SportID? { activity.flatMap(SportID.init(rawValue:)) }
    public var isMindful: Bool { activity == "mindful" }
}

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
    /// Time trackers: category → workout activity or mindful.
    public var categoryMap: [HealthCategoryMap]? { get { read("categoryMap") } set { write("categoryMap", newValue) } }
    public var linkedAt: String? { get { read("linkedAt") } set { write("linkedAt", newValue) } }
    public var backfilledAt: String? { get { read("backfilledAt") } set { write("backfilledAt", newValue) } }

    public var directionRaw: String? { read("direction") }
    public var aggregationRaw: String? { read("aggregation") }
}
