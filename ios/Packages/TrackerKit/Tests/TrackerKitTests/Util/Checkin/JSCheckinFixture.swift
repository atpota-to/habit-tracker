import Foundation
import Testing
@testable import TrackerKit

/// Reads the `js-checkin-*.json` fixtures: cases and what the web's own
/// checkin.js and checkinFlowMerge.js answered for them, written by
/// `ios/Tools/trackerkit-data/checkin.mjs` (Fixtures/README.md). Not a
/// suite; CheckinModelTests, CheckinStreakTests and CheckinFlowMergeTests
/// run every row, with `Mismatches`.
enum JSCheckinFixture {
    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`checkin.mjs#build`). The committed files are
    /// a few hundred rows a function; this is how thousands are compared
    /// without committing them.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_CHECKIN_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        let url: URL
        if let override {
            url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        } else {
            url = try #require(
                Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
                "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        }
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    static func calendar(_ zone: String) throws -> JSCalendar {
        JSCalendar(timeZone: try #require(TimeZone(identifier: zone), "no time zone \(zone)"))
    }

    static func date(ms: Double) -> Date {
        Date(timeIntervalSince1970: ms / 1000)
    }

    /// Two JSON values as JS tells them apart: strings by code unit (Swift's
    /// `==` takes "é" and "e" + U+0301 for one), numbers by value.
    static func same(_ a: JSONValue?, _ b: JSONValue?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (.string(x)?, .string(y)?): return x.utf8.elementsEqual(y.utf8)
        case let (.array(x)?, .array(y)?): return x.count == y.count && zip(x, y).allSatisfy { same($0, $1) }
        case let (.object(x)?, .object(y)?): return x.count == y.count && x.allSatisfy { key, value in y[key].map { same(value, $0) } ?? false }
        case let (x?, y?): return x == y
        default: return false
        }
    }

    static func same(_ a: [String], _ b: [String]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { $0.utf8.elementsEqual($1.utf8) }
    }

    /// A record's `count` as JS's `Number.isInteger(count) ? count : …` reads
    /// it for `randomMinutes`: a whole number, else nil.
    static func wholeNumber(_ value: JSONValue?) -> Int? {
        switch value {
        case .int(let n)?: n
        case .double(let x)? where x.isFinite && x.rounded(.towardZero) == x && abs(x) < 0x1p62: Int(x)
        default: nil
        }
    }

    static func checkin(_ value: JSONValue?) -> CheckinDef? {
        value?.objectValue.map(CheckinDef.init(raw:))
    }

    static func records(_ list: [JSONValue]) -> [OccurrenceRecord] {
        list.compactMap(OccurrenceRecord.init(json:))
    }
}

/// The opts a case hands the model, as JSON.
struct JSCheckinOpts: Decodable {
    var pausedUntil: JSONValue?
    var pauses: JSONValue?
    var later: JSONValue?
    var device: JSONValue?
    var now: Double?

    /// What the port takes: a `pausedUntil` that is no string is none (the
    /// JS reads only a string or a Date), and lists keep the items of their
    /// kind, as the JS's readers keep them.
    var options: CheckinOptions {
        CheckinOptions(pausedUntil: pausedUntil?.stringValue, pauses: pauses.flatMap { [PauseStretch](json: $0) },
                       later: later.flatMap { [String](json: $0) }, device: device.flatMap { CheckinDevice(json: $0) },
                       now: now.map(JSCheckinFixture.date(ms:)))
    }
}

/// A planned slot as the exporter writes one (checkin.mjs#slotOut), and the
/// port's slot in the same shape.
struct JSSlotRow: Decodable, Equatable, CustomStringConvertible {
    var slot: Int
    var date: String?
    var n: Int?
    var at: Double?
    var week: Bool?
    var start: String

    init(slot: Int, date: String?, n: Int?, at: Double?, week: Bool?, start: String) {
        self.slot = slot
        self.date = date
        self.n = n
        self.at = at
        self.week = week
        self.start = start
    }

