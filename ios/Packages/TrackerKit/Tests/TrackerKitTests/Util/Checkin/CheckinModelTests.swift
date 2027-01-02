// CheckinModel and its queue: `src/utils/checkin.js` (docs/ios/port/
// 04-utils-core.md §2.1, §3.11; vectors §5.2, from
// `scripts/check-checkin.mjs`). Europe/London at Sunday 18 October 2026,
// 20:20, unless a test names its zone. Every expected value is the bench's
// own or Node 22's from the web module. The bench's rows for `occurrenceRkey`
// and `isValidCheckinId` are `RecordKeyTests`'; its rows Swift's types rule
// out (a missing clock, a Date where a day goes, a check-in or a list of
// another type) have none here.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CheckinModelTests {
    typealias B = CheckinBench
    static let m = CheckinBench.model
    static let (TODAY, MONDAY, NOW, MON_AM) = (B.TODAY, B.MONDAY, B.NOW, B.MON_AM)

    static func states(_ c: CheckinDef, _ d: CheckinDevice?, _ r: [OccurrenceRecord], _ day: String, _ now: Date,
                       _ opts: CheckinOptions = .init()) -> [SlotState] {
        m.occurrenceStates(c, device: d, records: r, day: day, now: now, opts: opts)
    }

    static func next(_ c: CheckinDef, _ d: CheckinDevice?, _ r: [OccurrenceRecord], _ now: Date) -> SlotState? {
        m.nextOccurrence(c, device: d, records: r, now: now)
    }

    static func start(_ c: CheckinDef, _ d: CheckinDevice?, _ r: [OccurrenceRecord], _ now: Date) -> StartTarget? {
        m.startTarget(c, device: d, records: r, now: now)
    }

    /// The three moments of the live mood check-in today.
    static let draws = m.occurrencesFor(B.moodLive, device: B.devR, day: B.TODAY).map { $0.at! }

    // MARK: Constants

    @Test func constants() {
        #expect(CheckinModel.scheduleKinds == [.anytime, .times, .random, .count])
        #expect(OccurrenceState.allCases.map(\.rawValue)
            == ["upcoming", "due", "waiting", "open", "in-progress", "done", "missed", "paused"])
        #expect(CheckinModel.catchUpUntil == "12:00")
        #expect(CheckinModel.defaultRandomWindow == CheckinWindow(from: "10:00", to: "20:00"))
        #expect(CheckinModel.secondsPerCard * 6 == 120)
        #expect(CheckinModel.startedGraceMinutes == 60 && CheckinModel.maxCount == 24 && CheckinModel.maxN == 99)
    }

    // MARK: Rkeys

    @Test func parsesAnOccurrenceRkeyFromTheRight() {
        func parse(_ s: String) -> [String]? { CheckinModel.parseOccurrenceRkey(s).map { [$0.id, $0.date, String($0.n)] } }
        #expect(parse("evening-2026-10-18-1") == ["evening", "2026-10-18", "1"])
        #expect(parse("weekend-review-2026-10-17-12") == ["weekend-review", "2026-10-17", "12"])
        #expect(parse("a-2026-10-18-2026-10-18-1") == ["a-2026-10-18", "2026-10-18", "1"])
        #expect(parse("x-1-2026-01-01-9") == ["x-1", "2026-01-01", "9"])
        #expect(parse("abc--2026-10-18-3") == ["abc-", "2026-10-18", "3"])
        #expect(parse("3kp2abcdefghi-2026-10-18-99") == ["3kp2abcdefghi", "2026-10-18", "99"])
        for bad in ["evening-2026-10-18-01", "evening-2026-10-18-0", "evening-2026-10-18-100", "evening-2026-10-18", "evening",
                    "Evening-2026-10-18-1", "evening-2026-02-30-1", "-2026-10-18-1", "evening-2026-10-18-1x",
                    " evening-2026-10-18-1", "", "a-0050-01-01-1", "a-2026-10-18--1", "a-2026-10-18-1\n"] {
            #expect(parse(bad) == nil, "\(bad)")
        }
        #expect(CheckinModel.parseOccurrenceRkey(nil) == nil)
        let long = String(repeating: "a", count: 31) + "z"
        #expect(occurrenceRkey(checkinId: long, date: "2026-10-18", n: 99)?.count == 46)
    }

    @Test func rkeysRoundTripInsideTheRecordKeyCharset() {
        let charset = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._:~-")
        for id in ["morning", "evening", "mood-sample", "weigh-in", "weekend-review", "a", "0", "a-1", "x--y", "3kp2abcdefghi",
                   String(repeating: "a", count: 31) + "z"] {
            for date in ["2026-01-01", "2026-02-28", "2026-10-18", "2026-12-31", "2028-02-29"] {
                for n in [1, 2, 9, 10, 42, 99] {
                    let rkey = occurrenceRkey(checkinId: id, date: date, n: n)
                    let back = CheckinModel.parseOccurrenceRkey(rkey)
                    #expect(back?.id == id && back?.date == date && back?.n == n)
                    #expect(rkey?.allSatisfy(charset.contains) == true)
                }
            }
        }
    }

    @Test func theNextNIsOnePastTheDaysHighest() {
        #expect(Self.m.nextOccurrenceN([], checkinId: "review", date: Self.TODAY) == 1)
        let recs = [B.occ("review", Self.TODAY, 1), B.occ("review", Self.TODAY, 2, finish: nil), B.occ("review", B.back(1), 5),
                    B.occ("other", Self.TODAY, 7)]
        #expect(Self.m.nextOccurrenceN(recs, checkinId: "review", date: Self.TODAY) == 3)
        #expect(Self.m.nextOccurrenceN(recs, checkinId: "review", date: B.back(1)) == 6)
        #expect(Self.m.nextOccurrenceN(recs, checkinId: "review", date: Self.m.dayKey(Self.NOW)) == 3)
        #expect(Self.m.nextOccurrenceN([B.occ("review", Self.TODAY, 99)], checkinId: "review", date: Self.TODAY) == nil)
        #expect(Self.m.nextOccurrenceN(recs, checkinId: "review", date: "not a day") == nil)
    }

    // MARK: Records

    @Test func readsAnOccurrence() throws {
        let rec = B.occ("evening", Self.TODAY, 1, answered: B.answers(B.water, B.water) + [5, .null], skipped: B.u(B.run),
                        entries: ["at://x/e/1"])
        let o = try #require(Self.m.readOccurrence(rec))
        #expect(o.checkin == "evening" && o.date == Self.TODAY && o.n == 1 && o.rkey == "evening-2026-10-18-1")
        #expect(o.answered == B.u(B.water) && o.skipped == B.u(B.run) && o.entries == ["at://x/e/1"])
        #expect(o.finished && o.finishedAt == rec.value["finishedAt"]?.stringValue && o.record == rec)
        #expect(Self.m.readOccurrence(OccurrenceRecord(bare: rec.value))?.rkey == "evening-2026-10-18-1")
    }

    @Test func fallsBackToTheRkeyThenTheURI() {
        #expect(Self.m.readOccurrence(OccurrenceRecord(rkey: "mood-sample-2026-10-18-2", value: ["answered": []]))?.checkin == "mood-sample")
        #expect(Self.m.readOccurrence(OccurrenceRecord(uri: "at://did:plc:test/app.ethogram.checkin/weigh-in-2026-10-14-1",
                                                       value: [:]))?.date == "2026-10-14")
        #expect(Self.m.readOccurrence(OccurrenceRecord(bare: ["rkey": "mood-sample-2026-10-18-2"]))?.n == 2)
    }

    @Test func readsAMalformedOccurrenceSafely() {
        func read(_ v: JSONObject) -> ReadOccurrence? { Self.m.readOccurrence(OccurrenceRecord(value: v)) }
        let placed: JSONObject = ["checkin": "evening", "date": .string(Self.TODAY), "n": 1]
        #expect(read(placed.merging(["finishedAt": "garbage"]) { $1 })?.finished == false)
        #expect(read(placed.merging(["answered": "x"]) { $1 })?.answered == [])
        #expect(Self.m.readOccurrence(nil) == nil)
        #expect(read([:]) == nil && read(["checkin": "evening"]) == nil)
        #expect(read(placed.merging(["checkin": "Evening"]) { $1 }) == nil)
        #expect(read(placed.merging(["n": 0]) { $1 }) == nil)
    }

    @Test func distinctStringsByCodeUnit() {
        #expect(CheckinModel.unique(["b", "", "a", "b", "é", "e\u{301}", "é", "K", "\u{212A}"]).map { Array($0.utf8) }
            == ["b", "a", "é", "e\u{301}", "K", "\u{212A}"].map { Array($0.utf8) })
        #expect(CheckinModel.unique([]).isEmpty)
    }

    /// Reading from a day on skips old records unread, and gives what reading
    /// them all and dropping the old ones does.
    @Test func occurrencesFromADayOn() {
        func rec(_ rkey: String, _ value: JSONObject) -> OccurrenceRecord {
            OccurrenceRecord(uri: "at://\(B.DID)/\(B.NS).checkin/\(rkey)", rkey: rkey, value: value)
        }
        let odd = [
            // The value's day wins over the key's, either way round.
            rec("evening-2026-10-01-1", ["checkin": "evening", "date": "2026-10-16", "n": 1]),
            rec("evening-2026-10-16-2", ["checkin": "evening", "date": "2026-10-01", "n": 1]),
            // A value that can't be read falls back to the key.
            rec("evening-2026-10-17-1", ["checkin": "evening", "date": "2026-09-31", "n": 1]),
            rec("evening-2026-10-17-2", ["date": "2026-10-17"]), rec("evening-2026-10-02-1", ["date": "2026-10-02"]),
            rec("evening-2026-10-17-3", ["checkin": "evening", "date": "", "n": 1]),
            rec("evening-2026-10-17-4", ["checkin": "evening", "date": "2026", "n": 1]),
            // Another check-in's key, and a key that is no occurrence's.
            rec("evening-2-2026-10-17-1", ["checkin": "evening-2", "date": "2026-10-17", "n": 1]),
            rec("3kabc", ["checkin": "evening", "date": "2026-10-18", "n": 3]), rec("3kabd", ["checkin": "evening", "date": "2026-10-03", "n": 3]),
        ]
        let records = B.RECORDS + odd
        for since in ["2026-10-12", "2026-10-17", "2026-10-19", "2026-01-01"] {
            let all = Self.m.occurrences(in: records, of: "evening").filter { $0.date >= since }
            #expect(Self.m.occurrences(in: records, of: "evening", since: since) == all, "\(since)")
        }
        #expect(Self.m.occurrences(in: odd, of: "evening", since: "2026-10-12").map { "\($0.date) \($0.n)" }
            == ["2026-10-16 1", "2026-10-17 1", "2026-10-17 2", "2026-10-17 3", "2026-10-17 4", "2026-10-18 3"])
    }

    /// All a streak asks: the days of those that were finished, as reading every
    /// one whole gives them.
    @Test func theDaysItWasFinished() {
        func rec(_ rkey: String?, _ value: JSONObject) -> OccurrenceRecord { OccurrenceRecord(rkey: rkey, value: value) }
        let done = B.iso("2026-10-16", "21:04")
        let odd = [
            rec("evening-2026-10-16-1", ["checkin": "evening", "date": "2026-10-16", "n": 1, "finishedAt": .string(done), "answered": [5, .null, "x", "x"]]),
            rec("evening-2026-10-16-2", ["checkin": "evening", "date": "2026-10-16", "n": 2, "finishedAt": .string(done)]),
            rec("evening-2026-10-15-1", ["checkin": "evening", "date": "2026-10-15", "n": 1]),
            rec("evening-2026-10-14-1", ["checkin": "evening", "date": "2026-10-14", "n": 1, "finishedAt": "garbage"]),
            rec("evening-2026-10-13-1", ["finishedAt": .string(done)]), rec("evening-2026-02-30-1", ["finishedAt": .string(done)]),
            // The record's own check-in wins over its key's, either way round.
            rec("3kabc", ["checkin": "evening", "date": "2026-10-12", "n": 1, "finishedAt": .string(done)]),
            rec("evening-2026-10-11-1", ["checkin": "morning", "date": "2026-10-11", "n": 1, "finishedAt": .string(done)]),
            rec("evening-2-2026-10-10-1", ["checkin": "evening-2", "date": "2026-10-10", "n": 1, "finishedAt": .string(done)]),
            OccurrenceRecord(uri: "at://\(B.DID)/\(B.NS).checkin/evening-2026-10-09-1", value: ["finishedAt": .string(done)]),
            rec(nil, [:]),
        ]
        #expect(Self.m.finishedDays(in: odd, of: "evening") == ["2026-10-16", "2026-10-16", "2026-10-13", "2026-10-12", "2026-10-09"])
        for id in ["evening", "morning", "evening-2", "Bad Id", ""] {
            let whole = Self.m.occurrences(in: B.RECORDS + odd, of: id).filter(\.finished).map(\.date)
            #expect(Self.m.finishedDays(in: B.RECORDS + odd, of: id).sorted() == whole.sorted(), "\(id)")
        }
    }

    // MARK: Local days

    @Test func days() {
        let m = Self.m
        #expect(m.dayKey(Self.NOW) == Self.TODAY && m.dayKey(Self.MON_AM) == Self.MONDAY)
        #expect(m.dayKey(B.at(Self.TODAY, "23:59")) == Self.TODAY && m.dayKey(B.at(Self.MONDAY, "00:00")) == Self.MONDAY)
        #expect(m.isDay("2028-02-29") && m.isDay("0100-01-01"))
        for bad in ["2026-02-29", "2026-13-01", "2026-1-01", "2026-10-18T00:00", "0050-01-01", "0099-12-31", "0000-01-01", "x"] {
            #expect(!m.isDay(bad), "\(bad)")
        }
        #expect(!m.isDay(nil))
        #expect(m.parseDay(Self.TODAY) == B.at(Self.TODAY, "00:00") && m.parseDay(Self.NOW) == B.at(Self.TODAY, "00:00"))
        #expect(m.parseDay("x") == nil)
        #expect(m.parseDay("2026-03-29").map(ISOTime.string) == "2026-03-29T00:00:00.000Z")
        #expect(m.parseDay("2026-10-25").map(ISOTime.string) == "2026-10-24T23:00:00.000Z")
    }

    @Test func dayArithmetic() {
        let m = Self.m
        #expect(m.addDays("2026-12-31", 1) == "2027-01-01" && m.addDays("2027-01-01", -1) == "2026-12-31")
        #expect(m.addDays("2026-03-01", -1) == "2026-02-28" && m.addDays("2028-03-01", -1) == "2028-02-29")
        #expect(m.addDays(Self.TODAY, 0) == Self.TODAY && m.addDays(Self.NOW, 1) == Self.MONDAY)
        #expect(m.addDays(Self.TODAY, 1.7) == Self.MONDAY)
        #expect(m.addDays(Self.TODAY, 365) == "2027-10-18" && m.addDays(Self.TODAY, -365) == "2025-10-18")
        #expect(m.addDays("x", 1) == nil && m.addDays(Self.TODAY, .nan) == nil && m.addDays(Self.TODAY, .infinity) == nil)
        #expect(m.isoWeekday(Self.TODAY) == 7 && m.isoWeekday(Self.MONDAY) == 1 && m.isoWeekday("2026-10-14") == 3)
        #expect(m.isoWeekday("x") == nil)
        #expect(m.weekStart(Self.TODAY) == "2026-10-12" && m.weekStart(Self.MONDAY) == Self.MONDAY)
        #expect(m.weekStart("2026-10-14") == "2026-10-12" && m.weekStart("2027-01-03") == "2026-12-28")
        #expect(m.weekStart("2026-03-01") == "2026-02-23")
        #expect(m.weekDays(Self.TODAY) == (0 ... 6).map { B.back(6 - $0) } && m.weekDays("x").isEmpty)
    }

    @Test func clockTimes() {
        let m = Self.m
        let read = ["07:00": 420, "7:00": 420, " 20:30 ": 1230, "00:00": 0, "23:59": 1439, "24:00": 1440]
        for (text, minutes) in read { #expect(CheckinModel.parseClock(text) == minutes, "\(text)") }
        for bad in ["24:01", "12:60", "7:5", "", "020:30"] { #expect(CheckinModel.parseClock(bad) == nil, "\(bad)") }
        #expect(CheckinModel.parseClock(nil) == nil)
        #expect(m.hhmm(m.atClock(Self.TODAY, "20:30")) == "20:30" && m.atClock(Self.TODAY, "20:30").map(m.dayKey) == Self.TODAY)
        #expect(m.hhmm(m.atClock(Self.TODAY, minutes: 1500)) == "01:00")
        #expect(m.atClock(Self.TODAY, minutes: 1500).map(m.dayKey) == Self.MONDAY)
        #expect(m.atClock("x", "10:00") == nil && m.atClock(Self.TODAY, "nope") == nil)
        #expect(m.atClock(Self.TODAY, minutes: -5) == nil && m.hhmm(nil) == nil)
        #expect(m.atClock("2026-03-29", "01:30").map(ISOTime.string) == "2026-03-29T01:30:00.000Z")
        #expect(m.atClock("2026-10-25", "01:30").map(ISOTime.string) == "2026-10-25T00:30:00.000Z")
    }

    /// 400 days from 1 January 2026 in six zones against zone-free arithmetic,
    /// then every rule that reads a clock on the days the clocks change.
    @Test(arguments: ["America/New_York", "Europe/London", "Australia/Sydney", "America/Santiago", "Pacific/Auckland", "Asia/Kolkata"])
    func daylightSaving(_ zone: String) throws {
        let cal = JSCalendar(timeZone: TimeZone(identifier: zone)!)
        let m = CheckinModel(cal: cal)
        let first = JSEpoch.daysFromCivil(year: 2026, month: 1, day: 1)
        func key(_ i: Int) -> String {
            let (y, month, day) = JSEpoch.civil(fromDays: first + i)
            return "\(y)-\(JSEpoch.pad2(month))-\(JSEpoch.pad2(day))"
        }
        var transitions: [String] = []
        for i in 0 ..< 400 {
            let k = key(i)
            #expect(m.addDays("2026-01-01", Double(i)) == k && m.addDays(k, 1) == key(i + 1) && m.addDays(key(i + 1), -1) == k)
            // 1 January 2026 was a Thursday.
            #expect(m.isoWeekday(k) == (i + 3) % 7 + 1)
            #expect(m.weekStart(k) == key(i - (i + 3) % 7))
            let start = try #require(m.parseDay(k))
            #expect(m.dayKey(start) == k && m.atClock(k, "23:59").map(m.dayKey) == k)
            if m.parseDay(key(i + 1)) != start.addingTimeInterval(86400) { transitions.append(k) }
        }
        #expect(transitions.count == (zone == "Asia/Kolkata" ? 0 : 2))

        for d in transitions {
            let noon = B.at(d, "12:00", cal: cal)
            let next = try #require(m.addDays(d, 1))
            let slot = try #require(m.occurrenceStates(B.checkin("day", ["kind": "count", "count": 1]), device: nil, records: [],
                                                       day: d, now: noon).first)
            #expect(slot.opensAt == m.parseDay(d) && slot.closesAt == m.parseDay(next))
            #expect([23.0, 25.0].contains(slot.closesAt.timeIntervalSince(try #require(slot.opensAt)) / 3600))
            for t in ["00:30", "01:30", "02:30", "03:30", "23:30"] {
                let at = m.occurrencesFor(B.checkin("t", ["kind": "times"]), device: B.times(t), day: d).first?.at
                #expect(at.map(m.dayKey) == d, "\(d) \(t)")
            }
            let five = m.occurrencesFor(B.checkin("t", ["kind": "times", "count": 5]),
                                        device: B.times("00:30", "01:30", "02:30", "03:30", "04:30"), day: d).compactMap(\.at)
            #expect(five.count == 5 && five == five.sorted())
            let id = "r-" + zone.lowercased().filter { ("a" ... "z").contains($0) }
            let four = m.occurrencesFor(B.checkin(id, ["kind": "random", "count": 4]), device: B.window("00:00", "06:00"), day: d)
                .compactMap(\.at)
            #expect(four.count == 4 && four == four.sorted() && four.allSatisfy { m.dayKey($0) == d })
            let ev = B.checkin("ev", ["kind": "times"])
            let late = try #require(m.occurrenceStates(ev, device: B.times("20:30"), records: [], day: d,
                                                       now: B.at(next, "11:59", cal: cal)).first)
            #expect(late.state == .due && late.catchUp && m.hhmm(late.closesAt) == "12:00" && m.dayKey(late.closesAt) == next)
            let run = (-10 ... 10).map { B.occ("ev", m.addDays(d, Double($0))!, 1) }
            #expect(m.streak(ev, records: run, today: m.addDays(d, 10)!).length == 21)
            let inWeek = run.filter { m.weekStart($0.value["date"]!.stringValue!) == m.weekStart(d) }.count
            let week = m.slotProgress(B.checkin("ev", ["kind": "count", "count": 7, "period": "week"]), device: nil, records: run,
                                      day: d, now: noon)
            #expect(week.done == inWeek)
        }
    }

    // MARK: Schedules

    @Test func normalizesASchedule() {
        func read(_ s: JSONObject?) -> NormalizedSchedule { CheckinModel.normalizeSchedule(s.map(CheckinSchedule.init)) }
        #expect(read(nil) == NormalizedSchedule(kind: .anytime))
        #expect(read(["kind": "hourly"]).kind == .anytime)
        let counts: [(JSONValue, Int)] = [(0, 1), (30, 24), (2.5, 1), ("3", 1), (3, 3)]
        for (count, want) in counts { #expect(read(["kind": "count", "count": count]).count == want) }
        #expect(read(["kind": "count", "period": "month"]).period == .day)
        #expect(read(["kind": "count", "period": "week"]).period == .week)
        #expect(read(["kind": "times", "days": [7, 1, 1, 9, 0, "x", 3.5]]).days == [1, 7])
    }

    @Test func runsOnItsWeekdays() {
        let m = Self.m
        #expect(m.runsOn(B.weekdays, "2026-10-16") && m.runsOn(B.weekdays, Self.MONDAY))
        #expect(!m.runsOn(B.weekdays, "2026-10-17") && !m.runsOn(B.weekdays, Self.TODAY))
        #expect(m.runsOn(B.checkin("x", ["kind": "times", "days": [9]]), "2026-10-17"))
        #expect(m.runsOn(B.checkin("x", ["kind": "count", "days": [1]]), Self.TODAY))
        #expect(m.runsOn(B.checkin("x", ["kind": "anytime", "days": [1]]), Self.TODAY))
        #expect(!m.runsOn(B.evening, "x"))
    }

    @Test func pauses() {
        let m = Self.m
        #expect(m.isPaused(B.moodSample, now: Self.NOW, pausedUntil: nil) && !m.isPaused(B.evening, now: Self.NOW, pausedUntil: nil))
        #expect(m.isPaused(B.evening, now: Self.NOW, pausedUntil: "2026-10-25T00:00:00.000Z"))
        #expect(!m.isPaused(B.evening, now: Self.NOW, pausedUntil: "2026-10-01T00:00:00.000Z"))
        #expect(!m.isPaused(B.evening, now: Self.NOW, pausedUntil: "garbage"))
        #expect(!m.isPaused(B.evening, now: nil, pausedUntil: "2026-10-25T00:00:00.000Z"))
        #expect(m.isPaused(B.moodSample, now: nil, pausedUntil: nil) && !m.isPaused(nil, now: Self.NOW, pausedUntil: nil))
    }

    // MARK: Seeded random moments

    @Test func seeds() {
        let seeds: [(String, String, UInt32)] = [
            ("mood-sample", "2026-10-18", 4_041_516_563), ("mood-sample", "2026-10-19", 4_024_738_944),
            ("a", "2026-10-18", 4_206_221_242), ("evening", "2026-01-01", 543_050_783), ("night", "2026-10-18", 3_991_405_377),
            ("x", "2026-10-18", 743_890_927), ("é", "2026-10-18", 2_933_967_042), ("😀", "2026-10-18", 432_282_814),
        ]
        for (id, date, want) in seeds { #expect(CheckinPRNG.seed(id: id, date: date) == want, "\(id) \(date)") }
    }

    @Test func theGeneratorsNumbers() {
        func first(_ n: Int, _ seed: UInt32) -> [Double] {
            var r = CheckinPRNG.LCG(seed: seed)
            return (0 ..< n).map { _ in r.next() }
        }
        #expect(first(5, 12345) == [0.02040268573909998, 0.01654784823767841, 0.5431557944975793, 0.6349040560889989, 0.9100295137614012])
        #expect(first(3, 7) == [0.23878083983436227, 0.9134932646993548, 0.6124916663393378])
        #expect(first(3, 0) == [0.23606797284446657, 0.278566908556968, 0.8195337599609047])
        let fifty = first(50, 12345)
        #expect(fifty.allSatisfy { (0 ..< 1).contains($0) } && Set(fifty).count == 50)
    }

    @Test func drawsItsMoments() {
        func draw(_ id: String, _ date: String, _ count: Int?, _ from: String? = nil, _ to: String? = nil) -> [Int] {
            CheckinModel.randomMinutes(id: id, date: date, count: count,
                                       window: from == nil && to == nil ? nil : CheckinWindow(from: from, to: to))
        }
        let day = "2026-10-18"
        #expect(draw("mood-sample", day, 3, "10:00", "20:00") == [701, 868, 1115])
        #expect(draw("mood-sample", "2026-10-19", 3) == [667, 945, 1037])
        #expect(draw("night", day, 3, "20:00", "02:00") == [1237, 1400, 1509])
        #expect(draw("mood-sample", day, 3, "22:00", "02:00") == [1360, 1427, 1526])
        #expect(draw("tight", day, 24, "10:00", "10:10") == [600, 600, 600, 601, 601, 602, 602, 603, 603, 604, 604, 604, 605, 605,
                                                              605, 606, 606, 607, 607, 608, 608, 609, 609, 609])
        #expect(draw("x", day, 0) == [769] && draw("x", day, nil).count == 1 && draw("x", day, 99).count == 24)
        #expect(draw("energy", day, 3, "10:00", "20:00") == [699, 825, 1154])
        #expect(draw("mood-sample", day, 1) == [905])
        #expect(draw("mood-sample", day, 5, "08:30", "21:45") == [591, 723, 919, 1108, 1198])
        #expect(draw("a", day, 3, "10:00", "24:00") == [636, 1021, 1246])
        #expect(draw("a", day, 3, "24:00", "10:00") == [625, 901, 1061])
        #expect(Set((0 ..< 30).map { draw("mood-sample", Self.m.addDays("2026-10-01", Double($0))!, 3, "10:00", "20:00") }).count == 30)
    }

    @Test func plansItsRandomMoments() throws {
        func iso(_ d: CheckinDevice?, _ day: String = B.TODAY, _ c: CheckinDef = B.moodLive) -> [String] {
            Self.m.occurrencesFor(c, device: d, day: day).map { ISOTime.string($0.at!) }
        }
        let day = Self.m.occurrencesFor(B.moodLive, device: B.devR, day: Self.TODAY)
        #expect(iso(B.devR) == ["2026-10-18T10:41:00.000Z", "2026-10-18T13:28:00.000Z", "2026-10-18T17:35:00.000Z"])
        #expect(day.map(\.slot) == [1, 2, 3] && day.map(\.n) == [1, 2, 3] && day.allSatisfy { $0.kind == .random })
        #expect(day.map(\.rkey) == (1 ... 3).map { "mood-sample-2026-10-18-\($0)" })
        for (i, slot) in day.enumerated() {
            let minutes = Int(try #require(slot.at).timeIntervalSince(B.at(Self.TODAY, "00:00")) / 60)
            #expect((600 + 200 * i + 20 ..< 600 + 200 * i + 180).contains(minutes), "the middle of its third")
        }
        // The web's own spelling, and windows that fall back.
        let web = try JSONDecoder().decode(CheckinDevice.self, from: Data(#"{"window":{"start":"10:00","end":"20:00"}}"#.utf8))
        for d in [web, nil, B.window("nope", nil), B.window("09:00", "09:00")] { #expect(iso(d) == iso(B.devR)) }
        #expect(iso(B.window("22:00", "02:00")) == ["2026-10-18T21:40:00.000Z", "2026-10-18T22:47:00.000Z", "2026-10-19T00:26:00.000Z"])
        #expect(Self.m.occurrencesFor(B.moodLive, device: B.window("22:00", "02:00"), day: Self.TODAY).allSatisfy { $0.date == Self.TODAY })
        let monday = B.checkin("mood-sample", ["kind": "random", "count": 3, "days": [1]])
        #expect(Self.m.occurrencesFor(monday, device: B.devR, day: Self.TODAY).isEmpty)
        // A draw inside the hour the clocks skip lands past it, in order.
        let small = B.window("00:00", "06:00")
        #expect(iso(small, "2026-03-29") == ["2026-03-29T00:14:00.000Z", "2026-03-29T02:03:00.000Z", "2026-03-29T04:10:00.000Z"])
        #expect(iso(small, "2026-03-29", B.checkin("mood", ["kind": "random", "count": 3]))
            == ["2026-03-29T01:41:00.000Z", "2026-03-29T01:43:00.000Z", "2026-03-29T03:32:00.000Z"])
    }

    // MARK: Planned slots

    @Test func plansTimes() throws {
        func plan(_ c: CheckinDef, _ d: CheckinDevice?, _ day: String = B.TODAY) -> [CheckinSlot] {
            Self.m.occurrencesFor(c, device: d, day: day)
        }
        func clocks(_ s: [CheckinSlot]) -> [String?] { s.map { Self.m.hhmm($0.at) } }
        #expect(plan(B.morning, B.devM) == [CheckinSlot(checkin: "morning", kind: .times, slot: 1, date: Self.TODAY, n: 1,
                                                        rkey: "morning-2026-10-18-1", at: B.at(Self.TODAY, "07:00"), period: .day,
                                                        periodStart: Self.TODAY)])
        #expect(clocks(plan(B.checkin("two", ["kind": "times", "count": 2]), B.times("20:30", "07:00", "07:00"))) == ["07:00", "20:30"])
        #expect(plan(B.morning, B.times("07:00", "20:30")).count == 1)
        #expect(clocks(plan(B.checkin("three", ["kind": "times", "count": 3]), B.times("07:00"))) == ["07:00", nil, nil])
        #expect(clocks(plan(B.evening, nil)) == [nil] && clocks(plan(B.evening, CheckinDevice())) == [nil])
        #expect(clocks(plan(B.evening, B.times("7:5", "25:00", "abc", "24:00"))) == [nil])
        #expect(clocks(plan(B.evening, B.times("7:05"))) == ["07:05"])
        #expect(plan(B.weekdays, B.devE, "2026-10-17").isEmpty && plan(B.weekdays, B.devE, Self.MONDAY).count == 1)
        for bad in [CheckinDef(raw: [:]), B.checkin("Bad Id", ["kind": "times"]), CheckinDef(raw: ["id": 7])] {
            #expect(plan(bad, B.devE).isEmpty)
        }
        #expect(plan(B.evening, B.devE, "not a day").isEmpty)
    }

    @Test func plansCounts() {
        func plan(_ c: CheckinDef, _ day: String = B.TODAY) -> [CheckinSlot] { Self.m.occurrencesFor(c, device: nil, day: day) }
        let week = plan(B.weighIn)
        #expect(week.count == 2 && week.allSatisfy { $0.date == nil && $0.n == nil && $0.rkey == nil && $0.at == nil })
        #expect(week.allSatisfy { $0.period == .week && $0.periodStart == "2026-10-12" })
        #expect(plan(B.weighIn, "2026-10-12")[0].periodStart == "2026-10-12" && plan(B.weighIn, Self.MONDAY)[0].periodStart == Self.MONDAY)
        let daily = plan(B.checkin("water-check", ["kind": "count", "count": 3]))
        #expect(daily.map(\.n) == [1, 2, 3] && daily.allSatisfy { $0.date == Self.TODAY && $0.at == nil && $0.period == .day })
        #expect(plan(B.checkin("c", ["kind": "count", "count": 1, "days": [1]])).count == 1)
        #expect(plan(B.review).isEmpty && plan(B.checkin("x", ["kind": "later-kind", "count": 4])).isEmpty)
    }

    // MARK: States

    @Test func theEveningAndItsCatchUp() throws {
        func ev(_ r: [OccurrenceRecord], _ now: Date) -> SlotState { Self.states(B.evening, B.devE, r, Self.TODAY, now)[0] }
        let done = Self.states(B.morning, B.devM, B.RECORDS, Self.TODAY, Self.NOW)[0]
        #expect(done.state == .done && done.occurrence?.finishedAt == B.iso(Self.TODAY, "07:12"))
        let e = ev(B.RECORDS, Self.NOW)
        #expect(e.state == .upcoming && !e.catchUp && e.record == nil && e.slot.n == 1 && e.slot.rkey == "evening-2026-10-18-1")
        #expect(e.opensAt.map(ISOTime.string) == "2026-10-18T19:30:00.000Z" && ISOTime.string(e.closesAt) == "2026-10-19T11:00:00.000Z")
        #expect(ev(B.RECORDS, B.at(Self.TODAY, "20:30")).state == .due && ev(B.RECORDS, B.at(Self.TODAY, "23:59")).state == .due)
        let late = ev(B.RECORDS, Self.MON_AM)
        #expect(late.state == .due && late.catchUp && late.slot.date == Self.TODAY)
        #expect(ev(B.RECORDS, B.at(Self.MONDAY, "11:59")).state == .due && ev(B.RECORDS, B.at(Self.MONDAY, "12:00")).state == .missed)
        #expect(ev(B.RECORDS, B.at("2026-10-17", "10:00")).state == .upcoming)

        let started = B.tonight(B.answers(B.water, B.stretch))
        #expect(ev(started, B.at(Self.TODAY, "21:00")).state == .inProgress)
        #expect(ev(started, Self.MON_AM).state == .inProgress && ev(started, Self.MON_AM).catchUp)
        #expect(ev(started, B.at(Self.MONDAY, "12:00")).state == .missed)
        #expect(ev(B.tonight(start: "20:20"), Self.NOW).state == .inProgress)
        #expect(ev(B.tonight(finish: "21:14"), B.at("2026-10-21", "09:00")).state == .done)
    }

    @Test func aCatchUpEndsWhenTheNextOneOpens() {
        let missed = B.RECORDS.filter { $0.rkey != "morning-2026-10-18-1" }
        let late = Self.states(B.morning, B.devM, missed, Self.TODAY, B.at(Self.MONDAY, "06:59"))[0]
        #expect(late.state == .due && late.catchUp && late.closesAt == B.at(Self.MONDAY, "07:00"))
        #expect(Self.states(B.morning, B.devM, missed, Self.TODAY, B.at(Self.MONDAY, "07:00"))[0].state == .missed)
        #expect(Self.states(B.morning, B.devM, B.RECORDS, Self.MONDAY, B.at(Self.MONDAY, "06:00"))[0].state == .upcoming)
        #expect(Self.states(B.morning, B.devM, B.RECORDS, Self.MONDAY, Self.MON_AM)[0].state == .due)
        #expect(Self.states(B.weekdays, B.times("07:00"), [], "2026-10-16", B.at("2026-10-17", "11:59"))[0].catchUp)
    }

    @Test func twoTimesADay() {
        let lunch = B.checkin("lunch", ["kind": "times", "count": 2])
        let dev = B.times("12:00", "18:00")
        func at(_ hm: String, _ r: [OccurrenceRecord] = []) -> [SlotState] {
            Self.states(lunch, dev, r, B.TODAY, B.at(B.TODAY, hm))
        }
        #expect(at("13:00").map(\.state) == [.due, .upcoming])
        #expect(at("18:30").map(\.state) == [.missed, .due] && at("18:30")[0].closesAt == B.at(Self.TODAY, "18:00"))
        let begun = at("18:30", [B.occ("lunch", Self.TODAY, 1, start: "17:55", finish: nil)])
        #expect(begun.map(\.state) == [.inProgress, .due] && begun[0].closesAt == B.at(Self.TODAY, "18:55"))
        #expect(Self.states(lunch, B.times("12:00"), [], Self.TODAY, B.at(Self.TODAY, "09:00")).map(\.state) == [.upcoming, .open])
        let extra = at("19:00", [B.occ("lunch", Self.TODAY, 3)])
        #expect(extra.count == 3 && extra[2].extra && extra[2].state == .done && !extra[0].extra)
        #expect(Self.states(B.weekdays, B.times("07:00"), [B.occ("work", Self.TODAY, 1, finish: nil)], Self.TODAY, Self.NOW)[0].extra)
    }

    @Test func anAbandonedMorningClosesWhenTheEveningOpens() {
        let twice = B.checkin("twice-daily", ["kind": "times", "count": 2])
        let dev = B.times("07:00", "20:30")
        let left = [B.occ("twice-daily", Self.TODAY, 1, start: "07:05", finish: nil)]
        let nine = B.at(Self.TODAY, "21:00")
        let slots = Self.states(twice, dev, left, Self.TODAY, nine)
        #expect(slots.map(\.state) == [.missed, .due] && slots[0].closesAt == B.at(Self.TODAY, "20:30"))
        #expect(Self.states(twice, dev, left, Self.TODAY, B.at(Self.TODAY, "12:00"))[0].state == .inProgress)
        #expect(Self.next(twice, dev, left, nine)?.slot.n == 2 && Self.start(twice, dev, left, nine)?.n == 2)
        let evening = Self.states(twice, dev, [B.occ("twice-daily", Self.TODAY, 2, start: "20:35", finish: nil)], Self.TODAY,
                                  B.at(Self.MONDAY, "06:30"))
        #expect(evening[1].state == .inProgress && evening[1].catchUp)
    }

    @Test func pausedSlots() {
        let half = B.at(Self.TODAY, "20:31")
        func ev(_ c: CheckinDef, _ r: [OccurrenceRecord], _ now: Date, _ until: String? = nil) -> SlotState {
            Self.states(c, B.devE, r, Self.TODAY, now, CheckinOptions(pausedUntil: until))[0]
        }
        #expect(ev(B.evening, B.RECORDS, half, "2026-10-25T00:00:00.000Z").state == .paused)
        #expect(ev(B.evening, B.RECORDS, half, "2026-10-01T00:00:00.000Z").state == .due)
        #expect(ev(B.paused(B.evening), B.tonight(finish: "21:14"), Self.NOW).state == .done)
        let late = ev(B.paused(B.evening), B.RECORDS, Self.MON_AM)
        #expect(late.state == .paused && !late.catchUp)
        // Records that don't read are ignored.
        let junk = [OccurrenceRecord(value: [:]), OccurrenceRecord(value: ["checkin": "evening"])]
        #expect(ev(B.evening, junk, Self.NOW).state == .upcoming)
    }

    @Test func randomMomentsWait() {
        func mood(_ r: [OccurrenceRecord], _ now: Date) -> [SlotState] { Self.states(B.moodLive, B.devR, r, Self.TODAY, now) }
        let (d1, d2, d3) = (Self.draws[0], Self.draws[1], Self.draws[2])
        #expect(mood([], B.plus(d1, -1)).allSatisfy { $0.state == .upcoming })
        #expect(mood([], B.plus(d1, 1)).map(\.state) == [.waiting, .upcoming, .upcoming])
        #expect(mood([], B.plus(d2, 1)).map(\.state) == [.missed, .waiting, .upcoming])
        #expect(mood([], B.at(Self.TODAY, "23:59"))[2].state == .waiting)
        let after = mood([], B.at(Self.MONDAY, "00:00"))
        #expect(after[2].state == .missed && after.allSatisfy { !$0.catchUp })
        func hm(_ d: Date) -> String { Self.m.hhmm(d)! }
        let first = B.occ("mood-sample", Self.TODAY, 1, start: hm(B.plus(d1, 2)), finish: hm(B.plus(d1, 3)))
        #expect(mood([first], B.plus(d2, 1)).map(\.state) == [.done, .waiting, .upcoming])
        let second = B.occ("mood-sample", Self.TODAY, 2, start: hm(B.plus(d2, 2)), finish: nil)
        #expect(mood([second], B.plus(d3, 5))[1].state == .inProgress)
        #expect(Self.states(B.moodSample, B.devR, [], Self.TODAY, B.plus(d2, 1)).allSatisfy { $0.state == .paused })
    }

    @Test func aWeeklyCountsSlots() {
        func week(_ r: [OccurrenceRecord], _ day: String, _ now: Date) -> [SlotState] { Self.states(B.weighIn, nil, r, day, now) }
        let wed = [B.occ("weigh-in", "2026-10-14", 1, start: "07:20", finish: "07:21")]
        let w = week(wed, Self.TODAY, Self.NOW)
        #expect(w[0].state == .done && w[0].slot.date == "2026-10-14" && w[0].slot.rkey == "weigh-in-2026-10-14-1")
        #expect(w[1].state == .open && w[1].slot.date == nil)
        #expect(w.allSatisfy { $0.opensAt.map(ISOTime.string) == "2026-10-11T23:00:00.000Z" })
        #expect(w.allSatisfy { ISOTime.string($0.closesAt) == "2026-10-18T23:00:00.000Z" })
        #expect(week(wed, Self.TODAY, B.at(Self.MONDAY, "00:00"))[1].state == .missed)
        #expect(week(wed, Self.MONDAY, Self.MON_AM).map(\.state) == [.open, .open])
        #expect(week(wed, "2026-10-26", Self.NOW).map(\.state) == [.upcoming, .upcoming])
        #expect(week([B.occ("weigh-in", "2026-10-15", 1, finish: nil)], Self.TODAY, Self.NOW)[0].state == .inProgress)
        let three = week(["12", "14", "16"].map { B.occ("weigh-in", "2026-10-\($0)", 1) }, Self.TODAY, Self.NOW)
        #expect(three.map(\.state) == [.done, .done, .done] && three[2].extra && three[2].slot.date == "2026-10-16")
        #expect(week([B.occ("weigh-in", "2026-10-11", 1)], Self.TODAY, Self.NOW).allSatisfy { $0.state == .open })
    }

    @Test func aDailyCountAndAnytime() {
        let water = B.checkin("water-check", ["kind": "count", "count": 3])
        let gaps = Self.states(water, nil, [B.occ("water-check", Self.TODAY, 1), B.occ("water-check", Self.TODAY, 3, finish: nil)],
                               Self.TODAY, B.at(Self.TODAY, "15:00"))
        #expect(gaps.map(\.state) == [.done, .inProgress, .open] && gaps[1].slot.n == 3)
        #expect(gaps[2].slot.n == 4 && gaps[2].slot.rkey == "water-check-2026-10-18-4")
        #expect(Self.states(B.review, nil, [], Self.TODAY, Self.NOW).isEmpty)
        let two = [B.occ("weekend-review", Self.TODAY, 1), B.occ("weekend-review", Self.TODAY, 2, finish: nil),
                   B.occ("weekend-review", B.back(1), 1)]
        let r = Self.states(B.review, nil, two, Self.TODAY, Self.NOW)
        #expect(r.map(\.state) == [.done, .inProgress] && r.allSatisfy { $0.extra && $0.opensAt == nil })
        #expect(Self.states(B.review, nil, [two[1]], Self.TODAY, Self.MON_AM)[0].state == .missed)
    }

    // MARK: Catch-up

    @Test func lastNight() throws {
        func catchUp(_ r: [OccurrenceRecord], _ now: Date, later: [String]? = nil, _ c: CheckinDef = B.evening) -> CatchUp? {
            Self.m.catchUpFor(c, device: B.devE, records: r, now: now, opts: CheckinOptions(later: later))
        }
        let noon = B.at(Self.MONDAY, "12:00")
        let none = try #require(catchUp(B.RECORDS, Self.MON_AM))
        #expect(none.reason == .unfinished && none.date == Self.TODAY && none.until == noon && none.later.isEmpty)
        #expect(none.occurrence.slot.rkey == "evening-2026-10-18-1" && none.occurrence.state == .due)
        #expect(catchUp(B.RECORDS, noon) == nil && catchUp(B.RECORDS, Self.NOW) == nil)
        #expect(catchUp(B.tonight(B.answers(B.water)), Self.MON_AM)?.occurrence.state == .inProgress)

        // Finished at 21:14 with Garden log put off (D3).
        let done = B.tonight(B.answers(B.water, B.stretch, B.mood, B.run, B.strength), finish: "21:14")
        #expect(catchUp(done, Self.MON_AM) == nil)
        let left = try #require(catchUp(done, Self.MON_AM, later: B.u(B.garden)))
        #expect(left.reason == .later && left.later == B.u(B.garden) && left.date == Self.TODAY)
        #expect(left.occurrence.state == .done && left.until == noon)
        let q = Self.m.queueFor(B.evening, occurrence: left.occurrence.record, trackers: B.TRACKERS, entriesByTracker: B.ENTRIES,
                                later: left.later, day: Self.MONDAY)
        #expect(q == [QueueItem(uri: B.garden.uri, tracker: B.garden, later: true)])
        #expect(catchUp(done, noon, later: B.u(B.garden)) == nil)

        #expect(Self.m.catchUpFor(B.moodLive, device: B.devR, records: [], now: Self.MON_AM) == nil)
        #expect(catchUp([], Self.MON_AM, B.weighIn) == nil && catchUp([], Self.MON_AM, B.review) == nil)
        #expect(catchUp(B.RECORDS, Self.MON_AM, B.paused(B.evening)) == nil)
    }

    // MARK: The hero

    @Test func theNextOccurrence() throws {
        let ev = try #require(Self.next(B.evening, B.devE, B.RECORDS, Self.NOW))
        #expect(ev.state == .upcoming && Self.m.hhmm(ev.slot.at) == "20:30" && ev.slot.date == Self.TODAY && ev.rank == 4)
        let mo = try #require(Self.next(B.morning, B.devM, B.RECORDS, Self.NOW))
        #expect(mo.state == .upcoming && mo.slot.date == Self.MONDAY && Self.m.hhmm(mo.slot.at) == "07:00")
        #expect(Self.next(B.evening, B.devE, B.RECORDS, B.at(Self.TODAY, "20:31"))?.state == .due)
        #expect(Self.next(B.review, nil, [], Self.NOW) == nil && Self.next(B.moodSample, B.devR, [], Self.NOW) == nil)
        #expect(Self.next(B.moodSample, B.devR, [B.occ("mood-sample", Self.TODAY, 1, finish: nil)], Self.NOW)?.state == .inProgress)
        let week = Self.next(B.weighIn, nil, [], Self.NOW)
        #expect(week?.state == .open && week?.rank == 5)
        let met = Self.next(B.weighIn, nil, [B.occ("weigh-in", "2026-10-13", 1), B.occ("weigh-in", "2026-10-15", 1)], Self.NOW)
        #expect(met?.state == .upcoming && met?.slot.periodStart == Self.MONDAY && met?.opensAt == B.at(Self.MONDAY, "00:00"))
        let (nine, friday) = (B.times("09:00"), B.at("2026-10-16", "10:00"))
        #expect(Self.next(B.weekdays, nine, [], friday)?.slot.date == "2026-10-16")
        #expect(Self.next(B.weekdays, nine, [B.occ("work", "2026-10-16", 1)], friday)?.slot.date == Self.MONDAY)
        #expect(Self.next(B.checkin("z", ["kind": "times", "days": [3]]), nine, [], Self.NOW)?.slot.date == "2026-10-21")
    }

    @Test func ranksTheCheckins() {
        func rank(_ now: Date, _ r: [OccurrenceRecord] = B.RECORDS, _ list: [CheckinDef] = B.CHECKINS) -> [RankedCheckin] {
            Self.m.rankCheckins(list, devices: .map(B.DEVICES), records: r, now: now)
        }
        func ids(_ r: [RankedCheckin]) -> [String?] { r.map(\.checkin.id) }
        #expect(ids(rank(Self.NOW)) == ["evening", "morning", "weigh-in", "mood-sample", "weekend-review"])
        #expect(rank(Self.NOW).map(\.rank) == [4, 4, 5, 6, 6])
        func soonest(_ now: Date) -> RankedCheckin? {
            Self.m.soonestCheckin(B.CHECKINS, devices: .map(B.DEVICES), records: B.RECORDS, now: now)
        }
        #expect(soonest(Self.NOW)?.checkin.id == "evening" && soonest(B.at(Self.TODAY, "20:31"))?.next?.state == .due)
        #expect(ids(rank(Self.MON_AM)).prefix(2) == ["morning", "evening"] && rank(Self.MON_AM)[1].next?.catchUp == true)
        #expect(rank(Self.MON_AM)[1].rank == CheckinModel.catchUpRank)
        #expect(ids(rank(B.at(Self.MONDAY, "06:00")))[0] == "evening")
        let both = B.RECORDS + [B.occ("morning", Self.MONDAY, 1, start: "07:05", finish: nil)]
        #expect(Self.m.rankCheckins(B.CHECKINS, devices: .map(B.DEVICES), records: both, now: B.at(Self.MONDAY, "06:59")).count == 5)
        #expect(ids(rank(B.at(Self.MONDAY, "20:31"), both))[0] == "morning")
        #expect(ids(rank(Self.NOW, B.RECORDS, [B.weighIn, B.evening]))[0] == "evening")
        #expect(ids(rank(Self.NOW, B.RECORDS, [CheckinDef(raw: [:]), CheckinDef(raw: ["id": "Bad Id"]), B.evening])) == ["evening"])
        #expect(rank(Self.NOW, B.RECORDS, []).isEmpty)
        #expect(Self.m.rankCheckins(B.CHECKINS, devices: nil, records: B.RECORDS, now: Self.NOW).count == 5)
        #expect(ids(Self.m.rankCheckins(B.CHECKINS, devices: .function { B.DEVICES[$0] }, records: B.RECORDS, now: Self.NOW))[0] == "evening")
    }

    @Test func ranksTheSingleton() {
        func singleton(_ until: String?) -> CheckinsValue {
            var v = CheckinsValue(raw: ["checkins": .array(B.CHECKINS.map(\.json))])
            v.pausedUntil = until
            return v
        }
        let paused = singleton("2026-10-25T00:00:00.000Z")
        let all = Self.m.rankCheckins(paused, devices: .map(B.DEVICES), records: B.RECORDS, now: Self.NOW)
        #expect(all.count == 5 && all.allSatisfy { $0.next == nil && $0.rank == CheckinModel.noRank })
        #expect(Self.m.soonestCheckin(paused, devices: .map(B.DEVICES), records: B.RECORDS, now: Self.NOW) == nil)
        #expect(Self.m.soonestCheckin(singleton(nil), devices: .map(B.DEVICES), records: B.RECORDS, now: Self.NOW)?.checkin.id == "evening")
        #expect(Self.m.soonestCheckin(CheckinsValue(raw: [:]), devices: nil, records: B.RECORDS, now: Self.NOW) == nil)
    }

    // MARK: Start

    @Test func whatStartDoes() {
        #expect(Self.start(B.evening, B.devE, B.RECORDS, Self.NOW) == StartTarget(date: Self.TODAY, n: 1, rkey: "evening-2026-10-18-1"))
        #expect(Self.start(B.evening, B.devE, B.tonight(), B.at(Self.TODAY, "21:00"))?.resume == true)
        #expect(Self.start(B.morning, B.devM, B.RECORDS, Self.NOW) == nil)
        #expect(Self.start(B.evening, B.devE, B.RECORDS, Self.MON_AM)?.date == Self.TODAY)
        #expect(Self.start(B.review, nil, [], Self.NOW) == StartTarget(date: Self.TODAY, n: 1, rkey: "weekend-review-2026-10-18-1"))
        #expect(Self.start(B.review, nil, [B.occ("weekend-review", Self.TODAY, 1), B.occ("weekend-review", Self.TODAY, 2)], Self.NOW)?.n == 3)
        #expect(Self.start(B.weighIn, nil, [B.occ("weigh-in", "2026-10-14", 1)], Self.NOW)?.rkey == "weigh-in-2026-10-18-1")
        #expect(Self.start(B.weighIn, nil, [B.occ("weigh-in", Self.TODAY, 1)], Self.NOW)?.n == 2)
        #expect(Self.start(B.moodSample, B.devR, [], Self.NOW) == nil)
        #expect(Self.start(B.moodLive, B.devR, [], B.at(Self.TODAY, "09:00"))?.n == 1)
    }

    // MARK: Slot progress

    @Test func slotProgress() {
        func progress(_ c: CheckinDef, _ d: CheckinDevice?, _ r: [OccurrenceRecord], _ day: String = B.TODAY, _ now: Date = B.NOW)
            -> SlotProgress { Self.m.slotProgress(c, device: d, records: r, day: day, now: now) }
        let (d1, d2) = (Self.draws[0], Self.draws[1])
        let one = B.occ("mood-sample", Self.TODAY, 1, start: Self.m.hhmm(d1)!, finish: Self.m.hhmm(B.plus(d1, 1))!)
        #expect(progress(B.moodLive, B.devR, [one], Self.TODAY, B.plus(d2, 1))
            == SlotProgress(period: .day, periodStart: Self.TODAY, total: 3, done: 1, upcoming: 1, waiting: 1))
        let wed = B.occ("weigh-in", "2026-10-14", 1)
        #expect(progress(B.weighIn, nil, [wed]) == SlotProgress(period: .week, periodStart: "2026-10-12", total: 2, done: 1, open: 1))
        #expect(progress(B.weighIn, nil, [wed, B.occ("weigh-in", Self.TODAY, 1)]).met)
        #expect(progress(B.weighIn, nil, [wed], Self.MONDAY, Self.MON_AM).done == 0)
        let extra = progress(B.weighIn, nil, ["12", "13", "14"].map { B.occ("weigh-in", "2026-10-\($0)", 1) })
        #expect(extra.total == 2 && extra.done == 3 && extra.met)
        let any = progress(B.review, nil, [B.occ("weekend-review", Self.TODAY, 1)])
        #expect(any.total == 0 && any.done == 1 && !any.met)
        #expect(progress(B.moodSample, B.devR, []).paused == 3)
        #expect(progress(B.evening, B.devE, B.RECORDS).upcoming == 1)
        #expect(progress(B.evening, B.devE, B.RECORDS, Self.TODAY, B.at(Self.TODAY, "20:31")).due == 1)
        #expect(progress(CheckinDef(raw: [:]), B.devE, B.RECORDS).total == 0)
        #expect(progress(B.evening, B.devE, B.RECORDS, "x").periodStart == nil)
    }

    // MARK: The queue

    static func queue(_ c: CheckinDef?, _ o: OccurrenceRecord?, _ entries: [String: [EntryRef]] = B.ENTRIES, later: [String] = [],
                      day: String? = B.TODAY, trackers: [TrackerRef] = B.TRACKERS) -> [String] {
        m.queueFor(c, occurrence: o, trackers: trackers, entriesByTracker: entries, later: later, day: day).map(\.uri)
    }

    static func progress(_ c: CheckinDef?, _ o: OccurrenceRecord?, _ entries: [String: [EntryRef]] = B.ENTRIES, later: [String] = [],
                         day: String? = B.TODAY) -> QueueProgress {
        m.progressFor(c, occurrence: o, trackers: B.TRACKERS, entriesByTracker: entries, later: later, day: day)
    }

    /// Tonight, with Water and Stretch answered.
    static let two = B.occ("evening", B.TODAY, 1, answered: B.answers(B.water, B.stretch), finish: nil)
    static let fourLeft = B.u(B.mood, B.run, B.strength, B.garden)

    @Test func whatIsStillToAsk() {
        #expect(Self.queue(B.evening, nil) == B.u(B.water, B.stretch, B.mood, B.run, B.strength, B.garden))
        #expect(Self.progress(B.evening, nil) == QueueProgress(toGo: 6, total: 6, position: 1, seconds: 120))
        #expect(Self.queue(B.evening, Self.two) == Self.fourLeft)
        #expect(Self.progress(B.evening, Self.two) == QueueProgress(toGo: 4, done: 2, total: 6, answered: 2, position: 3, seconds: 80))
        let no = B.occ("evening", Self.TODAY, 1, answered: B.answers(B.water, B.stretch), skipped: B.u(B.run), finish: nil)
        #expect(Self.queue(B.evening, no) == B.u(B.mood, B.strength, B.garden))
        #expect(Self.progress(B.evening, no) == QueueProgress(toGo: 3, done: 3, total: 6, answered: 2, skipped: 1, position: 4, seconds: 60))
        #expect(CheckinModel.asksAgainAfterLogging(B.water))
        #expect([B.stretch, B.mood, B.run, B.garden].allSatisfy { !CheckinModel.asksAgainAfterLogging($0) })
    }

    @Test func laterGoesToTheEnd() {
        let q = Self.m.queueFor(B.evening, occurrence: Self.two, trackers: B.TRACKERS, entriesByTracker: B.ENTRIES,
                                later: B.u(B.mood), day: Self.TODAY)
        #expect(q.map(\.uri) == B.u(B.run, B.strength, B.garden, B.mood) && q.map(\.later) == [false, false, false, true])
        #expect(Self.progress(B.evening, Self.two, later: B.u(B.mood)).later == 1)
        #expect(Self.queue(B.evening, Self.two, later: B.u(B.garden, B.mood)) == B.u(B.run, B.strength, B.garden, B.mood))
        #expect(Self.queue(B.evening, Self.two, later: [B.water.uri, B.GONE, "", B.mood.uri, B.mood.uri])
            == B.u(B.run, B.strength, B.garden, B.mood))
    }

    @Test func whatWasLoggedOutsideTheCheckin() {
        let today = B.adding(B.stretch, Self.TODAY, 1)
        #expect(!Self.queue(B.evening, nil, today).contains(B.stretch.uri))
        #expect(Self.progress(B.evening, nil, today) == QueueProgress(toGo: 5, done: 1, total: 6, logged: 1, position: 2, seconds: 100))
        #expect(!Self.queue(B.evening, nil, B.adding(B.stretch, Self.TODAY, 0)).contains(B.stretch.uri))
        #expect(Self.queue(B.evening, nil).contains(B.stretch.uri))
        #expect(Self.queue(B.evening, nil, B.adding(B.garden, Self.TODAY, 1)).contains(B.garden.uri))
        // Last night's catch-up is judged on last night.
        let night = B.occ("evening", Self.TODAY, 1, answered: B.answers(B.water), finish: nil)
        #expect(Self.queue(B.evening, night, B.adding(B.stretch, Self.MONDAY, 1), day: Self.MONDAY).contains(B.stretch.uri))
        #expect(!Self.queue(B.evening, night, today, day: Self.MONDAY).contains(B.stretch.uri))
        // A no, then a value logged on its page: logged (Node).
        let no = B.occ("evening", Self.TODAY, 1, skipped: B.u(B.stretch), finish: nil)
        #expect(Self.progress(B.evening, no, today).logged == 1 && Self.progress(B.evening, no).skipped == 1)
    }

    @Test func theMorningsQueue() {
        let done = B.RECORDS.first { $0.rkey == "morning-2026-10-18-1" }
        #expect(Self.queue(B.morning, done).isEmpty)
        #expect(Self.progress(B.morning, done) == QueueProgress(done: 2, total: 2, answered: 2, position: 2))
        let monday = Self.progress(B.morning, nil, day: Self.MONDAY)
        #expect(monday.toGo == 2 && monday.seconds == 40)
    }

    @Test func whatACheckinNeverAsks() {
        let junk = CheckinDef(raw: ["id": "junk", "schedule": ["kind": "anytime"], "trackers": [
            .string(B.water.uri), .string(B.old.uri), .string(B.steps.uri), .string(B.secret.uri), .string(B.GONE),
            .string(B.water.uri), .null, 42, .string(B.mood.uri),
        ]])
        #expect(Self.queue(junk, nil) == B.u(B.water, B.mood) && Self.progress(junk, nil).total == 2)
        let byUri = Dictionary(uniqueKeysWithValues: B.TRACKERS.map { ($0.uri, $0) })
        #expect(Self.m.queueFor(B.evening, occurrence: Self.two, trackers: byUri, entriesByTracker: [:], later: [], day: Self.TODAY)
            .map(\.uri) == Self.fourLeft)
        #expect(Self.queue(B.evening, OccurrenceRecord(bare: Self.two.value)) == Self.fourLeft)
        #expect(Self.queue(B.evening, nil, B.adding(B.stretch, Self.TODAY, 1), day: nil).count == 6)
        #expect(Self.queue(nil, Self.two).isEmpty && Self.queue(B.evening, Self.two, trackers: []).isEmpty)
        #expect(Self.queue(CheckinDef(raw: ["id": "e", "trackers": "nope"]), nil).isEmpty)
        #expect(Self.progress(nil, nil, [:], day: nil) == QueueProgress())
        let removed = B.occ("evening", Self.TODAY, 1, answered: B.answers(B.water, B.meditate) + [.string(B.GONE)], finish: nil)
        #expect(Self.progress(B.evening, removed).answered == 1)
    }

    // MARK: What never reaches the record

    @Test func deviceFieldsAreStripped() throws {
        #expect(CheckinModel.deviceOnlyKeys == ["times", "window", "remind", "reminders", "later"])
        let settings: JSONObject = ["times": ["20:30"], "window": ["from": "10:00"], "remind": true, "reminders": [], "later": []]
        let merged = settings.merging(["id": "evening", "schedule": .object(settings.merging(["kind": "times", "count": 1]) { $1 })]) { $1 }
        var clean = CheckinModel.withoutDeviceFields(.object(merged))
        #expect(clean["id"] == "evening" && Set(clean.keys) == ["id", "schedule"])
        // Shallow: a schedule is cleaned by its own call.
        let schedule = CheckinModel.withoutDeviceFields(clean["schedule"])
        #expect(schedule == ["kind": "times", "count": 1])
        clean["schedule"] = .object(schedule)
        #expect(!String(decoding: try TrackerJSON.encode(.object(clean)), as: UTF8.self).contains("20:30"))
        #expect(CheckinModel.withoutDeviceFields(nil).isEmpty && CheckinModel.withoutDeviceFields([1]).isEmpty)
    }

    @Test func aDevicesSettingsKeepTheirSpelling() throws {
        let d = CheckinDevice(times: ["20:30"], window: CheckinWindow(from: "22:00", to: "02:00"), remind: true)
        #expect(try JSONDecoder().decode(CheckinDevice.self, from: JSONEncoder().encode(d)) == d)
        let mixed = try JSONDecoder().decode(CheckinWindow.self, from: Data(#"{"start":"22:00","to":"02:00","end":7}"#.utf8))
        #expect(mixed == CheckinWindow(from: "22:00", to: "02:00"))
    }
}
