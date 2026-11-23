import Foundation
import Testing
@testable import TrackerKit

/// `CheckinModel.streak` against utils/checkin.js#streak: 04 §5.3's
/// vectors, which are check-checkin's streak groups (with the slot states
/// and the night window they sit beside), then every row of
/// `js-checkin-streaks.json` and the streaks of `js-checkin-santiago.json`.
@Suite struct CheckinStreakTests {
    typealias B = CheckinBench
    let m = CheckinBench.model
    let today = CheckinBench.today
    let monday = CheckinBench.monday

    func at(_ day: String, _ hm: String) -> Date {
        B.at(day, hm)
    }

    func streak(_ c: CheckinDef?, _ recs: [OccurrenceRecord], _ day: String, _ opts: CheckinOptions = .init()) -> StreakResult {
        m.streak(c, records: recs, today: day, opts: opts)
    }

    func streak(_ c: CheckinDef?, _ recs: [OccurrenceRecord], _ now: Date, _ opts: CheckinOptions = .init()) -> StreakResult {
        m.streak(c, records: recs, now: now, opts: opts)
    }

    /// RECORDS without the evening's at these `back(n)`.
    func without(_ offs: Int...) -> [OccurrenceRecord] {
        let days = offs.map(B.back)
        return B.records.filter { !($0.value["checkin"] == "evening" && days.contains($0.value["date"]?.stringValue ?? "")) }
    }

    // MARK: daily, one rest day a week (D3)

