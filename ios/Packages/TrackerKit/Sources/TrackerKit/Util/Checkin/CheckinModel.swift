import Foundation

// utils/checkin.js (04 §1.1, §2.1): the check-in model. A check-in is a
// named, ordered run of trackers asked one card at a time. Everything here
// is derived from three inputs and `now`, which is always an argument:
//
//   the record half   the `checkins` singleton keeps only a check-in's SHAPE
//                     (`CheckinDef`: id, name, trackers, the schedule's kind,
//                     count, period and days, paused, pauses), and each
//                     occurrence that was started is a `checkin` record
//                     (`OccurrenceRecord`), keyed `<id>-<YYYY-MM-DD>-<n>`;
//   the device half   the clock times, the random window and Later stay on
//                     the device and never reach a record (D-1, D-2):
//                     `CheckinDevice`, `CheckinWindow`, `CheckinOptions.later`.
//
// The two halves are separate types, and `withoutDeviceFields` is what takes
// the device half off anything on its way to the public record.
//
// Days are local civil days (`YYYY-MM-DD`), as an entry's `date` is. Day
// arithmetic goes through the JS Date constructor's own overflow (local
// noon, `JSCalendar`), never 86 400 second steps, so a 23 or 25 hour day
// cannot shift a date. Weeks start on Monday (D-18).
//
// The queue is `CheckinQueue.swift` and the streak `CheckinStreak.swift`.
//
// Where this is narrower than the JS, on purpose:
// - a timestamp (`startedAt`, `finishedAt`, a pause's `start` and `end`,
//   `pausedUntil`) is what `JSDate.parse` reads, which is narrower than V8's
//   `Date.parse` (01 §3.6); one with no offset is local time in `cal`'s
//   zone, as in the JS;
// - `pausedUntil` is a string. The JS also takes a Date: pass
//   `ISOTime.string(date)`;
// - the JS takes a day key or a Date wherever it takes a day; here a day is
//   a key (`dayKey(now)` gives a Date's), except where an overload says so;
// - a list of records holds records. A JS list can hold anything else too
//   (`null`, `42`), which the JS passes over;
// - a device's `times` are strings: read from JSON, anything else in the
//   list is left out, as the JS leaves it out when it parses them.
//
// And where the JS itself breaks down, this returns nothing instead:
// - a day key is four digits of year. The JS writes a year before 1000
//   unpadded and a year past 9999 with five digits, and then reads its own
//   key back as no day. So for the first week of the year 1000 `weekDays`
//   is empty here (seven nulls there), and `occurrenceStates` is empty for
//   a day whose close cannot be worked out (the JS carries a null
//   `closesAt`, or throws a TypeError: 31 December 9999);
// - a zone that left a day out whole (Pacific/Apia has no 30 December
//   2011): the JS's `addDays(day, -1)` from the day after answers that same
//   day, so the walks of `streak` never end there. Here they stop.

// MARK: - The device half (D-1)

/// The window a `random` check-in draws its moments in on this device:
/// two `HH:MM` clocks. `to` before `from` is a window past midnight.
///
/// Read from JSON it takes both spellings, the device store's
/// `{ from, to }` and the model's own `{ start, end }`, `start` and `end`
/// first when a side has both (checkin.js#windowMinutes:
/// `window.start ?? window.from`). It is written as `{ from, to }`.
public struct CheckinWindow: Sendable, Hashable, Codable, JSONConvertible {
    public var from: String?
    public var to: String?

    public init(from: String? = nil, to: String? = nil) {
        self.from = from
        self.to = to
    }

    /// nil unless `json` is an object. A side that is not a string reads
    /// as none, and the window then falls back to the default one.
    public init?(json: JSONValue) {
        guard let object = json.objectValue else { return nil }
        self.init(from: Self.side(object, "start", "from"), to: Self.side(object, "end", "to"))
    }

    /// JS `w[first] ?? w[second]`: the first, unless it is missing or null.
    private static func side(_ object: JSONObject, _ first: String, _ second: String) -> String? {
        if let value = object[first], !value.isNull { return value.stringValue }
        return object[second]?.stringValue
    }

    public var json: JSONValue {
        var object: JSONObject = [:]
        if let from { object["from"] = .string(from) }
        if let to { object["to"] = .string(to) }
        return .object(object)
    }

    public init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer().decode(JSONValue.self)
        guard let window = CheckinWindow(json: value) else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "A check-in window is an object."))
        }
        self = window
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(json)
    }
}

/// What this device keeps for one check-in (state/checkinDevice.js): its
/// clock times, its random window, and whether it reminds. None of it is
/// ever in a record (D-1): it would publish the owner's routine.
///
/// Also the value the device store hands out (00 C-37).
public struct CheckinDevice: Sendable, Hashable, Codable, JSONConvertible {
    /// `HH:MM` clocks, for a `times` check-in. The model reads them
    /// through `parseClock`, so a malformed one is passed over.
    public var times: [String]?
    /// For a `random` check-in. None, or a malformed one, is 10:00 to 20:00.
    public var window: CheckinWindow?
    public var remind: Bool?

    public init(times: [String]? = nil, window: CheckinWindow? = nil, remind: Bool? = nil) {
        self.times = times
        self.window = window
        self.remind = remind
    }

    /// nil unless `json` is an object. `times` keeps its strings.
    public init?(json: JSONValue) {
        guard let object = json.objectValue else { return nil }
        self.init(times: object["times"].flatMap { [String](json: $0) },
                  window: object["window"].flatMap { CheckinWindow(json: $0) },
                  remind: object["remind"]?.boolValue)
    }

    public var json: JSONValue {
        var object: JSONObject = [:]
        if let times { object["times"] = times.json }
        if let window { object["window"] = window.json }
        if let remind { object["remind"] = .bool(remind) }
        return .object(object)
    }

    public init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer().decode(JSONValue.self)
        guard let device = CheckinDevice(json: value) else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "A check-in's device settings are an object."))
        }
        self = device
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(json)
    }
}

/// A check-in's device settings by its id: a table, or a function.
public enum CheckinDeviceLookup: Sendable {
    case map([String: CheckinDevice])
    case function(@Sendable (String) -> CheckinDevice?)

    func device(for id: String) -> CheckinDevice? {
        switch self {
        case .map(let table): table[id]
        case .function(let find): find(id)
        }
    }
}

// MARK: - Seeded random moments

/// The draw behind a `random` check-in's moments (04 §2.1.4): the only LCG
/// (00 §3.16). The server's `backend/lib/push-schedule.js` draws the same
/// moments, so both are exact to the bit.
public enum CheckinPRNG {
    /// checkin.js#seedFor: FNV-1a, 32 bits, over the UTF-16 code units of
    /// `"<id>|<date>"`.
    public static func seed(id: String, date: String) -> UInt32 {
        var hash: UInt32 = 0x811C_9DC5
        for unit in "\(id)|\(date)".utf16 {
            hash ^= UInt32(unit)
            hash = hash &* 0x0100_0193                       // Math.imul, then >>> 0
        }
        return hash
    }

    /// checkin.js#lcg: the Numerical Recipes constants. The same seed gives
    /// the same numbers, each in 0 ..< 1.
    public struct LCG: Sendable {
        private var state: UInt64

        public init(seed: UInt32) {
            state = UInt64(seed)
        }

        public mutating func next() -> Double {
            // Below 2^53 in the JS too, so its doubles hold it exactly.
            state = (state &* 1_664_525 &+ 1_013_904_223) & 0xFFFF_FFFF
            return Double(state) / 4_294_967_296
        }
    }
}

