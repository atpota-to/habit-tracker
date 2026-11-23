import Foundation
import Testing
import TrackerKit

private typealias F = JSAnalyticsFixture

/// utils/metrics.js (04 §2.7): the rows of 04 §5.9, then every row of
/// `js-analytics-metrics-<zone>.json` and `js-analytics-trackers.json`,
/// which hold what the web's own functions answered.
@Suite struct MetricsTests {
    private static let cal = JSCoreFixture.london
    private static let metrics = Metrics(cal: cal)
    /// `NOW`: Sunday 18 October 2026, 20:20 in London.
    private static let now = cal.make(2026, 9, 18, 20, 20)

    /// Entries of October 2026, one for each `(day, value)`.
    private static func october(_ days: [(Int, Double?)]) -> [DayValue] {
        days.map { DayValue(date: "2026-10-" + (String($0.0).count < 2 ? "0" : "") + String($0.0), value: $0.1) }
    }

    private static func october(_ days: Int...) -> [DayValue] {
        october(days.map { ($0, 1) })
    }

    // MARK: - 04 §5.9

    @Test func dailyStreak() {
        let m = Self.metrics
        #expect(m.habitStreak(Self.october(13, 14, 15, 16, 17), period: "daily", target: 1, now: Self.now) == 5)
        #expect(m.habitStreak(Self.october(13, 14, 15, 16, 17, 18), period: "daily", target: 1, now: Self.now) == 6)
        // A week later the run is over.
        #expect(m.habitStreak(Self.october(13, 14, 15, 16, 17), period: "daily", target: 1, now: Self.cal.make(2026, 9, 25, 9, 0)) == 0)
    }

    @Test func theCurrentPeriodIsNows() {
        let m = Self.metrics
        let entries = Self.october(13, 14, 15, 16, 17)
        #expect(m.periodProgress(entries, period: "daily", target: 1, now: Self.cal.make(2026, 9, 17, 9, 0)).met)
        #expect(!m.periodProgress(entries, period: "daily", target: 1, now: Self.cal.make(2026, 9, 18, 9, 0)).met)
    }

    @Test func weeklyAndMonthlyStreaks() {
        let m = Self.metrics
        let september28 = DayValue(date: "2026-09-28", value: 1)
        let september21 = DayValue(date: "2026-09-21", value: 1)
        #expect(m.habitStreak([september28] + Self.october(6, 12), period: "weekly", target: 1, now: Self.now) == 3)
        #expect(m.habitStreak([september21] + Self.october(6, 12), period: "weekly", target: 1, now: Self.now) == 2)

        let months = [DayValue(date: "2026-08-03", value: 1), DayValue(date: "2026-09-15", value: 1)]
        #expect(m.habitStreak(months, period: "monthly", target: 1, now: Self.now) == 2)
        #expect(m.habitStreak(months + Self.october(1), period: "monthly", target: 1, now: Self.now) == 3)
    }

    @Test func aDayOfTwoAndTwoEntriesOfOne() {
        let entries = Self.october([(16, 2), (17, 1), (17, 1)])
        #expect(Self.metrics.habitStreak(entries, period: "daily", target: 2, now: Self.now) == 2)
    }

    @Test func periodDataByWeek() {
        let data = Self.metrics.periodData(Self.october([(12, 0), (13, 2), (19, -1)]), period: "weekly")
        #expect(data == ["2026-10-12": PeriodTally(count: 2, logged: true), "2026-10-19": PeriodTally(count: 0, logged: true)])
    }

    @Test func weeklyProgress() {
        let progress = Self.metrics.periodProgress(Self.october(12, 14), period: "weekly", target: 3, now: Self.now)
        #expect(progress == PeriodProgress(count: 2, target: 3, met: false))
    }

    @Test func successAndLoggedCounts() {
        let entries = Self.october([(16, 0), (17, 2), (18, 1)])
        #expect(Self.metrics.successCount(entries, period: "daily", target: 1) == 2)
        #expect(Self.metrics.loggedPeriodCount(entries, period: "daily") == 3)
    }

    @Test func scopeHasNoUpperBound() {
        let kept = Self.metrics.entriesInScope(Self.october(11, 12, 25), period: "week", scope: "current", rollingWindowDays: nil,
                                               now: Self.now)
        #expect(kept.map(\.date) == ["2026-10-12", "2026-10-25"])
    }

