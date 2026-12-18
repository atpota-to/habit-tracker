// Metrics: `src/utils/metrics.js` (docs/ios/port/04-utils-core.md §2.7, §3.4,
// vectors §5.9; check-welcome's metrics group). Europe/London unless a test
// names another zone; `Metrics` prints no words, so no locale is read. The
// rows marked Node were computed by Node 22 with TZ set to the zone and the
// web module imported as it is (K2.2a's differential run); where the JS read
// the clock, its `Date` was faked to `now`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct MetricsTests {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let m = Metrics(cal: london)

    /// `new Date(y, m0, d, h, mi)` in London.
    static func D(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date {
        london.make(y, m0, d, h, mi)
    }

    /// 04 §5's NOW: Sunday 18 October 2026, 20:20 BST.
    static let now = D(2026, 9, 18, 20, 20)

    static func e(_ date: String?, _ value: Double?) -> DayValue {
        DayValue(date: date, value: value)
    }

    static func oct(_ day: Int) -> String {
        "2026-10-\(day < 10 ? "0" : "")\(day)"
    }

    static func days(_ keys: [String], _ value: Double = 1) -> [DayValue] {
        keys.map { e($0, value) }
    }

    static func tracker(_ value: JSONObject) -> TrackerRef {
        TrackerRef(uri: "at://did:plc:me/to.atpota.tracker.number/t", rkey: "t",
                   collection: "to.atpota.tracker.number", value: value)
    }

    /// A tracker whose goal has this cadence.
    static func cadence(_ c: JSONObject) -> TrackerRef {
        tracker(["goal": ["type": "streak", "cadence": .object(c)]])
    }

    static func goal(_ g: JSONObject) -> TrackerRef {
        tracker(["goal": .object(g)])
    }

    // MARK: 04 §5.9

    @Test func dailyStreakAtNow() {
        let base = Self.days((13 ... 17).map(Self.oct))
        #expect(Self.m.habitStreak(base, period: "daily", target: 1, now: Self.now) == 5)
        #expect(Self.m.habitStreak(base + [Self.e(Self.oct(18), 1)], period: "daily", target: 1, now: Self.now) == 6)
        #expect(Self.m.habitStreak(base, period: "daily", target: 1, now: Self.D(2026, 9, 25, 9, 0)) == 0)
    }

    @Test func currentPeriodIsNows() {
        let base = Self.days((13 ... 17).map(Self.oct))
        #expect(Self.m.periodProgress(base, period: "daily", target: 1, now: Self.D(2026, 9, 17, 9, 0)).met)
        #expect(!Self.m.periodProgress(base, period: "daily", target: 1, now: Self.D(2026, 9, 18, 9, 0)).met)
    }

    @Test func weeklyAndMonthlyStreaks() {
        let m = Self.m
        #expect(m.habitStreak(Self.days(["2026-09-28", "2026-10-06", "2026-10-12"]), period: "weekly", now: Self.now) == 3)
        #expect(m.habitStreak(Self.days(["2026-09-21", "2026-10-06", "2026-10-12"]), period: "weekly", now: Self.now) == 2)
        #expect(m.habitStreak(Self.days(["2026-08-03", "2026-09-15"]), period: "monthly", now: Self.now) == 2)
        #expect(m.habitStreak(Self.days(["2026-08-03", "2026-09-15", "2026-10-01"]), period: "monthly", now: Self.now) == 3)
    }

    @Test func multiPerDayStreakSumsTheDay() {
        let entries = [Self.e(Self.oct(16), 2), Self.e(Self.oct(17), 1), Self.e(Self.oct(17), 1)]
        #expect(Self.m.habitStreak(entries, period: "daily", target: 2, now: Self.now) == 2)
    }

    @Test func periodDataTallies() {
        let data = Self.m.periodData([Self.e(Self.oct(12), 0), Self.e(Self.oct(13), 2), Self.e(Self.oct(19), -1)],
                                     period: "weekly")
        #expect(data == ["2026-10-12": PeriodTally(count: 2, logged: true),
                         "2026-10-19": PeriodTally(count: 0, logged: true)])
    }

    @Test func weeklyProgress() {
        let p = Self.m.periodProgress(Self.days([Self.oct(12), Self.oct(14)]), period: "weekly", target: 3, now: Self.now)
        #expect(p == PeriodProgress(count: 2, target: 3, met: false))
    }

    @Test func successAndLoggedCounts() {
        let entries = [Self.e(Self.oct(10), 0), Self.e(Self.oct(11), 2), Self.e(Self.oct(12), 1)]
        #expect(Self.m.successCount(entries, period: "daily", target: 1) == 2)
        #expect(Self.m.loggedPeriodCount(entries, period: "daily") == 3)
    }

    @Test func currentWeekHasNoUpperBound() {
        let scoped = Self.m.entriesInScope(Self.days([Self.oct(11), Self.oct(12), Self.oct(25)]), period: "week",
                                           scope: "current", rollingWindowDays: nil, now: Self.now)
        #expect(scoped.map(\.date) == ["2026-10-12", "2026-10-25"])
    }

    @Test func currentMeanAndTotal() {
        let entries = [Self.e("a", 3), Self.e("b", nil), Self.e("c", 5)]
        #expect(Metrics.targetCurrentScaled(entries, aggregation: "sum", startValueScaled: 9) == 8)
        #expect(Metrics.targetCurrentScaled([], aggregation: "latest", startValueScaled: 9) == 9)
        #expect(Metrics.meanScaled([Self.e("a", 3), Self.e("b", 4)]) == 3.5)
    }

    @Test func reachedAndMax() {
        let reach = Self.goal(["type": "reach", "targetValue": 10, "aggregation": "sum"])
        #expect(Metrics.goalReached(reach, [Self.e("a", 4), Self.e("b", 6)]))
        // `[4, 'x', -2]` as records: a string value reads as no value (`Number('x') || 0`).
        let raw: [JSONValue] = [4, "x", -2]
        let records: [EntryRef] = raw.enumerated().map { i, v in
            EntryRef(uri: "at://did:plc:me/to.atpota.tracker.entry/e\(i)", rkey: "e\(i)",
                     collection: "to.atpota.tracker.entry", value: ["date": .string(Self.oct(i + 1)), "value": v])
        }
        #expect(Metrics.allTimeMaxScaled(records.map(\.dayValue)) == 4)
    }

    @Test func milestones() {
        #expect(Metrics.streakMilestone(7) == 7)
        #expect(Metrics.streakMilestone(8) == 0)
        #expect(Metrics.streakMilestone(1000) == 1000)
        #expect(Metrics.streakMilestone(1001) == 0)
        #expect(Metrics.streakMilestone(0) == 0)
        #expect(Metrics.streakMilestones == [3, 7, 14, 30, 60, 100, 150, 200, 365, 500, 1000])
    }

    // MARK: The words tables

    @Test func periodWords() {
        #expect(Metrics.periodLabel == ["daily": "day", "weekly": "week", "monthly": "month", "yearly": "year"])
        #expect(Metrics.periodThis == ["daily": "today", "weekly": "this week", "monthly": "this month",
                                       "yearly": "this year"])
        // C-179: own keys only (JS `PERIOD_LABEL['toString']` is a function).
        #expect(Metrics.periodLabel["toString"] == nil)
    }

    // MARK: The cadence (Node)

    @Test func habitPeriodReadsTheFrequency() {
        #expect(Metrics.habitPeriod(Self.tracker([:])) == "daily")
        #expect(Metrics.habitPeriod(Self.cadence(["frequency": "weekly"])) == "weekly")
        #expect(Metrics.habitPeriod(Self.cadence(["frequency": ""])) == "daily")
        #expect(Metrics.habitPeriod(Self.cadence(["frequency": "fortnightly"])) == "fortnightly")
        // A goal that isn't an object has no cadence.
        #expect(Metrics.habitPeriod(Self.tracker(["goal": "weekly"])) == "daily")
    }

    @Test func habitTargetFloorsToOneOrMore() {
        #expect(Metrics.habitTarget(Self.cadence(["timesPerPeriod": "3"])) == 3)
        #expect(Metrics.habitTarget(Self.cadence(["timesPerPeriod": 2.7])) == 2)
        #expect(Metrics.habitTarget(Self.cadence(["timesPerPeriod": 0])) == 1)
        #expect(Metrics.habitTarget(Self.cadence(["timesPerPeriod": -2])) == 1)
        #expect(Metrics.habitTarget(Self.cadence(["timesPerPeriod": [4]])) == 4)
        #expect(Metrics.habitTarget(Self.cadence(["timesPerPeriod": "x"])) == 1)
        #expect(Metrics.habitTarget(Self.cadence([:])) == 1)
        #expect(Metrics.habitTarget(Self.tracker([:])) == 1)
        // JS Infinity: no count meets it, nor Int.max.
        #expect(Metrics.habitTarget(Self.cadence(["timesPerPeriod": "Infinity"])) == Int.max)
        #expect(Metrics.habitTarget(Self.cadence(["timesPerPeriod": 1e300])) == Int.max)
    }

    @Test func habitRateClamps() {
        #expect(Metrics.habitRate(Self.cadence(["rate": 150])) == 100)
        #expect(Metrics.habitRate(Self.cadence(["rate": -5])) == 0)
        #expect(Metrics.habitRate(Self.cadence(["rate": "70"])) == 70)
        #expect(Metrics.habitRate(Self.cadence(["rate": "x"])) == 0)
        #expect(Metrics.habitRate(Self.cadence(["rate": "Infinity"])) == 0)
        #expect(Metrics.habitRate(Self.cadence([:])) == 0)
        #expect(Metrics.habitRate(Self.cadence(["rate": 50.5])) == 50.5)
        #expect(Metrics.habitRate(Self.cadence(["rate": -0.0])).sign == .plus)
    }

    @Test func perDayCapsAreDailyOnly() {
        #expect(Metrics.habitPerDayMax(Self.cadence(["frequency": "fortnightly", "timesPerPeriod": 3])) == 0)
        #expect(Metrics.habitPerDayMax(Self.cadence(["timesPerPeriod": 3])) == 3)
        #expect(Metrics.habitPerDayMax(Self.cadence(["frequency": "weekly", "timesPerPeriod": 3])) == 0)
        #expect(Metrics.habitMultiPerDay(Self.cadence(["timesPerPeriod": 3])))
        #expect(!Metrics.habitMultiPerDay(Self.cadence(["timesPerPeriod": 1])))
        #expect(!Metrics.habitMultiPerDay(Self.cadence(["frequency": "weekly", "timesPerPeriod": 3])))
    }

    // MARK: Periods and odd days (Node)

    @Test func dayKeysReadAsV8ReadsThem() {
        // `junk`, `""` and `2026-13-01` are Invalid Dates, all one period;
        // `2026-02-31` rolls to 3 March; `2026-10` and `2026` are the 1st.
        let data = Self.m.periodData([Self.e("junk", 1), Self.e("2026-02-31", 2), Self.e("2026-10", 1),
                                      Self.e("2026", 0), Self.e("", 1), Self.e("2026-13-01", 1), Self.e(nil, 5),
                                      Self.e("0050-03-15", 1)], period: "daily")
        #expect(data == ["NaN-NaN-NaN": PeriodTally(count: 3, logged: true),
                         "2026-03-03": PeriodTally(count: 2, logged: true),
                         "2026-10-01": PeriodTally(count: 1, logged: true),
                         "2026-01-01": PeriodTally(count: 0, logged: true),
                         "50-03-15": PeriodTally(count: 1, logged: true)])
        let odd = [Self.e("junk", 1), Self.e("nope", 0), Self.e(Self.oct(18), 1)]
        #expect(Self.m.loggedPeriodCount(odd) == 2)
        #expect(Self.m.successCount(odd) == 2)
    }

    @Test func monthAndYearStartsTakeTheConstructorsYear() {
        // `new Date(50, 2, 1)` is 1950: the month's and year's first day go
        // through the constructor; a week's through `setDate`, which keeps 50.
        let monthly = Self.m.periodData(Self.days(["0050-03-15", "0099-12-31", "0100-01-01", Self.oct(18)]),
                                        period: "monthly")
        #expect(Set(monthly.keys) == ["1950-03-01", "1999-12-01", "100-01-01", "2026-10-01"])
        #expect(Set(Self.m.periodData(Self.days(["0050-03-15", Self.oct(18)]), period: "yearly").keys)
                == ["1950-01-01", "2026-01-01"])
        #expect(Set(Self.m.periodData(Self.days(["0050-03-15"]), period: "weekly").keys) == ["50-03-14"])
    }

    @Test func periodKeys() {
        #expect(Self.m.periodKey(Self.now, "daily") == "2026-10-18")
        #expect(Self.m.periodKey(Self.now, "weekly") == "2026-10-12")
        #expect(Self.m.periodKey(Self.now, "monthly") == "2026-10-01")
        #expect(Self.m.periodKey(Self.now, "yearly") == "2026-01-01")
        #expect(Self.m.periodKey(Self.now, "hourly") == "2026-10-18")
    }

    @Test func streaksAcrossDSTAndYears() {
        let m = Self.m
        #expect(m.habitStreak(Self.days(["2026-10-12", "2026-10-19", "2026-10-26"]), period: "weekly",
                              now: Self.D(2026, 10, 2, 9)) == 3)
        #expect(m.habitStreak(Self.days(["2026-10-24", "2026-10-25", "2026-10-26"]),
                              now: Self.D(2026, 9, 26, 0, 30)) == 3)
        #expect(m.habitStreak(Self.days(["2026-03-28", "2026-03-29", "2026-03-30"]),
                              now: Self.D(2026, 2, 30, 1, 30)) == 3)
        #expect(m.habitStreak([Self.e("2024-05-01", 1), Self.e("2025-12-31", 1), Self.e("2026-01-01", 0)],
                              period: "yearly", now: Self.now) == 2)
        // An unknown period is daily.
        #expect(m.habitStreak(Self.days([Self.oct(17), Self.oct(18)]), period: "fortnightly", now: Self.now) == 2)
        #expect(m.habitStreak(Self.days([Self.oct(17), Self.oct(18)]), period: "", now: Self.now) == 2)
    }

    @Test func santiagoSkippedMidnight() {
        // 6 September 2026 starts at 01:00 in Santiago; it is still one day.
        let cal = JSCalendar(timeZone: TimeZone(identifier: "America/Santiago")!)
        let m = Metrics(cal: cal)
        let now = cal.make(2026, 8, 7, 12)
        #expect(m.habitStreak(Self.days(["2026-09-04", "2026-09-05", "2026-09-06", "2026-09-07"]), now: now) == 4)
        #expect(m.periodData([Self.e("2026-09-06", 1), Self.e("2026-09-07", 2)], period: "daily")
                == ["2026-09-06": PeriodTally(count: 1, logged: true), "2026-09-07": PeriodTally(count: 2, logged: true)])
        #expect(m.habitStreak(Self.days(["2026-08-31", "2026-09-07"]), period: "weekly", now: now) == 2)
        #expect(m.entriesInScope(Self.days(["2026-09-05", "2026-09-06"]), period: "rolling", scope: "current",
                                 rollingWindowDays: 2, now: now).map(\.date) == ["2026-09-06"])
    }

    @Test func aTargetUnderOneReadsAsOne() {
        // The JS walks back forever (every period meets 0); no caller passes one.
        let entries = Self.days([Self.oct(17), Self.oct(18)])
        #expect(Self.m.habitStreak(entries, target: 0, now: Self.now) == 2)
        #expect(Self.m.habitStreak(entries, target: -3, now: Self.now) == 2)
        // The finite readers keep the JS's answer: every logged period meets 0.
        #expect(Self.m.successCount([Self.e(Self.oct(17), 0)], target: 0) == 1)
        #expect(Self.m.todayState([Self.e(Self.oct(18), 0)], target: 0, now: Self.now) == .hit)
    }

    // MARK: Forgiving streaks (Node)

    @Test func forgivingStreaks() {
        let history = [Self.e(Self.oct(12), 1), Self.e(Self.oct(13), 0), Self.e(Self.oct(14), 1),
                       Self.e(Self.oct(15), 1), Self.e(Self.oct(16), 1), Self.e(Self.oct(17), 1)]
        #expect(Self.m.forgivingStreak(history, ratePct: 80, now: Self.now)
                == ForgivingStreak(streak: 6, rate: 0.8333333333333334, target: 0.8, met: true, hits: 5, total: 6))
        #expect(Self.m.forgivingStreak(history, ratePct: 100, now: Self.now)
                == ForgivingStreak(streak: 4, rate: 0.8333333333333334, target: 1, met: false, hits: 5, total: 6))
        #expect(Self.m.forgivingStreak([], now: Self.now)
                == ForgivingStreak(streak: 0, rate: 0, target: 1, met: false, hits: 0, total: 0))
        // An unlogged day ends the walk.
        #expect(Self.m.forgivingStreak(Self.days([Self.oct(14), Self.oct(16), Self.oct(17), Self.oct(18)]),
                                       ratePct: 50, now: Self.now)
                == ForgivingStreak(streak: 3, rate: 1, target: 0.5, met: true, hits: 4, total: 4))
        // NaN reads as 0.
        #expect(Self.m.forgivingStreak([Self.e(Self.oct(17), 0), Self.e(Self.oct(16), 1)], ratePct: .nan, now: Self.now)
                == ForgivingStreak(streak: 2, rate: 0.5, target: 0, met: true, hits: 1, total: 2))
    }

    // MARK: Windows at `now` (Node; the JS read the clock)

    @Test func lastDaysAcrossTheClockChange() {
        let now = Self.D(2026, 9, 26, 0, 30)   // 00:30 GMT, the day after the clocks go back
        let days = Self.m.lastNDays([Self.e("2026-10-24", 2), Self.e("2026-10-25", 0), Self.e("2026-10-26", nil)],
                                    n: 4, now: now)
        #expect(days.map(\.date) == ["2026-10-23", "2026-10-24", "2026-10-25", "2026-10-26"])
        #expect(days.map(\.state) == [PeriodState.none, .hit, .miss, PeriodState.none])
        #expect(days.map(\.today) == [false, false, false, true])
        #expect(Self.m.lastNDays([], n: 0, now: now).isEmpty)
        #expect(Self.m.lastNDays([], n: -2, now: now).isEmpty)
    }

    @Test func lastPeriods() {
        let entries = [Self.e("2026-09-29", 1), Self.e("2026-10-06", 2), Self.e("2026-10-07", 1),
                       Self.e("2026-10-13", 0), Self.e("2026-10-15", 1)]
        let weeks = Self.m.lastNPeriods(entries, period: "weekly", n: 3, target: 2, now: Self.now)
        #expect(weeks.map(\.key) == ["2026-09-28", "2026-10-05", "2026-10-12"])
        #expect(weeks.map(\.state) == [.partial, .hit, .partial])
        #expect(weeks.map(\.count) == [1, 3, 1])
        #expect(weeks.map(\.target) == [2, 2, 2])
        #expect(weeks.map(\.current) == [false, false, true])
        let months = Self.m.lastNPeriods([Self.e("2026-09-03", 1)], period: "monthly", n: 2, now: Self.now)
        #expect(months.map(\.key) == ["2026-09-01", "2026-10-01"])
        #expect(months.map(\.state) == [.hit, PeriodState.none])
        #expect(Self.m.lastNPeriods([], n: 0, now: Self.now).isEmpty)
    }

    @Test func heatmap() {
        let cells = Self.m.heatmapDays([Self.e(Self.oct(18), 1)], weeks: 1, now: Self.now)
        #expect(cells.map(\.date) == (12 ... 18).map(Self.oct))
        #expect(cells.last?.state == .hit && cells.last?.today == true)
        #expect(cells.dropLast().allSatisfy { $0.state == PeriodState.none && !$0.today })
        #expect(Self.m.heatmapDays([], now: Self.now).count == 98)
        #expect(Self.m.heatmapDays([], weeks: 0, now: Self.now).isEmpty)
    }

    @Test func todayStates() {
        let m = Self.m
        #expect(m.todayState([Self.e(Self.oct(13), 1)], period: "weekly", target: 2, now: Self.now) == .partial)
        #expect(m.todayState([Self.e(Self.oct(13), 0)], period: "weekly", target: 2, now: Self.now) == .miss)
        #expect(m.todayState([Self.e(Self.oct(13), 2)], period: "weekly", target: 2, now: Self.now) == .hit)
        #expect(m.todayState([], period: "weekly", target: 2, now: Self.now) == PeriodState.none)
        #expect(m.todayState([Self.e(Self.oct(18), 1)], now: Self.now) == .hit)
    }

    @Test func todayValue() {
        #expect(Self.m.todayValueScaled([Self.e(Self.oct(18), 4)], now: Self.now) == .some(.some(4)))
        // An entry without a value (JS `undefined`) is not "no entry".
        #expect(Self.m.todayValueScaled([Self.e(Self.oct(18), nil)], now: Self.now) == .some(nil))
        #expect(Self.m.todayValueScaled([Self.e(Self.oct(17), 4)], now: Self.now) == nil)
    }

    @Test func valuesByDateLastWins() {
        let map = Self.m.valuesByDate([Self.e(Self.oct(18), 1), Self.e(Self.oct(18), 3), Self.e(Self.oct(17), nil),
                                       Self.e(nil, 2)])
        #expect(map.count == 2)
        #expect(map[Self.oct(18)] == .some(3))
        #expect(map[Self.oct(17)] == .some(nil))
        // C-179: a Swift dictionary keeps `__proto__` as a day like any other.
        #expect(Self.m.valuesByDate([Self.e("__proto__", 1)])["__proto__"] == .some(1))
    }

    // MARK: Scope (Node)

    @Test func rollingWindows() {
        let m = Self.m
        func scoped(_ e: [DayValue], _ period: String?, _ window: Double? = nil, scope: String? = "current") -> [String?] {
            m.entriesInScope(e, period: period, scope: scope, rollingWindowDays: window, now: Self.now).map(\.date)
        }
        #expect(scoped(Self.days(["2026-10-15", "2026-10-16", "2026-10-20"]), "rolling", 3) == ["2026-10-16", "2026-10-20"])
        // `setDate(getDate() - w + 1)` truncates the whole sum: 18 - 1.5 + 1 is day 17.
        #expect(scoped(Self.days(["2026-10-16", "2026-10-17"]), "rolling", 1.5) == ["2026-10-17"])
        #expect(scoped(Self.days(["2026-09-30", "2026-10-01"]), "rolling", 18.5) == ["2026-09-30", "2026-10-01"])
        #expect(scoped(Self.days(["2026-09-29", "2026-09-30"]), "rolling", 19.5) == ["2026-09-30"])
        // nil, 0 and NaN are the default week.
        for window: Double? in [nil, 0, .nan] {
            #expect(scoped(Self.days(["2026-10-11", "2026-10-12"]), "rolling", window) == ["2026-10-12"])
        }
        // Past JS's dates the start is "NaN-NaN-NaN": every dated entry sorts
        // before it but those spelled with a late letter; an undated one stays.
        #expect(scoped([Self.e(Self.oct(18), 1), Self.e("junk", 1), Self.e(nil, 1), Self.e("NaN-NaN-NaN", 1),
                        Self.e("-1-01-01", 1)], "rolling", 1e9) == ["junk", nil, "NaN-NaN-NaN"])
        #expect(scoped([Self.e("2026-09-30", 1), Self.e("2026-10-01", 1), Self.e(nil, 2)], "month") == ["2026-10-01", nil])
        #expect(scoped(Self.days(["2026-10-17", "2026-10-18"]), "day") == ["2026-10-18"])
        #expect(scoped(Self.days(["2026-01-01"]), "year") == ["2026-01-01"])
        #expect(scoped(Self.days(["2026-01-01"]), "week", scope: "all") == ["2026-01-01"])
        #expect(scoped(Self.days(["2026-01-01"]), "week", scope: nil) == ["2026-01-01"])
    }

    // MARK: Values (Node)

    @Test func recentValuesSliceAsJS() {
        let e = [Self.e("a", 1), Self.e("b", 2), Self.e("c", 3)]
        #expect(Metrics.recentValues(e, n: 2) == [2, 3])
        #expect(Metrics.recentValues(e, n: 0) == [1, 2, 3])
        #expect(Metrics.recentValues(e, n: -1) == [2, 3])
        #expect(Metrics.recentValues(e, n: Int.min).isEmpty)
        #expect(Metrics.recentValues([Self.e("a", 1), Self.e("b", nil), Self.e("c", 3)]) == [1, 0, 3])
        #expect(Metrics.targetCurrentScaled([Self.e("a", 3), Self.e("b", nil)], aggregation: "latest",
                                            startValueScaled: 9) == 0)
        #expect(Metrics.meanScaled([]) == 0)
        #expect(Metrics.allTimeMaxScaled([Self.e("a", -3), Self.e("b", -1)]) == 0)
        #expect(Metrics.allTimeMaxScaled([]) == 0)
    }

    @Test func goalReachedReadsTheGoal() {
        let falling = [Self.e("a", 72), Self.e("b", 69)]
        #expect(Metrics.goalReached(Self.goal(["type": "reach", "targetValue": 70, "aggregation": "latest",
                                               "direction": "decrease"]), falling))
        #expect(!Metrics.goalReached(Self.goal(["type": "reach", "targetValue": 70, "aggregation": "mean",
                                                "direction": "decrease"]), falling))
        // No entries: a latest reading starts from `startValue`, a total from 0.
        #expect(Metrics.goalReached(Self.goal(["type": "reach", "targetValue": 10, "aggregation": "latest",
                                               "startValue": 12]), []))
        #expect(!Metrics.goalReached(Self.goal(["type": "reach", "targetValue": 10, "aggregation": "sum",
                                                "startValue": 12]), []))
        // Two strings compare as JS compares strings: "7" >= "10".
        #expect(Metrics.goalReached(Self.goal(["type": "reach", "targetValue": "10", "aggregation": "latest",
                                               "startValue": "7"]), []))
        #expect(!Metrics.goalReached(Self.goal(["type": "reach", "aggregation": "sum"]), [Self.e("a", 5)]))
        #expect(!Metrics.goalReached(Self.goal(["type": "reach", "targetValue": .null]), [Self.e("a", 5)]))
        #expect(!Metrics.goalReached(Self.goal(["type": "streak", "targetValue": 1]), [Self.e("a", 5)]))
        #expect(!Metrics.goalReached(Self.tracker([:]), [Self.e("a", 5)]))
        #expect(Metrics.goalReached(Self.goal(["type": "reach", "targetValue": 0]), []))
        #expect(!Metrics.goalReached(Self.goal(["type": "reach", "targetValue": "x"]), [Self.e("a", 5)]))
    }

    // MARK: Odd calendars (Node; verify-K2.2a)

    @Test func apiaSkippedDay() {
        // Samoa skipped 30 December 2011: `setDate` into it lands on the 31st,
        // so the JS lists the 31st twice (its daily streak walk would loop there).
        let cal = JSCalendar(timeZone: TimeZone(identifier: "Pacific/Apia")!)
        let m = Metrics(cal: cal)
        let now = cal.make(2012, 0, 1, 12)
        let entries = [Self.e("2011-12-29", 1), Self.e("2011-12-30", 0), Self.e("2011-12-31", 2)]
        let days = m.lastNDays(entries, n: 4, now: now)
        #expect(days.map(\.date) == ["2011-12-29", "2011-12-31", "2011-12-31", "2012-01-01"])
        #expect(days.map(\.state) == [.hit, .hit, .hit, PeriodState.none])
        #expect(days.map(\.today) == [false, false, false, true])
        #expect(m.periodData(entries, period: "daily") == ["2011-12-29": PeriodTally(count: 1, logged: true),
                                                           "2011-12-31": PeriodTally(count: 2, logged: true)])
        let weeks = m.lastNPeriods([Self.e("2011-12-30", 1)], period: "weekly", n: 2, now: now)
        #expect(weeks.map(\.key) == ["2011-12-19", "2011-12-26"])
        #expect(weeks.map(\.state) == [PeriodState.none, .hit])
        #expect(m.todayState([Self.e("2012-01-01", 1)], now: now) == .hit)
        #expect(m.entriesInScope(Self.days(["2011-12-28", "2011-12-29", "2011-12-31"]), period: "rolling",
                                 scope: "current", rollingWindowDays: 3, now: now).map(\.date) == ["2011-12-31"])
        // The JS never returns here (the walk meets the 31st again and again);
        // the Swift walk stops within the periods logged.
        let met = Self.days(["2011-12-29", "2011-12-31", "2012-01-01"])
        #expect(m.habitStreak(met, now: now) <= 3)
        #expect(m.forgivingStreak(met, now: now).streak <= 3)
    }

    @Test func monthWalksThroughTheYearHundred() {
        // `prevPeriodStart` steps back with `setMonth` (year 99 stays 99), but
        // the next `periodStart` is `new Date(99, 11, 1)`: 1999. The keys jump.
        let now = Self.london.makeRaw(100, 1, 10, 12)
        let months = Self.m.lastNPeriods([Self.e("0100-01-05", 1), Self.e("0099-12-05", 1)], period: "monthly", n: 4,
                                         now: now)
        #expect(months.map(\.key) == ["1999-11-01", "99-12-01", "100-01-01", "100-02-01"])
        #expect(months.map(\.state) == [PeriodState.none, PeriodState.none, .hit, PeriodState.none])
        #expect(Self.m.lastNPeriods([], period: "yearly", n: 3, now: now).map(\.key)
                == ["1998-01-01", "99-01-01", "100-01-01"])
        // The streak walks through the same jump: 100-02, 100-01, then 1999-12.
        #expect(Self.m.habitStreak(Self.days(["0100-02-05", "0100-01-05", "0099-12-05"]), period: "monthly",
                                   now: now) == 3)
    }

    @Test func asuncionSkippedFirstOfTheMonth() {
        // 1 October 2023 started at 01:00 in Paraguay: the month's first day
        // and every day key still read as that day.
        let cal = JSCalendar(timeZone: TimeZone(identifier: "America/Asuncion")!)
        let m = Metrics(cal: cal)
        let months = m.lastNPeriods([Self.e("2023-10-01", 1), Self.e("2023-09-30", 1)], period: "monthly", n: 2,
                                    now: cal.make(2023, 9, 10, 9))
        #expect(months.map(\.key) == ["2023-09-01", "2023-10-01"])
        #expect(months.map(\.state) == [.hit, .hit])
        #expect(m.habitStreak(Self.days(["2023-09-29", "2023-09-30", "2023-10-01", "2023-10-02"]),
                              now: cal.make(2023, 9, 2, 9)) == 4)
        #expect(m.periodData(Self.days(["2023-10-01", "2023-10-02"]), period: "weekly")
                == ["2023-09-25": PeriodTally(count: 1, logged: true), "2023-10-02": PeriodTally(count: 1, logged: true)])
    }

    @Test func lordHoweHalfHourChange() {
        // 5 April 2026: 02:00 goes back to 01:30; 01:45 is read the first time.
        let cal = JSCalendar(timeZone: TimeZone(identifier: "Australia/Lord_Howe")!)
        let m = Metrics(cal: cal)
        let now = cal.make(2026, 3, 5, 1, 45)
        let entries = Self.days(["2026-04-03", "2026-04-04", "2026-04-05"])
        #expect(m.lastNDays(Array(entries.dropFirst()), n: 3, now: now).map(\.state) == [PeriodState.none, .hit, .hit])
        #expect(m.habitStreak(entries, now: now) == 3)
    }

    // MARK: Targets of 0 and odd rates (Node; verify-K2.2a)

    @Test func zeroTargetsAndInfiniteRates() {
        // A target of 0 meets every period, the unlogged current one too, and
        // that one ends the forgiving walk before it starts.
        #expect(Self.m.forgivingStreak([Self.e(Self.oct(16), 0), Self.e(Self.oct(17), 0)], target: 0, now: Self.now)
                == ForgivingStreak(streak: 0, rate: 1, target: 1, met: true, hits: 2, total: 2))
        #expect(Self.m.forgivingStreak([Self.e(Self.oct(17), 0), Self.e(Self.oct(18), 0)], target: 0, now: Self.now)
                == ForgivingStreak(streak: 2, rate: 1, target: 1, met: true, hits: 2, total: 2))
        #expect(Self.m.forgivingStreak([Self.e(Self.oct(17), 1), Self.e(Self.oct(16), 0)], ratePct: .infinity,
                                       now: Self.now)
                == ForgivingStreak(streak: 1, rate: 0.5, target: 1, met: false, hits: 1, total: 2))
        let days = Self.m.lastNPeriods([Self.e(Self.oct(17), 0)], n: 2, target: 0, now: Self.now)
        #expect(days.map(\.state) == [.hit, PeriodState.none])
        #expect(days.map(\.count) == [0, 0])
    }

    @Test func goalReachedCoercesAsJS() {
        func reached(_ g: JSONObject, _ e: [DayValue] = []) -> Bool { Metrics.goalReached(Self.goal(g), e) }
        // An array target reads through its string: [10] is 10, [10, 1] NaN.
        #expect(reached(["type": "reach", "targetValue": [10], "aggregation": "sum"], [Self.e("a", 4), Self.e("b", 6)]))
        #expect(!reached(["type": "reach", "targetValue": [10, 1], "aggregation": "sum"], [Self.e("a", 40)]))
        // An object target is "[object Object]": a string start compares as text.
        #expect(reached(["type": "reach", "targetValue": [:], "startValue": "a"]))
        #expect(!reached(["type": "reach", "targetValue": [:], "startValue": "["]))
        #expect(reached(["type": "reach", "targetValue": true, "startValue": 1]))
        #expect(reached(["type": "reach", "targetValue": "", "startValue": []]))
        // With no entries a total is 0 and a mean 0, whatever the start.
        #expect(reached(["type": "reach", "targetValue": 5, "direction": "decrease", "aggregation": "sum"]))
        #expect(!reached(["type": "reach", "targetValue": -1, "direction": "decrease", "aggregation": "mean",
                          "startValue": -5]))
    }

    @Test func aFrequencyThatIsNotAStringIsNotDaily() {
        // JS compares `habitPeriod(t) === 'daily'`, which an array never is.
        for (frequency, period) in [(JSONValue.array(["daily"]), "daily"), (["weekly"], "weekly"), ([], ""),
                                    (5, "5"), (true, "true")] {
            let t = Self.cadence(["frequency": frequency, "timesPerPeriod": 3])
            #expect(Metrics.habitPeriod(t) == period)
            #expect(!Metrics.habitMultiPerDay(t))
            #expect(Metrics.habitPerDayMax(t) == 0)
        }
        #expect(Metrics.habitPerDayMax(Self.cadence(["frequency": .null, "timesPerPeriod": 3])) == 3)
        #expect(Metrics.habitPerDayMax(Self.cadence(["frequency": false, "timesPerPeriod": 3])) == 3)
    }
}