// MARK: - The record half

/// A schedule with every field read the way the lexicon says
/// (checkin.js#normalizeSchedule).
public struct NormalizedSchedule: Sendable, Hashable {
    /// `anytime` for none and for a kind this app does not know.
    public var kind: ScheduleKind
    /// 1...24, and 1 for anything that is not a whole number.
    public var count: Int
    public var period: SchedulePeriod
    /// The valid ISO weekdays (1 Monday to 7 Sunday), sorted. Empty is
    /// every day.
    public var days: [Int]

    public init(kind: ScheduleKind = .anytime, count: Int = 1, period: SchedulePeriod = .day, days: [Int] = []) {
        self.kind = kind
        self.count = count
        self.period = period
        self.days = days
    }

    /// A `count` per week: the one schedule whose period is not the day.
    var isWeekly: Bool { kind == .count && period == .week }
}

/// A stored occurrence as the JS reads it: a store record
/// `{ uri, rkey, value }`, or a bare occurrence value.
public struct OccurrenceRecord: Sendable, Hashable {
    public var uri: String?
    public var rkey: String?
    public var value: JSONObject

    public init(uri: String?, rkey: String?, value: JSONObject) {
        self.uri = uri
        self.rkey = rkey
        self.value = value
    }

    public init(_ ref: OccurrenceRef) {
        self.init(uri: ref.uri, rkey: ref.rkey, value: ref.value)
    }

    /// An object as checkin.js#readOccurrence takes one handed to it. With
    /// a `value` that is an object it is a record, and its `uri` and `rkey`
    /// are the strings beside that. Without one it is the value itself (a
    /// bare value normally has no `uri` or `rkey`; one that does is read
    /// with them, as the JS reads `record.rkey` off it).
    public init(bare value: JSONObject) {
        let uri = value["uri"]?.stringValue
        let rkey = value["rkey"]?.stringValue
        switch value["value"] {
        case .object(let inner)?: self.init(uri: uri, rkey: rkey, value: inner)
        // JS `typeof [] === 'object'`: a list is taken for the value, and holds none of its keys.
        case .array?: self.init(uri: uri, rkey: rkey, value: [:])
        default: self.init(uri: uri, rkey: rkey, value: value)
        }
    }

    /// nil unless `json` is an object: the JS passes over anything else.
    public init?(json: JSONValue) {
        guard let object = json.objectValue else { return nil }
        self.init(bare: object)
    }
}

/// An occurrence that could be placed (checkin.js#readOccurrence).
public struct ReadOccurrence: Sendable, Hashable {
    /// The check-in's id.
    public var checkin: String
    public var date: String
    public var n: Int
    /// `<checkin>-<date>-<n>`, whatever key the record was stored under.
    public var rkey: String
    public var answered: [String]
    public var skipped: [String]
    public var entries: [String]
    /// nil when the record's is not a time.
    public var startedAt: String?
    public var finishedAt: String?
    /// The record has a `finishedAt` that is a time.
    public var finished: Bool
    /// The record it was read from, as it was given.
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

// MARK: - Slots and their states

/// What an occurrence is at a given moment (OCCURRENCE_STATES, in its
/// order).
///
/// `waiting` is a random moment that has passed unanswered. `open` is a
/// slot with no clock time (a `count` slot, or a `times` slot this device
/// has no time for) that can be done any time in its period. `paused` is a
/// planned slot of a paused check-in, or a closed one a pause touched.
public enum OccurrenceState: String, Sendable, CaseIterable {
    case upcoming, due, waiting, open
    case inProgress = "in-progress"
    case done, missed, paused

    /// The hero's rank (RANK): what to show first among several check-ins.
    /// nil for a state that is never shown. Last night's catch-up is
    /// `CheckinModel.catchUpRank`, between `waiting` and `upcoming`.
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

/// A planned occurrence of a check-in for one local day, before any record
/// or clock is looked at (checkin.js#occurrencesFor).
public struct CheckinSlot: Sendable, Hashable {
    /// The check-in's id.
    public var checkin: String
    /// The schedule's kind, normalized.
    public var kind: ScheduleKind
    /// 1-based, within its period.
    public var slot: Int
    /// nil for a weekly `count` slot until it happens: it is keyed by the
    /// day it happened.
    public var date: String?
    public var n: Int?
    public var rkey: String?
    /// nil for a slot with no clock time.
    public var at: Date?
    public var period: SchedulePeriod
    /// The day, or the Monday of the week.
    public var periodStart: String

