// Check-ins: the model (docs/ios/port/04-utils-core.md §1.1, §2.1, §3.11;
// vectors §5.2; `src/utils/checkin.js`; decisions D-1, D-2, D-11, D-18,
// D-19). A check-in is a named, ordered run of trackers asked one card at a
// time. Which occurrences a day holds, which one is due, what last night left
// open and what Start does are all worked out here, from three inputs and a
// clock, and never stored. `CheckinQueue` has the cards and `CheckinStreak`
// the streak; Home, the check-in itself and the reminders (`Reminders`,
// `LocalReminderPlanner`) all read this one model.
//
// THE INPUTS. The repo keeps only a check-in's shape (`CheckinDef`: its id,
// name, trackers and schedule). The device keeps its clock times, random
// window and Later (`CheckinDevice`, D-1). A started occurrence is a record,
// rkey `<id>-<YYYY-MM-DD>-<n>` (`OccurrenceRecord`).
//
// RAW READS. Every field is read as the JS reads it: an unknown schedule kind
// is anytime, a count that isn't a whole number is 1, a weekday outside 1…7
// is dropped, a malformed clock time or pause is dropped, and an occurrence
// whose own fields don't place it is placed by its rkey. Text compares by
// code unit (`JSText.utf8Equal`), never by Swift's canonical equivalence.
//
// DAYS. A day is a local civil day, `YYYY-MM-DD` as `entry.date`; a week
// starts on Monday (D-18). Day arithmetic is on the calendar, never in steps
// of 86 400 000 ms, so a 23- or 25-hour day can't shift a date. It is worked
// out without a zone, as the reminder server does
// (`backend/lib/push-schedule.js`); only a zone that once skipped a whole
// civil day (Samoa, 30 December 2011) would answer otherwise. A clock time
// becomes an instant through `JSCalendar.make`, which rolls a time inside a
// DST gap forward and takes the earlier of a repeated one.
//
// THE CLOCK. `now` is always an argument and the zone is `cal`'s (C-31).
// Instants compare as whole epoch milliseconds, as JS times do.

import Foundation

// MARK: - Shapes

/// What an occurrence is at a given moment.
public enum OccurrenceState: String, Sendable, CaseIterable {
    /// Not open yet: before its time, or a later day or week.
    case upcoming
    /// A `times` slot past its time, unanswered.
    case due
    /// A `random` moment that has passed unanswered.
    case waiting
    /// A slot with no clock time, inside its day or week.
    case open
    /// Started (a record) and not finished.
    case inProgress = "in-progress"
    /// Its record has `finishedAt`.
    case done
    /// Its window closed without it finishing.
    case missed
    /// A planned slot of a paused check-in, or one a recorded pause touched.
    case paused

    /// `RANK`: what the hero shows first. An unfinished catch-up is
    /// `CheckinModel.catchUpRank` (3) and nothing to show `noRank` (6); nil
    /// for a state the hero never shows.
    public var rank: Int? {
        switch self {
        case .inProgress: 0
        case .due: 1
        case .waiting: 2
        case .upcoming: 4
        case .open: 5
        case .done, .missed, .paused: nil
        }
    }
}

/// A schedule read as the lexicon says (`normalizeSchedule`).
public struct NormalizedSchedule: Sendable, Hashable {
    public var kind: ScheduleKind
    /// 1…24.
    public var count: Int
    public var period: SchedulePeriod
    /// ISO weekdays (1 = Monday), sorted; empty is every day.
    public var days: [Int]

    public init(kind: ScheduleKind, count: Int = 1, period: SchedulePeriod = .day, days: [Int] = []) {
        self.kind = kind
        self.count = count
        self.period = period
        self.days = days
    }

    /// A count kept per Monday-start week.
    public var isWeekly: Bool { kind == .count && period == .week }
}

/// A random check-in's window on this device, two "HH:MM" times; one that
/// ends at or before it starts runs past midnight. Reads the web's
/// `{ start, end }` as well as `{ from, to }`, and writes `{ from, to }`.
public struct CheckinWindow: Sendable, Hashable, Codable {
    public var from: String?
    public var to: String?

    public init(from: String? = nil, to: String? = nil) {
        self.from = from
        self.to = to
    }

    private enum CodingKeys: String, CodingKey { case from, to, start, end }

    /// A value of another type reads as absent, as the JS guards read it.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func text(_ key: CodingKeys) -> String? { try? c.decodeIfPresent(String.self, forKey: key) }
        from = text(.from) ?? text(.start)
        to = text(.to) ?? text(.end)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(from, forKey: .from)
        try c.encodeIfPresent(to, forKey: .to)
    }
}

/// What this device keeps for one check-in (`state/checkinDevice.js`), never
/// in a record (D-1).
public struct CheckinDevice: Sendable, Hashable, Codable {
    /// "HH:MM" clock times of a `times` check-in.
    public var times: [String]?
    public var window: CheckinWindow?
    /// Remind me on this device.
    public var remind: Bool?

    public init(times: [String]? = nil, window: CheckinWindow? = nil, remind: Bool? = nil) {
        self.times = times
        self.window = window
        self.remind = remind
    }
}

/// A stored occurrence as the JS reads it: a store record `{ uri, rkey,
/// value }`, or a bare value.
public struct OccurrenceRecord: Sendable, Hashable {
    public var uri: String?
    public var rkey: String?
    public var value: JSONObject

    public init(uri: String? = nil, rkey: String? = nil, value: JSONObject) {
        self.uri = uri
        self.rkey = rkey
        self.value = value
    }

    public init(_ ref: OccurrenceRef) {
        self.init(uri: ref.uri, rkey: ref.rkey, value: ref.value)
    }

    /// A value on its own. The JS then reads `uri` and `rkey` off the same
    /// object, so an unplaceable value that carries them is still placed.
    public init(bare value: JSONObject) {
        self.init(uri: value["uri"]?.stringValue, rkey: value["rkey"]?.stringValue, value: value)
    }
}

