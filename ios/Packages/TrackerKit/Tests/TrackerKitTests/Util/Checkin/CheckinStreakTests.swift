// The check-in streak: `src/utils/checkin.js#streak` (docs/ios/port/
// 04-utils-core.md §2.1.13, §3.11; vectors §5.3, from
// `scripts/check-checkin.mjs`), and the bench's groups on pauses and on a
// random window past midnight, which read the whole model. Europe/London at
// Sunday 18 October 2026, 20:20.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CheckinStreakTests {
    typealias B = CheckinBench
    static let m = CheckinBench.model
    static let (TODAY, MONDAY, NOW, MON_AM) = (B.TODAY, B.MONDAY, B.NOW, B.MON_AM)

    static func streak(_ c: CheckinDef?, _ r: [OccurrenceRecord], _ today: String = B.TODAY, _ opts: CheckinOptions = .init()) -> StreakResult {
        m.streak(c, records: r, today: today, opts: opts)
    }

    static func streak(_ c: CheckinDef?, _ r: [OccurrenceRecord], at now: Date, _ opts: CheckinOptions = .init()) -> StreakResult {
        m.streak(c, records: r, now: now, opts: opts)
    }

    /// The history without the evenings those days before Sunday.
    static func without(_ offs: Int...) -> [OccurrenceRecord] {
        let gone = Set(offs.map { "evening-\(B.back($0))-1" })
        return B.RECORDS.filter { !gone.contains($0.rkey!) }
    }

    static func evenings(_ days: [Int]) -> [OccurrenceRecord] { days.map { B.occ("evening", B.back($0), 1) } }

    // MARK: Daily, one rest day a week (D3)

    @Test func beforeAndAfterTonight() {
        #expect(Self.streak(B.evening, B.RECORDS) == StreakResult(length: 23, longest: 23))
        let tonight = B.tonight(finish: "21:14")
        #expect(Self.streak(B.evening, tonight) == StreakResult(length: 24, longest: 24, thisPeriodMet: true))
        #expect(Self.streak(B.morning, B.RECORDS).length == 24 && Self.streak(B.morning, B.RECORDS, at: Self.MON_AM).length == 24)
        #expect(Self.streak(B.evening, tonight, at: Self.MON_AM).length == 24)
        #expect(Self.streak(B.evening, B.RECORDS, at: Self.NOW).length == 23)
    }

    @Test func oneRestDayAWeek() {
        let one = Self.streak(B.evening, Self.without(5))
        #expect(one.length == 22 && one.rested == 1)
        let two = Self.streak(B.evening, Self.without(5, 4))
        #expect(two.length == 3 && two.longest == 18)
        let weeks = Self.streak(B.evening, Self.without(5, 9))
        #expect(weeks.length == 21 && weeks.rested == 2)
        #expect(Self.streak(B.evening, Self.without(6, 7)).length == 21)
        let yesterday = Self.streak(B.evening, Self.without(1))
        #expect(yesterday.length == 22 && yesterday.rested == 1)
        #expect(Self.streak(B.evening, Self.without(1, 2)).length == 0)
    }

    @Test func lastNightStaysOpen() {
        #expect(Self.streak(B.evening, B.RECORDS, at: Self.MON_AM) == StreakResult(length: 23, longest: 23))
        let afterNoon = Self.streak(B.evening, B.RECORDS, at: B.at(Self.MONDAY, "12:30"))
        #expect(afterNoon.length == 23 && afterNoon.rested == 1)
        #expect(Self.streak(B.evening, B.RECORDS, Self.MONDAY).rested == 1)
        #expect(Self.streak(B.evening, B.RECORDS, Self.MONDAY, CheckinOptions(now: Self.MON_AM)).rested == 0)
        let missed = B.RECORDS.filter { $0.rkey != "morning-2026-10-18-1" }
        #expect(Self.streak(B.morning, missed, at: B.at(Self.MONDAY, "07:10"), CheckinOptions(device: B.devM)).rested == 1)
        let late = B.RECORDS + [B.occ("evening", Self.TODAY, 1, start: "08:50", finishedAt: B.iso(Self.MONDAY, "09:00"))]
        #expect(Self.streak(B.evening, late, at: B.at(Self.MONDAY, "10:00")).length == 24)
    }

    @Test func daysOffAreNeutral() {
        let kept = (0 ..< 21).map { Self.m.addDays("2026-09-28", Double($0))! }.filter { Self.m.isoWeekday($0)! <= 5 }.map { B.occ("work", $0, 1) }
        let work = Self.streak(B.weekdays, kept)
        #expect(work.length == 15 && work.rested == 0)
        #expect(Self.streak(B.checkin("work", ["kind": "times"]), kept) == StreakResult(length: 5, longest: 5, rested: 1))
    }

    @Test func whatKeepsADay() {
        let lunch = B.checkin("lunch", ["kind": "times", "count": 2])
        #expect(Self.streak(lunch, [B.occ("lunch", Self.TODAY, 1), B.occ("lunch", Self.TODAY, 2), B.occ("lunch", B.back(1), 1)]).length == 2)
        #expect(Self.streak(lunch, [B.occ("lunch", B.back(1), 2)]).length == 1)
        let unfinished = B.RECORDS.map { r in
            var r = r
            if r.rkey == "evening-\(B.back(2))-1" { r.value["finishedAt"] = nil }
            return r
        }
        #expect(Self.streak(B.evening, unfinished).length == 22)
        let pairs = [(1, 1), (2, 1), (2, 2), (3, 1), (3, 2)].map { B.occ("twice", B.back($0), $1) }
        let twice = Self.streak(B.checkin("twice", ["kind": "count", "count": 2]), pairs)
        #expect(twice.length == 2 && twice.rested == 1 && twice.unit == .day)
        #expect(Self.streak(B.moodLive, [(1, 3), (2, 1), (3, 2)].map { B.occ("mood-sample", B.back($0), $1) }).length == 3)
    }

    @Test func theLongest() {
        let runs = Self.streak(B.evening, Self.evenings(Array(30 ... 39) + Array(1 ... 4)))
        #expect(runs.length == 4 && runs.longest == 10)
    }

    /// A run counts from its own end: the rest day a later day used up is
    /// still free to a run that ends before it (Node).
    @Test func aRunsOwnRestDays() {
        // Kept Monday, Tuesday, Thursday and Saturday of one week, the whole
        // week before it, and Wednesday of this one.
        let kept = ["2026-10-07", "2026-10-03", "2026-10-01", "2026-09-29", "2026-09-28"] + (21 ... 27).map { "2026-09-\($0)" }
        #expect(Self.streak(B.evening, kept.map { B.occ("evening", $0, 1) }, "2026-10-07")
            == StreakResult(length: 1, longest: 10, thisPeriodMet: true))
    }

    /// A profile reads a stranger's check-ins, so a long pause over scattered
    /// answers, or thousands of pauses, may not cost their product.
    @Test(.timeLimit(.minutes(1))) func aLongHistory() {
        let days: [String] = (1 ... 10_000).map { Self.m.addDays(B.TODAY, Double(-3 * $0))! }
        let kept = days.map { B.occ("evening", $0, 1) }
        let whole: JSONValue = ["start": "1900-01-01T00:00:00.000Z", "end": .string(B.iso(B.TODAY, "08:00"))]
        #expect(Self.streak(B.with(B.evening, pauses: [whole]), kept, at: Self.sunday) == StreakResult(length: 10_000, longest: 10_000))
        let each: [JSONValue] = days.map { day in ["start": .string("\(day)T06:00:00.000Z"), "end": .string("\(day)T07:00:00.000Z")] }
        #expect(Self.streak(B.with(B.evening, pauses: each), kept, at: Self.sunday) == StreakResult(length: 1, longest: 2, rested: 1))
    }

    /// Joined and halved, the stretches answer as they do one by one.
    @Test func pausesTouched() {
        let ends: [Double] = [2, 3, 5, 5, 6, 9, .infinity]
        for picked in 0 ..< 1 << 7 {
            let spans = [PauseSpan](zip([1, 2, 3, 4, 5, 8, 11], ends).enumerated().filter { picked >> $0.offset & 1 == 1 }
                .map { PauseSpan(start: $0.element.0, end: $0.element.1) }.reversed())
            let joined = PauseSpan.joined(spans)
            for a in 0 ... 12 {
                for b in a + 1 ... 13 { #expect(PauseSpan.touch(joined, a, b) == PauseSpan.overlap(spans, a, b), "\(spans) \(a) \(b)") }
            }
        }
    }

    @Test func malformedInput() {
        #expect(Self.streak(B.evening, []) == StreakResult())
        let junk = [OccurrenceRecord(value: [:]), OccurrenceRecord(value: ["checkin": "evening"]), B.occ("morning", Self.TODAY, 1),
                    B.occ("evening", B.back(1), 1, finishedAt: "garbage")]
        #expect(Self.streak(B.evening, junk).length == 0)
        #expect(Self.streak(B.evening, [B.occ("evening", "2026-10-25", 1), B.occ("evening", B.back(1), 1)]).length == 1)
        #expect(Self.streak(nil, B.RECORDS) == StreakResult() && Self.streak(B.evening, B.RECORDS, "x") == StreakResult())
        #expect(Self.streak(CheckinDef(raw: ["id": "Bad Id"]), B.RECORDS) == StreakResult())
    }

    // MARK: Pauses, during and after

    /// Kept the 20 days to Thursday 8 October, away Friday 9 to the morning of
    /// Sunday 18, looked at on Sunday at 09:00.
    static let kept20 = evenings(Array(10 ... 29))
    static let sunday = B.at(B.TODAY, "09:00")
    static let holiday: JSONValue = ["start": .string(B.iso("2026-10-09", "09:00")), "end": .string(B.iso(B.TODAY, "08:00"))]
    static let begun: JSONValue = ["start": .string(B.iso("2026-10-09", "09:00"))]

    @Test func paused() {
        let old = Self.evenings(Array(6 ... 23))
        #expect(Self.streak(B.paused(B.evening), old).length == 18)
        #expect(Self.streak(B.evening, old, Self.TODAY, CheckinOptions(pausedUntil: "2026-10-25T00:00:00.000Z")).length == 18)
        let counted = Self.streak(B.evening, old)
        #expect(counted.length == 0 && counted.longest == 18)
    }

    @Test func aHolidayIsNeutral() {
        let after = B.with(B.evening, pauses: [Self.holiday])
        #expect(Self.streak(B.paused(B.evening), Self.kept20, at: Self.sunday).length == 20)
        #expect(Self.streak(B.paused(B.evening, pauses: [Self.begun]), Self.kept20, at: Self.sunday).length == 20)
        #expect(Self.streak(after, Self.kept20, at: Self.sunday) == StreakResult(length: 20, longest: 20))
        #expect(Self.streak(after, Self.kept20 + [B.occ("evening", "2026-10-12", 1)], at: Self.sunday).length == 21)
        #expect(Self.streak(B.evening, Self.kept20, at: Self.sunday).length == 0)
        let junk: [JSONValue] = [["start": "garbage"], ["start": Self.holiday.objectValue!["end"]!, "end": Self.holiday.objectValue!["start"]!], .null]
        #expect(Self.streak(B.with(B.evening, pauses: junk), Self.kept20, at: Self.sunday).length == 0)
    }

    @Test func theAccountsPause() {
        func account(_ until: String, _ pauses: [JSONValue]? = nil) -> Int {
            Self.streak(B.evening, Self.kept20, at: Self.sunday,
                        CheckinOptions(pausedUntil: until, pauses: pauses.map(B.stretches))).length
        }
        let end = B.iso(Self.TODAY, "08:00")
        #expect(account(end, [Self.holiday]) == 20 && account(end) == 20)
        let still = "2026-10-25T00:00:00.000Z"
        #expect(account(still, [["start": .string(B.iso("2026-10-09", "09:00")), "end": .string(still)]]) == 20)
    }

    @Test func afterAPauseItIsAnOrdinaryStreak() {
        let after = B.with(B.evening, pauses: [Self.holiday])
        #expect(Self.streak(after, Self.kept20, at: B.at("2026-10-21", "13:00")).length == 0)
        let on = Self.kept20 + [B.occ("evening", Self.TODAY, 1), B.occ("evening", Self.MONDAY, 1)]
        #expect(Self.streak(after, on, at: B.at("2026-10-20", "09:00")).length == 22)
        // Misses before the pause began still count, resumed or not.
        let gapFirst = Self.evenings(Array(13 ... 32))
        #expect(Self.streak(after, gapFirst, at: Self.sunday).length == 0)
        #expect(Self.streak(B.paused(B.evening, pauses: [Self.begun]), gapFirst, at: Self.sunday).length == 0)
    }

    @Test func aPausedWeek() {
        let kept = ["2026-09-29", "2026-10-02", "2026-10-06", "2026-10-08"].map { B.occ("weigh-in", $0, 1) }
        let away: JSONValue = ["start": .string(B.iso("2026-10-12", "08:00")), "end": .string(B.iso(Self.TODAY, "20:00"))]
        #expect(Self.streak(B.with(B.weighIn, pauses: [away]), kept, "2026-10-21").length == 2)
        #expect(Self.streak(B.weighIn, kept, "2026-10-21").length == 0)
    }

    @Test func theSlotsAPauseTouched() {
        let after = B.with(B.evening, pauses: [Self.holiday])
        func state(_ c: CheckinDef, _ day: String, _ now: Date, _ pauses: [PauseStretch]? = nil) -> OccurrenceState {
            Self.m.occurrenceStates(c, device: B.devE, records: [], day: day, now: now, opts: CheckinOptions(pauses: pauses))[0].state
        }
        #expect(state(after, "2026-10-12", Self.sunday) == .paused)
        #expect(state(B.evening, "2026-10-12", Self.sunday, B.stretches([Self.holiday])) == .paused)
        #expect(state(after, "2026-10-07", Self.sunday) == .missed)
        #expect(state(after, Self.TODAY, B.at(Self.TODAY, "21:00")) == .due)
        #expect(Self.m.slotProgress(after, device: B.devE, records: [], day: "2026-10-12", now: Self.sunday).paused == 1)
    }

    // MARK: A random window past midnight

    @Test func theWindowStaysOpenPastMidnight() {
        let night = B.checkin("night", ["kind": "random", "count": 3], name: "Night", trackers: B.u(B.mood))
        let dev = B.window("20:00", "02:00")
        let late = B.at(Self.MONDAY, "01:50")
        func next(_ r: [OccurrenceRecord], _ now: Date) -> SlotState? { Self.m.nextOccurrence(night, device: dev, records: r, now: now) }
        let third = Self.m.occurrenceStates(night, device: dev, records: [], day: Self.TODAY, now: late)[2]
        #expect(third.state == .waiting && third.slot.at.map(Self.m.dayKey) == Self.MONDAY)
        #expect(next([], late)?.state == .waiting && next([], late)?.slot.date == Self.TODAY && next([], late)?.slot.n == 3)
        #expect(Self.m.startTarget(night, device: dev, records: [], now: late) == StartTarget(date: Self.TODAY, n: 3, rkey: "night-2026-10-18-3"))
        let begun = [B.occ("night", Self.TODAY, 3, start: "01:20", finish: nil)]
        #expect(next(begun, late)?.state == .inProgress)
        let start = Self.m.startTarget(night, device: dev, records: begun, now: late)
        #expect(start?.resume == true && start?.date == Self.TODAY)
        let shut = next([], B.at(Self.MONDAY, "02:00"))
        #expect(shut?.state == .upcoming && shut?.slot.date == Self.MONDAY && shut?.slot.n == 1)
        #expect(Self.m.nextOccurrence(B.moodLive, device: B.devR, records: [], now: late)?.slot.date == Self.MONDAY)

        let kept = (1 ... 8).map { B.occ("night", B.back($0), 2, start: "22:30", finish: "22:31") }
        let open = Self.streak(night, kept, at: late, CheckinOptions(device: dev))
        #expect(open.length == 8 && open.rested == 0)
        #expect(Self.streak(night, kept, at: B.at(Self.MONDAY, "02:30"), CheckinOptions(device: dev)).rested == 1)
        #expect(Self.streak(night, kept, at: late).rested == 1)
    }

    // MARK: Weeks and anytime

    @Test func weeks() {
        func weigh(_ days: String...) -> [OccurrenceRecord] { days.map { B.occ("weigh-in", "2026-\($0)", 1) } }
        let history = weigh("09-29", "10-02", "10-05", "10-09", "10-14")
        #expect(Self.streak(B.weighIn, history) == StreakResult(length: 2, unit: .week, longest: 2))
        let met = history + weigh("10-18")
        #expect(Self.streak(B.weighIn, met) == StreakResult(length: 3, unit: .week, longest: 3, thisPeriodMet: true))
        #expect(Self.streak(B.weighIn, met, at: Self.MON_AM).length == 3 && Self.streak(B.weighIn, met, "2026-10-27").length == 0)
        #expect(Self.streak(B.weighIn, weigh("09-29", "10-05", "10-09", "10-14", "10-18")).length == 2)
        #expect(Self.streak(B.weighIn, weigh("10-11", "10-12")).length == 0)
        #expect(Self.streak(B.weighIn, weigh("10-10", "10-11", "10-12", "10-18")).length == 2)
        #expect(Self.streak(B.weighIn, weigh("10-13") + [B.occ("weigh-in", "2026-10-13", 2)]).length == 1)
    }

    @Test func anytime() {
        func review(_ back: Int, _ n: Int = 1, finish: String? = "18:00") -> OccurrenceRecord {
            B.occ("weekend-review", B.back(back), n, start: "17:00", finish: finish)
        }
        let days = [9, 8, 7, 6, 4, 3, 1].map { review($0) }
        #expect(Self.streak(B.review, days) == StreakResult(length: 1, longest: 4))
        #expect(Self.streak(B.review, days + [review(0)]).length == 2)
        #expect(Self.streak(B.review, [review(1), review(2), review(2, 2)]).length == 2)
        #expect(Self.streak(B.review, [review(1, finish: nil)]).length == 0)
    }

    // MARK: Purity

    static let records = B.tonight(B.answers(B.water)) + [B.occ("weigh-in", "2026-10-14", 1), B.occ("weekend-review", B.TODAY, 1)]

    /// Every answer of the model for the bench's records, as text.
    static func everything() -> String {
        let tonight = records[records.count - 3]
        var out: [Any?] = []
        for c in B.CHECKINS {
            let device = B.DEVICES[c.id ?? ""]
            out += [m.occurrencesFor(c, device: device, day: TODAY)]
            out += [NOW, MON_AM].map { m.occurrenceStates(c, device: device, records: records, day: TODAY, now: $0) }
            out += [m.catchUpFor(c, device: device, records: records, now: MON_AM, opts: CheckinOptions(later: [B.garden.uri])),
                    m.nextOccurrence(c, device: device, records: records, now: NOW),
                    m.startTarget(c, device: device, records: records, now: NOW),
                    m.slotProgress(c, device: device, records: records, day: TODAY, now: NOW),
                    streak(c, records, at: NOW), streak(c, records, TODAY, CheckinOptions(device: device, now: MON_AM)),
                    m.queueFor(c, occurrence: tonight, trackers: B.TRACKERS, entriesByTracker: B.ENTRIES, later: [B.mood.uri], day: TODAY)
                        .map { "\($0.uri) \($0.later)" },
                    m.progressFor(c, occurrence: tonight, trackers: B.TRACKERS, entriesByTracker: B.ENTRIES, later: [B.mood.uri], day: TODAY)]
        }
        let ranked = m.rankCheckins(B.CHECKINS, devices: .map(B.DEVICES), records: records, now: NOW)
        out += [ranked.map { "\($0.checkin.id ?? "") \($0.rank)" }, m.nextOccurrenceN(records, checkinId: "evening", date: TODAY)]
        return out.map { String(describing: $0) }.joined(separator: "\n")
    }

    @Test func theSameInputsGiveTheSameAnswers() {
        let first = Self.everything()
        #expect(first == Self.everything() && first.contains("evening-2026-10-18-1"))
    }

    /// The bench traps `new Date()` and `Math.random()`; here no source of the
    /// check-in model may name a clock, a random source or the device's settings.
    @Test(.enabled(if: LexiconSet.insideRepo(), "outside a repo checkout: no Sources/ to read"))
    func readsNoClockAndNoRandomness() throws {
        let folder = try #require(SourceLintTests.sourcesDirectory()).appendingPathComponent("TrackerKit/Util/Checkin")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        #expect(files.count >= 7)
        let clock = try Regex(#"\bDate\(\)|\bDate\.now|\.now\(\)|\.random(Element)?\(|RandomNumberGenerator|\.(current|autoupdatingCurrent)\b|UUID\(\)"#)
        for file in files {
            for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
                #expect(!SourceLintTests.codePart(line).contains(clock), "\(file.lastPathComponent): \(line)")
            }
        }
    }
}
