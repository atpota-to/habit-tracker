// Check-ins (01 §2.7, §2.8, §4.7): the setup singleton
// `to.atpota.tracker.checkins` with its `#checkin`, `#pause` and
// `#schedule`, and `to.atpota.tracker.checkin`, one record per occurrence.
//
// The two collections differ by one letter: `CheckinsValue` is the setup,
// `CheckinOccurrenceValue` one occurrence.
//
// Both are public records. A check-in's clock times, its random window,
// its reminders, Later and Let go are kept on the device and are never in
// either record (D-1, D-2).

// MARK: - The setup

/// `to.atpota.tracker.checkins`, at the key `self`: every check-in, in the
/// owner's order, and the pauses of the whole account.
///
/// `pausedUntil` pauses every check-in: none is due before that instant.
/// `pauses` are the account's pauses, oldest first, the current one
/// included, kept so the days inside one stay out of every streak.
public struct CheckinsValue: LexiconRecord {
    public static let collection = TrackerCollection.checkins

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var checkins: [CheckinDef]? { get { read("checkins") } set { write("checkins", newValue) } }
    public var pausedUntil: String? { get { read("pausedUntil") } set { write("pausedUntil", newValue) } }
    public var pauses: [PauseStretch]? { get { read("pauses") } set { write("pauses", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
}

/// One check-in (`#checkin`): a name, the trackers it asks about in order,
/// and the shape of when it runs.
///
/// `id` is the prefix of every occurrence's record key, so it is safe as
/// one (`isValidCheckinId`), and is never used again, not even after the
/// check-in is deleted. Renaming changes `name` only. `trackers` holds
/// public-repo URIs only: a tracker in a space is never listed, since the
/// record is public. `pauses` are this check-in's own, oldest first; the
/// one still open has no `end`.
public struct CheckinDef: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var id: String? { get { read("id") } set { write("id", newValue) } }
    public var name: String? { get { read("name") } set { write("name", newValue) } }
    public var trackers: [String]? { get { read("trackers") } set { write("trackers", newValue) } }
    public var schedule: CheckinSchedule? { get { read("schedule") } set { write("schedule", newValue) } }
    public var paused: Bool? { get { read("paused") } set { write("paused", newValue) } }
    public var pauses: [PauseStretch]? { get { read("pauses") } set { write("pauses", newValue) } }

    /// JS `checkin.paused === true`: paused only when the record says
    /// `true`.
    public var effectivePaused: Bool { paused ?? false }
}

/// One stretch a check-in, or every check-in, was paused (`#pause`). No
/// `end` means it still is.
public struct PauseStretch: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var start: String? { get { read("start") } set { write("start", newValue) } }
    public var end: String? { get { read("end") } set { write("end", newValue) } }
}

/// The shape of a check-in's schedule (`#schedule`), never its clock
/// times.
///
/// `anytime` has no schedule: the owner starts it. `times` runs at set
/// times on chosen days, and `count` is how many a day. `random` runs
/// `count` times a day at random, on chosen days. `count` runs `count`
/// times per `period`, whenever the owner likes; a week starts on Monday.
/// `days` are ISO weekdays, 1 for Monday to 7 for Sunday (a tracker's
/// reminder counts from Sunday as 0); none, or an empty list, is every
/// day.
///
/// `kind` and `period` are open sets in the lexicon. One this app does not
/// know stays in the record (`kindRaw` has the kind) and reads as
/// `anytime` and as `day`.
public struct CheckinSchedule: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// The `kind` string as the record has it, one this app does not know
    /// included, where `kind` reads nil. The store writes such a schedule
    /// back as it came.
    public var kindRaw: String? { get { read("kind") } set { write("kind", newValue) } }
    public var kind: ScheduleKind? { get { read("kind") } set { write("kind", newValue) } }
    public var count: Int? { get { read("count") } set { write("count", newValue) } }
    public var period: SchedulePeriod? { get { read("period") } set { write("period", newValue) } }
    public var days: [Int]? { get { read("days") } set { write("days", newValue) } }

    /// `kind`, or `anytime` for none and for one this app does not know.
    public var effectiveKind: ScheduleKind { kind ?? .anytime }

    /// checkin.js#normalizeSchedule's `count`: a whole number held to
    /// 1...24, and 1, the lexicon's default, for a missing key or anything
    /// else. It reads `raw`, because JS `Number.isInteger` takes a whole
    /// number of any size, past `Int` too.
    public var effectiveCount: Int {
        switch raw["count"] {
        case .int(let number)?:
            return min(24, max(1, number))
        case .double(let number)? where number.isFinite && number.rounded(.towardZero) == number:
            return number >= 24 ? 24 : number <= 1 ? 1 : Int(number)
        default:
            return 1
        }
    }

    /// JS `period === 'week' ? 'week' : 'day'`.
    public var effectivePeriod: SchedulePeriod { period ?? .day }
}

// MARK: - One occurrence

/// `to.atpota.tracker.checkin`: one run of a check-in. Streaks and "done"
/// read these.
///
/// `checkin` is the check-in's `id`, not a URI. `date` is the local civil
/// day and `n` counts the day's occurrences from 1; the record key is
/// `<checkin>-<date>-<n>` (`occurrenceRkey`). `answered` and `skipped` are
/// the URIs of the trackers answered and of those given a real no, both
/// written as `[]` at the start. `entries` are the URIs of the entries
/// written for time, list, dataset and game answers (D-19), and the key
/// is removed when there are none. No `finishedAt` means the run is still
/// going, or was left. The answers themselves are ordinary entry records,
/// and a skip is never an entry.
public struct CheckinOccurrenceValue: LexiconRecord {
    public static let collection = TrackerCollection.checkin

    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var checkin: String? { get { read("checkin") } set { write("checkin", newValue) } }
    public var date: String? { get { read("date") } set { write("date", newValue) } }
    public var n: Int? { get { read("n") } set { write("n", newValue) } }
    public var answered: [String]? { get { read("answered") } set { write("answered", newValue) } }
    public var skipped: [String]? { get { read("skipped") } set { write("skipped", newValue) } }
    public var entries: [String]? { get { read("entries") } set { write("entries", newValue) } }
    public var startedAt: String? { get { read("startedAt") } set { write("startedAt", newValue) } }
    public var finishedAt: String? { get { read("finishedAt") } set { write("finishedAt", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
}