/// An occurrence record read and placed (`readOccurrence`).
public struct ReadOccurrence: Sendable, Hashable {
    /// The check-in's id.
    public var checkin: String
    /// The day it is about: its answers are dated this.
    public var date: String
    /// 1…99.
    public var n: Int
    public var rkey: String
    /// Tracker URIs answered, and said a real no to.
    public var answered: [String]
    public var skipped: [String]
    /// Entry URIs written for answers that append (D-19).
    public var entries: [String]
    /// Kept only when they parse.
    public var startedAt: String?
    public var finishedAt: String?
    public var finished: Bool
    public var record: OccurrenceRecord

    public init(checkin: String, date: String, n: Int, rkey: String, answered: [String] = [], skipped: [String] = [],
                entries: [String] = [], startedAt: String? = nil, finishedAt: String? = nil, finished: Bool = false,
                record: OccurrenceRecord) {
        self.checkin = checkin
        self.date = date
        self.n = n
        self.rkey = rkey
        self.answered = answered
        self.skipped = skipped
        self.entries = entries
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.finished = finished
        self.record = record
    }
}

/// A planned occurrence, before any record or clock is looked at.
public struct CheckinSlot: Sendable, Hashable {
    /// The check-in's id.
    public var checkin: String
    public var kind: ScheduleKind
    /// 1-based in its day or week.
    public var slot: Int
    /// nil for a weekly slot until it happens: it keys by the day it happened.
    public var date: String?
    public var n: Int?
    public var rkey: String?
    /// Its moment; nil for a count's slot, or a time this device doesn't have.
    public var at: Date?
    public var period: SchedulePeriod
    /// The day, or the week's Monday.
    public var periodStart: String

    public init(checkin: String, kind: ScheduleKind, slot: Int, date: String?, n: Int?, rkey: String?, at: Date?,
                period: SchedulePeriod, periodStart: String) {
        self.checkin = checkin
        self.kind = kind
        self.slot = slot
        self.date = date
        self.n = n
        self.rkey = rkey
        self.at = at
        self.period = period
        self.periodStart = periodStart
    }
}

/// A slot merged with its record and given a state at a moment.
public struct SlotState: Sendable, Hashable {
    /// Filled by a record, it takes the record's date, n and rkey.
    public var slot: CheckinSlot
    public var record: OccurrenceRecord?
    public var occurrence: ReadOccurrence?
    public var finished: Bool
    /// nil only for a record beyond the plan.
    public var opensAt: Date?
    public var closesAt: Date
    /// Beyond the plan: started by hand, or left by a schedule since changed.
    public var extra: Bool
    public var state: OccurrenceState
    /// Still open after its own day ended (last night's leftovers).
    public var catchUp: Bool
    /// 0…5, set by `nextOccurrence` only.
    public var rank: Int?

    public init(slot: CheckinSlot, record: OccurrenceRecord? = nil, occurrence: ReadOccurrence? = nil,
                finished: Bool = false, opensAt: Date?, closesAt: Date, extra: Bool = false, state: OccurrenceState,
                catchUp: Bool = false, rank: Int? = nil) {
        self.slot = slot
        self.record = record
        self.occurrence = occurrence
        self.finished = finished
        self.opensAt = opensAt
        self.closesAt = closesAt
        self.extra = extra
        self.state = state
        self.catchUp = catchUp
        self.rank = rank
    }
}

/// The JS `opts` of the model's calls; each reads only its own.
public struct CheckinOptions: Sendable, Hashable {
    /// The account-wide pause and its recorded stretches (the singleton's
    /// `pausedUntil` and `pauses`).
    public var pausedUntil: String?
    public var pauses: [PauseStretch]?
    /// `catchUpFor`: yesterday's Later list.
    public var later: [String]?
    /// `streak`: sharpens when yesterday closes.
    public var device: CheckinDevice?
    /// `streak`: the moment, when `today` is given as a day.
    public var now: Date?

    public init(pausedUntil: String? = nil, pauses: [PauseStretch]? = nil, later: [String]? = nil,
                device: CheckinDevice? = nil, now: Date? = nil) {
        self.pausedUntil = pausedUntil
        self.pauses = pauses
        self.later = later
        self.device = device
        self.now = now
    }
}

/// Why last night is still open.
public enum CatchUpReason: String, Sendable {
    /// It wasn't finished: resume or start it.
    case unfinished
    /// It was finished with cards put off.
    case later
}

/// Last night's leftovers (spec D1b).
public struct CatchUp: Sendable, Hashable {
    public var occurrence: SlotState
    /// Yesterday: its answers are dated this.
    public var date: String
    public var until: Date
    public var reason: CatchUpReason
    /// The trackers put off, for `.later`.
    public var later: [String]

    public init(occurrence: SlotState, date: String, until: Date, reason: CatchUpReason, later: [String] = []) {
        self.occurrence = occurrence
        self.date = date
        self.until = until
        self.reason = reason
        self.later = later
    }
}

/// What Start does.
public struct StartTarget: Sendable, Hashable {
    public var date: String
    public var n: Int
    public var rkey: String?
    /// The record it resumes.
    public var record: OccurrenceRecord?
    public var resume: Bool

    public init(date: String, n: Int, rkey: String?, record: OccurrenceRecord? = nil, resume: Bool = false) {
        self.date = date
        self.n = n
        self.rkey = rkey
        self.record = record
        self.resume = resume
    }
}

/// How a day's, or a weekly count's week's, slots stand ("2 of 3 today").
public struct SlotProgress: Sendable, Hashable {
    public var period: SchedulePeriod
    /// The day or the week's Monday; nil when `day` isn't a day.
    public var periodStart: String?
    /// Planned slots.
    public var total: Int
    /// Finished occurrences, those beyond the plan included.
    public var done: Int
    public var met: Bool
    public var upcoming: Int
    public var due: Int
    public var waiting: Int
    public var open: Int
    public var inProgress: Int
    public var missed: Int
    public var paused: Int

    public init(period: SchedulePeriod, periodStart: String?, total: Int = 0, done: Int = 0, met: Bool = false,
                upcoming: Int = 0, due: Int = 0, waiting: Int = 0, open: Int = 0, inProgress: Int = 0,
                missed: Int = 0, paused: Int = 0) {
        self.period = period
        self.periodStart = periodStart
        self.total = total
        self.done = done
        self.met = met
        self.upcoming = upcoming
        self.due = due
        self.waiting = waiting
        self.open = open
        self.inProgress = inProgress
        self.missed = missed
        self.paused = paused
    }
}