    init(_ s: CheckinSlot) {
        self.init(slot: s.slot, date: s.date, n: s.n, at: CheckinBench.ms(s.at), week: s.period == .week ? true : nil, start: s.periodStart)
    }

    var description: String {
        "#\(slot) \(date ?? "-") n\(n.map(String.init) ?? "-") at \(at.map { String(Int64($0)) } ?? "-")\(week == true ? " week" : "") \(start)"
    }
}

/// A slot state as the exporter writes one (checkin.mjs#stateOut): the
/// record is its index in the list the case was handed.
struct JSStateRow: Decodable {
    var slot: Int
    var date: String?
    var n: Int?
    var at: Double?
    var week: Bool?
    var start: String
    var record: Int?
    var finished: Bool?
    var opens: Double?
    var closes: Double
    var extra: Bool?
    var state: String
    var catchUp: Bool?
    var rank: Int?
}

/// A slot state, the JS's or the port's, in one comparable shape. The
/// record is the record itself, so two equal records in one list are one.
struct StateRow: Equatable, CustomStringConvertible {
    var slot: JSSlotRow
    var record: OccurrenceRecord?
    var finished: Bool
    var opens: Double?
    var closes: Double
    var extra: Bool
    var state: String
    var catchUp: Bool
    var rank: Int?

    init(_ js: JSStateRow, records: [OccurrenceRecord]) {
        slot = JSSlotRow(slot: js.slot, date: js.date, n: js.n, at: js.at, week: js.week, start: js.start)
        record = js.record.flatMap { records.indices.contains($0) ? records[$0] : nil }
        finished = js.finished ?? false
        opens = js.opens
        closes = js.closes
        extra = js.extra ?? false
        state = js.state
        catchUp = js.catchUp ?? false
        rank = js.rank
    }

    init(_ s: SlotState) {
        slot = JSSlotRow(s.slot)
        record = s.record
        finished = s.finished
        opens = CheckinBench.ms(s.opensAt)
        closes = JSTime.ms(s.closesAt)
        extra = s.extra
        state = s.state.rawValue
        catchUp = s.catchUp
        rank = s.rank
    }

    var description: String {
        "\(slot) rec \(record?.rkey ?? record.map { _ in "bare" } ?? "-") \(finished ? "finished " : "")opens \(opens.map { String(Int64($0)) } ?? "-") "
            + "closes \(Int64(closes))\(extra ? " extra" : "") \(state)\(catchUp ? " catchUp" : "")\(rank.map { " rank \($0)" } ?? "")"
    }
}

/// What a slot state holds that the exporter checks rather than writes:
/// its check-in, its kind, its rkey, and an occurrence that is its record's
/// read. Empty when all of it holds.
func slotStateProblems(_ s: SlotState, id: String, kind: ScheduleKind, model: CheckinModel) -> [String] {
    var problems: [String] = []
    if !s.slot.checkin.utf8.elementsEqual(id.utf8) { problems.append("checkin \(s.slot.checkin), not \(id)") }
    if s.slot.kind != kind { problems.append("kind \(s.slot.kind), not \(kind)") }
    let rkey = s.slot.n.flatMap { n in s.slot.date.flatMap { occurrenceRkey(checkinId: id, date: $0, n: n) } }
    if s.slot.rkey != rkey { problems.append("rkey \(s.slot.rkey ?? "nil"), not \(rkey ?? "nil")") }
    if s.occurrence != s.record.flatMap({ model.readOccurrence($0) }) { problems.append("an occurrence that is not its record's") }
    if s.finished != (s.occurrence?.finished ?? false) { problems.append("finished \(s.finished) against its occurrence") }
    return problems
}

struct JSProgressRow: Decodable, Equatable {
    var period: String
    var periodStart: String?
    var total: Int
    var done: Int
    var met: Bool
    var upcoming: Int
    var due: Int
    var waiting: Int
    var open: Int
    var inProgress: Int
    var missed: Int
    var paused: Int