    @Test func currentAndMean() {
        let entries = Self.october([(16, 3), (17, nil), (18, 5)])
        #expect(Metrics.targetCurrentScaled(entries, aggregation: "sum", startValueScaled: 9) == 8)
        #expect(Metrics.targetCurrentScaled([], aggregation: "latest", startValueScaled: 9) == 9)
        #expect(Metrics.targetCurrentScaled(entries, aggregation: "latest", startValueScaled: 9) == 5)
        #expect(Metrics.targetCurrentScaled(entries, aggregation: nil) == 5)
        #expect(Metrics.meanScaled(Self.october([(17, 3), (18, 4)])) == 3.5)
        #expect(Metrics.meanScaled([]) == 0)
    }

    @Test func goalReachedAndMax() {
        let goal: JSONObject = ["type": "reach", "aggregation": "sum", "targetValue": 10]
        let tracker = JSAnalyticsFixture.tracker(value: ["goal": .object(goal)])
        #expect(Metrics.goalReached(tracker, Self.october([(17, 4), (18, 6)])))
        #expect(!Metrics.goalReached(tracker, Self.october([(17, 4), (18, 5)])))
        // 'x' is no number, and reads as missing (04 §6 question 6).
        #expect(Metrics.allTimeMaxScaled(Self.october([(16, 4), (17, nil), (18, -2)])) == 4)
        #expect(Metrics.allTimeMaxScaled([]) == 0)
    }

    @Test func milestones() {
        #expect(Metrics.streakMilestone(7) == 7)
        #expect(Metrics.streakMilestone(8) == 0)
        #expect(Metrics.streakMilestones == [3, 7, 14, 30, 60, 100, 150, 200, 365, 500, 1000])
    }

    // MARK: - 04 §2.7

    @Test func periodKeys() {
        let m = Self.metrics
        #expect(m.periodKey(Self.now, "daily") == "2026-10-18")
        #expect(m.periodKey(Self.now, "weekly") == "2026-10-12")
        #expect(m.periodKey(Self.now, "monthly") == "2026-10-01")
        #expect(m.periodKey(Self.now, "yearly") == "2026-01-01")
        // Any other word counts by the day.
        #expect(m.periodKey(Self.now, "hourly") == "2026-10-18")
        #expect(m.periodKey(Self.now, "week") == "2026-10-18")
    }

    @Test func aDateThatIsNoDayIsOnePeriod() {
        let m = Self.metrics
        let entries = [DayValue(date: "junk", value: 2), DayValue(date: "", value: 3), DayValue(date: "2026-13-01", value: 1),
                       DayValue(date: nil, value: 9), DayValue(date: "2026-10-18", value: 1)]
        for period in ["daily", "weekly", "monthly", "yearly"] {
            let data = m.periodData(entries, period: period)
            #expect(data["NaN-NaN-NaN"] == PeriodTally(count: 6, logged: true), "\(period)")
            #expect(data.count == 2, "\(period)")
        }
        #expect(m.loggedPeriodCount(entries) == 2)
        #expect(m.successCount(entries) == 2)
    }

    @Test func lastDaysAndPeriods() {
        let m = Self.metrics
        let entries = Self.october([(15, 2), (16, 0), (17, 0.5), (18, nil), (12, -1)])
        let days = m.lastNDays(entries, n: 7, now: Self.now)
        #expect(days.map(\.date) == ["2026-10-12", "2026-10-13", "2026-10-14", "2026-10-15", "2026-10-16", "2026-10-17", "2026-10-18"])
        #expect(days.map(\.state) == [.none, .none, .none, .hit, .miss, .none, .none])
        #expect(days.map(\.today) == [false, false, false, false, false, false, true])
        #expect(m.lastNDays(entries, n: 0, now: Self.now).isEmpty)
        #expect(m.lastNDays(entries, n: -3, now: Self.now).isEmpty)

        let heat = m.heatmapDays(entries, weeks: 1, now: Self.now)
        #expect(heat.map(\.date) == days.map(\.date))
        #expect(heat.map(\.state) == days.map(\.state))
        #expect(m.heatmapDays(entries, weeks: 14, now: Self.now).count == 98)
        #expect(m.heatmapDays(entries, weeks: .min, now: Self.now).isEmpty)

        let weeks = m.lastNPeriods(entries, period: "weekly", n: 3, target: 2, now: Self.now)
        #expect(weeks.map(\.key) == ["2026-09-28", "2026-10-05", "2026-10-12"])
        #expect(weeks.map(\.state) == [.none, .none, .hit])
        #expect(weeks.map(\.count) == [0, 0, 2.5])
        #expect(weeks.map(\.current) == [false, false, true])
        #expect(weeks.allSatisfy { $0.target == 2 })
        #expect(m.lastNPeriods(entries, period: "weekly", n: 0, target: 2, now: Self.now).isEmpty)

        #expect(m.todayState(entries, period: "daily", target: 1, now: Self.now) == .miss)
        #expect(m.todayState(entries, period: "weekly", target: 3, now: Self.now) == .partial)
        #expect(m.todayState([], period: "daily", target: 1, now: Self.now) == PeriodState.none)
    }