/// One check-in in hero order.
public struct RankedCheckin: Sendable, Hashable {
    public var checkin: CheckinDef
    public var next: SlotState?
    /// `next`'s rank, or `CheckinModel.noRank`.
    public var rank: Int

    public init(checkin: CheckinDef, next: SlotState?, rank: Int) {
        self.checkin = checkin
        self.next = next
        self.rank = rank
    }
}

/// A check-in's device settings by id: a map, or a function (02's
/// `CheckinDeviceStore`).
public enum CheckinDeviceLookup: Sendable {
    case map([String: CheckinDevice])
    case function(@Sendable (String) -> CheckinDevice?)

    public subscript(id: String) -> CheckinDevice? {
        switch self {
        case .map(let devices): devices[id]
        case .function(let device): device(id)
        }
    }
}

// MARK: - Seeded random moments

/// The generator a random check-in's moments are drawn with. The web app and
/// the reminder server hold copies, so every device draws the same moments
/// for the same window (C-11).
public enum CheckinPRNG {
    /// `seedFor(id, date)`: FNV-1a, 32-bit, over the UTF-16 units of
    /// `"\(id)|\(date)"`.
    public static func seed(id: String, date: String) -> UInt32 {
        var h: UInt32 = 0x811c_9dc5
        for unit in "\(id)|\(date)".utf16 {
            h ^= UInt32(unit)
            h = h &* 0x0100_0193
        }
        return h
    }

    /// `lcg(seed)`: the Numerical Recipes constants; numbers in 0..<1.
    public struct LCG: Sendable {
        private var state: UInt32

        public init(seed: UInt32) { state = seed }

        public mutating func next() -> Double {
            state = state &* 1_664_525 &+ 1_013_904_223
            return Double(state) / 4_294_967_296
        }
    }
}

// MARK: - The model

/// `checkin.js` in one zone.
public struct CheckinModel: Sendable {
    public let cal: JSCalendar

    public init(cal: JSCalendar) {
        self.cal = cal
    }

    /// `SCHEDULE_KINDS`, in the web's order.
    public static let scheduleKinds: [ScheduleKind] = [.anytime, .times, .random, .count]
    /// A `times` check-in not finished by the end of its day stays open until
    /// this time the next day, or until its next occurrence opens if sooner.
    public static let catchUpUntil = "12:00"
    /// A started `times` slot closes when the next one opens, but never
    /// sooner than this long after it was started.
    public static let startedGraceMinutes = 60
    /// Six cards is "About 2 minutes".
    public static let secondsPerCard = 20
    /// The lexicon's limits: a schedule's count, and an occurrence's n.
    public static let maxCount = 24
    public static let maxN = 99
    /// The window a random check-in draws in when the device has none.
    public static let defaultRandomWindow = CheckinWindow(from: "10:00", to: "20:00")
    /// The device's settings by the names they go by. None may reach the
    /// public check-ins record (D-1).
    public static let deviceOnlyKeys = ["times", "window", "remind", "reminders", "later"]
    /// `RANK.catchUp`: last night's unfinished check-in, after a waiting
    /// moment and before the next upcoming one.
    public static let catchUpRank = 3
    /// `RANK.none`: nothing to show.
    public static let noRank = 6

    // MARK: Days and clock times

    /// The local day of a moment.
    public func dayKey(_ d: Date) -> String { cal.dayKey(d) }

    /// A real `YYYY-MM-DD` day (`2026-02-30` is not one).
    public func isDay(_ s: String?) -> Bool { Self.number(ofDay: s) != nil }

    /// A day's first local instant (00:00, or 01:00 where DST skips midnight).
    public func parseDay(_ day: String) -> Date? { Self.number(ofDay: day).map(midnight) }
    public func parseDay(_ d: Date) -> Date { cal.startOfDay(d) }

    /// The day `n` days on (negative: before), `n` cut to a whole number; nil
    /// when `day` isn't a day or `n` isn't finite.
    public func addDays(_ day: String, _ n: Double) -> String? {
        guard let from = Self.number(ofDay: day), n.isFinite, abs(n) <= 1e8 else { return nil }
        return Self.text(ofDay: from + Int(n))
    }
    public func addDays(_ d: Date, _ n: Double) -> String? { addDays(dayKey(d), n) }

    /// 1 = Monday … 7 = Sunday.
    public func isoWeekday(_ day: String) -> Int? { Self.number(ofDay: day).map(Self.weekday) }

    /// The Monday that starts the week holding `day` (D-18).
    public func weekStart(_ day: String) -> String? {
        Self.number(ofDay: day).map { Self.text(ofDay: Self.monday(of: $0)) }
    }

    /// The seven days of the week holding `day`, Monday first; empty when it
    /// isn't a day.
    public func weekDays(_ day: String) -> [String] {
        guard let n = Self.number(ofDay: day) else { return [] }
        let monday = Self.monday(of: n)
        return (0 ..< 7).map { Self.text(ofDay: monday + $0) }
    }

    /// Minutes after midnight for "HH:MM" or "H:MM", trimmed: 0…1439, and
    /// "24:00" as 1440. Not `DurationText.parseClock`, which reads a
    /// stopwatch's time (C-141).
    public static func parseClock(_ s: String?) -> Int? {
        guard let s else { return nil }
        let t = Array(JSText.trim(s).utf8)
        if t.elementsEqual("24:00".utf8) { return 1440 }
        guard t.count == 4 || t.count == 5, t[t.count - 3] == UInt8(ascii: ":"),
              let hour = JSEpoch.number(t, 0, t.count - 3), let minute = JSEpoch.number(t, t.count - 2, 2),
              hour < 24, minute < 60 else { return nil }
        return hour * 60 + minute
    }