    init(_ p: SlotProgress) {
        period = p.period.rawValue
        periodStart = p.periodStart
        total = p.total
        done = p.done
        met = p.met
        upcoming = p.upcoming
        due = p.due
        waiting = p.waiting
        open = p.open
        inProgress = p.inProgress
        missed = p.missed
        paused = p.paused
    }
}

struct JSStreakRow: Decodable, Equatable {
    var length: Int
    var unit: String
    var longest: Int
    var thisPeriodMet: Bool
    var rested: Int

    init(_ s: StreakResult) {
        length = s.length
        unit = s.unit.rawValue
        longest = s.longest
        thisPeriodMet = s.thisPeriodMet
        rested = s.rested
    }
}

/// `js-checkin-model.json`.
struct JSCheckinModelFixture: Decodable {
    var zone: String
    var constants: Constants
    /// The `n` of each `addDays` and the clock of each `atClock` in `days`.
    var dayArgs: DayArgs
    var days: [Day]
    var dates: [DateRow]
    var clocks: [[JSONValue]]
    var schedules: [ScheduleRow]
    var seeds: [[JSONValue]]
    var lcgs: [[JSONValue]]
    var draws: [[JSONValue]]
    var rkeys: [[JSONValue]]
    var parses: [[JSONValue]]
    var reads: [ReadRow]
    var device: [[JSONValue]]
    var paused: [PausedRow]
    var slots: [SlotsRow]
    var nexts: [NextRow]

    struct Constants: Decodable {
        var kinds: [String]
        var states: [String]
        var catchUpUntil: String
        var grace: Int
        var window: [String: String]
        var secondsPerCard: Int
        var maxCount: Int
        var maxN: Int
        var idPattern: String
        var deviceOnly: [String]
    }

    struct DayArgs: Decodable {
        var add: [Double]
        var clock: [JSONValue]
    }

    /// `add` is `addDays(d, n)` and `clock` `atClock(d, c)`, one for each
    /// of `dayArgs`.
    struct Day: Decodable {
        var d: String
        var isDay: Bool
        var parse: Double?
        var wd: Int?
        var ws: String?
        var week: [String?]
        var add: [String?]?
        var clock: [Double?]?
    }

    struct DateRow: Decodable {
        var t: Double
        var key: String
        var hhmm: String
        var parse: Double?
        var add: String?
        var back: String?
    }

    struct Normalized: Decodable, Equatable {
        var kind: String
        var count: Int
        var period: String
        var days: [Int]
    }

    struct ScheduleRow: Decodable {
        var s: JSONValue?
        var r: Normalized
        var runs: [Bool]
    }

    struct ReadOut: Decodable, Equatable {
        var checkin: String
        var date: String
        var n: Int
        var rkey: String
        var answered: [String]
        var skipped: [String]
        var entries: [String]
        var startedAt: String?
        var finishedAt: String?
        var finished: Bool

        init(_ o: ReadOccurrence) {
            checkin = o.checkin
            date = o.date
            n = o.n
            rkey = o.rkey
            answered = o.answered
            skipped = o.skipped
            entries = o.entries
            startedAt = o.startedAt
            finishedAt = o.finishedAt
            finished = o.finished
        }

        static func == (a: ReadOut, b: ReadOut) -> Bool {
            [a.checkin, a.date, a.rkey].elementsEqual([b.checkin, b.date, b.rkey]) { $0.utf8.elementsEqual($1.utf8) } && a.n == b.n
                && JSCheckinFixture.same(a.answered, b.answered) && JSCheckinFixture.same(a.skipped, b.skipped)
                && JSCheckinFixture.same(a.entries, b.entries) && a.startedAt == b.startedAt && a.finishedAt == b.finishedAt && a.finished == b.finished
        }
    }

    struct ReadRow: Decodable {
        var rec: JSONValue?
        var r: ReadOut?
    }

    struct PausedRow: Decodable {
        var c: JSONValue?
        var now: Double?
        var until: JSONValue?
        var r: Bool
    }

