// The walks a day at a time over a day that never was: Samoa had no 30 December
// 2011 and Kwajalein no 21 August 1993, so a step back from the one after it
// lands on that same day again (`setDate`, 00 §7). Each walk is run from every day
// around it, and has to end. What each of them says of such a week is its own
// suite's. Tokelau and Kiritimati skipped one too. Going the other way,
// Kwajalein had 30 September 1969 twice, and Samoa 4 July 1892.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SkippedDayTests {
    typealias B = BenchFixtures

    /// A place whose calendar skips a day, and the twelve dates around it.
    struct Place: Sendable, CustomTestStringConvertible {
        var zone: String
        var from: String
        var skipped: String

        var testDescription: String { zone }
        var cal: JSCalendar { JSCalendar(timeZone: TimeZone(identifier: zone)!) }
        var dates: Dates { Dates(cal: cal, words: DateWords(locale: B.en, cal: cal)) }

        /// Eleven days, 24 hours apart: one date isn't among them.
        var nows: [Date] {
            let first = cal.make(from: from)
            return (0 ..< 11).map { first.addingTimeInterval(Double($0) * 86400) }
        }
        var days: [String] { nows.map(cal.dayKey) }
    }

    static let places = [Place(zone: "Pacific/Apia", from: "2011-12-25", skipped: "2011-12-30"),
                         Place(zone: "Pacific/Kwajalein", from: "1993-08-16", skipped: "1993-08-21"),
                         Place(zone: "Pacific/Fakaofo", from: "2011-12-25", skipped: "2011-12-30"),
                         Place(zone: "Pacific/Kiritimati", from: "1994-12-26", skipped: "1994-12-31")]

    static let stretch = B.tracker("number", "skipped1", [
        "name": "Stretch", "inputMethod": "toggle", "scale": 0, "goal": ["type": "streak", "cadence": ["frequency": "daily"]],
    ])

    static func entries(_ days: some Sequence<String>) -> [EntryRef] {
        days.map { day in
            EntryRef(uri: "at://did:plc:me/to.atpota.tracker.entry/\(day)", rkey: day, collection: TrackerCollection.entry.nsid,
                     value: ["date": .string(day), "value": 1])
        }
    }

    static func values(_ days: some Sequence<String>) -> [DayValue] { days.map { DayValue(date: $0, value: 1) } }

    /// The day that never was, and that the day before the next one is the next one.
    @Test(arguments: places) func theDayIsSkipped(_ at: Place) throws {
        let days = at.days, cal = at.cal
        #expect(Set(days).count == 11 && !days.contains(at.skipped) && days.first == at.from)
        let after = try #require(zip(days, at.nows).first { $0.0 > at.skipped })
        #expect(cal.dayKey(cal.addingDays(-1, to: after.1)) == after.0)
        #expect(at.nows.dropFirst().map { cal.dayKey(cal.dayBefore($0)) } == Array(days.dropLast()))
    }

    /// A run that starts after a day missed is its own days, never that many
    /// again of the day after the one skipped (`scripts/check-home.mjs`).
    @Test(.timeLimit(.minutes(1)), arguments: places) func aRunSinceADayMissed(_ at: Place) {
        let m = Metrics(cal: at.cal), missed = 2
        for (i, now) in at.nows.enumerated().dropFirst(missed + 1) {
            let kept = Array(at.days[..<missed]) + at.days[(missed + 1)...i], n = i - missed
            #expect(m.habitStreak(Self.values(kept), now: now) == n && m.forgivingStreak(Self.values(kept), now: now).streak == n)
            let window = at.dates.weekWindow(anchor: now, now: now)
            #expect(Kept.weekSummary(Self.stretch, entries: Self.entries(kept), window: window, now: now, cal: at.cal, locale: B.en,
                                     viewer: B.metric, ctx: nil, log: .silent) == "\(n)-day streak")
        }
    }

    /// The ledger's week: the days kept in a row ending today, or yesterday
    /// while today is still open.
    @Test(.timeLimit(.minutes(1)), arguments: places) func theLedger(_ at: Place) {
        let days = at.days, m = Metrics(cal: at.cal)
        for (i, now) in at.nows.enumerated() {
            let window = at.dates.weekWindow(anchor: now, now: now)
            func week(_ kept: ArraySlice<String>) -> String {
                let entries = [Self.stretch.uri: Self.entries(kept)]
                let rows = Kept.ledgerRows([Self.stretch], entriesByTracker: entries, window: window, now: now, cal: at.cal, locale: B.en,
                                           viewer: B.metric, ctx: nil)
                #expect((6 ... 7).contains(rows.first?.cells.count ?? 0))
                return Kept.weekSummary(Self.stretch, entries: Self.entries(kept), window: window, now: now, cal: at.cal, locale: B.en,
                                        viewer: B.metric, ctx: nil, log: .silent)
            }
            #expect(week(days[...i]) == "\(i + 1)-day streak")
            // As the streak everywhere else.
            let open = m.habitStreak(Self.values(days[..<i]), now: now)
            if open > 0 { #expect(week(days[..<i]) == "\(open)-day streak") } else { #expect(!week(days[..<i]).contains("streak")) }
        }
    }

    /// The streaks, and the periods and days a page draws.
    @Test(.timeLimit(.minutes(1)), arguments: places) func theStreaks(_ at: Place) {
        let days = at.days, m = Metrics(cal: at.cal), engine = GoalEngine(cal: at.cal, viewer: B.metric)
        for (i, now) in at.nows.enumerated() {
            let kept = Self.values(days[...i])
            #expect(m.habitStreak(kept, now: now) == i + 1)
            #expect(m.forgivingStreak(kept, now: now).streak == i + 1)
            #expect(engine.deriveGoalStatus(Self.stretch, entries: Self.entries(days[...i]), now: now).current == Double(i + 1))
            for period in ["daily", "weekly", "monthly", "yearly"] {
                #expect(m.habitStreak(kept, period: period, now: now) >= 1)
                #expect(m.lastNPeriods(kept, period: period, n: 14, now: now).count == 14)
            }
            #expect(m.lastNDays(kept, n: 14, now: now).count == 14 && !m.heatmapDays(kept, weeks: 3, now: now).isEmpty)
        }
    }

    /// The bars, the line and the calendar.
    @Test(.timeLimit(.minutes(1)), arguments: places) func theCharts(_ at: Place) {
        let days = at.days, a = Analytics(cal: at.cal, words: DateWords(locale: B.en, cal: at.cal))
        for (i, now) in at.nows.enumerated() {
            let kept = Self.values(days[...i])
            #expect(a.series(kept, fill: true, now: now).map(\.key) == Array(days[...i]))
            #expect(!a.series(kept, rangeDays: 14, fill: true, now: now).isEmpty)
            for period in [BucketPeriod.day, .week, .month, .year] {
                #expect((1 ... Analytics.maxDenseBuckets).contains(a.buckets(kept, period: period, rangeDays: 14, fill: true, now: now).count))
            }
            #expect((20 ... 21).contains(a.calendarCells(kept, weeks: 3, now: now).count))
        }
    }

    /// A day that came twice is one day of a run, which goes on past it to the
    /// first there is.
    @Test(.timeLimit(.minutes(1)), arguments: [("Pacific/Kwajalein", "1969-09-26", "1969-09-30"), ("Pacific/Apia", "1892-06-30", "1892-07-04")])
    func aDayThatCameTwice(zone: String, from: String, twice: String) {
        let at = Place(zone: zone, from: from, skipped: ""), cal = at.cal, m = Metrics(cal: cal), days = at.days
        #expect(Set(days).count == 10 && days.count { $0 == twice } == 2)
        for (i, now) in at.nows.enumerated() {
            let kept = Set(days[...i]).sorted(), window = at.dates.weekWindow(anchor: now, now: now)
            func week(_ kept: [String]) -> String {
                Kept.weekSummary(Self.stretch, entries: Self.entries(kept), window: window, now: now, cal: cal, locale: B.en, viewer: B.metric,
                                 ctx: nil, log: .silent)
            }
            #expect(m.habitStreak(Self.values(kept), now: now) == kept.count && week(kept) == "\(kept.count)-day streak")
            #expect(week([]).contains("streak") == false)
        }
    }

    /// The check-ins, which count dates rather than step a clock.
    @Test(.timeLimit(.minutes(1)), arguments: places) func theCheckins(_ at: Place) {
        let days = at.days, model = CheckinModel(cal: at.cal)
        let flow = CheckinFlow(model: model, words: DateWords(locale: B.en, cal: at.cal), locale: B.en, viewer: B.metric)
        let schedules = [
            ReminderSchedule(checkinId: "evening", name: "Evening", kind: "times", times: ["00:00", "20:30"], timezone: at.zone),
            ReminderSchedule(checkinId: "mood", name: "Mood", kind: "random", count: 3, window: CheckinWindow(from: "22:00", to: "02:00"),
                             timezone: at.zone),
        ]
        for (i, now) in at.nows.enumerated() {
            let records = days[...i].map { CheckinBench.occ("evening", $0, 1) }
            #expect((1 ... i + 1).contains(model.streak(CheckinBench.evening, records: records, now: now).length))
            #expect((1 ... i + 1).contains(flow.runOfDays(Self.entries(days[...i]), date: days[i])))
            let planned = LocalReminderPlanner(cal: at.cal).plan(schedules, now: JSEpoch.ms(now)) { _ in false }
            #expect(!planned.isEmpty && Set(planned.map(\.identifier)).count == planned.count)
        }
    }
}

private extension JSCalendar {
    /// Noon on a day by name.
    func make(from day: String) -> Date {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        return make(parts[0], parts[1] - 1, parts[2], 12)
    }
}