    /// The local moment of a clock time on a day; nil when either isn't one.
    /// "24:00" is the next midnight, and a time DST skips lands just after
    /// the gap (02:30 on a spring-forward night is 03:30).
    public func atClock(_ day: String, _ clock: String) -> Date? {
        Self.parseClock(clock).flatMap { atClock(day, minutes: Double($0)) }
    }

    /// The same for minutes after midnight; 1440 and beyond roll into the
    /// next day. nil for a negative or non-finite number.
    public func atClock(_ day: String, minutes: Double) -> Date? {
        guard let n = Self.number(ofDay: day), minutes.isFinite, minutes >= 0, minutes < 1e11 else { return nil }
        return moment(n, Int(minutes))
    }

    /// "20:30", 24-hour and local.
    public func hhmm(_ d: Date?) -> String? {
        guard let d else { return nil }
        let p = cal.parts(of: d)
        return "\(JSEpoch.pad2(p.hour)):\(JSEpoch.pad2(p.minute))"
    }

    // MARK: Schedules

    /// A shallow copy without `deviceOnlyKeys`; anything but an object reads
    /// as empty.
    public static func withoutDeviceFields(_ obj: JSONValue?) -> JSONObject {
        guard var out = obj?.objectValue else { return [:] }
        for key in deviceOnlyKeys { out.removeValue(forKey: key) }
        return out
    }

    public static func normalizeSchedule(_ s: CheckinSchedule?) -> NormalizedSchedule {
        NormalizedSchedule(kind: s?.effectiveKind ?? .anytime, count: clampCount(s?.raw["count"]),
                           period: s?.effectivePeriod ?? .day,
                           days: Set((s?.days ?? []).filter { (1 ... 7).contains($0) }).sorted())
    }

    /// Does it run on this day? Only `times` and `random` have weekdays; the
    /// other kinds run every day.
    public func runsOn(_ c: CheckinDef, _ day: String) -> Bool {
        guard let n = Self.number(ofDay: day) else { return false }
        return Self.runs(Self.normalizeSchedule(c.schedule), n)
    }

    /// Paused at `now`: this check-in is, or the whole account until
    /// `pausedUntil`. Without a `now` only `c.paused` counts. An instance
    /// method where 04 §3.11 has a static one: a datetime with no offset is
    /// read in `cal`'s zone, as `Date.parse` does.
    public func isPaused(_ c: CheckinDef?, now: Date?, pausedUntil: String?) -> Bool {
        if c?.paused == true { return true }
        guard let now, let until = JSDate.parseMs(pausedUntil, cal: cal) else { return false }
        return until > Double(JSEpoch.ms(now))
    }

    /// A random check-in's moments on a day, as ascending minutes after its
    /// midnight (past 1440 for a window that runs past midnight). The window
    /// is cut into `count` equal parts and one moment drawn in the middle 80%
    /// of each, so they never bunch up; seeded by the id and the day alone.
    public static func randomMinutes(id: String, date: String, count: Int?, window: CheckinWindow?) -> [Int] {
        let n = min(maxCount, max(1, count ?? 1))
        let (start, end) = windowMinutes(window)
        var draw = CheckinPRNG.LCG(seed: CheckinPRNG.seed(id: id, date: date))
        _ = draw.next()   // warm up: an LCG's first step still tracks its seed
        let width = Double(end - start) / Double(n)
        return (0 ..< n).map { i in
            Int((Double(start) + width * (Double(i) + 0.1 + 0.8 * draw.next())).rounded(.down))
        }
    }

    // MARK: Occurrence records

    /// An occurrence rkey's parts, or nil. Read from the end: an id may hold
    /// "-", even digits that look like a date. No leading zero on n and no
    /// impossible day.
    public static func parseOccurrenceRkey(_ rkey: String?) -> (id: String, date: String, n: Int)? {
        guard let rkey else { return nil }
        let b = Array(rkey.utf8)
        guard let dash = b.lastIndex(of: UInt8(ascii: "-")), dash >= 12 else { return nil }
        let tail = b[(dash + 1)...]
        guard tail.count == 1 || tail.count == 2, tail.first != UInt8(ascii: "0"),
              let n = JSEpoch.number(b, dash + 1, tail.count), b[dash - 11] == UInt8(ascii: "-") else { return nil }
        let id = String(decoding: b[..<(dash - 11)], as: UTF8.self)
        let date = String(decoding: b[(dash - 10) ..< dash], as: UTF8.self)
        guard isValidCheckinId(id), isRealDay(date) else { return nil }
        return (id, date, n)
    }

    /// A stored occurrence read and placed, or nil when it can't be. Its
    /// value's fields win together; the rkey (or the URI's last segment) is
    /// the fallback when any of them is missing or invalid.
    public func readOccurrence(_ r: OccurrenceRecord?) -> ReadOccurrence? {
        guard let r else { return nil }
        let v = CheckinOccurrenceValue(raw: r.value)
        let id: String
        let date: String
        let n: Int
        if let c = v.checkin, let d = v.date, let k = v.n, isValidCheckinId(c), isRealDay(d),
           (1 ... Self.maxN).contains(k) {
            (id, date, n) = (c, d, k)
        } else if let p = Self.parseOccurrenceRkey(r.rkey) ?? Self.parseOccurrenceRkey(r.uri.map(Self.lastSegment)) {
            (id, date, n) = p
        } else {
            return nil
        }
        func time(_ s: String?) -> String? { JSDate.parseMs(s, cal: cal) == nil ? nil : s }
        let finishedAt = time(v.finishedAt)
        return ReadOccurrence(checkin: id, date: date, n: n, rkey: "\(id)-\(date)-\(n)",
                              answered: Self.unique(v.answered ?? []), skipped: Self.unique(v.skipped ?? []),
                              entries: Self.unique(v.entries ?? []), startedAt: time(v.startedAt),
                              finishedAt: finishedAt, finished: finishedAt != nil, record: r)
    }

    /// The n of a new occurrence that day: one past the day's highest; nil
    /// past 99.
    public func nextOccurrenceN(_ records: [OccurrenceRecord], checkinId: String, date: String) -> Int? {
        guard isDay(date) else { return nil }
        return Self.nextN(occurrences(in: records, of: checkinId), date)
    }

    // MARK: Planned occurrences