    struct SlotsRow: Decodable {
        var c: JSONValue
        var device: JSONValue?
        var day: String
        var r: [JSSlotRow]
    }

    struct NextRow: Decodable {
        var id: String
        var records: [JSONValue]
        var day: String
        var r: Int?
    }
}

/// `js-checkin-states.json`, and the `states` of the Santiago file.
struct JSCheckinStatesFixture: Decodable {
    var zone: String?
    var pools: [[JSONValue]]
    var cases: [Case]
    var ranks: [Rank]

    struct Case: Decodable {
        var c: JSONValue
        var device: JSONValue?
        var pool: Int?
        var day: String
        var now: Double
        var opts: JSCheckinOpts?
        var states: [JSStateRow]
        var progress: JSProgressRow
        var nextN: Int?
        var catchUp: CatchUpRow?
        var next: JSStateRow?
        var start: StartRow?
    }

    struct CatchUpRow: Decodable {
        var occurrence: JSStateRow
        var date: String
        var until: Double
        var reason: String
        var later: [String]
    }

    struct StartRow: Decodable, Equatable {
        var date: String
        var n: Int
        var rkey: String?
        var record: Int?
        var resume: Bool
    }

    struct Rank: Decodable {
        var list: [JSONValue]
        var singleton: JSONValue?
        var devices: [String: JSONValue]
        /// The pools whose records, joined in this order, the case was handed.
        var pools: [Int]
        var now: Double
        var opts: JSCheckinOpts?
        var r: [Row]

        struct Row: Decodable {
            var i: Int
            var next: JSStateRow?
            var rank: Int
        }
    }
}

/// `js-checkin-streaks.json`, and the `streaks` of the Santiago file.
struct JSCheckinStreaksFixture: Decodable {
    var zone: String?
    var pools: [[JSONValue]]
    var cases: [Case]

    struct Case: Decodable {
        var c: JSONValue
        var pool: Int
        var day: String
        var now: Double
        var opts: JSCheckinOpts?
        /// `streak(c, records, new Date(now), opts)` (opts' `now` is not read).
        var atNow: JSStreakRow
        /// `streak(c, records, day, opts)` with opts' `now`.
        var onDay: JSStreakRow
    }
}

/// `js-checkin-santiago.json`.
struct JSCheckinSantiagoFixture: Decodable {
    var zone: String
    var states: JSCheckinStatesFixture
    var streaks: JSCheckinStreaksFixture
}

/// `js-checkin-queue.json`.
struct JSCheckinQueueFixture: Decodable {
    var trackers: [JSONValue]
    var entries: [String: [JSONValue]]
    var asks: [Bool]
    var cases: [Case]

    struct Case: Decodable {
        var c: JSONValue
        var occurrence: JSONValue?
        var later: JSONValue?
        var day: String?
        /// Absent: the shared `entries`. `none`: no table at all; `empty`: `{}`.
        var entries: String?
        var r: [Item]
        var p: Progress
    }

    struct Item: Decodable {
        var uri: String
        var t: Int
        var later: Bool
    }

    struct Progress: Decodable, Equatable {
        var toGo: Int
        var done: Int
        var total: Int
        var answered: Int
        var skipped: Int
        var logged: Int
        var later: Int
        var position: Int
        var seconds: Int

        init(_ p: QueueProgress) {
            toGo = p.toGo
            done = p.done
            total = p.total
            answered = p.answered
            skipped = p.skipped
            logged = p.logged
            later = p.later
            position = p.position
            seconds = p.seconds
        }
    }
}

/// `js-checkin-merge.json`.
struct JSCheckinMergeFixture: Decodable {
    var merges: [Merge]
    var sames: [Same]

    struct Merge: Decodable {
        var local: JSONObject?
        var server: JSONObject?
        var base: JSONObject?
        var r: JSONObject?
    }

    struct Same: Decodable {
        var a: JSONObject?
        var b: JSONObject?
        var r: Bool
    }
}