    @Test func dailyWithOneRestDayAWeek() {
        #expect(streak(B.evening, B.records, today) == StreakResult(length: 23, unit: .day, longest: 23, thisPeriodMet: false, rested: 0))
        let tonight = B.records + [B.occ("evening", today, 1, finish: "21:14")]
        let s1 = streak(B.evening, tonight, today)
        #expect(s1.length == 24 && s1.thisPeriodMet && s1.longest == 24)
        #expect(streak(B.morning, B.records, today).length == 24 && streak(B.morning, B.records, B.monAM).length == 24)
        #expect(streak(B.evening, tonight, B.monAM).length == 24)
        #expect(streak(B.evening, B.records, B.now).length == 23)

        let tue = streak(B.evening, without(5), today)
        #expect(tue.length == 22 && tue.rested == 1)
        #expect(streak(B.evening, without(5, 4), today).length == 3)
        #expect(streak(B.evening, without(5, 4), today).longest == 18)
        let twoWeeks = streak(B.evening, without(5, 9), today)
        #expect(twoWeeks.length == 21 && twoWeeks.rested == 2)
        #expect(streak(B.evening, without(6, 7), today).length == 21)
        let sat = streak(B.evening, without(1), today)
        #expect(sat.length == 22 && sat.rested == 1)
        #expect(streak(B.evening, without(1, 2), today).length == 0)

        // The catch-up keeps last night open in the streak too.
        let sunMissing = streak(B.evening, B.records, B.monAM)
        #expect(sunMissing.length == 23 && sunMissing.rested == 0)
        let atNoon = streak(B.evening, B.records, at(monday, "12:30"))
        #expect(atNoon.length == 23 && atNoon.rested == 1)
        #expect(streak(B.evening, B.records, monday).rested == 1)
        #expect(streak(B.evening, B.records, monday, CheckinOptions(now: B.monAM)).rested == 0)
        let noMorning = B.records.filter { $0.rkey != "morning-2026-10-18-1" }
        #expect(streak(B.morning, noMorning, at(monday, "07:10"), CheckinOptions(device: B.devM)).rested == 1)
        let lateFinish = B.records + [B.occ("evening", today, 1, start: "08:50", finishedAt: B.iso(monday, "09:00"))]
        #expect(streak(B.evening, lateFinish, at(monday, "10:00")).length == 24)

        // Weekdays the schedule skips are neutral.
        let work = B.checkin(["id": "work", "schedule": ["kind": "times", "days": [1, 2, 3, 4, 5]]])
        var workRecs: [OccurrenceRecord] = []
        for i in 0..<21 {
            let d = m.addDays("2026-09-28", Double(i))!
            if m.isoWeekday(d)! <= 5 { workRecs.append(B.occ("work", d, 1)) }
        }
        #expect(streak(work, workRecs, today).length == 15 && streak(work, workRecs, today).rested == 0)
        let everyDay = streak(B.with(work, ["schedule": ["kind": "times"]]), workRecs, today)
        #expect(everyDay.length == 5 && everyDay.rested == 1 && everyDay.longest == 5)

        // How a day is judged.
        let lunch = B.checkin(["id": "lunch", "schedule": ["kind": "times", "count": 2]])
        #expect(streak(lunch, [B.occ("lunch", today, 1), B.occ("lunch", today, 2), B.occ("lunch", B.back(1), 1)], today).length == 2)
        #expect(streak(lunch, [B.occ("lunch", B.back(1), 2)], today).length == 1)
        let unfinished = B.records.map { r -> OccurrenceRecord in
            guard r.rkey == "evening-\(B.back(2))-1" else { return r }
            var r = r
            r.value["finishedAt"] = nil
            return r
        }
        #expect(streak(B.evening, unfinished, today).length == 22)
        let twice = B.checkin(["id": "twice", "schedule": ["kind": "count", "count": 2]])
        let tw = [B.occ("twice", B.back(1), 1), B.occ("twice", B.back(2), 1), B.occ("twice", B.back(2), 2), B.occ("twice", B.back(3), 1), B.occ("twice", B.back(3), 2)]
        let ts = streak(twice, tw, today)
        #expect(ts.length == 2 && ts.rested == 1 && ts.unit == .day)
        let rnd = [B.occ("mood-sample", B.back(1), 3), B.occ("mood-sample", B.back(2), 1), B.occ("mood-sample", B.back(3), 2)]
        #expect(streak(B.moodLive, rnd, today).length == 3)

        // Paused: the streak holds.
        let oldRuns = B.records.filter { $0.value["checkin"] == "evening" && !jsTextAfter($0.value["date"]?.stringValue ?? "", B.back(6)) }
        #expect(streak(B.with(B.evening, ["paused": true]), oldRuns, today).length == 18)
        #expect(streak(B.evening, oldRuns, today, CheckinOptions(pausedUntil: "2026-10-25T00:00:00.000Z")).length == 18)
        let unpaused = streak(B.evening, oldRuns, today)
        #expect(unpaused.length == 0 && unpaused.longest == 18)

        // Longest.
        let runs = (0..<10).map { B.occ("evening", B.back(30 + $0), 1) } + (0..<4).map { B.occ("evening", B.back(1 + $0), 1) }
        let lr = streak(B.evening, runs, today)
        #expect(lr.length == 4 && lr.longest == 10)

        // Malformed.
        #expect(streak(B.evening, [], today) == StreakResult(length: 0, unit: .day, longest: 0, thisPeriodMet: false, rested: 0))
        let junk = [OccurrenceRecord(bare: [:]), OccurrenceRecord(bare: ["value": ["checkin": "evening"]]), B.occ("morning", today, 1),
                    B.occ("evening", B.back(1), 1, finish: nil, finishedAt: "garbage")]
        #expect(streak(B.evening, junk, today).length == 0)
        #expect(streak(B.evening, [B.occ("evening", "2026-10-25", 1), B.occ("evening", B.back(1), 1)], today).length == 1)
        #expect(streak(nil, B.records, today).length == 0 && streak(B.evening, B.records, "x").length == 0 && streak(B.evening, [], today).length == 0)
        #expect(streak(B.checkin(["id": "Bad Id", "schedule": ["kind": "times"]]), B.records, today).length == 0)
        #expect(streak(B.weighIn, [], today) == StreakResult(unit: .week))
    }

    // MARK: pauses are neutral, during and after