    /// The planned occurrences of one local day: `times` one per device time
    /// (the earliest `count`, a missing one with no moment), `random` `count`
    /// seeded moments, `count` that many unscheduled slots for the day or the
    /// week holding it, `anytime` none (it is started by hand, `startTarget`).
    public func occurrencesFor(_ c: CheckinDef, device: CheckinDevice?, day: String) -> [CheckinSlot] {
        guard let id = c.id, isValidCheckinId(id), let n = Self.number(ofDay: day) else { return [] }
        return plan(id, Self.normalizeSchedule(c.schedule), device, n)
    }

    /// The occurrences of one local day (a weekly count's whole week), merged
    /// with its records and given a state at `now`. Records beyond the plan
    /// come last. A `times` slot closes when the day's next timed one opens,
    /// the last one with the catch-up; a started one never closes sooner than
    /// `startedGraceMinutes` after it was started, and never after the day's.
    public func occurrenceStates(_ c: CheckinDef, device: CheckinDevice?, records: [OccurrenceRecord], day: String,
                                 now: Date, opts: CheckinOptions = .init()) -> [SlotState] {
        guard let id = c.id, isValidCheckinId(id), let n = Self.number(ofDay: day) else { return [] }
        return states(c, id, device, occurrences(in: records, of: id), n, now, opts)
    }

    /// Last night's leftovers of a `times` check-in (spec D1b): yesterday's
    /// occurrence that wasn't finished, one started first and then the latest;
    /// else yesterday's finished one with the cards put off (`opts.later`).
    /// Both until yesterday closes.
    public func catchUpFor(_ c: CheckinDef, device: CheckinDevice?, records: [OccurrenceRecord], now: Date,
                           opts: CheckinOptions = .init()) -> CatchUp? {
        let since = Self.number(ofDay: dayKey(now)).map { Self.text(ofDay: Self.monday(of: $0 - 1)) }
        return catchUp(c, c.id, device, c.id.map { occurrences(in: records, of: $0, since: since) } ?? [], now, opts)
    }

    /// The occurrence a check-in's hero is about, or nil. In order: the one in
    /// progress, a due one, a waiting random moment, last night's unfinished
    /// catch-up, the next upcoming one (today, else in the next 14 days), then
    /// an open slot. A random window past midnight keeps last night's late
    /// moments in the running until it ends. Paused, or anytime: only one in
    /// progress.
    public func nextOccurrence(_ c: CheckinDef, device: CheckinDevice?, records: [OccurrenceRecord], now: Date,
                               opts: CheckinOptions = .init()) -> SlotState? {
        guard let id = c.id, isValidCheckinId(id), let today = Self.number(ofDay: dayKey(now)) else { return nil }
        // Only records from yesterday's week on can matter: last night, this
        // week's count, the days ahead.
        let recent = occurrences(in: records, of: id, since: Self.text(ofDay: Self.monday(of: today - 1)))
        var found: [SlotState] = []
        func add(_ s: SlotState, _ rank: Int?) {
            guard let rank else { return }
            var ranked = s
            ranked.rank = rank
            found.append(ranked)
        }
        if let last = catchUp(c, id, device, recent, now, opts), last.reason == .unfinished {
            add(last.occurrence, Self.catchUpRank)
        }
        if Self.normalizeSchedule(c.schedule).kind == .random {
            for s in states(c, id, device, recent, today - 1, now, opts) where s.state == .waiting || s.state == .inProgress {
                add(s, s.state.rank)
            }
        }
        for s in states(c, id, device, recent, today, now, opts) { add(s, s.state.rank) }
        if !found.isEmpty {
            return found.stableSorted { a, b in
                (a.rank ?? 0, Self.timeKey(a), a.slot.slot) < (b.rank ?? 0, Self.timeKey(b), b.slot.slot)
            }[0]
        }
        if isPaused(c, now: now, pausedUntil: opts.pausedUntil) { return nil }
        for ahead in 1 ... 14 {
            if var up = states(c, id, device, recent, today + ahead, now, opts).first(where: { $0.state == .upcoming }) {
                up.rank = OccurrenceState.upcoming.rank
                return up
            }
        }
        return nil
    }

    /// Several check-ins in hero order: by rank, then time, then the user's
    /// own order. One without a valid id is left out.
    public func rankCheckins(_ list: [CheckinDef], devices: CheckinDeviceLookup?, records: [OccurrenceRecord],
                             now: Date, opts: CheckinOptions = .init()) -> [RankedCheckin] {
        list.compactMap { c -> RankedCheckin? in
            guard let id = c.id, isValidCheckinId(id) else { return nil }
            let next = nextOccurrence(c, device: devices?[id], records: records, now: now, opts: opts)
            return RankedCheckin(checkin: c, next: next, rank: next?.rank ?? Self.noRank)
        }
        .stableSorted { a, b in (a.rank, Self.timeKey(a.next)) < (b.rank, Self.timeKey(b.next)) }
    }

    /// The same for the check-ins record, whose `pausedUntil` and `pauses`
    /// apply unless `opts` gives them.
    public func rankCheckins(_ singleton: CheckinsValue, devices: CheckinDeviceLookup?, records: [OccurrenceRecord],
                             now: Date, opts: CheckinOptions = .init()) -> [RankedCheckin] {
        var o = opts
        o.pausedUntil = opts.pausedUntil ?? singleton.pausedUntil
        o.pauses = opts.pauses ?? singleton.pauses
        return rankCheckins(singleton.checkins ?? [], devices: devices, records: records, now: now, opts: o)
    }

    /// The check-in that gets the hero: the first ranked with something to show.
    public func soonestCheckin(_ list: [CheckinDef], devices: CheckinDeviceLookup?, records: [OccurrenceRecord],
                               now: Date, opts: CheckinOptions = .init()) -> RankedCheckin? {
        rankCheckins(list, devices: devices, records: records, now: now, opts: opts).first { $0.next != nil }
    }

    public func soonestCheckin(_ singleton: CheckinsValue, devices: CheckinDeviceLookup?, records: [OccurrenceRecord],
                               now: Date, opts: CheckinOptions = .init()) -> RankedCheckin? {
        rankCheckins(singleton, devices: devices, records: records, now: now, opts: opts).first { $0.next != nil }
    }

