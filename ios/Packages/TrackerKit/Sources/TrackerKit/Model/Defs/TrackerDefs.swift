// The tracker records' small defs (docs/ios/port/01-model.md §2.2, §4.6):
// `source`, `#share` (with the off-lexicon `trigger`, §2.10), `#reminder`,
// `#rating`, `#preset`, `#entryConfig`, `#entryOption`, `#routeSettings` and
// `#precision`.
// Each is a lens over its raw object (00 §3.2): unknown keys and unknown enum
// strings survive a read-modify-write that doesn't set them, and a read
// default is a computed getter, never written.

import Foundation

/// A copy's `source` (Track this too): the record it came from.
public struct TrackerSource: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var uri: String? { get { read("uri") } set { write("uri", newValue) } }
    public var did: String? { get { read("did") } set { write("did", newValue) } }
    public var handle: String? { get { read("handle") } set { write("handle", newValue) } }
}

/// `#share`, the auto-post config, plus the off-lexicon `trigger` (§2.10).
/// The lexicons declare `share` on time, game and project only; the web
/// writes it on every tracker, so every tracker reads it.
public struct ShareConfig: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var enabled: Bool? { get { read("enabled") } set { write("enabled", newValue) } }
    public var every: Int? { get { read("every") } set { write("every", newValue) } }
    public var includeStreak: Bool? { get { read("includeStreak") } set { write("includeStreak", newValue) } }
    public var message: String? { get { read("message") } set { write("message", newValue) } }
    /// Off-lexicon (§2.10).
    public var trigger: ShareTrigger? { get { read("trigger") } set { write("trigger", newValue) } }

    /// JS `!share?.enabled` (trackerStore `maybeAutoShare`): truthiness.
    public var effectiveEnabled: Bool { jsTruthy(raw["enabled"]) }
    /// Read default 1 (the clamp, `Math.max(1, Math.floor(every) || 1)`, is
    /// the store's).
    public var effectiveEvery: Int { every ?? 1 }
    /// JS `share.includeStreak !== false`.
    public var effectiveIncludeStreak: Bool { raw["includeStreak"] != .bool(false) }
    /// Read default `.cadence`; a stored trigger the tracker can no longer
    /// offer reading as cadence is 05's (`shareTriggers.triggerOf`).
    public var effectiveTrigger: ShareTrigger { trigger ?? .cadence }
}

/// `#reminder` (number, time, game). `daysOfWeek`: 0 = Sunday.
public struct Reminder: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var time: String? { get { read("time") } set { write("time", newValue) } }
    public var daysOfWeek: [Int]? { get { read("daysOfWeek") } set { write("daysOfWeek", newValue) } }
    public var enabled: Bool? { get { read("enabled") } set { write("enabled", newValue) } }
}

/// `#rating` (a number tracker's rating range; the challenge template's).
public struct RatingDef: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var min: Int? { get { read("min") } set { write("min", newValue) } }
    public var max: Int? { get { read("max") } set { write("max", newValue) } }
    public var labels: [String]? { get { read("labels") } set { write("labels", newValue) } }
}

/// `#preset` (a number tracker's one-tap values).
public struct Preset: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var id: String? { get { read("id") } set { write("id", newValue) } }
    public var label: String? { get { read("label") } set { write("label", newValue) } }
    public var value: Int? { get { read("value") } set { write("value", newValue) } }
    public var op: PresetOp? { get { read("op") } set { write("op", newValue) } }
    public var note: String? { get { read("note") } set { write("note", newValue) } }
}

/// `#entryConfig`, a number tracker's `entry` key (`TrackerValue.entryConfig`).
public struct EntryConfig: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var method: EntryControlMethod? { get { read("method") } set { write("method", newValue) } }
    public var min: Int? { get { read("min") } set { write("min", newValue) } }
    public var max: Int? { get { read("max") } set { write("max", newValue) } }
    public var step: Int? { get { read("step") } set { write("step", newValue) } }
    public var options: [EntryOption]? { get { read("options") } set { write("options", newValue) } }
}

/// `#entryOption` (a dropdown or cycle choice).
public struct EntryOption: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var label: String? { get { read("label") } set { write("label", newValue) } }
    public var value: Int? { get { read("value") } set { write("value", newValue) } }
}

/// `#routeSettings`, a workout's `routes` (P8.6, D-28). The app writes
/// exactly `{ visibility }`; an absent `routes` key is off (09
/// `workout.cleanRoutes`).
public struct RouteSettings: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var visibility: RouteVisibility? { get { read("visibility") } set { write("visibility", newValue) } }

    /// The raw string, so an unknown visibility stays visible.
    public var visibilityRaw: String? { read("visibility") }
}

/// `#precision` (web D-54): the decimal places a measured figure is read and
/// typed at, for a reader in the unit it names. The app keeps it and doesn't
/// act on it yet (00 §8, I-155).
public struct PrecisionDef: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// A string, as a pin is (C-113).
    public var unit: String? { get { read("unit") } set { write("unit", newValue) } }
    public var places: Int? { get { read("places") } set { write("places", newValue) } }
}