    @Test func pausesAreNeutral() {
        // Kept the 20 days to Thursday 8 October, paused Friday 9 to the
        // morning of Sunday 18 (a week's holiday), checked at 09:00 on the Sunday.
        let kept20 = (0..<20).map { B.occ("evening", B.back(10 + $0), 1) }
        let sunAm = at(today, "09:00")
        let holiday: JSONValue = ["start": .string(B.iso("2026-10-09", "09:00")), "end": .string(B.iso(today, "08:00"))]
        let holidayStart: JSONValue = ["start": .string(B.iso("2026-10-09", "09:00"))]
        let holidayEnd = B.iso(today, "08:00")
        let paused = B.with(B.evening, ["paused": true])
        let pausedHoliday = B.with(B.evening, ["pauses": [holiday]])
        #expect(streak(paused, kept20, sunAm).length == 20)
        #expect(streak(B.with(B.evening, ["paused": true, "pauses": [holidayStart]]), kept20, sunAm).length == 20)
        #expect(streak(pausedHoliday, kept20, sunAm).length == 20)
        #expect(streak(pausedHoliday, kept20, sunAm).rested == 0)
        let holidayStretch = PauseStretch(raw: holiday.objectValue!)
        #expect(streak(B.evening, kept20, sunAm, CheckinOptions(pausedUntil: holidayEnd, pauses: [holidayStretch])).length == 20)
        #expect(streak(B.evening, kept20, sunAm, CheckinOptions(pausedUntil: holidayEnd)).length == 20)
        let stillPaused = PauseStretch(raw: ["start": .string(B.iso("2026-10-09", "09:00")), "end": "2026-10-25T00:00:00.000Z"])
        #expect(streak(B.evening, kept20, sunAm, CheckinOptions(pausedUntil: "2026-10-25T00:00:00.000Z", pauses: [stillPaused])).length == 20)
        #expect(streak(pausedHoliday, kept20 + [B.occ("evening", "2026-10-12", 1)], sunAm).length == 21)
        #expect(streak(B.evening, kept20, sunAm).length == 0)
        let garbage = B.with(B.evening, ["pauses": [["start": "garbage"], ["start": .string(holidayEnd), "end": .string(B.iso("2026-10-09", "09:00"))], .null]])
        #expect(streak(garbage, kept20, sunAm).length == 0)

        // After the pause it is an ordinary streak again.
        #expect(streak(pausedHoliday, kept20, at("2026-10-21", "13:00")).length == 0)
        #expect(streak(pausedHoliday, kept20 + [B.occ("evening", today, 1), B.occ("evening", monday, 1)], at("2026-10-20", "09:00")).length == 22)
        // Misses before the pause began still count, paused or resumed.
        let gapFirst = (0..<20).map { B.occ("evening", B.back(13 + $0), 1) }
        #expect(streak(pausedHoliday, gapFirst, sunAm).length == 0)
        #expect(streak(B.with(B.evening, ["paused": true, "pauses": [holidayStart]]), gapFirst, sunAm).length == 0)

        // Weeks: a week the pause touched is neutral.
        func w(_ date: String) -> OccurrenceRecord { B.occ("weigh-in", date, 1, start: "07:20", finish: "07:21") }
        let wk = [w("2026-09-29"), w("2026-10-02"), w("2026-10-06"), w("2026-10-08")]
        let away: JSONValue = ["start": .string(B.iso("2026-10-12", "08:00")), "end": .string(B.iso(today, "20:00"))]
        #expect(streak(B.with(B.weighIn, ["pauses": [away]]), wk, "2026-10-21").length == 2)
        #expect(streak(B.weighIn, wk, "2026-10-21").length == 0)

        // The slots themselves: closed in a pause reads paused, not missed.
        func state(_ c: CheckinDef, _ day: String, _ when: Date, _ opts: CheckinOptions = .init()) -> OccurrenceState? {
            m.occurrenceStates(c, device: B.devE, records: [], day: day, now: when, opts: opts).first?.state
        }
        #expect(state(pausedHoliday, "2026-10-12", sunAm) == .paused)
        #expect(state(B.evening, "2026-10-12", sunAm, CheckinOptions(pauses: [holidayStretch])) == .paused)
        #expect(state(pausedHoliday, "2026-10-07", sunAm) == .missed)
        #expect(state(pausedHoliday, today, at(today, "21:00")) == .due)
        #expect(m.slotProgress(pausedHoliday, device: B.devE, records: [], day: "2026-10-12", now: sunAm).paused == 1)
    }