    /// What Start does: resume the one in progress, start the next one (a due,
    /// waiting or open slot, last night's, or today's upcoming one early), or
    /// for `anytime` and `count` start one more today. nil when paused with
    /// nothing to resume, or with nothing left today.
    public func startTarget(_ c: CheckinDef, device: CheckinDevice?, records: [OccurrenceRecord], now: Date,
                            opts: CheckinOptions = .init()) -> StartTarget? {
        guard let id = c.id, isValidCheckinId(id) else { return nil }
        let today = dayKey(now)
        let next = nextOccurrence(c, device: device, records: records, now: now, opts: opts)
        if let next, let date = next.slot.date, let n = next.slot.n {
            if let record = next.record {
                return StartTarget(date: date, n: n, rkey: next.slot.rkey, record: record, resume: true)
            }
            if next.state != .upcoming || date == today {
                return StartTarget(date: date, n: n, rkey: next.slot.rkey)
            }
        }
        if isPaused(c, now: now, pausedUntil: opts.pausedUntil) { return nil }
        let kind = Self.normalizeSchedule(c.schedule).kind
        guard kind == .anytime || kind == .count,
              let n = nextOccurrenceN(records, checkinId: id, date: today) else { return nil }
        return StartTarget(date: today, n: n, rkey: occurrenceRkey(checkinId: id, date: today, n: n))
    }

    /// How a day's (a weekly count's week's) slots stand at `now`.
    public func slotProgress(_ c: CheckinDef, device: CheckinDevice?, records: [OccurrenceRecord], day: String,
                             now: Date, opts: CheckinOptions = .init()) -> SlotProgress {
        let weekly = Self.normalizeSchedule(c.schedule).isWeekly
        let all = occurrenceStates(c, device: device, records: records, day: day, now: now, opts: opts)
        func count(_ state: OccurrenceState) -> Int { all.count { $0.state == state } }
        let total = all.count { !$0.extra }
        let done = count(.done)
        return SlotProgress(period: weekly ? .week : .day, periodStart: weekly ? weekStart(day) : isDay(day) ? day : nil,
                            total: total, done: done, met: total > 0 && done >= total, upcoming: count(.upcoming),
                            due: count(.due), waiting: count(.waiting), open: count(.open),
                            inProgress: count(.inProgress), missed: count(.missed), paused: count(.paused))
    }
}

// MARK: - Internals

/// A stretch of paused time in epoch ms, `end` infinite while it lasts.
struct PauseSpan: Sendable, Hashable {
    var start: Double
    var end: Double

    /// Does any span touch [a, b)? Never when `a` is unknown.
    static func overlap(_ spans: [PauseSpan], _ a: Int?, _ b: Int) -> Bool {
        guard let a else { return false }
        return spans.contains { $0.start < Double(b) && $0.end > Double(a) }
    }

    /// The same stretches in order, those that meet made one: what `touch` reads.
    static func joined(_ spans: [PauseSpan]) -> [PauseSpan] {
        var out: [PauseSpan] = []
        for span in spans.sorted(by: { $0.start < $1.start }) {
            if let last = out.indices.last, span.start <= out[last].end {
                out[last].end = max(out[last].end, span.end)
            } else {
                out.append(span)
            }
        }
        return out
    }

    /// `overlap` over `joined` stretches, by halves: a streak asks once a day
    /// of a history that may hold thousands of them.
    static func touch(_ joined: [PauseSpan], _ a: Int, _ b: Int) -> Bool {
        var (low, high) = (0, joined.count)
        while low < high {
            let middle = (low + high) / 2
            if joined[middle].start < Double(b) { low = middle + 1 } else { high = middle }
        }
        return low > 0 && joined[low - 1].end > Double(a)
    }
}

extension CheckinModel {
    // A civil day as days since 1970-01-01: the arithmetic `addDays`,
    // `isoWeekday` and `weekStart` do on day keys.

    static func number(ofDay s: String?) -> Int? {
        guard let s, isRealDay(s), let d = JSEpoch.isoDay(s) else { return nil }
        return JSEpoch.daysFromCivil(year: d.year, month: d.month, day: d.day)
    }

    static func text(ofDay n: Int) -> String {
        let d = JSEpoch.civil(fromDays: n)
        return "\(d.year)-\(JSEpoch.pad2(d.month))-\(JSEpoch.pad2(d.day))"
    }

    /// ISO weekday, 1 = Monday.
    static func weekday(_ n: Int) -> Int { (JSEpoch.weekday0(days: n) + 6) % 7 + 1 }

    static func monday(of n: Int) -> Int { n + 1 - weekday(n) }

    /// `new Date(y, m, d)`.
    func midnight(_ n: Int) -> Date { moment(n, 0) }

    /// `new Date(y, m, d, 0, minutes)`.
    func moment(_ n: Int, _ minutes: Int) -> Date {
        let d = JSEpoch.civil(fromDays: n)
        return cal.make(d.year, d.month - 1, d.day, 0, minutes)
    }

    /// Distinct non-empty strings, in order, compared by code unit
    /// (`[...new Set(list.filter(Boolean))]`).
    static func unique(_ list: [String]) -> [String] {
        var seen = Set<CodeUnits>()
        return list.filter { !$0.isEmpty && seen.insert(CodeUnits($0)).inserted }
    }

    /// A whole number clamped to 1…24; 1 for anything else.
    private static func clampCount(_ v: JSONValue?) -> Int {
        switch v {
        case .int(let i)?: min(maxCount, max(1, i))
        case .double(let d)? where d.isFinite && d == d.rounded(.towardZero): d >= Double(maxCount) ? maxCount : max(1, Int(max(d, 1)))
        default: 1
        }
    }

    static func runs(_ s: NormalizedSchedule, _ day: Int) -> Bool {
        guard s.kind == .times || s.kind == .random else { return true }
        return s.days.isEmpty || s.days.contains(weekday(day))
    }