    public init(checkin: String, kind: ScheduleKind, slot: Int, date: String? = nil, n: Int? = nil, rkey: String? = nil,
                at: Date? = nil, period: SchedulePeriod = .day, periodStart: String) {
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

/// A slot merged with its stored record and given a state at `now`
/// (checkin.js#occurrenceStates).
public struct SlotState: Sendable, Hashable {
    /// The planned slot. A slot filled by a record takes the record's `n`,
    /// `rkey` and (for a `count`) `date`.
    public var slot: CheckinSlot
    public var record: OccurrenceRecord?
    public var occurrence: ReadOccurrence?
    public var finished: Bool
    /// nil for a record beyond the plan.
    public var opensAt: Date?
    public var closesAt: Date
    /// A record beyond the plan: started by hand, or the schedule changed.
    public var extra: Bool
    public var state: OccurrenceState
    /// A `times` slot still due or in progress after its day ended.
    public var catchUp: Bool
    /// Set by `nextOccurrence`: 0...5.
    public var rank: Int?

    public init(slot: CheckinSlot, record: OccurrenceRecord? = nil, occurrence: ReadOccurrence? = nil, finished: Bool = false,
                opensAt: Date? = nil, closesAt: Date, extra: Bool = false, state: OccurrenceState, catchUp: Bool = false,
                rank: Int? = nil) {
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

    /// `slot.date`: the JS item is flat, and these four are read most.
    public var date: String? { slot.date }
    public var n: Int? { slot.n }
    public var rkey: String? { slot.rkey }
    public var at: Date? { slot.at }
}

/// The `opts` of the model's functions. All of it is optional.
public struct CheckinOptions: Sendable, Hashable {
    /// The account-wide pause (the singleton's `pausedUntil`).
    public var pausedUntil: String?
    /// The account's recorded pauses (the singleton's `pauses`).
    public var pauses: [PauseStretch]?
    /// A day's Later list, in the order things were put off (`catchUpFor`).
    /// Device state: it is never in a record.
    public var later: [String]?
    /// `streak`: sharpens the catch-up's close and a random window's end.
    public var device: CheckinDevice?
    /// `streak`, for a `today` given as a day key: keeps last night's
    /// catch-up open.
    public var now: Date?

    public init(pausedUntil: String? = nil, pauses: [PauseStretch]? = nil, later: [String]? = nil, device: CheckinDevice? = nil,
                now: Date? = nil) {
        self.pausedUntil = pausedUntil
        self.pauses = pauses
        self.later = later
        self.device = device
        self.now = now
    }
}

public enum CatchUpReason: String, Sendable {
    /// Yesterday's occurrence was not finished and its catch-up is open.
    case unfinished
    /// It was finished with cards put off, open until the same close.
    case later
}

/// Last night's leftovers (checkin.js#catchUpFor).
public struct CatchUp: Sendable, Hashable {
    public var occurrence: SlotState
    /// Yesterday: the day its answers are dated.
    public var date: String
    public var until: Date
    public var reason: CatchUpReason
    /// The cards put off, for `later`. Empty for `unfinished`.
    public var later: [String]

    public init(occurrence: SlotState, date: String, until: Date, reason: CatchUpReason, later: [String] = []) {
        self.occurrence = occurrence
        self.date = date
        self.until = until
        self.reason = reason
        self.later = later
    }
}

/// What Start does (checkin.js#startTarget).
public struct StartTarget: Sendable, Hashable {
    public var date: String
    public var n: Int
    public var rkey: String?
    /// The stored record to resume. nil for a new occurrence.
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

/// How a day's, or a weekly count's week's, slots stand
/// (checkin.js#slotProgress): "2 of 3 today".
public struct SlotProgress: Sendable, Hashable {
    public var period: SchedulePeriod
    /// nil when the day is no day.
    public var periodStart: String?
    /// Planned slots.
    public var total: Int
    /// Finished occurrences, the ones beyond the plan included.
    public var done: Int
    /// `done >= total > 0`.
    public var met: Bool
    public var upcoming: Int
    public var due: Int
    public var waiting: Int
    public var open: Int
    public var inProgress: Int
    public var missed: Int
    public var paused: Int

    public init(period: SchedulePeriod = .day, periodStart: String? = nil, total: Int = 0, done: Int = 0, met: Bool = false,
                upcoming: Int = 0, due: Int = 0, waiting: Int = 0, open: Int = 0, inProgress: Int = 0, missed: Int = 0,
                paused: Int = 0) {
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

/// One check-in in hero order (checkin.js#rankCheckins).
public struct RankedCheckin: Sendable, Hashable {
    public var checkin: CheckinDef
    public var next: SlotState?
    /// `next.rank`, or `CheckinModel.noRank` with nothing to show.
    public var rank: Int

    public init(checkin: CheckinDef, next: SlotState?, rank: Int) {
        self.checkin = checkin
        self.next = next
        self.rank = rank
    }
}

// MARK: - The model

/// utils/checkin.js in one time zone.
public struct CheckinModel: Sendable, Hashable {
    public let cal: JSCalendar

    public init(cal: JSCalendar) {
        self.cal = cal
    }

    // MARK: Constants

    /// SCHEDULE_KINDS.
    public static let scheduleKinds: [ScheduleKind] = [.anytime, .times, .random, .count]
    /// CATCH_UP_UNTIL: a `times` check-in not finished by the end of its
    /// day stays open until this local time the next day, or until its
    /// next occurrence opens if that comes first.
    public static let catchUpUntil = "12:00"
    /// STARTED_GRACE_MINUTES: a `times` occurrence started but not finished
    /// closes when the next timed slot opens, but never sooner than this
    /// long after it was started.
    public static let startedGraceMinutes = 60
    /// DEFAULT_RANDOM_WINDOW: where a `random` check-in draws with no
    /// window on this device.
    public static let defaultRandomWindow = CheckinWindow(from: "10:00", to: "20:00")
    /// SECONDS_PER_CARD: six cards is two minutes.
    public static let secondsPerCard = 20
    /// MAX_COUNT: the lexicon's limit on `schedule.count`.
    public static let maxCount = 24
    /// MAX_N: the lexicon's limit on an occurrence's `n`.
    public static let maxN = 99
    /// DEVICE_ONLY_KEYS: the device's settings by the names they go by.
    /// None may reach the public record (D-1).
    public static let deviceOnlyKeys = ["times", "window", "remind", "reminders", "later"]
    /// RANK.catchUp: last night's unfinished catch-up in the hero's order.
    public static let catchUpRank = 3
    /// RANK.none: a check-in with nothing to show.
    public static let noRank = 6

    private static let catchUpMinutes = 720.0

    // MARK: Local days and clock times

    /// The local day of an instant, `YYYY-MM-DD`.
    public func dayKey(_ date: Date) -> String {
        cal.dayKey(date)
    }

    /// True for a real `YYYY-MM-DD` calendar day (`2026-02-30` is none).
    ///
    /// As the JS does, it builds local noon of the day and reads it back,
    /// so a day this zone left out whole is no day, and neither is one
    /// before the year 100.
    public func isDay(_ day: String?) -> Bool {
        probe(day) != nil
    }

    /// The first local instant of a day: 00:00, or 01:00 where the clocks
    /// skip midnight. nil if it is not a day.
    public func parseDay(_ day: String) -> Date? {
        guard let p = probe(day) else { return nil }
        return cal.make(p.year, p.month0, p.day)
    }

    /// The first local instant of the day `date` is on. (The JS answers
    /// null outside the years 1000 to 9999, where its own key is no day.)
    public func parseDay(_ date: Date) -> Date {
        cal.startOfDay(date)
    }

    /// The day `n` days after `day` (before it, for a negative `n`). `n`
    /// is cut to a whole number toward zero. nil if `day` is no day, `n`
    /// is not finite, or the answer is past what a Date holds.
    public func addDays(_ day: String, _ n: Double) -> String? {
        guard let p = probe(day), n.isFinite else { return nil }
        let local = JSTime.localMs(year: Double(p.year), month0: Double(p.month0), day: Double(p.day) + n.rounded(.towardZero),
                                   timeMs: 12 * 3_600_000)
        // JS: an Invalid Date, which has no day key.
        guard abs(local) <= JSTime.maxMs else { return nil }
        return cal.dayKey(JSTime.date(ms: cal.utc(fromLocal: local)))
    }

    /// The same from an instant, read as its local day.
    public func addDays(_ date: Date, _ n: Double) -> String? {
        addDays(cal.dayKey(date), n)
    }

    /// The ISO weekday of a day: 1 Monday to 7 Sunday. nil if not a day.
    public func isoWeekday(_ day: String) -> Int? {
        probe(day).map { ($0.weekday0 + 6) % 7 + 1 }
    }

    /// The Monday that starts the week holding `day` (D-18).
    public func weekStart(_ day: String) -> String? {
        guard let weekday = isoWeekday(day) else { return nil }
        return addDays(day, Double(1 - weekday))
    }

    /// The seven days, Monday first, of the week holding `day`. Empty if
    /// `day` is no day.
    public func weekDays(_ day: String) -> [String] {
        guard let monday = weekStart(day) else { return [] }
        return (0..<7).compactMap { addDays(monday, Double($0)) }
    }

    /// Minutes after midnight for `HH:MM` or `H:MM`, 0...1439, and `24:00`
    /// as 1440. nil for anything else (`7:5`, `24:01`, `12:60`).
    public static func parseClock(_ clock: String?) -> Int? {
        guard let clock else { return nil }
        let text = Array(JSText.trim(clock).utf8)
        if text.elementsEqual("24:00".utf8) { return 1440 }
        // JS /^([01]?\d|2[0-3]):([0-5]\d)$/, on ASCII digits.
        guard let colon = text.firstIndex(of: UInt8(ascii: ":")), colon == 1 || colon == 2, text.count == colon + 3,
              let hour = JSTime.number(text, 0, colon), hour <= 23,
              let minute = JSTime.number(text, colon + 1, 2), minute <= 59
        else { return nil }
        return hour * 60 + minute
    }

    /// The local moment `clock` (`HH:MM`) on `day`. A wall time the clocks
    /// skip lands just after the gap.
    public func atClock(_ day: String, _ clock: String) -> Date? {
        guard let minutes = Self.parseClock(clock) else { return nil }
        return atClock(day, minutes: Double(minutes))
    }

    /// The local moment `minutes` after midnight on `day`: 1440 and beyond
    /// roll into the next day. nil if `day` is no day, or `minutes` is
    /// negative, not finite, or past what a Date holds (the JS has an
    /// Invalid Date there).
    public func atClock(_ day: String, minutes: Double) -> Date? {
        guard let p = probe(day), minutes.isFinite, minutes >= 0 else { return nil }
        let local = JSTime.localMs(year: Double(p.year), month0: Double(p.month0), day: Double(p.day),
                                   timeMs: minutes.rounded(.towardZero) * 60_000)
        guard abs(local) <= JSTime.maxMs else { return nil }
        return JSTime.date(ms: cal.utc(fromLocal: local))
    }

    /// `HH:MM`, 24 hours, local.
    public func hhmm(_ date: Date?) -> String? {
        guard let date else { return nil }
        let parts = cal.parts(of: date)
        return JSTime.padded(parts.hour, 2) + ":" + JSTime.padded(parts.minute, 2)
    }

    /// checkin.js#ymd, with the weekday its probe already knows: the year,
    /// 0-based month and day of a real calendar day, else nil.
    private func probe(_ day: String?) -> (year: Int, month0: Int, day: Int, weekday0: Int)? {
        guard let day, LocalDay.isValid(day) else { return nil }
        let bytes = Array(day.utf8)
        guard let year = JSTime.number(bytes, 0, 4), let month = JSTime.number(bytes, 5, 2),
              let dayOfMonth = JSTime.number(bytes, 8, 2),
              // A month or a day out of range rolls over, and so never reads back.
              (1...12).contains(month), (1...31).contains(dayOfMonth)
        else { return nil }
        let noon = cal.parts(of: cal.make(year, month - 1, dayOfMonth, 12))
        guard noon.year == year, noon.month0 == month - 1, noon.day == dayOfMonth else { return nil }
        return (year, month - 1, dayOfMonth, noon.weekday0)
    }

    // MARK: Schedules and the device's fields

    /// A shallow copy of a check-in, or of a schedule, without
    /// `deviceOnlyKeys`. Anything but an object reads as `{}`.
    ///
    /// Everything on its way to the public `checkins` record goes through
    /// this: a setup form edits a check-in together with this device's
    /// settings. It is shallow, so a check-in's `schedule` is passed
    /// through it on its own.
    public static func withoutDeviceFields(_ object: JSONValue?) -> JSONObject {
        guard var out = object?.objectValue else { return [:] }
        for key in deviceOnlyKeys { out.removeValue(forKey: key) }
        return out
    }

    /// A schedule with every field read the way the lexicon says: an
    /// unknown kind is `anytime`, `count` is a whole number held to 1...24
    /// (1 otherwise), an unknown period is `day`, and `days` keeps the
    /// valid ISO weekdays, each once, sorted.
    public static func normalizeSchedule(_ schedule: CheckinSchedule?) -> NormalizedSchedule {
        let schedule = schedule ?? CheckinSchedule()
        var days: [Int] = []
        for item in schedule.raw["days"]?.arrayValue ?? [] {
            // Number.isInteger: a whole number, however it is held.
            guard let weekday = item.intValue, (1...7).contains(weekday), !days.contains(weekday) else { continue }
            days.append(weekday)
        }
        return NormalizedSchedule(kind: schedule.effectiveKind, count: schedule.effectiveCount, period: schedule.effectivePeriod,
                                  days: days.sorted())
    }

    /// Does the check-in run on this day? Only `times` and `random` have
    /// weekdays: the other kinds run every day. False if `day` is no day.
    public func runsOn(_ checkin: CheckinDef, _ day: String) -> Bool {
        runsOn(Self.normalizeSchedule(checkin.schedule), day)
    }

    /// `runsOn` with the check-in's schedule already normalized, for a
    /// walk that asks it of every day.
    func runsOn(_ schedule: NormalizedSchedule, _ day: String) -> Bool {
        guard let weekday = isoWeekday(day) else { return false }
        if schedule.kind != .times, schedule.kind != .random { return true }
        return schedule.days.isEmpty || schedule.days.contains(weekday)
    }

    /// Is the check-in paused at `now`? Either this one is (`paused` is
    /// `true`), or the whole account is until `pausedUntil`, the
    /// singleton's field. Without `now` only the check-in's own counts.
    ///
    /// Not static, as 04 §3.11 first had it: `pausedUntil` is read as
    /// `Date.parse` reads it, and a timestamp with no offset is local time.
    public func isPaused(_ checkin: CheckinDef?, now: Date?, pausedUntil: String? = nil) -> Bool {
        if checkin?.raw["paused"] == .bool(true) { return true }
        guard let now, let until = time(pausedUntil) else { return false }
        return until > JSTime.ms(now)
    }

    /// The `count` random moments of a check-in on a day, as minutes after
    /// that day's midnight (past 1440 for a window that runs past
    /// midnight), ascending.
    ///
    /// Stratified: the window is cut into `count` equal parts and one
    /// moment is drawn inside the middle 80% of each, so moments never
    /// bunch up. Seeded by id and date only, so a second device with the
    /// same window draws the same moments. `count` is held to 1...24, and
    /// nil (the JS's "not a whole number") is 1.
    public static func randomMinutes(id: String, date: String, count: Int?, window: CheckinWindow?) -> [Int] {
        let n = count.map { min(maxCount, max(1, $0)) } ?? 1
        let (start, end) = windowMinutes(window)
        var random = CheckinPRNG.LCG(seed: CheckinPRNG.seed(id: id, date: date))
        _ = random.next()                                     // warm up: an LCG's first step still tracks its seed
        let width = Double(end - start) / Double(n)
        return (0..<n).map { i in
            // The JS's order: start + width * ((i + 0.1) + (0.8 * r)).
            Int((Double(start) + width * ((Double(i) + 0.1) + (0.8 * random.next()))).rounded(.down))
        }
    }

    /// This device's clock times as minutes: malformed ones and `24:00`
    /// dropped, each once, sorted.
    static func deviceTimes(_ device: CheckinDevice?) -> [Int] {
        var minutes: [Int] = []
        for clock in device?.times ?? [] {
            guard let m = parseClock(clock), m < 1440, !minutes.contains(m) else { continue }
            minutes.append(m)
        }
        return minutes.sorted()
    }

    /// This device's random window as minutes. A window past midnight
    /// (22:00 to 02:00) keeps its late moments on this day's occurrence,
    /// so `end` can run past 1440. Missing or malformed is the default.
    static func windowMinutes(_ window: CheckinWindow?) -> (start: Int, end: Int) {
        guard let start = parseClock(window?.from), let end = parseClock(window?.to), start != end, start < 1440 else {
            return (600, 1200)                                // DEFAULT_RANDOM_WINDOW
        }
        return (start, end <= start ? end + 1440 : end)
    }

    // MARK: Time values

    /// `Date.parse(s)` as a JS time value, nil where the JS has NaN.
    func time(_ text: String?) -> Double? {
        JSDate.parse(text, cal: cal).map(JSTime.ms)
    }

    /// checkin.js#msOf of a record's value: a string is parsed, and
    /// anything else is NaN.
    private func msOf(_ value: JSONValue?) -> Double {
        time(value?.stringValue) ?? .nan
    }

    /// A recorded pause as [start, end) in milliseconds. An open one (no
    /// `end`: still paused) runs to infinity.
    typealias PauseSpan = (start: Double, end: Double)

    /// checkin.js#pauseSpans: the recorded stretches. Malformed, empty and
    /// backwards ones are dropped.
    func pauseSpans(_ list: [PauseStretch]?) -> [PauseSpan] {
        var out: [PauseSpan] = []
        for stretch in list ?? [] {
            let start = msOf(stretch.raw["start"])
            let end: Double
            switch stretch.raw["end"] {
            case nil, .null?: end = .infinity
            case let value?: end = msOf(value)
            }
            if start.isFinite, end > start { out.append((start, end)) }
        }
        return out
    }

    /// checkin.js#overlaps: does a pause touch the window from `a` to `b`?
    /// False when either bound is missing.
    static func overlaps(_ spans: [PauseSpan], _ a: Double?, _ b: Double?) -> Bool {
        guard let a, let b else { return false }
        return spans.contains { $0.start < b && $0.end > a }
    }

    // MARK: Occurrence rkeys and records

    /// Parses an occurrence rkey `<id>-<YYYY-MM-DD>-<n>`, or nil.
    ///
    /// Read from the right: an id may hold `-`, even digits that look like
    /// a date, and the date and `n` are always the last two parts. No
    /// leading zero on `n`, no impossible date.
    ///
    /// The day is checked without a time zone (as `occurrenceRkey` checks
    /// it, 01): the model's own readers also ask `isDay` in theirs.
    public static func parseOccurrenceRkey(_ rkey: String?) -> (id: String, date: String, n: Int)? {
        guard let rkey else { return nil }
        // JS /^([a-z0-9][a-z0-9-]{0,31})-(\d{4}-\d{2}-\d{2})-([1-9]\d?)$/
        let bytes = Array(rkey.utf8)
        let hyphen = UInt8(ascii: "-")
        guard let last = bytes.lastIndex(of: hyphen), last >= 12, bytes[last - 11] == hyphen else { return nil }
        let digits = bytes[(last + 1)...]
        guard digits.count == 1 || digits.count == 2, digits.allSatisfy(JSTime.isDigit), digits.first != UInt8(ascii: "0"),
              let n = JSTime.number(bytes, last + 1, digits.count)
        else { return nil }
        let id = String(decoding: bytes[..<(last - 11)], as: UTF8.self)
        let date = String(decoding: bytes[(last - 10)..<last], as: UTF8.self)
        guard isValidCheckinId(id), isCalendarDay(date) else { return nil }
        return (id, date, n)
    }

    /// `parseOccurrenceRkey` as the JS runs it: the day has to be one in
    /// this zone too.
    private func parseRkey(_ rkey: String?) -> (id: String, date: String, n: Int)? {
        guard let parsed = Self.parseOccurrenceRkey(rkey), isDay(parsed.date) else { return nil }
        return parsed
    }

    /// Reads a stored occurrence, or nil when it cannot be placed. The
    /// value's `checkin`, `date` and `n` win. When they are incomplete the
    /// record's key is the fallback, then the last part of its URI.
    /// `finished` needs a `finishedAt` that is a time.
    public func readOccurrence(_ record: OccurrenceRecord?) -> ReadOccurrence? {
        guard let record else { return nil }
        let value = record.value
        var placed: (id: String, date: String, n: Int)?
        if let checkin = value["checkin"]?.stringValue, isValidCheckinId(checkin),
           let date = value["date"]?.stringValue, isDay(date),
           let n = value["n"]?.intValue, (1...Self.maxN).contains(n) {
            placed = (checkin, date, n)
        } else {
            placed = parseRkey(record.rkey) ?? parseRkey(record.uri.map(Self.lastSegment))
        }
        guard let placed else { return nil }
        let startedAt = value["startedAt"]?.stringValue
        let finishedAt = value["finishedAt"]?.stringValue
        let finished = time(finishedAt) != nil
        return ReadOccurrence(
            checkin: placed.id, date: placed.date, n: placed.n, rkey: "\(placed.id)-\(placed.date)-\(placed.n)",
            answered: CheckinText.uniqueStrings(value["answered"]), skipped: CheckinText.uniqueStrings(value["skipped"]),
            entries: CheckinText.uniqueStrings(value["entries"]),
            startedAt: time(startedAt) != nil ? startedAt : nil, finishedAt: finished ? finishedAt : nil, finished: finished,
            record: record)
    }

    /// The n for a new occurrence of a check-in on a day: one more than
    /// that day's highest. nil past 99, and when `date` is no day.
    public func nextOccurrenceN(_ records: [OccurrenceRecord], checkinId: String, date: String) -> Int? {
        guard isDay(date) else { return nil }
        let top = occurrencesOf(records, checkinId).reduce(0) { JSText.utf8Equal($1.date, date) ? max($0, $1.n) : $0 }
        return top + 1 <= Self.maxN ? top + 1 : nil
    }

    /// JS `uri.split('/').pop()`: what follows the last `/`, or the whole.
    private static func lastSegment(_ uri: String) -> String {
        let bytes = uri.utf8
        guard let slash = bytes.lastIndex(of: UInt8(ascii: "/")) else { return uri }
        return String(decoding: bytes[bytes.index(after: slash)...], as: UTF8.self)
    }

    /// checkin.js#mightBelong: could this record belong to check-in `id`?
    /// The JS's look before the full read. It is part of the answer, not
    /// only a short cut: a record whose own key names no occurrence is not
    /// looked up by its URI here.
    private func mightBelong(_ record: OccurrenceRecord, _ id: String) -> Bool {
        if let checkin = record.value["checkin"]?.stringValue, JSText.utf8Equal(checkin, id) { return true }
        let key = record.rkey ?? record.uri.map(Self.lastSegment) ?? ""
        return key.utf8.starts(with: "\(id)-".utf8)
    }

    /// checkin.js#occurrencesOf: one check-in's readable occurrences,
    /// oldest first (date, then n).
    func occurrencesOf(_ records: [OccurrenceRecord], _ id: String?) -> [ReadOccurrence] {
        guard let id, isValidCheckinId(id) else { return [] }
        return records
            .filter { mightBelong($0, id) }
            .compactMap { readOccurrence($0) }
            .filter { JSText.utf8Equal($0.checkin, id) }
            .stableSorted { a, b in
                // Day keys are ASCII, so bytes order them as the JS's code units do.
                if !JSText.utf8Equal(a.date, b.date) { return a.date.utf8.lexicographicallyPrecedes(b.date.utf8) }
                return a.n < b.n
            }
    }

    // MARK: Planned occurrences

    private static func slotOf(_ id: String, _ kind: ScheduleKind, slot: Int, date: String?, n: Int?, at: Date?,
                               period: SchedulePeriod, periodStart: String) -> CheckinSlot {
        var rkey: String?
        if let n, let date { rkey = occurrenceRkey(checkinId: id, date: date, n: n) }
        return CheckinSlot(checkin: id, kind: kind, slot: slot, date: date, n: n, rkey: rkey, at: at, period: period,
                           periodStart: periodStart)
    }

    /// The planned occurrences ("slots") of a check-in for one local day,
    /// before any record or clock is looked at:
    ///
    /// - `times`: one per device time (earliest first) on the scheduled
    ///   weekdays, `count` of them. A slot this device has no time for has
    ///   no `at`.
    /// - `random`: `count` seeded moments inside the device's window.
    /// - `count`: `count` unscheduled slots for the day, or for the
    ///   Monday-start week holding `day` (then `date`, `n` and `rkey` are
    ///   nil until it happens, since it keys by the day it happened).
    /// - `anytime`: none. It is started by hand (`startTarget`).
    ///
    /// Empty for a check-in with no valid id, and for a day that is none.
    public func occurrencesFor(_ checkin: CheckinDef, device: CheckinDevice?, day: String) -> [CheckinSlot] {
        guard let id = checkin.id, isValidCheckinId(id), isDay(day) else { return [] }
        let schedule = Self.normalizeSchedule(checkin.schedule)
        let range = 1...schedule.count
        switch schedule.kind {
        case .anytime:
            return []
        case .count:
            if schedule.period == .week {
                guard let monday = weekStart(day) else { return [] }
                return range.map { Self.slotOf(id, .count, slot: $0, date: nil, n: nil, at: nil, period: .week, periodStart: monday) }
            }
            return range.map { Self.slotOf(id, .count, slot: $0, date: day, n: $0, at: nil, period: .day, periodStart: day) }
        case .times, .random:
            guard runsOn(checkin, day) else { return [] }
            // Wall times become instants, sorted again: a time inside a DST
            // gap moves forward an hour and may pass the next one, and slot
            // n follows real time.
            func instants(_ minutes: [Int]) -> [Date] {
                minutes.compactMap { atClock(day, minutes: Double($0)) }.stableSorted { JSTime.ms($0) < JSTime.ms($1) }
            }
            if schedule.kind == .times {
                let ats = instants(Array(Self.deviceTimes(device).prefix(schedule.count)))
                return range.map {
                    Self.slotOf(id, .times, slot: $0, date: day, n: $0, at: $0 <= ats.count ? ats[$0 - 1] : nil, period: .day,
                                periodStart: day)
                }
            }
            return instants(Self.randomMinutes(id: id, date: day, count: schedule.count, window: device?.window)).enumerated().map {
                Self.slotOf(id, .random, slot: $0.offset + 1, date: day, n: $0.offset + 1, at: $0.element, period: .day,
                            periodStart: day)
            }
        }
    }

    /// checkin.js#closeOf: when a day's occurrences stop being open (a
    /// started one stays open until here too, except an earlier `times`
    /// slot, which closes at the next):
    ///
    /// - `times`: the catch-up. `catchUpUntil` the next day, or that day's
    ///   first timed slot if it comes earlier, never before the day ends.
    /// - `random`: the end of the day, or the window's end when it runs
    ///   past midnight.
    /// - `count`: the end of the day, or of the week.
    /// - `anytime`: the end of the day.
    ///
    /// nil where the JS has a null close or throws: a day whose next day,
    /// or whose week, its own keys cannot name.
    func closeOf(_ checkin: CheckinDef?, device: CheckinDevice?, date: String?) -> Date? {
        guard let date, let next = addDays(date, 1), let endOfDay = parseDay(next) else { return nil }
        let schedule = Self.normalizeSchedule(checkin?.schedule)
        switch schedule.kind {
        case .times:
            guard var close = atClock(next, minutes: Self.catchUpMinutes) else { return nil }
            if let checkin, let first = occurrencesFor(checkin, device: device, day: next).lazy.compactMap(\.at).first {
                close = Self.earlier(close, first)
            }
            return Self.later(close, endOfDay)
        case .random:
            guard let windowEnd = atClock(date, minutes: Double(Self.windowMinutes(device?.window).end)) else { return nil }
            return Self.later(endOfDay, windowEnd)
        case .count where schedule.isWeekly:
            return weekStart(date).flatMap { addDays($0, 7) }.flatMap { parseDay($0) }
        case .count, .anytime:
            return endOfDay
        }
    }

    private static func later(_ a: Date, _ b: Date) -> Date {
        JSTime.ms(a) >= JSTime.ms(b) ? a : b
    }

    private static func earlier(_ a: Date, _ b: Date) -> Date {
        JSTime.ms(a) <= JSTime.ms(b) ? a : b
    }

    // MARK: Occurrence state

    private static func stateOf(_ item: SlotState, at t: Double, paused: Bool, spans: [PauseSpan]) -> OccurrenceState {
        let closes = JSTime.ms(item.closesAt)
        if item.finished { return .done }
        if item.record != nil { return t < closes ? .inProgress : .missed }
        if paused { return .paused }
        let opens = item.opensAt.map(JSTime.ms)
        if let opens, t < opens { return .upcoming }
        // Closed unanswered: a pause that touched its window explains it.
        if t >= closes { return overlaps(spans, opens, closes) ? .paused : .missed }
        if item.slot.at == nil { return .open }
        return item.slot.kind == .random ? .waiting : .due
    }

    /// A slot with what its record says (checkin.js#fromRecord): a filled
    /// one takes the record's `n` and `rkey`.
    private static func item(_ slot: CheckinSlot, _ occurrence: ReadOccurrence?, opensAt: Date?, closesAt: Date,
                             extra: Bool) -> SlotState {
        var slot = slot
        if let occurrence {
            slot.n = occurrence.n
            slot.rkey = occurrence.rkey
        }
        return SlotState(slot: slot, record: occurrence?.record, occurrence: occurrence, finished: occurrence?.finished ?? false,
                         opensAt: opensAt, closesAt: closesAt, extra: extra, state: .upcoming)
    }

    /// The occurrences of a check-in for one local day (the whole week for
    /// a weekly `count`), merged with its stored records and given a state
    /// at `now`:
    ///
    /// - `upcoming`: not open yet (before its time, or a later day or week).
    /// - `due`: a `times` slot past its time, unanswered. The last slot of
    ///   the day stays due through the catch-up (`catchUp` after
    ///   midnight); an earlier slot closes when the next opens.
    /// - `waiting`: a `random` moment has passed unanswered. It waits until
    ///   the next moment, the last one until the end of the day.
    /// - `open`: a slot with no clock time, inside its day or week.
    /// - `inProgress`: started (a record) but not finished. Open until the
    ///   day's close, except that a `times` slot closes when the next
    ///   timed slot opens, or `startedGraceMinutes` after it was started
    ///   if later (the last slot keeps the catch-up).
    /// - `done`: the record has `finishedAt`.
    /// - `missed`: its window closed without it finishing.
    /// - `paused`: a planned slot of a paused check-in (never due), or a
    ///   closed one a recorded pause touched (the check-in's `pauses`, or
    ///   the account's in `opts.pauses`), not missed.
    ///
    /// `opts.pausedUntil` is the singleton's account-wide pause. Records
    /// beyond the plan (started by hand, or a schedule that changed) come
    /// last, with `extra`. A started occurrence is judged before the pause
    /// is: one already begun stays in progress while paused.
    ///
    /// Empty for a check-in with no valid id and for a day that is none.
    public func occurrenceStates(_ checkin: CheckinDef, device: CheckinDevice?, records: [OccurrenceRecord], day: String,
                                 now: Date, opts: CheckinOptions = .init()) -> [SlotState] {
        guard let id = checkin.id, isValidCheckinId(id), isDay(day),
              let close = closeOf(checkin, device: device, date: day)
        else { return [] }
        let t = JSTime.ms(now)
        let schedule = Self.normalizeSchedule(checkin.schedule)
        let paused = isPaused(checkin, now: now, pausedUntil: opts.pausedUntil)
        let spans = pauseSpans(checkin.pauses) + pauseSpans(opts.pauses)
        let plan = occurrencesFor(checkin, device: device, day: day)
        let mine = occurrencesOf(records, id)
        var out: [SlotState] = []

        if schedule.kind == .count || schedule.kind == .anytime {
            // Unscheduled: records fill the slots in the order they happened.
            let weekly = schedule.isWeekly
            let days = weekly ? weekDays(day) : [day]
            let inPeriod = mine.filter { CheckinText.contains(days, $0.date) }
            let opensAt = days.first.flatMap { parseDay($0) }
            var nextN = nextOccurrenceN(records, checkinId: id, date: day)
            for (index, planned) in plan.enumerated() {
                var slot = planned
                let occurrence = index < inPeriod.count ? inPeriod[index] : nil
                if let occurrence {
                    slot.date = occurrence.date
                } else if !weekly {
                    slot.n = nextN
                    slot.rkey = nextN.flatMap { occurrenceRkey(checkinId: id, date: day, n: $0) }
                    nextN = nextN.flatMap { $0 < Self.maxN ? $0 + 1 : nil }
                }
                out.append(Self.item(slot, occurrence, opensAt: opensAt, closesAt: close, extra: false))
            }
            // Extras (for `anytime`, all of them). Outside a week each is on
            // `day` itself, so its own day's close is this one.
            for occurrence in inPeriod.dropFirst(plan.count) {
                let slot = Self.slotOf(id, schedule.kind, slot: out.count + 1, date: occurrence.date, n: occurrence.n, at: nil,
                                       period: weekly ? .week : .day, periodStart: days.first ?? day)
                out.append(Self.item(slot, occurrence, opensAt: nil, closesAt: close, extra: true))
            }
        } else {
            // times and random: slot n is record n.
            let dayRecords = mine.filter { JSText.utf8Equal($0.date, day) }
            for (index, slot) in plan.enumerated() {
                let occurrence = dayRecords.first { $0.n == slot.n }
                let nextTimed = plan[(index + 1)...].lazy.compactMap(\.at).first
                // The JS tells "the day's close" from "the next slot's time" by
                // which object it holds. Here that is whether there is a next.
                let natural = slot.at != nil ? nextTimed : nil
                var closesAt = natural ?? close
                if let occurrence, !occurrence.finished, schedule.kind == .times, let natural {
                    // Started and left: it closes when the next timed slot
                    // opens, but not within the grace after it was begun.
                    if let began = time(occurrence.startedAt) {
                        let grace = JSTime.date(ms: began + Double(Self.startedGraceMinutes) * 60_000)
                        closesAt = Self.earlier(close, Self.later(natural, grace))
                    }
                } else if let occurrence, !occurrence.finished {
                    closesAt = close
                }
                out.append(Self.item(slot, occurrence, opensAt: slot.at ?? parseDay(day), closesAt: closesAt, extra: false))
            }
            for occurrence in dayRecords where !plan.contains(where: { $0.n == occurrence.n }) {
                let slot = Self.slotOf(id, schedule.kind, slot: occurrence.n, date: day, n: occurrence.n, at: nil, period: .day,
                                       periodStart: day)
                out.append(Self.item(slot, occurrence, opensAt: nil, closesAt: close, extra: true))
            }
        }

        let nextDay = addDays(day, 1).flatMap { parseDay($0) }.map(JSTime.ms)
        for index in out.indices {
            let state = Self.stateOf(out[index], at: t, paused: paused, spans: spans)
            out[index].state = state
            out[index].catchUp = schedule.kind == .times && (state == .due || state == .inProgress)
                && (nextDay.map { t >= $0 } ?? false)
        }
        return out
    }

    /// Last night's leftovers (D1b), for a `times` check-in at `now`:
    ///
    /// - `unfinished`: yesterday's occurrence was not finished and its
    ///   catch-up has not closed. Resume or start it: its answers are
    ///   dated yesterday.
    /// - `later`: yesterday's occurrence was finished with cards put off
    ///   (`opts.later`, that day's Later list), open until the same close.
    ///
    /// Run `queueFor` on `occurrence.record` with `date` for the cards
    /// themselves. nil for every other kind of schedule.
    public func catchUpFor(_ checkin: CheckinDef, device: CheckinDevice?, records: [OccurrenceRecord], now: Date,
                           opts: CheckinOptions = .init()) -> CatchUp? {
        guard Self.normalizeSchedule(checkin.schedule).kind == .times, let date = addDays(now, -1) else { return nil }
        let t = JSTime.ms(now)
        let states = occurrenceStates(checkin, device: device, records: records, day: date, now: now, opts: opts)
        let open = states.filter(\.catchUp).stableSorted { a, b in
            let first = a.state == .inProgress ? 0 : 1
            let second = b.state == .inProgress ? 0 : 1
            return first != second ? first < second : a.slot.slot > b.slot.slot
        }
        if let first = open.first {
            return CatchUp(occurrence: first, date: date, until: first.closesAt, reason: .unfinished, later: [])
        }
        let put = CheckinText.uniqueStrings(opts.later ?? [])
        guard !put.isEmpty, let last = states.last(where: { $0.state == .done }),
              let until = closeOf(checkin, device: device, date: date), t < JSTime.ms(until)
        else { return nil }
        return CatchUp(occurrence: last, date: date, until: until, reason: .later, later: put)
    }

    // MARK: The hero

    /// checkin.js#timeKey: when an occurrence is about, for ordering.
    private static func timeKey(_ item: SlotState?) -> Double {
        guard let item else { return .infinity }
        return JSTime.ms(item.slot.at ?? item.opensAt ?? item.closesAt)
    }

    /// The occurrence a check-in's hero is about at `now`, or nil. In
    /// priority order: the one in progress, a due one, a waiting random
    /// moment, last night's unfinished catch-up, the next upcoming one
    /// (today, else the next 14 days), then an open slot.
    ///
    /// A random window past midnight keeps last night's late moments in
    /// the running (waiting or in progress, dated yesterday) until the
    /// window ends. The answer's `at` is the hero's time ("It asks at
    /// 20:30") and its `rank` is 0...5 in that order. Paused: only an
    /// occurrence already in progress. `anytime`: only one in progress.
    public func nextOccurrence(_ checkin: CheckinDef, device: CheckinDevice?, records: [OccurrenceRecord], now: Date,
                               opts: CheckinOptions = .init()) -> SlotState? {
        guard let id = checkin.id, isValidCheckinId(id) else { return nil }
        let today = dayKey(now)
        // Only records from yesterday's week on can matter (last night, this
        // week's count, days ahead): the years of history are read once.
        let yesterday = addDays(today, -1)
        let since = yesterday.flatMap { weekStart($0) }
        let recent = since.map { since in
            occurrencesOf(records, id).filter { !$0.date.utf8.lexicographicallyPrecedes(since.utf8) }.map(\.record)
        } ?? []

        func ranked(_ item: SlotState, _ rank: Int) -> SlotState {
            var item = item
            item.rank = rank
            return item
        }
        func states(_ day: String?) -> [SlotState] {
            guard let day else { return [] }
            return occurrenceStates(checkin, device: device, records: recent, day: day, now: now, opts: opts)
        }

        var candidates: [SlotState] = []
        if let catchUp = catchUpFor(checkin, device: device, records: recent, now: now, opts: opts), catchUp.reason == .unfinished {
            candidates.append(ranked(catchUp.occurrence, Self.catchUpRank))
        }
        if Self.normalizeSchedule(checkin.schedule).kind == .random {
            for item in states(yesterday) where item.state == .waiting || item.state == .inProgress {
                if let rank = item.state.rank { candidates.append(ranked(item, rank)) }
            }
        }
        for item in states(today) {
            if let rank = item.state.rank { candidates.append(ranked(item, rank)) }
        }
        let first = candidates.stableSorted { a, b in
            let (rankA, rankB) = (a.rank ?? Self.noRank, b.rank ?? Self.noRank)
            if rankA != rankB { return rankA < rankB }
            let (keyA, keyB) = (Self.timeKey(a), Self.timeKey(b))
            if keyA != keyB { return keyA < keyB }
            return a.slot.slot < b.slot.slot
        }.first
        if let first { return first }
        if isPaused(checkin, now: now, pausedUntil: opts.pausedUntil) { return nil }
        for ahead in 1...14 {
            if let upcoming = states(addDays(today, Double(ahead))).first(where: { $0.state == .upcoming }) {
                return ranked(upcoming, OccurrenceState.upcoming.rank ?? 4)
            }
        }
        return nil
    }

    /// Several check-ins in hero order at `now`: the one due soonest first
    /// (rank as `nextOccurrence`, `noRank` for nothing to show), ties by
    /// time and then by the owner's order. A check-in with no valid id is
    /// left out.
    public func rankCheckins(_ list: [CheckinDef], devices: CheckinDeviceLookup?, records: [OccurrenceRecord], now: Date,
                             opts: CheckinOptions = .init()) -> [RankedCheckin] {
        var rows: [(row: RankedCheckin, key: Double, index: Int)] = []
        for checkin in list {
            guard let id = checkin.id, isValidCheckinId(id) else { continue }
            let next = nextOccurrence(checkin, device: devices?.device(for: id), records: records, now: now, opts: opts)
            rows.append((RankedCheckin(checkin: checkin, next: next, rank: next?.rank ?? Self.noRank), Self.timeKey(next), rows.count))
        }
        return rows.stableSorted { a, b in
            if a.row.rank != b.row.rank { return a.row.rank < b.row.rank }
            // Two with no time are level (in the JS, infinity less infinity
            // is NaN, which is falsy) and fall through to the list's order.
            if a.key != b.key { return a.key < b.key }
            return a.index < b.index
        }.map(\.row)
    }

    /// The same from the `checkins` singleton, whose `pausedUntil` and
    /// `pauses` apply unless `opts` gives its own.
    public func rankCheckins(_ singleton: CheckinsValue, devices: CheckinDeviceLookup?, records: [OccurrenceRecord], now: Date,
                             opts: CheckinOptions = .init()) -> [RankedCheckin] {
        var opts = opts
        opts.pausedUntil = opts.pausedUntil ?? singleton.pausedUntil
        opts.pauses = opts.pauses ?? singleton.pauses
        return rankCheckins(singleton.checkins ?? [], devices: devices, records: records, now: now, opts: opts)
    }

    /// The check-in that gets the hero: `rankCheckins`' first with
    /// something to show, or nil.
    public func soonestCheckin(_ list: [CheckinDef], devices: CheckinDeviceLookup?, records: [OccurrenceRecord], now: Date,
                               opts: CheckinOptions = .init()) -> RankedCheckin? {
        rankCheckins(list, devices: devices, records: records, now: now, opts: opts).first { $0.next != nil }
    }

    public func soonestCheckin(_ singleton: CheckinsValue, devices: CheckinDeviceLookup?, records: [OccurrenceRecord], now: Date,
                               opts: CheckinOptions = .init()) -> RankedCheckin? {
        rankCheckins(singleton, devices: devices, records: records, now: now, opts: opts).first { $0.next != nil }
    }

    /// What Start does at `now`: resume the occurrence in progress, start
    /// the next one today (a due, waiting or open slot, last night's
    /// catch-up or late random moment, or an upcoming one started early),
    /// or, for `anytime` and `count`, start one more today.
    ///
    /// nil when paused with nothing to resume, and on a `times` or
    /// `random` day with nothing left.
    public func startTarget(_ checkin: CheckinDef, device: CheckinDevice?, records: [OccurrenceRecord], now: Date,
                            opts: CheckinOptions = .init()) -> StartTarget? {
        guard let id = checkin.id, isValidCheckinId(id) else { return nil }
        let today = dayKey(now)
        let next = nextOccurrence(checkin, device: device, records: records, now: now, opts: opts)
        if let next, let record = next.record, let date = next.slot.date, let n = next.slot.n {
            return StartTarget(date: date, n: n, rkey: next.slot.rkey, record: record, resume: true)
        }
        if let next, let date = next.slot.date, let n = next.slot.n, next.state != .upcoming || JSText.utf8Equal(date, today) {
            return StartTarget(date: date, n: n, rkey: next.slot.rkey, record: nil, resume: false)
        }
        if isPaused(checkin, now: now, pausedUntil: opts.pausedUntil) { return nil }
        let kind = Self.normalizeSchedule(checkin.schedule).kind
        guard kind == .anytime || kind == .count, let n = nextOccurrenceN(records, checkinId: id, date: today) else { return nil }
        return StartTarget(date: today, n: n, rkey: occurrenceRkey(checkinId: id, date: today, n: n), record: nil, resume: false)
    }

    /// How a day's (or a weekly count's week's) slots stand at `now`, for
    /// "2 of 3 today" and "One is waiting".
    public func slotProgress(_ checkin: CheckinDef, device: CheckinDevice?, records: [OccurrenceRecord], day: String, now: Date,
                             opts: CheckinOptions = .init()) -> SlotProgress {
        let weekly = Self.normalizeSchedule(checkin.schedule).isWeekly
        let states = occurrenceStates(checkin, device: device, records: records, day: day, now: now, opts: opts)
        func count(_ state: OccurrenceState) -> Int {
            states.count { $0.state == state }
        }
        let total = states.count { !$0.extra }
        let done = count(.done)
        return SlotProgress(
            period: weekly ? .week : .day,
            periodStart: isDay(day) ? (weekly ? weekStart(day) : day) : nil,
            total: total, done: done, met: total > 0 && done >= total,
            upcoming: count(.upcoming), due: count(.due), waiting: count(.waiting), open: count(.open),
            inProgress: count(.inProgress), missed: count(.missed), paused: count(.paused))
    }
}

// MARK: - Lists of strings, as the JS holds them

/// What checkin.js and checkinFlowMerge.js do with a list of URIs: keep
/// the strings that are not empty, each once, in the order they came. A
/// string is told from another by its code units (JS `===`), where Swift's
/// `==` would call two spellings of one text the same.
enum CheckinText {
    /// `[...new Set(x.filter((u) => typeof u === 'string' && u))]` of a
    /// record's value. `[]` for anything that is not a list.
    static func uniqueStrings(_ value: JSONValue?) -> [String] {
        uniqueStrings((value?.arrayValue ?? []).compactMap(\.stringValue))
    }

    static func uniqueStrings(_ list: [String]) -> [String] {
        var seen = JSStringMap<Bool>()
        var out: [String] = []
        for text in list where !text.isEmpty && seen[text] == nil {
            seen.set(text, true)
            out.append(text)
        }
        return out
    }

    /// JS `list.includes(text)`.
    static func contains(_ list: [String], _ text: String) -> Bool {
        list.contains { JSText.utf8Equal($0, text) }
    }
}