    /// An unrecorded pause (04 §2.1.16): an account stretch that reaches
    /// `pausedUntil` itself records it, and one that stops short leaves the
    /// rest to be inferred; an inferred pause that ended after today's
    /// period starts from the last day kept before today. (Node.)
    @Test func unrecordedPausesAreInferred() {
        let gapFirst = (0..<20).map { B.occ("evening", B.back(13 + $0), 1) }
        let sunAm = at(today, "09:00")
        let start = B.iso("2026-10-09", "09:00"), end = B.iso(today, "08:00")
        let reaches = PauseStretch(raw: ["start": .string(start), "end": .string(end)])
        let short = PauseStretch(raw: ["start": .string(start), "end": .string(B.iso(today, "07:59"))])
        #expect(streak(B.evening, gapFirst, sunAm, CheckinOptions(pausedUntil: end, pauses: [reaches])).length == 0)
        #expect(streak(B.evening, gapFirst, sunAm, CheckinOptions(pausedUntil: end, pauses: [short])).length == 20)

        let kept = [B.occ("evening", B.back(0), 1)] + (0..<10).map { B.occ("evening", B.back(3 + $0), 1) }
        let ended = CheckinOptions(pausedUntil: B.iso(monday, "12:00"), now: at("2026-10-20", "09:00"))
        #expect(streak(B.evening, kept, today, ended) == StreakResult(length: 11, unit: .day, longest: 11, thisPeriodMet: true, rested: 0))
        #expect(streak(B.evening, kept, today) == StreakResult(length: 1, unit: .day, longest: 10, thisPeriodMet: true, rested: 0))
    }

    // MARK: random, a window past midnight

    @Test func aRandomWindowPastMidnight() throws {
        let night = B.checkin(["id": "night", "name": "Night", "trackers": B.uris(B.mood).json, "schedule": ["kind": "random", "count": 3]])
        let devN = CheckinDevice(window: CheckinWindow(from: "20:00", to: "02:00"))
        let late = at(monday, "01:50")
        let sun = m.occurrenceStates(night, device: devN, records: [], day: today, now: late)
        #expect(sun[2].state == .waiting && sun[2].at.map(m.dayKey) == monday)
        let next = try #require(m.nextOccurrence(night, device: devN, records: [], now: late))
        #expect(next.state == .waiting && next.date == today && next.n == 3)
        #expect(m.startTarget(night, device: devN, records: [], now: late) == StartTarget(date: today, n: 3, rkey: "night-\(today)-3", record: nil, resume: false))
        let begun = [B.occ("night", today, 3, start: "01:20", finish: nil)]
        #expect(m.nextOccurrence(night, device: devN, records: begun, now: late)?.state == .inProgress)
        #expect(m.startTarget(night, device: devN, records: begun, now: late)?.resume == true && m.startTarget(night, device: devN, records: begun, now: late)?.date == today)
        let after = try #require(m.nextOccurrence(night, device: devN, records: [], now: at(monday, "02:00")))
        #expect(after.state == .upcoming && after.date == monday && after.n == 1)
        #expect(m.nextOccurrence(B.moodLive, device: B.devR, records: [], now: late)?.date == monday)

        let kept = (0..<8).map { B.occ("night", B.back(1 + $0), 2, start: "22:30", finish: "22:31") }
        let open = streak(night, kept, late, CheckinOptions(device: devN))
        #expect(open.length == 8 && open.rested == 0)
        #expect(streak(night, kept, at(monday, "02:30"), CheckinOptions(device: devN)).rested == 1)
        #expect(streak(night, kept, late).rested == 1)
    }