    /// Recorded pauses as spans; one with no `end` (absent or null) is still
    /// on. Malformed and empty ones are dropped.
    func pauseSpans(_ list: [PauseStretch]?) -> [PauseSpan] {
        (list ?? []).compactMap { p in
            guard let start = JSDate.parseMs(p.start, cal: cal) else { return nil }
            let end: Double
            switch p.raw["end"] {
            case nil, .null?: end = .infinity
            case .string(let s)?:
                guard let parsed = JSDate.parseMs(s, cal: cal) else { return nil }
                end = parsed
            default: return nil
            }
            return end > start ? PauseSpan(start: start, end: end) : nil
        }
    }

    /// The device's clock times as minutes: distinct, sorted, "24:00" and
    /// malformed ones dropped.
    private static func deviceTimes(_ device: CheckinDevice?) -> [Int] {
        Set((device?.times ?? []).compactMap(parseClock).filter { $0 < 1440 }).sorted()
    }

    /// The random window in minutes; `end` runs past 1440 for one that runs
    /// past midnight, whose late moments stay on the day it opened. Missing or
    /// malformed is `defaultRandomWindow`.
    private static func windowMinutes(_ window: CheckinWindow?) -> (start: Int, end: Int) {
        var start = 600
        var end = 1200
        if let s = parseClock(window?.from), let e = parseClock(window?.to), s != e, s < 1440 { (start, end) = (s, e) }
        return (start, end <= start ? end + 1440 : end)
    }

    /// `rkeyOfUri`: what follows a URI's last slash.
    static func lastSegment(_ uri: String) -> String {
        uri.utf8.lastIndex(of: UInt8(ascii: "/")).map { String(uri[uri.utf8.index(after: $0)...]) } ?? uri
    }

    /// One check-in's readable occurrences, oldest first (date, then n); from
    /// the day `since` on when it is given.
    func occurrences(in records: [OccurrenceRecord], of id: String, since: String? = nil) -> [ReadOccurrence] {
        guard isValidCheckinId(id) else { return [] }
        // A cheap look before the full read: the store holds every check-in's
        // occurrences for years.
        let prefix = "\(id)-".utf8
        return records.filter { r in
            let key = (r.rkey ?? r.uri.map(Self.lastSegment) ?? "").utf8, keyed = key.starts(with: prefix)
            // An older one needs no full read. Its key says the same day, so
            // neither way of placing it could make it a later one.
            if let since, keyed, let day = r.value["date"]?.stringValue, day.utf8.count == 10, Analytics.precedes(day, since),
               key.dropFirst(prefix.count).starts(with: day.utf8) { return false }
            if keyed { return true }
            return r.value["checkin"]?.stringValue.map { JSText.utf8Equal($0, id) } ?? false
        }
        .compactMap(readOccurrence)
        .filter { o in o.checkin == id && since.map { o.date >= $0 } ?? true }
        .stableSorted { a, b in (a.date, a.n) < (b.date, b.n) }
    }

    private static func nextN(_ mine: [ReadOccurrence], _ date: String) -> Int? {
        let top = mine.lazy.filter { $0.date == date }.map(\.n).max() ?? 0
        return top < maxN ? top + 1 : nil
    }

    private static func slot(_ id: String, _ kind: ScheduleKind, _ slot: Int, date: String?, n: Int?, at: Date? = nil,
                             period: SchedulePeriod, periodStart: String) -> CheckinSlot {
        CheckinSlot(checkin: id, kind: kind, slot: slot, date: date, n: n,
                    rkey: occurrenceRkey(checkinId: id, date: date, n: n), at: at, period: period, periodStart: periodStart)
    }

    /// The instants of a `times` or `random` day, in order. Sorted again after
    /// becoming instants: a time inside a DST gap moves forward an hour and
    /// may pass the next one, and slot n follows real time.
    private func instants(_ id: String, _ s: NormalizedSchedule, _ device: CheckinDevice?, _ day: Int) -> [Date] {
        guard Self.runs(s, day) else { return [] }
        let minutes = switch s.kind {
        case .times: Array(Self.deviceTimes(device).prefix(s.count))
        case .random: Self.randomMinutes(id: id, date: Self.text(ofDay: day), count: s.count, window: device?.window)
        case .anytime, .count: [Int]()
        }
        return minutes.map { moment(day, $0) }.sorted()
    }

    private func plan(_ id: String, _ s: NormalizedSchedule, _ device: CheckinDevice?, _ day: Int) -> [CheckinSlot] {
        let date = Self.text(ofDay: day)
        switch s.kind {
        case .anytime:
            return []
        case .count:
            let monday = Self.text(ofDay: Self.monday(of: day))
            return (1 ... s.count).map { k in
                s.isWeekly ? Self.slot(id, s.kind, k, date: nil, n: nil, period: .week, periodStart: monday)
                    : Self.slot(id, s.kind, k, date: date, n: k, period: .day, periodStart: date)
            }
        case .times, .random:
            guard Self.runs(s, day) else { return [] }
            let ats = instants(id, s, device, day)
            return (1 ... s.count).map { k in
                Self.slot(id, s.kind, k, date: date, n: k, at: k <= ats.count ? ats[k - 1] : nil, period: .day,
                          periodStart: date)
            }
        }
    }

    /// When a day's occurrences stop being open: `times` with the catch-up
    /// (`catchUpUntil` the next day, or that day's first timed slot if sooner,
    /// never before the day ends); `random` at the end of the day, or of a
    /// window that runs past it; a weekly count with its week; else with the
    /// day.
    func close(_ id: String, _ s: NormalizedSchedule, _ device: CheckinDevice?, _ day: Int) -> Date {
        let endOfDay = midnight(day + 1)
        switch s.kind {
        case .times:
            var close = moment(day + 1, 720)
            if let first = instants(id, s, device, day + 1).first { close = min(close, first) }
            return max(close, endOfDay)
        case .random:
            return max(endOfDay, moment(day, Self.windowMinutes(device?.window).end))
        case .count where s.isWeekly:
            return midnight(Self.monday(of: day) + 7)
        case .count, .anytime:
            return endOfDay
        }
    }