    @Test func todaysValueHasThreeAnswers() {
        let m = Self.metrics
        #expect(m.todayValueScaled(Self.october([(18, 3)]), now: Self.now) == .some(3))
        // An entry today with no value.
        #expect(m.todayValueScaled(Self.october([(18, nil)]), now: Self.now) == .some(nil))
        // No entry today.
        #expect(m.todayValueScaled(Self.october([(17, 3)]), now: Self.now) == .none)
        // A later entry of the day stands.
        #expect(m.todayValueScaled(Self.october([(18, 3), (18, 7)]), now: Self.now) == .some(7))
        #expect(m.valuesByDate(Self.october([(18, 3), (18, nil)])) == ["2026-10-18": nil])
    }

    @Test func recentValuesSliceLikeJS() {
        let entries = Self.october([(15, 1), (16, 2), (17, nil), (18, 4)])
        #expect(Metrics.recentValues(entries, n: 2) == [0, 4])
        #expect(Metrics.recentValues(entries) == [1, 2, 0, 4])
        #expect(Metrics.recentValues(entries, n: 100) == [1, 2, 0, 4])
        // slice(-0) is the whole list, and slice(1) drops the first.
        #expect(Metrics.recentValues(entries, n: 0) == [1, 2, 0, 4])
        #expect(Metrics.recentValues(entries, n: -1) == [2, 0, 4])
        #expect(Metrics.recentValues(entries, n: -9).isEmpty)
        #expect(Metrics.recentValues(entries, n: .min).isEmpty)
        #expect(Metrics.recentValues(entries, n: .max) == [1, 2, 0, 4])
    }

    @Test func forgivingStreakHoldsWhileTheRateDoes() {
        let m = Self.metrics
        // 18 met, 17 missed (a logged 0), 16 and 15 met, 14 not logged.
        let entries = Self.october([(15, 1), (16, 1), (17, 0), (18, 1)])
        let strict = m.forgivingStreak(entries, period: "daily", target: 1, ratePct: 100, now: Self.now)
        #expect(strict == ForgivingStreak(streak: 1, rate: 0.75, target: 1, met: false, hits: 3, total: 4))
        let forgiving = m.forgivingStreak(entries, period: "daily", target: 1, ratePct: 50, now: Self.now)
        #expect(forgiving == ForgivingStreak(streak: 4, rate: 0.75, target: 0.5, met: true, hits: 3, total: 4))
        // The rate is held to 0...100, and NaN is 0.
        #expect(m.forgivingStreak(entries, ratePct: 250, now: Self.now).target == 1)
        #expect(m.forgivingStreak(entries, ratePct: .nan, now: Self.now).target == 0)
        #expect(m.forgivingStreak([], now: Self.now) == ForgivingStreak(streak: 0, rate: 0, target: 1, met: false, hits: 0, total: 0))
    }

    // MARK: - Numbers no record should hold

    @Test func aTargetBelowOneCountsAsOne() {
        // The JS never returns for these: every period is met.
        let m = Self.metrics
        let entries = Self.october(16, 17, 18)
        #expect(m.habitStreak(entries, period: "daily", target: 0, now: Self.now) == 3)
        #expect(m.habitStreak(entries, period: "weekly", target: -5, now: Self.now) == 1)
        #expect(m.habitStreak([], period: "daily", target: .min, now: Self.now) == 0)
    }