    // MARK: weeks and anytime

    @Test func weeksAndAnytime() {
        func w(_ date: String, _ n: Int = 1) -> OccurrenceRecord { B.occ("weigh-in", date, n, start: "07:20", finish: "07:21") }
        let hist = [w("2026-09-29"), w("2026-10-02"), w("2026-10-05"), w("2026-10-09"), w("2026-10-14")]
        let s0 = streak(B.weighIn, hist, today)
        #expect(s0.length == 2 && s0.unit == .week && !s0.thisPeriodMet)
        let s1 = streak(B.weighIn, hist + [w(today)], today)
        #expect(s1.length == 3 && s1.thisPeriodMet && s1.longest == 3)
        #expect(streak(B.weighIn, hist + [w(today)], B.monAM).length == 3)
        #expect(streak(B.weighIn, hist + [w(today)], "2026-10-27").length == 0)
        #expect(streak(B.weighIn, [w("2026-09-29"), w("2026-10-05"), w("2026-10-09"), w("2026-10-14"), w(today)], today).length == 2)
        #expect(streak(B.weighIn, [w("2026-10-11"), w("2026-10-12")], today).length == 0)
        #expect(streak(B.weighIn, [w("2026-10-10"), w("2026-10-11"), w("2026-10-12"), w(today)], today).length == 2)
        #expect(streak(B.weighIn, [w("2026-10-13"), w("2026-10-13", 2)], today).length == 1)

        func r(_ date: String, _ n: Int = 1, _ finish: String? = "18:00") -> OccurrenceRecord {
            B.occ("weekend-review", date, n, start: "17:00", finish: finish)
        }
        let days = [r(B.back(9)), r(B.back(8)), r(B.back(7)), r(B.back(6)), r(B.back(4)), r(B.back(3)), r(B.back(1))]
        let a = streak(B.review, days, today)
        #expect(a.length == 1 && a.longest == 4 && a.unit == .day && a.rested == 0)
        #expect(streak(B.review, days + [r(today)], today).length == 2)
        #expect(streak(B.review, [r(B.back(1)), r(B.back(2)), r(B.back(2), 2)], today).length == 2)
        #expect(streak(B.review, [r(B.back(1), 1, nil)], today).length == 0)
    }

    // MARK: long histories

    /// Walks over years of records, where every run end walks back toward
    /// the first record over the same periods (the walk remembers what it
    /// judged; the weeks used are a set, as the JS's `Set`). Each answer
    /// was measured with Node in Europe/London from the same records
    /// (`occ` at 20:31 to 20:52, as `B.occ` writes them).
    @Test func longHistories() {
        let evening = B.checkin(["id": "evening", "schedule": ["kind": "times", "count": 1]])
        let now = at(today, "20:20")
        // Two years kept six days a week, every Wednesday missed.
        var rest: [OccurrenceRecord] = []
        for back in 1...730 {
            let day = m.addDays(today, Double(-back))!
            if m.isoWeekday(day) != 3 { rest.append(B.occ("evening", day, 1)) }
        }
        #expect(streak(evening, rest, now) == StreakResult(length: 626, unit: .day, longest: 626, thisPeriodMet: false, rested: 104))
        // A Tuesday missed too in two weeks: the walks break there.
        let broken = rest.filter { !["2026-03-03", "2025-06-17"].contains($0.value["date"]?.stringValue ?? "") }
        #expect(streak(evening, broken, now) == StreakResult(length: 195, unit: .day, longest: 221, thisPeriodMet: false, rested: 32))
        // And a paused fortnight with nothing kept in it.
        let fortnight = B.with(evening, ["pauses": [["start": .string(B.iso("2025-12-01", "09:00")), "end": .string(B.iso("2025-12-15", "09:00"))]]])
        let gap = broken.filter { record in
            let date = record.value["date"]?.stringValue ?? ""
            return !(date >= "2025-12-01" && date < "2025-12-15")
        }
        #expect(streak(fortnight, gap, now) == StreakResult(length: 195, unit: .day, longest: 209, thisPeriodMet: false, rested: 32))
        // Paused for two years with a record every other day: each record
        // ends a run, and each run walks back to the first.
        let sparse = stride(from: 2.0, through: 730.0, by: 2.0).map { back in B.occ("evening", m.addDays(today, -back)!, 1) }
        let pauseDay = m.addDays(today, -731.0)!
        let paused = B.with(evening, ["pauses": [["start": .string(B.iso(pauseDay, "00:00"))]]])
        #expect(streak(paused, sparse, now) == StreakResult(length: 365, unit: .day, longest: 365, thisPeriodMet: false, rested: 0))
        #expect(sundays(back: "1926-01-03") == StreakResult(length: 3, unit: .day, longest: 3, thisPeriodMet: false, rested: 5262))
    }