    private func states(_ c: CheckinDef, _ id: String, _ device: CheckinDevice?, _ mine: [ReadOccurrence], _ day: Int,
                        _ now: Date, _ opts: CheckinOptions) -> [SlotState] {
        let s = Self.normalizeSchedule(c.schedule)
        let date = Self.text(ofDay: day)
        let t = JSEpoch.ms(now)
        let paused = isPaused(c, now: now, pausedUntil: opts.pausedUntil)
        let spans = pauseSpans(c.pauses) + pauseSpans(opts.pauses)
        let plan = plan(id, s, device, day)
        let dayClose = close(id, s, device, day)
        let nextDay = JSEpoch.ms(midnight(day + 1))

        func state(_ slot: CheckinSlot, _ o: ReadOccurrence?, _ opensAt: Date?, _ closesAt: Date) -> OccurrenceState {
            let closes = JSEpoch.ms(closesAt)
            if let o { return o.finished ? .done : t < closes ? .inProgress : .missed }
            if paused { return .paused }
            let opens = opensAt.map(JSEpoch.ms)
            if let opens, t < opens { return .upcoming }
            // Closed unanswered: a pause that touched its window explains it.
            if t >= closes { return PauseSpan.overlap(spans, opens, closes) ? .paused : .missed }
            if slot.at == nil { return .open }
            return s.kind == .random ? .waiting : .due
        }
        func item(_ slot: CheckinSlot, _ o: ReadOccurrence?, opensAt: Date?, closesAt: Date, extra: Bool) -> SlotState {
            var filled = slot
            if let o { (filled.date, filled.n, filled.rkey) = (o.date, o.n, o.rkey) }
            let now = state(slot, o, opensAt, closesAt)
            return SlotState(slot: filled, record: o?.record, occurrence: o, finished: o?.finished ?? false,
                             opensAt: opensAt, closesAt: closesAt, extra: extra, state: now,
                             catchUp: s.kind == .times && (now == .due || now == .inProgress) && t >= nextDay)
        }

        var out: [SlotState] = []
        switch s.kind {
        case .count, .anytime:
            // Unscheduled: records fill the slots in the order they happened.
            let first = s.isWeekly ? Self.monday(of: day) : day
            let days = (0 ..< (s.isWeekly ? 7 : 1)).map { Self.text(ofDay: first + $0) }
            let inPeriod = mine.filter { days.contains($0.date) }
            var free = Self.nextN(mine, date)
            for (i, planned) in plan.enumerated() {
                let o = i < inPeriod.count ? inPeriod[i] : nil
                var slot = planned
                if o == nil, !s.isWeekly {
                    slot.n = free
                    slot.rkey = occurrenceRkey(checkinId: id, date: date, n: free)
                    free = free.flatMap { $0 < Self.maxN ? $0 + 1 : nil }
                }
                out.append(item(slot, o, opensAt: midnight(first), closesAt: dayClose, extra: false))
            }
            for o in inPeriod.dropFirst(plan.count) {
                let slot = Self.slot(id, s.kind, out.count + 1, date: o.date, n: o.n, period: s.isWeekly ? .week : .day,
                                     periodStart: days[0])
                out.append(item(slot, o, opensAt: nil, closesAt: dayClose, extra: true))
            }
        case .times, .random:
            // Slot n is record n.
            let today = mine.filter { $0.date == date }
            for (i, slot) in plan.enumerated() {
                let o = today.first { $0.n == slot.n }
                let nextTimed = plan[(i + 1)...].lazy.compactMap(\.at).first
                var closes = slot.at == nil ? dayClose : nextTimed ?? dayClose
                if let o, !o.finished { closes = startedClose(o, s, closes, dayClose) }
                out.append(item(slot, o, opensAt: slot.at ?? midnight(day), closesAt: closes, extra: false))
            }
            for o in today where !plan.contains(where: { $0.n == o.n }) {
                let slot = Self.slot(id, s.kind, o.n, date: date, n: o.n, period: .day, periodStart: date)
                out.append(item(slot, o, opensAt: nil, closesAt: dayClose, extra: true))
            }
        }
        return out
    }

    /// A started occurrence's close: a `times` slot's own, or
    /// `startedGraceMinutes` after it was started if later, never past the
    /// day's; a random one's is the day's.
    private func startedClose(_ o: ReadOccurrence, _ s: NormalizedSchedule, _ natural: Date, _ dayClose: Date) -> Date {
        guard s.kind == .times else { return dayClose }
        guard let began = JSDate.parseMs(o.startedAt, cal: cal) else { return natural }
        return min(dayClose, max(natural, JSEpoch.date(ms: Int(began) + Self.startedGraceMinutes * 60_000)))
    }

    private func catchUp(_ c: CheckinDef, _ id: String?, _ device: CheckinDevice?, _ mine: [ReadOccurrence],
                         _ now: Date, _ opts: CheckinOptions) -> CatchUp? {
        let s = Self.normalizeSchedule(c.schedule)
        guard s.kind == .times, let id, isValidCheckinId(id), let today = Self.number(ofDay: dayKey(now)) else { return nil }
        let date = Self.text(ofDay: today - 1)
        let all = states(c, id, device, mine, today - 1, now, opts)
        let open = all.filter(\.catchUp).stableSorted { a, b in
            (a.state == .inProgress ? 0 : 1, -a.slot.slot) < (b.state == .inProgress ? 0 : 1, -b.slot.slot)
        }
        if let first = open.first {
            return CatchUp(occurrence: first, date: date, until: first.closesAt, reason: .unfinished)
        }
        let put = Self.unique(opts.later ?? [])
        let until = close(id, s, device, today - 1)
        guard !put.isEmpty, let done = all.last(where: { $0.state == .done }), JSEpoch.ms(now) < JSEpoch.ms(until)
        else { return nil }
        return CatchUp(occurrence: done, date: date, until: until, reason: .later, later: put)
    }

    /// The moment a hero sorts by: its time, else when it opens or closes.
    private static func timeKey(_ s: SlotState?) -> Double {
        guard let s else { return .infinity }
        return Double(JSEpoch.ms(s.slot.at ?? s.opensAt ?? s.closesAt))
    }
}