    @Test func aWalkThatCannotMoveEnds() throws {
        // Pacific/Apia had no 30 December 2011: the day before the 31st is the 31st again, and the
        // JS walks onto it for ever.
        let apia = Metrics(cal: JSCalendar(timeZone: try #require(TimeZone(identifier: "Pacific/Apia"))))
        let entries = ["2011-12-28", "2011-12-29", "2011-12-31", "2012-01-01"].map { DayValue(date: $0, value: 1) }
        let now = apia.cal.make(2012, 0, 1, 8)
        #expect(apia.habitStreak(entries, period: "daily", target: 1, now: now) == 2)
        #expect(apia.forgivingStreak(entries, period: "daily", target: 1, ratePct: 0, now: now).streak == 2)
        // By the week the walk steps over the gap, as it does in JS.
        #expect(apia.habitStreak(entries, period: "weekly", target: 1, now: now) == 1)
        // Before the gap nothing is in the way.
        #expect(apia.habitStreak(entries, period: "daily", target: 1, now: apia.cal.make(2011, 11, 29, 12)) == 2)
        // The list readers are bounded, and repeat the day as the JS does.
        #expect(apia.lastNPeriods(entries, period: "daily", n: 4, target: 1, now: now).map(\.key)
            == ["2011-12-31", "2011-12-31", "2011-12-31", "2012-01-01"])
        #expect(apia.lastNDays(entries, n: 4, now: now).map(\.date) == ["2011-12-29", "2011-12-31", "2011-12-31", "2012-01-01"])
    }

    /// The walk's first step starts at `now`, which is no midnight: on the
    /// day after a skipped one, stepping back lands on that same day's
    /// midnight, another moment with the same key. The day is counted once,
    /// at any hour.
    @Test func theDayAfterASkippedOneIsCountedOnce() throws {
        // (zone, the day after the one it skipped, as year, month0, day)
        let gaps: [(String, Int, Int, Int)] = [
            ("Pacific/Apia", 2011, 11, 31), ("Pacific/Fakaofo", 2011, 11, 31),
            ("Pacific/Kiritimati", 1995, 0, 1), ("Pacific/Kwajalein", 1993, 7, 22),
        ]
        for (zone, year, month0, day) in gaps {
            let m = Metrics(cal: JSCalendar(timeZone: try #require(TimeZone(identifier: zone))))
            let after = m.cal.make(year, month0, day)
            // The zone has no day before `after`: one step back from it is `after` again.
            #expect(m.cal.addingDays(-1, to: after) == after, "\(zone)")
            let key = m.cal.dayKey(after)
            // That day, and the two days before the gap.
            let before = [3, 2].map { m.cal.dayKey(m.cal.addingDays(-$0, to: after)) }
            let entries = (before + [key]).map { DayValue(date: $0, value: 1) }
            for hour in [0, 10, 23] {
                let now = m.cal.make(year, month0, day, hour)
                #expect(m.habitStreak(entries, period: "daily", target: 1, now: now) == 1, "\(zone) at \(hour):00")
                let forgiving = m.forgivingStreak(entries, period: "daily", target: 1, ratePct: 0, now: now)
                #expect(forgiving.streak == 1, "\(zone) at \(hour):00")
                #expect(forgiving.total == 3)
            }
            // A day logged with nothing done is one period of the forgiving walk, not two.
            let missed = before.map { DayValue(date: $0, value: 1) } + [DayValue(date: key, value: 0)]
            let late = m.cal.make(year, month0, day, 10)
            #expect(m.habitStreak(missed, period: "daily", target: 1, now: late) == 0, "\(zone)")
            #expect(m.forgivingStreak(missed, period: "daily", target: 1, ratePct: 0, now: late).streak == 1, "\(zone)")
        }
        // The suite's own entries, read on the 31st.
        let apia = Metrics(cal: JSCalendar(timeZone: try #require(TimeZone(identifier: "Pacific/Apia"))))
        let entries = ["2011-12-28", "2011-12-29", "2011-12-31", "2012-01-01"].map { DayValue(date: $0, value: 1) }
        let now = apia.cal.make(2011, 11, 31, 10)
        #expect(apia.habitStreak(entries, period: "daily", target: 1, now: now) == 1)
        #expect(apia.forgivingStreak(entries, period: "daily", target: 1, ratePct: 0, now: now).streak == 1)
    }

    @Test func hugeAndNonFiniteNumbersNeverTrap() {
        let m = Self.metrics
        let entries = Self.october([(16, 1e308), (16, 1e308), (17, .infinity), (18, .nan), (15, -.infinity), (14, 9.3e18)])
        let data = m.periodData(entries, period: "weekly")
        #expect(data["2026-10-12"]?.count == .infinity)
        // Today is not met yet; the 17th and 16th hold an infinity each, and the 15th nothing above 0.
        #expect(m.habitStreak(entries, period: "daily", target: .max, now: Self.now) == 2)
        #expect(m.habitStreak(entries, period: "daily", target: 1, now: Self.cal.make(2026, 9, 17, 12)) == 2)
        #expect(m.periodProgress(entries, period: "weekly", target: .max, now: Self.now).met)
        #expect(m.todayState(entries, period: "daily", target: 1, now: Self.now) == .miss)
        #expect(Metrics.targetCurrentScaled(entries, aggregation: "sum").isNaN)             // Infinity + -Infinity
        #expect(Metrics.allTimeMaxScaled(entries) == .infinity)
        #expect(Metrics.meanScaled(Self.october([(17, 1e308), (18, 1e308)])) == .infinity)
        // A window no Date reaches back to.
        let kept = m.entriesInScope(entries + [DayValue(date: nil, value: 1)], period: "rolling", scope: "current",
                                    rollingWindowDays: .infinity, now: Self.now)
        #expect(kept == [DayValue(date: nil, value: 1)])
        #expect(m.entriesInScope(entries, period: "rolling", scope: "current", rollingWindowDays: -.greatestFiniteMagnitude,
                                 now: Self.now).isEmpty)
    }

    @Test func cadenceReadersHoldTheirNumbers() {
        func tracker(_ cadence: JSONObject) -> TrackerRef {
            JSAnalyticsFixture.tracker(value: ["goal": ["cadence": .object(cadence)]])
        }
        #expect(Metrics.habitTarget(tracker(["timesPerPeriod": .double(1e30)])) == .max)
        #expect(Metrics.habitTarget(tracker(["timesPerPeriod": .double(.infinity)])) == .max)
        #expect(Metrics.habitTarget(tracker(["timesPerPeriod": .double(-.infinity)])) == 1)
        #expect(Metrics.habitTarget(tracker(["timesPerPeriod": .double(.nan)])) == 1)
        #expect(Metrics.habitTarget(tracker(["timesPerPeriod": "3.9"])) == 3)
        #expect(Metrics.habitPerDayMax(tracker(["frequency": "daily", "timesPerPeriod": .double(1e30)])) == .max)
        #expect(Metrics.habitRate(tracker(["rate": .double(.infinity)])) == 0)
        #expect(Metrics.habitRate(tracker(["rate": .double(-0.0)])).sign == .plus)
        // A tracker with no goal at all.
        let open = JSAnalyticsFixture.tracker(value: [:])
        #expect(Metrics.habitPeriod(open) == "daily")
        #expect(Metrics.habitTarget(open) == 1)
        #expect(Metrics.habitRate(open) == 0)
        #expect(!Metrics.habitMultiPerDay(open))
        #expect(Metrics.habitPerDayMax(open) == 1)
    }

    // MARK: - The web's own answers

    @Test(arguments: JSAnalyticsFixture.zones) func everyFixtureCase(zoneName: String) throws {
        let (cases, cal, zone, tz) = try JSAnalyticsFixture.loadZone("js-analytics-metrics-\(zoneName)")
        let metrics = Metrics(cal: cal)
        var m = Mismatches()
        for (index, row) in cases.enumerated() {
            let e = try JSAnalyticsFixture.dayValues(row["e"])
            let nowMs = try F.int(row["now"])
            let now = JSCoreFixture.date(ms: nowMs)
            let period = try F.string(row["period"])
            let target = try F.int(row["target"])
            let rate = try F.number(row["rate"])
            let n = try F.int(row["n"])
            let start = try F.number(row["start"])
            let recentN = try F.int(row["recentN"])
            // Where this machine's zone rules are not Node's, near the moment or near an entry's day.
            let unsure = zone.differs(near: nowMs)
                || e.contains { $0.date.flatMap { cal.parseLocal(day: $0) }.map { zone.differs(near: JSCoreFixture.ms($0)) } ?? false }
            let name = "\(zoneName) case \(index) (\(period), target \(target))"

            let byDate = metrics.valuesByDate(e).map { "\($0.key)=\(JSAnalyticsFixture.text($0.value))" }.sorted()
            let wantByDate = try JSAnalyticsFixture.lists(row["byDate"])
                .map { "\(try F.string($0[0]))=\(JSAnalyticsFixture.text(try JSAnalyticsFixture.num($0[1])))" }.sorted()
            m.checkLines(byDate, wantByDate, "\(name) valuesByDate")

            let data = metrics.periodData(e, period: period)
                .map { "\($0.key)=\(JSAnalyticsFixture.text($0.value.count)),\($0.value.logged)" }.sorted()
            let wantData = try JSAnalyticsFixture.lists(row["data"])
                .map { "\(try F.string($0[0]))=\(JSAnalyticsFixture.text(try JSAnalyticsFixture.num($0[1]))),\(try F.bool($0[2]))" }
                .sorted()
            m.checkLines(data, wantData, "\(name) periodData", zoneDataDiffers: unsure)

            m.check(metrics.habitStreak(e, period: period, target: target, now: now), try F.int(row["streak"]),
                    "\(name) habitStreak", zoneDataDiffers: unsure)
            m.check(metrics.successCount(e, period: period, target: target), try F.int(row["success"]),
                    "\(name) successCount", zoneDataDiffers: unsure)
            m.check(metrics.loggedPeriodCount(e, period: period), try F.int(row["logged"]),
                    "\(name) loggedPeriodCount", zoneDataDiffers: unsure)

            let progress = metrics.periodProgress(e, period: period, target: target, now: now)
            let wantProgress = try F.list(row["progress"])
            m.check("\(JSAnalyticsFixture.text(progress.count)) \(progress.met) \(progress.target)",
                    "\(JSAnalyticsFixture.text(try JSAnalyticsFixture.num(wantProgress[0]))) \(try F.bool(wantProgress[1])) \(target)",
                    "\(name) periodProgress", zoneDataDiffers: unsure)

            let forgiving = metrics.forgivingStreak(e, period: period, target: target, ratePct: rate, now: now)
            let f = try F.list(row["forgiving"])
            let wantForgiving = ForgivingStreak(
                streak: try F.int(f[0]), rate: try F.number(f[1]),
                target: try F.number(f[2]), met: try F.bool(f[3]),
                hits: try F.int(f[4]), total: try F.int(f[5]))
            m.check(forgiving, wantForgiving, "\(name) forgivingStreak at \(rate)%", zoneDataDiffers: unsure)

            let periods = metrics.lastNPeriods(e, period: period, n: n, target: target, now: now)
                .map { "\($0.key)|\($0.state.rawValue)|\(JSAnalyticsFixture.text($0.count))|\($0.current)|\($0.target)" }
            let wantPeriods = try JSAnalyticsFixture.lists(row["periods"]).map {
                "\(try F.string($0[0]))|\(try F.string($0[1]))|\(JSAnalyticsFixture.text(try JSAnalyticsFixture.num($0[2])))|\(try F.bool($0[3]))|\(target)"
            }
            m.checkLines(periods, wantPeriods, "\(name) lastNPeriods(\(n))", zoneDataDiffers: unsure)

            let days = metrics.lastNDays(e, n: n, now: now).map { "\($0.date)|\($0.state.rawValue)|\($0.today)" }
            let wantDays = try JSAnalyticsFixture.lists(row["days"]).map {
                "\(try F.string($0[0]))|\(try F.string($0[1]))|\(try F.bool($0[2]))"
            }
            m.checkLines(days, wantDays, "\(name) lastNDays(\(n))", zoneDataDiffers: unsure)

            m.check(metrics.todayState(e, period: period, target: target, now: now).rawValue, try F.string(row["state"]),
                    "\(name) todayState", zoneDataDiffers: unsure)

            let today: String
            switch metrics.todayValueScaled(e, now: now) {
            case .none: today = "no entry"
            case .some(let value): today = JSAnalyticsFixture.text(value)
            }
            let wantToday = try row["today"]?.arrayValue.map { JSAnalyticsFixture.text(try JSAnalyticsFixture.num($0[0])) } ?? "no entry"
            m.check(today, wantToday, "\(name) todayValueScaled", zoneDataDiffers: unsure)

            m.checkNumber(Metrics.targetCurrentScaled(e, aggregation: "sum", startValueScaled: start),
                          try JSAnalyticsFixture.num(row["sum"]), "\(name) targetCurrentScaled sum")
            m.checkNumber(Metrics.targetCurrentScaled(e, aggregation: "latest", startValueScaled: start),
                          try JSAnalyticsFixture.num(row["latest"]), "\(name) targetCurrentScaled latest")
            m.checkNumber(Metrics.meanScaled(e), try JSAnalyticsFixture.num(row["mean"]), "\(name) meanScaled")
            m.checkNumber(Metrics.allTimeMaxScaled(e), try JSAnalyticsFixture.num(row["max"]), "\(name) allTimeMaxScaled")
            let recent = Metrics.recentValues(e, n: recentN).map { JSAnalyticsFixture.text($0) }
            let wantRecent = try F.list(row["recent"]).map { JSAnalyticsFixture.text(try JSAnalyticsFixture.num($0)) }
            m.checkLines(recent, wantRecent, "\(name) recentValues(\(recentN))")

            for scope in try JSAnalyticsFixture.rows(row["scope"]) {
                let window = try JSAnalyticsFixture.num(scope["w"])
                let kept = metrics.entriesInScope(e, period: scope["p"]?.stringValue, scope: scope["s"]?.stringValue,
                                                  rollingWindowDays: window, now: now)
                let want = try F.list(scope["kept"]).map { e[try F.int($0)] }
                m.checkLines(JSAnalyticsFixture.pairs(kept), JSAnalyticsFixture.pairs(want),
                             "\(name) entriesInScope(\(scope["p"]?.stringValue ?? "-"), \(scope["s"]?.stringValue ?? "-"), \(String(describing: window)))",
                             zoneDataDiffers: unsure)
            }
        }
        m.report("metrics.js in \(zoneName)", tz: tz)
        JSAnalyticsFixture.note("metrics.js in \(zoneName)", m)
    }

    @Test func everyTrackerRow() throws {
        let fixture = try JSAnalyticsFixture.load("js-analytics-trackers")
        var m = Mismatches()

        #expect(fixture["milestones"]?.arrayValue?.compactMap(\.intValue) == Metrics.streakMilestones)
        #expect(fixture["periodLabel"]?.objectValue?.compactMapValues(\.stringValue) == Metrics.periodLabel)
        #expect(fixture["periodThis"]?.objectValue?.compactMapValues(\.stringValue) == Metrics.periodThis)
        for row in try JSAnalyticsFixture.lists(fixture["milestone"]) {
            let n = try F.int(row[0])
            m.check(Metrics.streakMilestone(n), try F.int(row[1]), "streakMilestone(\(n))")
        }

        /// A JS number as the `Int` the port answers: `Int.max` past an Int.
        func whole(_ value: JSONValue?) throws -> Int {
            let number = try F.number(value)
            return number >= 9_223_372_036_854_775_808 ? .max : try #require(Int(exactly: number))
        }
        for (index, row) in try JSAnalyticsFixture.rows(fixture["habit"]).enumerated() {
            let value = try F.object(row["tracker"]?.objectValue?["value"])
            let tracker = JSAnalyticsFixture.tracker(value: value)
            let name = "habit \(index) \(String(describing: value["goal"]))"
            m.checkText(Metrics.habitPeriod(tracker), try F.string(row["period"]), "\(name) habitPeriod")
            m.check(Metrics.habitTarget(tracker), try whole(row["target"]), "\(name) habitTarget")
            m.checkNumber(Metrics.habitRate(tracker), try JSAnalyticsFixture.num(row["rate"]), "\(name) habitRate")
            m.check(Metrics.habitMultiPerDay(tracker), try F.bool(row["multi"]), "\(name) habitMultiPerDay")
            m.check(Metrics.habitPerDayMax(tracker), try whole(row["perDayMax"]), "\(name) habitPerDayMax")
        }

        for (index, row) in try JSAnalyticsFixture.rows(fixture["goalReached"]).enumerated() {
            let tracker = JSAnalyticsFixture.tracker(value: row["goal"].map { ["goal": $0] } ?? [:])
            let e = try JSAnalyticsFixture.dayValues(row["e"])
            m.check(Metrics.goalReached(tracker, e), try F.bool(row["r"]),
                    "goalReached \(index) \(String(describing: row["goal"])) over \(JSAnalyticsFixture.pairs(e))")
        }
        m.report("metrics.js over tracker records")
        JSAnalyticsFixture.note("metrics.js over tracker records", m)
        #expect(m.checked > 900, "the tracker fixture has lost rows")
    }
}
