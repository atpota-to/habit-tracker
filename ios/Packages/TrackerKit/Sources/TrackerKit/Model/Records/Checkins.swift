// The check-in setup singleton and one occurrence (docs/ios/port/
// 01-model.md §2.7, §2.8, §4.7). Clock times, random windows and reminders
// are device-local and never in these records (D-1, D-2).

import Foundation

/// `app.ethogram.checkins` (rkey "self"): every check-in's shape.
public struct CheckinsValue: LexiconRecord {
    public static let collection = TrackerCollection.checkins
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var checkins: [CheckinDef]? { get { read("checkins") } set { write("checkins", newValue) } }
    /// Only in the personal space's record (D-47): every check-in's id, in
    /// the order the web shows them.
    public var order: [String]? { get { read("order") } set { write("order", newValue) } }
    public var pausedUntil: String? { get { read("pausedUntil") } set { write("pausedUntil", newValue) } }
    /// Oldest first.
    public var pauses: [PauseStretch]? { get { read("pauses") } set { write("pauses", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
}

/// `#checkin`: one check-in. `id` is never reused; `trackers` is the ask
/// order, public-repo URIs only.
public struct CheckinDef: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var id: String? { get { read("id") } set { write("id", newValue) } }
    public var name: String? { get { read("name") } set { write("name", newValue) } }
    public var trackers: [String]? { get { read("trackers") } set { write("trackers", newValue) } }
    public var schedule: CheckinSchedule? { get { read("schedule") } set { write("schedule", newValue) } }
    public var paused: Bool? { get { read("paused") } set { write("paused", newValue) } }
    public var pauses: [PauseStretch]? { get { read("pauses") } set { write("pauses", newValue) } }
}

/// `#pause`: `end` absent is still paused.
public struct PauseStretch: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var start: String? { get { read("start") } set { write("start", newValue) } }
    public var end: String? { get { read("end") } set { write("end", newValue) } }
}

/// `#schedule`: the shape only. `days` is ISO weekdays (1 = Monday), times
/// and random only; absent or empty is every day.
public struct CheckinSchedule: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var kind: ScheduleKind? { get { read("kind") } set { write("kind", newValue) } }
    public var count: Int? { get { read("count") } set { write("count", newValue) } }
    public var period: SchedulePeriod? { get { read("period") } set { write("period", newValue) } }
    public var days: [Int]? { get { read("days") } set { write("days", newValue) } }

    /// The raw `kind`, so an unknown kind stays visible.
    public var kindRaw: String? { read("kind") }
    /// An unknown kind reads as anytime (its raw string kept).
    public var effectiveKind: ScheduleKind { kind ?? .anytime }
    /// An unknown period reads as day (a week starts Monday).
    public var effectivePeriod: SchedulePeriod { period ?? .day }
}

/// `app.ethogram.checkin`: one occurrence, rkey `<checkin>-<date>-<n>`.
/// `checkin` is a `#checkin.id`, not a URI.
public struct CheckinOccurrenceValue: LexiconRecord {
    public static let collection = TrackerCollection.checkin
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var checkin: String? { get { read("checkin") } set { write("checkin", newValue) } }
    public var date: String? { get { read("date") } set { write("date", newValue) } }
    public var n: Int? { get { read("n") } set { write("n", newValue) } }
    public var answered: [String]? { get { read("answered") } set { write("answered", newValue) } }
    public var skipped: [String]? { get { read("skipped") } set { write("skipped", newValue) } }
    /// Entry URIs written for time, list, dataset and game answers (D-19).
    public var entries: [String]? { get { read("entries") } set { write("entries", newValue) } }
    public var startedAt: String? { get { read("startedAt") } set { write("startedAt", newValue) } }
    public var finishedAt: String? { get { read("finishedAt") } set { write("finishedAt", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
}