    /// A Sunday-only check-in, two recent Sundays and one long ago (a
    /// profile reads other people's records): no week misses twice, so the
    /// walk goes all the way back.
    func sundays(back old: String) -> StreakResult {
        let sunday = B.checkin(["id": "a", "name": "Sunday", "trackers": [], "schedule": ["kind": "times", "count": 1, "days": [7]]])
        let records = ["2026-11-15", "2026-11-08", old].map { B.occ("a", $0, 1) }
        return streak(sunday, records, B.london.make(2026, 10, 23, 12))
    }

    /// Five hundred years of Sundays: 26,133 rests in one walk. When the
    /// used weeks were a list, each rest searched every one before it:
    /// 16.5 s in a release build (the JS, 2 s), and this test ran 300 s in
    /// a debug build, past its limit. It takes about 3 s now.
    @Test(.timeLimit(.minutes(2))) func fiveHundredYearsOfSundays() {
        #expect(sundays(back: "1526-01-03") == StreakResult(length: 3, unit: .day, longest: 3, thisPeriodMet: false, rested: 26133))
    }

    // MARK: js-checkin-streaks.json, and the Santiago file's

    static func checkStreaks(_ f: JSCheckinStreaksFixture, cal: JSCalendar, _ name: String) throws {
        let m = CheckinModel(cal: cal)
        let pools = f.pools.map(JSCheckinFixture.records)
        var mismatches = Mismatches()
        for (index, row) in f.cases.enumerated() {
            let c = JSCheckinFixture.checkin(row.c)
            let records = pools[row.pool]
            var opts = row.opts?.options ?? CheckinOptions()
            let what = "\(name) case \(index): \(row.c) on \(row.day) at \(Int64(row.now)), opts \(String(describing: row.opts.map { "\($0)" }))"
            mismatches.check(JSStreakRow(m.streak(c, records: records, today: row.day, opts: opts)), row.onDay, "\(what): streak(day)")
            opts.now = nil
            mismatches.check(JSStreakRow(m.streak(c, records: records, now: JSCheckinFixture.date(ms: row.now), opts: opts)), row.atNow, "\(what): streak(Date)")
        }
        mismatches.report("\(name): streak")
    }

    @Test func streaksAreTheWebs() throws {
        let f: JSCheckinStreaksFixture = try JSCheckinFixture.load("js-checkin-streaks")
        try Self.checkStreaks(f, cal: JSCheckinFixture.calendar(f.zone ?? "Europe/London"), "js-checkin-streaks")
    }

    @Test func santiagoStreaksAreTheWebs() throws {
        let f: JSCheckinSantiagoFixture = try JSCheckinFixture.load("js-checkin-santiago")
        try Self.checkStreaks(f.streaks, cal: JSCheckinFixture.calendar(f.zone), "js-checkin-santiago")
    }
}
