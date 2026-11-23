import Foundation
import Testing
import TrackerKit

private typealias F = JSAnalyticsFixture

/// utils/analytics.js (04 §2.8.1): the rows of 04 §5.10, then every row of
/// `js-analytics-charts-<zone>.json`, `js-analytics-entries.json` and
/// `js-analytics-accounts.json`, which hold what the web's own functions
/// answered. The last runs `Metrics` and `GameAnalytics` too, over two whole
/// accounts.
@Suite struct AnalyticsTests {
    private static let cal = JSCoreFixture.london
    private static let analytics = Analytics(cal: cal, locale: JSCoreFixture.enUS)
    /// `NOW`: Sunday 18 October 2026, 20:20 in London.
    private static let now = cal.make(2026, 9, 18, 20, 20)

    /// 04 §5.10's `ents`: 3 (12 Oct), 5 (14), 2 (18), 7 (30 Sep).
    private static let ents = [
        DayValue(date: "2026-10-12", value: 3), DayValue(date: "2026-10-14", value: 5), DayValue(date: "2026-10-18", value: 2),
        DayValue(date: "2026-09-30", value: 7),
    ]

    private static func entry(_ rkey: String, _ value: JSONObject) -> EntryRef {
        JSSmallFixture.record(.entry, rkey: rkey, value: value)
    }

    private static func day(_ key: String) -> Date? {
        cal.parseLocal(day: key)
    }

    // MARK: - 04 §5.10

    @Test func seriesOfAWeek() {
        let points = Self.analytics.series(Self.ents, rangeDays: 7, now: Self.now)
        #expect(points == [
            SeriesPoint(key: "2026-10-12", date: Self.day("2026-10-12"), value: 3),
            SeriesPoint(key: "2026-10-14", date: Self.day("2026-10-14"), value: 5),
            SeriesPoint(key: "2026-10-18", date: Self.day("2026-10-18"), value: 2),
        ])
    }

    @Test func seriesFilledWithGaps() {
        let points = Self.analytics.series(Self.ents, rangeDays: 7, fill: true, empty: nil, now: Self.now)
        #expect(points.map(\.key) == (12...18).map { "2026-10-\($0)" })
        #expect(points.map(\.value) == [3, nil, 5, nil, nil, nil, 2])
        #expect(points.map(\.empty) == [false, true, false, true, true, true, false])
        #expect(points.map(\.date) == (12...18).map { Self.day("2026-10-\($0)") })
    }

    @Test func fillDaysOverTheSpanOfTheData() {
        let a = Self.analytics
        let points = a.series([DayValue(date: "2026-10-14", value: 1), DayValue(date: "2026-10-16", value: 2)], now: Self.now)
        let filled = a.fillDays(points, now: Self.now)
        #expect(filled.map(\.key) == ["2026-10-14", "2026-10-15", "2026-10-16"])
        #expect(filled.map(\.value) == [1, 0, 2])
        #expect(filled.map(\.empty) == [false, true, false])
    }

    @Test func bucketsByWeekAndMonth() {
        let a = Self.analytics
        let weeks = a.buckets(Self.ents, period: .week, aggregation: .sum, now: Self.now)
        #expect(weeks.map(\.key) == ["2026-09-28", "2026-10-12"])
        #expect(weeks.map(\.value) == [7, 10])
        #expect(weeks.map { JSCoreFixture.loose($0.label) } == ["Sep 28", "Oct 12"])
        #expect(weeks.map(\.date) == [Self.day("2026-09-28"), Self.day("2026-10-12")])

        let months = a.buckets(Self.ents, period: .month, aggregation: .mean, now: Self.now)
        #expect(months.map(\.key) == ["2026-09-01", "2026-10-01"])
        #expect(months.map(\.value) == [7, 3.3333333333333335])
        #expect(months.map { JSCoreFixture.loose($0.label) } == ["Sep 26", "Oct 26"])
    }

    @Test func bucketsFilled() {
        let bars = Self.analytics.buckets(Self.ents, period: .week, aggregation: .max, rangeDays: 28, fill: true, now: Self.now)
        #expect(bars.map(\.key) == ["2026-09-21", "2026-09-28", "2026-10-05", "2026-10-12"])
        #expect(bars.map(\.value) == [0, 7, 0, 5])
        #expect(bars.map(\.empty) == [true, false, true, false])
    }

    @Test func calendarOfTwoWeeks() {
        let cells = Self.analytics.calendarCells(Self.ents, weeks: 2, now: Self.now)
        let keys = (5...18).map { day -> String in day < 10 ? "2026-10-0\(day)" : "2026-10-\(day)" }
        #expect(cells.map(\.key) == keys)
        #expect(cells.map(\.value) == [nil, nil, nil, nil, nil, nil, nil, 3, nil, 5, nil, nil, nil, 2])
        #expect(cells.map(\.today) == (5...18).map { $0 == 18 })
        #expect(cells.map(\.weekday) == [0, 1, 2, 3, 4, 5, 6, 0, 1, 2, 3, 4, 5, 6])
        #expect(cells.allSatisfy { !$0.future })
        #expect(Analytics.maxValue(cells.map(\.value)) == 5)
    }

    @Test func distributionByChoice() {
        let entries = ["Curry", "Soup", "Curry", "", "Apple", "Soup"].enumerated().map {
            Self.entry("c\($0.offset)", ["date": "2026-10-18", "choice": .string($0.element)])
        }
        #expect(Analytics.distributionByChoice(entries) == [
            ChoiceShare(label: "Curry", count: 2, pct: 0.4), ChoiceShare(label: "Soup", count: 2, pct: 0.4),
            ChoiceShare(label: "Apple", count: 1, pct: 0.2),
        ])
    }

    @Test func durationByCategory() {
        let entries = [
            Self.entry("a", ["date": "2026-10-18", "value": 1500, "choice": "Fiction"]),
            Self.entry("b", ["date": "2026-10-18", "value": 3960]),
            Self.entry("c", ["date": "2026-10-17", "value": 2100, "choice": "Papers"]),
            Self.entry("d", ["date": "2026-10-17", "value": 600, "choice": ""]),
        ]
        #expect(Self.analytics.durationByCategory(entries, now: Self.now) == [
            CategoryTime(label: nil, seconds: 4560, count: 2, pct: 0.5588235294117647),
            CategoryTime(label: "Papers", seconds: 2100, count: 1, pct: 0.25735294117647056),
            CategoryTime(label: "Fiction", seconds: 1500, count: 1, pct: 0.18382352941176472),
        ])
    }

    @Test func dailyProjections() {
        let dated = [
            Self.entry("a", ["date": "2026-10-18"]), Self.entry("b", ["date": "2026-10-16"]), Self.entry("c", ["date": "2026-10-18"]),
            Self.entry("d", ["value": 1]),
        ]
        #expect(Analytics.dailyItemCounts(dated) == [DayValue(date: "2026-10-16", value: 1), DayValue(date: "2026-10-18", value: 2)])

        let timed = [
            Self.entry("a", ["date": "2026-10-18", "value": 1500]), Self.entry("b", ["date": "2026-10-16", "value": .null]),
            Self.entry("c", ["date": "2026-10-18", "value": 60]), Self.entry("d", ["date": "2026-10-15"]),
        ]
        #expect(Analytics.dailyDurationTotals(timed) == [DayValue(date: "2026-10-18", value: 1560)])
    }

    @Test func sessionsOfADay() {
        let b = Self.entry("b", ["date": "2026-10-18", "value": 600, "startedAt": "2026-10-18T09:00:00.000Z"])
        let a = Self.entry("a", ["date": "2026-10-18", "value": 60, "createdAt": "2026-10-18T08:00:00.000Z", "choice": "X", "note": "n"])
        let other = Self.entry("o", ["date": "2026-10-17", "value": 60])
        #expect(Self.analytics.sessionsForDay([b, a, other], "2026-10-18") == [
            DaySession(rkey: "a", startedAt: "2026-10-18T08:00:00.000Z", endedAt: "2026-10-18T08:01:00.000Z", seconds: 60, category: "X",
                       note: "n", entry: a),
            DaySession(rkey: "b", startedAt: "2026-10-18T09:00:00.000Z", endedAt: "2026-10-18T09:10:00.000Z", seconds: 600, category: nil,
                       note: nil, entry: b),
        ])
    }

    @Test func doubleStops() {
        let s = "2026-10-18T19:00:00.000Z"
        let t = "2026-10-18T07:30:00.000Z"
        let u = "at://did:plc:test/to.atpota.tracker.time/u"
        let entries = [
            Self.entry("x", ["startedAt": .string(s), "endedAt": "2026-10-18T19:52:00.000Z", "value": 2820]),
            Self.entry("y", ["startedAt": .string(s), "endedAt": "2026-10-18T19:40:00.000Z", "value": 2100]),
            Self.entry("z", ["startedAt": .string(t), "value": 1]),
        ]
        #expect(Analytics.findSessionConflicts([u: entries]) == [
            SessionConflict(trackerUri: u, startedAt: s, sessions: [
                SessionConflict.Stop(rkey: "y", endedAt: "2026-10-18T19:40:00.000Z", seconds: 2100),
                SessionConflict.Stop(rkey: "x", endedAt: "2026-10-18T19:52:00.000Z", seconds: 2820),
            ]),
        ])
    }

    // MARK: - 04 §2.8.1

    @Test func keysAndDays() {
        let a = Self.analytics
        #expect(a.localKey(Self.now) == "2026-10-18")
        #expect(a.parseDay("2026-10-18") == Self.cal.make(2026, 9, 18))
        #expect(a.parseDay("junk") == nil)
        #expect(a.bucketLabel(Self.now, .year) == "2026")
        #expect(JSCoreFixture.loose(a.bucketLabel(Self.now, .month)) == "Oct 26")
        #expect(JSCoreFixture.loose(a.bucketLabel(Self.now, .week)) == "Oct 18")
        #expect(JSCoreFixture.loose(a.bucketLabel(Self.now, .day)) == "Oct 18")
    }

    @Test func aDateThatIsNoDay() {
        let a = Self.analytics
        let entries = [DayValue(date: "junk", value: 2), DayValue(date: "2026-10-18", value: 1), DayValue(date: nil, value: 9)]
        // series keeps the point, with no date; filling then has no window to draw.
        #expect(a.series(entries, now: Self.now) == [
            SeriesPoint(key: "2026-10-18", date: Self.day("2026-10-18"), value: 1), SeriesPoint(key: "junk", date: nil, value: 2),
        ])
        #expect(a.series(entries, fill: true, now: Self.now).isEmpty)
        // buckets gathers such entries in one bar, as the JS does.
        let bars = a.buckets(entries, period: .week, now: Self.now)
        #expect(bars.map(\.key) == ["2026-10-12", "NaN-NaN-NaN"])
        #expect(bars.map(\.date) == [Self.day("2026-10-12"), nil])
        #expect(bars.map(\.value) == [1, 2])
        #expect(bars[1].label == "Invalid Date")
        #expect(a.buckets(entries, period: .year, now: Self.now).map(\.label) == ["2026", "NaN"])
        #expect(a.buckets(entries, period: .week, fill: true, now: Self.now).isEmpty)
    }

    @Test func rangesThatReachPastEveryDate() {
        let a = Self.analytics
        let undated = DayValue(date: nil, value: 4)
        // The JS's cutoff is an Invalid Date, whose key sorts after every day key.
        #expect(a.withinRange(Self.ents + [undated], rangeDays: 1_000_000_000_000, now: Self.now) == [undated])
        #expect(a.withinRange(Self.ents + [undated], rangeDays: .max, now: Self.now) == [undated])
        #expect(a.withinRange(Self.ents + [undated], rangeDays: .min, now: Self.now) == [undated])
        #expect(a.withinRange(Self.ents, rangeDays: 0, now: Self.now) == Self.ents)
        // A negative range starts after today.
        #expect(a.withinRange(Self.ents + [DayValue(date: "2026-10-24", value: 1)], rangeDays: -5, now: Self.now).map(\.date) == ["2026-10-24"])
        #expect(a.series(Self.ents, rangeDays: .max, fill: true, now: Self.now).map(\.key) == ["2026-10-18"])
        #expect(a.buckets(Self.ents, rangeDays: .min, fill: true, now: Self.now).map(\.key) == ["2026-10-12"])
        #expect(a.calendarCells(Self.ents, weeks: .max, now: Self.now).isEmpty)
        #expect(a.calendarCells(Self.ents, weeks: 1_000_000_000_000, now: Self.now).isEmpty)
        #expect(a.calendarCells(Self.ents, weeks: 0, now: Self.now).isEmpty)
        #expect(a.calendarCells(Self.ents, weeks: .min, now: Self.now).isEmpty)
        #expect(a.durationByCategory([Self.entry("a", ["date": "2026-10-18", "value": 5])], rangeDays: .max, now: Self.now).isEmpty)
    }

    @Test func longWindowsKeepTheirNewestEnd() {
        let a = Self.analytics
        let old = [DayValue(date: "2001-03-04", value: 1), DayValue(date: "2026-10-18", value: 6)]
        let days = a.series(old, fill: true, now: Self.now)
        #expect(days.count == 1830)
        #expect(days.last?.key == "2026-10-18")
        #expect(days.first?.key == "2021-10-15")
        let weeks = a.buckets(old, period: .week, fill: true, now: Self.now)
        #expect(weeks.count == 520)
        #expect(weeks.last?.key == "2026-10-12")
        #expect(weeks.first?.key == "2016-10-31")
    }

    @Test func withinRangeOfEntriesReadsTheDateAsText() {
        let entries = [
            Self.entry("a", ["date": "2026-10-18"]), Self.entry("b", ["date": "2026-10-11"]), Self.entry("c", [:]),
            Self.entry("d", ["date": .null]), Self.entry("e", ["date": 2025]), Self.entry("f", ["date": 3]),
        ]
        // The window is 12 to 18 October: `undefined`, `null` and `3` sort after its first day, `2025` before.
        #expect(Self.analytics.withinRange(entries, rangeDays: 7, now: Self.now).map(\.rkey) == ["a", "c", "d", "f"])
    }

    @Test func numbersNoRecordShouldHold() {
        let a = Self.analytics
        let entries = [DayValue(date: "2026-10-17", value: .infinity), DayValue(date: "2026-10-17", value: -.infinity),
                       DayValue(date: "2026-10-18", value: .nan), DayValue(date: "2026-10-18", value: 1e308)]
        #expect(a.series(entries, now: Self.now).map(\.value) == [.infinity, -.infinity, 0, 1e308])
        let sums = a.buckets(entries, period: .day, aggregation: .sum, now: Self.now)
        #expect(sums[0].value?.isNaN == true)                                  // Infinity + -Infinity
        #expect(sums[1].value == 1e308)
        #expect(a.buckets(entries, period: .day, aggregation: .max, now: Self.now).map(\.value) == [.infinity, 1e308])
        #expect(a.buckets(entries, period: .day, aggregation: .min, now: Self.now).map(\.value) == [-.infinity, 0])
        #expect(Analytics.maxValue([.infinity, .nan, nil, 3, -2]) == 3)
        #expect(Analytics.maxValue([]) == 0)

        // A session whose end is past what a Date holds: the JS throws; here it has no end.
        let endless = Self.entry("a", ["date": "2026-10-18", "value": .double(1e300), "startedAt": "2026-10-18T09:00:00.000Z"])
        let sessions = a.sessionsForDay([endless], "2026-10-18")
        #expect(sessions.map(\.endedAt) == [nil])
        #expect(sessions.map(\.seconds) == [1e300])
        let totals = a.durationByCategory([endless, Self.entry("b", ["date": "2026-10-18", "value": .double(-1e300)])], now: Self.now)
        #expect(totals.map(\.pct) == [0])                                      // a total of 0
    }

    @Test func aChoiceThatIsNotAStringIsNone() {
        let entries = [
            Self.entry("a", ["date": "2026-10-18", "value": 10, "choice": 5]), Self.entry("b", ["date": "2026-10-18", "value": 10, "choice": "5"]),
            Self.entry("c", ["date": "2026-10-18", "value": 10, "choice": true]),
        ]
        #expect(Analytics.distributionByChoice(entries) == [ChoiceShare(label: "5", count: 1, pct: 1)])
        #expect(Self.analytics.durationByCategory(entries, now: Self.now).map(\.label) == [nil, "5"])
    }

    @Test func sessionConflictIsCodable() throws {
        let conflict = SessionConflict(trackerUri: "at://x/y/z", startedAt: "2026-10-18T19:00:00.000Z",
                                       sessions: [SessionConflict.Stop(rkey: "y", endedAt: "2026-10-18T19:40:00.000Z", seconds: 2100)])
        let data = try JSONEncoder().encode(conflict)
        #expect(try JSONDecoder().decode(SessionConflict.self, from: data) == conflict)
        let object = try F.object(try TrackerJSON.decode(data))
        #expect(Set(object.keys) == ["trackerUri", "startedAt", "sessions"])
        #expect(Set(try F.object(object["sessions"]?.arrayValue?.first).keys) == ["rkey", "endedAt", "seconds"])
    }

    // MARK: - The web's own answers: lists of { date, value }

    private static func line(_ key: String, _ date: Date?, _ value: Double?, _ flag: Bool) -> String {
        "\(key)|\(JSAnalyticsFixture.ms(date).map(String.init) ?? "null")|\(JSAnalyticsFixture.text(value))|\(flag ? 1 : 0)"
    }

    /// A fixture row `[key, date, value, …]` as `line` writes one. `flag` is
    /// the place of the row's `empty`, when it has one.
    private static func line(_ row: [JSONValue], flag: Int?) throws -> String {
        let key = try F.string(row[0])
        let value = try F.num(row[2])
        return line(key, F.instant(row[1]), value, flag.map { row[$0].intValue == 1 } ?? false)
    }

    /// Holds an answer against what the fixture kept of it: every row, or
    /// (for a long one) its length, its ends and the rows that are not
    /// filled in. `labels` are the words of each row, compared loosely.
    private static func check(_ m: inout Mismatches, _ got: [String], labels: [String]?, _ kept: JSONObject, flag: Int,
                              label: Int?, empty: Double?, _ name: String, unsure: Bool) throws {
        if let rows = kept["rows"]?.arrayValue {
            let want = try rows.map { try line(try F.list($0), flag: flag) }
            m.checkLines(got, want, name, zoneDataDiffers: unsure)
            if let labels, let label {
                let wantLabels = rows.map { JSCoreFixture.loose($0.arrayValue?[label].stringValue ?? "") }
                m.check(labels.map(JSCoreFixture.loose), wantLabels, "\(name) labels", zoneDataDiffers: unsure)
            }
            return
        }
        let n = try F.int(kept["n"])
        m.check(got.count, n, "\(name) length", zoneDataDiffers: unsure)
        guard got.count == n, n > 0 else { return }
        m.check(got[0], try line(try F.list(kept["first"]), flag: flag), "\(name) first row", zoneDataDiffers: unsure)
        m.check(got[n - 1], try line(try F.list(kept["last"]), flag: flag), "\(name) last row", zoneDataDiffers: unsure)
        var known: Set<Int> = []
        for item in try JSAnalyticsFixture.lists(kept["known"]) {
            let at = try F.int(item[0])
            known.insert(at)
            m.check(got[at], try line(try F.list(item[1]), flag: flag), "\(name) row \(at)", zoneDataDiffers: unsure)
        }
        // Every other row is a filled one, worth `empty` (when the fixture kept every row that is not).
        let filled = "|\(JSAnalyticsFixture.text(empty))|1"
        let unfilled = try F.int(kept["unfilled"])
        m.check(got.count { !$0.hasSuffix("|1") }, unfilled, "\(name) rows that are not filled in", zoneDataDiffers: unsure)
        if unfilled == known.count {
            let wrong = got.indices.filter { !known.contains($0) && !got[$0].hasSuffix(filled) }
            m.check(wrong, [], "\(name) rows that should be filled in", zoneDataDiffers: unsure)
        }
    }

    private static func cellLine(_ cell: CalendarCell) -> String {
        [cell.key, String(JSCoreFixture.ms(cell.date)), cell.value.map(JSAnalyticsFixture.spelled) ?? "", cell.today ? "1" : "0",
         cell.future ? "1" : "0", String(cell.weekday)].joined(separator: "|")
    }

    @Test(arguments: JSAnalyticsFixture.zones) func everyChartCase(zoneName: String) throws {
        let (cases, cal, zone, tz) = try JSAnalyticsFixture.loadZone("js-analytics-charts-\(zoneName)")
        let analytics = Analytics(cal: cal, locale: JSCoreFixture.enUS)
        var m = Mismatches()
        for (index, row) in cases.enumerated() {
            let e = try JSAnalyticsFixture.dayValues(row["e"])
            let nowMs = try F.int(row["now"])
            let now = JSCoreFixture.date(ms: nowMs)
            let range = try F.int(row["range"])
            let scale = try F.int(row["scale"])
            let empty = try JSAnalyticsFixture.num(row["empty"])
            let periodName = try F.string(row["period"])
            let aggregationName = try F.string(row["agg"])
            let period = try #require(BucketPeriod(rawValue: periodName))
            let aggregation = try #require(BucketAggregation(rawValue: aggregationName))
            let unsure = zone.differs(near: nowMs)
                || e.contains { $0.date.flatMap { cal.parseLocal(day: $0) }.map { zone.differs(near: JSCoreFixture.ms($0)) } ?? false }
            let name = "\(zoneName) case \(index) (range \(range), scale \(scale), \(period.rawValue) \(aggregation.rawValue))"

            m.check(analytics.localKey(now), try F.string(row["today"]), "\(name) localKey", zoneDataDiffers: unsure)

            let within = analytics.withinRange(e, rangeDays: range, now: now)
            let wantWithin = try F.list(row["within"]).map { e[try F.int($0)] }
            m.checkLines(JSAnalyticsFixture.pairs(within), JSAnalyticsFixture.pairs(wantWithin), "\(name) withinRange", zoneDataDiffers: unsure)

            let points = analytics.series(e, rangeDays: range, scale: scale, now: now)
            let wantPoints = try JSAnalyticsFixture.lists(row["series"]).map { try Self.line($0, flag: nil) }
            m.checkLines(points.map { Self.line($0.key, $0.date, $0.value, $0.empty) }, wantPoints, "\(name) series", zoneDataDiffers: unsure)
            m.checkNumber(Analytics.maxValue(points.map(\.value)), try JSAnalyticsFixture.num(row["max"]), "\(name) maxValue")

            let filled = analytics.series(e, rangeDays: range, scale: scale, fill: true, empty: empty, now: now)
            try Self.check(&m, filled.map { Self.line($0.key, $0.date, $0.value, $0.empty) }, labels: nil,
                           try F.object(row["filled"]), flag: 3, label: nil, empty: empty, "\(name) series, filled", unsure: unsure)
            // fillDays is that second half on its own.
            m.checkLines(analytics.fillDays(points, rangeDays: range, empty: empty, now: now).map { Self.line($0.key, $0.date, $0.value, $0.empty) },
                         filled.map { Self.line($0.key, $0.date, $0.value, $0.empty) }, "\(name) fillDays")

            let bars = analytics.buckets(e, period: period, aggregation: aggregation, rangeDays: range, scale: scale, now: now)
            let wantBars = try JSAnalyticsFixture.lists(row["bars"])
            m.checkLines(bars.map { Self.line($0.key, $0.date, $0.value, $0.empty) }, try wantBars.map { try Self.line($0, flag: nil) },
                         "\(name) buckets", zoneDataDiffers: unsure)
            m.check(bars.map { JSCoreFixture.loose($0.label) }, wantBars.map { JSCoreFixture.loose($0[3].stringValue ?? "") },
                    "\(name) bucket labels", zoneDataDiffers: unsure)

            let filledBars = analytics.buckets(e, period: period, aggregation: aggregation, rangeDays: range, scale: scale, fill: true,
                                               empty: empty, now: now)
            try Self.check(&m, filledBars.map { Self.line($0.key, $0.date, $0.value, $0.empty) }, labels: filledBars.map(\.label),
                           try F.object(row["filledBars"]), flag: 4, label: 3, empty: empty, "\(name) buckets, filled",
                           unsure: unsure)
            m.checkLines(analytics.fillBuckets(bars, period: period, rangeDays: range, empty: empty, now: now)
                             .map { Self.line($0.key, $0.date, $0.value, $0.empty) + "|" + $0.label },
                         filledBars.map { Self.line($0.key, $0.date, $0.value, $0.empty) + "|" + $0.label }, "\(name) fillBuckets")

            if let weeks = row["weeks"]?.intValue {
                let cells = analytics.calendarCells(e, weeks: weeks, scale: scale, now: now)
                let want = try F.list(row["cells"]).compactMap(\.stringValue)
                m.checkLines(cells.map(Self.cellLine), want, "\(name) calendarCells(\(weeks))", zoneDataDiffers: unsure)
                m.checkNumber(Analytics.maxValue(cells.map(\.value)), try JSAnalyticsFixture.num(row["cellMax"]), "\(name) maxValue of cells",
                              zoneDataDiffers: unsure)
            }
        }
        m.report("analytics.js over days in \(zoneName)", tz: tz)
        JSAnalyticsFixture.note("analytics.js over days in \(zoneName)", m)
    }

    // MARK: - The web's own answers: whole entries

    private static func shares(_ value: JSONValue?) throws -> [String] {
        try JSAnalyticsFixture.lists(value).map {
            "\($0[0].stringValue ?? "null")|\(try F.int($0[1]))|\(JSAnalyticsFixture.text(try JSAnalyticsFixture.num($0[2])))"
        }
    }

    private static func categories(_ value: JSONValue?) throws -> [String] {
        try JSAnalyticsFixture.lists(value).map {
            "\($0[0].stringValue ?? "null")|\(JSAnalyticsFixture.text(try JSAnalyticsFixture.num($0[1])))|\(try F.int($0[2]))|\(JSAnalyticsFixture.text(try JSAnalyticsFixture.num($0[3])))"
        }
    }

    private static func lines(_ shares: [ChoiceShare]) -> [String] {
        shares.map { "\($0.label)|\($0.count)|\(JSAnalyticsFixture.text($0.pct))" }
    }

    private static func lines(_ categories: [CategoryTime]) -> [String] {
        categories.map { "\($0.label ?? "null")|\(JSAnalyticsFixture.text($0.seconds))|\($0.count)|\(JSAnalyticsFixture.text($0.pct))" }
    }

    private static func lines(_ sessions: [DaySession]) -> [String] {
        sessions.map {
            "\($0.rkey)|\($0.startedAt ?? "null")|\($0.endedAt ?? "null")|\(JSAnalyticsFixture.text($0.seconds))|\($0.category ?? "null")|\($0.note ?? "null")"
        }
    }

    private static func sessions(_ value: JSONValue?) throws -> [String] {
        try JSAnalyticsFixture.rows(value).map {
            "\(try F.string($0["rkey"]))|\($0["startedAt"]?.stringValue ?? "null")|\($0["endedAt"]?.stringValue ?? "null")|\(JSAnalyticsFixture.text(try JSAnalyticsFixture.num($0["seconds"])))|\($0["category"]?.stringValue ?? "null")|\($0["note"]?.stringValue ?? "null")"
        }
    }

    private static func lines(_ conflicts: [SessionConflict]) -> [String] {
        conflicts.map { conflict in
            "\(conflict.trackerUri) \(conflict.startedAt): "
                + conflict.sessions.map { "\($0.rkey)|\($0.endedAt)|\(JSAnalyticsFixture.text($0.seconds))" }.joined(separator: ", ")
        }
    }

    private static func conflicts(_ value: JSONValue?) throws -> [String] {
        try JSAnalyticsFixture.rows(value).map { conflict in
            let sessions = try JSAnalyticsFixture.lists(conflict["sessions"]).map {
                "\(try F.string($0[0]))|\(try F.string($0[1]))|\(JSAnalyticsFixture.text(try JSAnalyticsFixture.num($0[2])))"
            }
            return "\(try F.string(conflict["trackerUri"])) \(try F.string(conflict["startedAt"])): "
                + sessions.joined(separator: ", ")
        }
    }

    @Test func everyEntriesCase() throws {
        let fixture = try JSAnalyticsFixture.load("js-analytics-entries")
        let now = JSCoreFixture.date(ms: try F.int(fixture["now"]))
        let a = Self.analytics
        var m = Mismatches()
        for (index, row) in try JSAnalyticsFixture.rows(fixture["cases"]).enumerated() {
            let entries = try JSAnalyticsFixture.entries(row["entries"])
            let name = "case \(index)"
            m.checkLines(JSAnalyticsFixture.pairs(Analytics.dailyItemCounts(entries)), try JSAnalyticsFixture.pairs(row["counts"]),
                         "\(name) dailyItemCounts")
            m.checkLines(JSAnalyticsFixture.pairs(Analytics.dailyDurationTotals(entries)), try JSAnalyticsFixture.pairs(row["durations"]),
                         "\(name) dailyDurationTotals")
            m.checkLines(Self.lines(Analytics.distributionByChoice(entries)), try Self.shares(row["choices"]), "\(name) distributionByChoice")

            let range = try F.int(row["range"])
            let within = try F.list(row["within"]).map { entries[try F.int($0)].rkey }
            m.checkLines(a.withinRange(entries, rangeDays: range, now: now).map(\.rkey), within, "\(name) withinRange(\(range))")
            m.checkLines(Self.lines(a.durationByCategory(entries, rangeDays: range, now: now)), try Self.categories(row["categories"]),
                         "\(name) durationByCategory(\(range))")

            let day = try F.string(row["day"])
            let sessions = a.sessionsForDay(entries, day)
            m.checkLines(Self.lines(sessions), try Self.sessions(row["sessions"]), "\(name) sessionsForDay(\(day))")
            let places = try JSAnalyticsFixture.rows(row["sessions"]).map { entries[try F.int($0["at"])] }
            m.check(sessions.map(\.entry), places, "\(name) sessionsForDay entries")

            let fieldKey = try F.string(row["fieldKey"])
            let fieldScale = try F.int(row["fieldScale"])
            m.checkLines(JSAnalyticsFixture.pairs(Analytics.fieldSeries(entries, fieldKey: fieldKey, scale: fieldScale)),
                         try JSAnalyticsFixture.pairs(row["field"]), "\(name) fieldSeries(\(fieldKey), \(fieldScale))")

            let rollup = RollupDef(raw: try F.object(row["rollup"]))
            let fieldScales = try F.object(row["fieldScales"]).compactMapValues(\.intValue)
            m.checkLines(JSAnalyticsFixture.pairs(Analytics.rollupSeries(entries, rollup: rollup, fieldScales: fieldScales)),
                         try JSAnalyticsFixture.pairs(row["rolled"]),
                         "\(name) rollupSeries(\(String(describing: rollup.raw["expr"])), \(fieldScales))")
        }
        for (index, row) in try JSAnalyticsFixture.rows(fixture["conflicts"]).enumerated() {
            var byTracker: [String: [EntryRef]] = [:]
            for (uri, list) in try F.object(row["byTracker"]) { byTracker[uri] = try JSAnalyticsFixture.entries(list) }
            m.checkLines(Self.lines(Analytics.findSessionConflicts(byTracker)), try Self.conflicts(row["found"]), "conflicts \(index)")
        }
        m.report("analytics.js over entries")
        JSAnalyticsFixture.note("analytics.js over entries", m)
        #expect(m.checked > 450, "the entries fixture has lost rows (\(m.checked) checked)")
    }

    // MARK: - The web's own answers: two whole accounts

    /// An account's trackers and entries, as a snapshot holds them.
    private static func account(_ trackers: JSONValue?, _ entriesByTracker: JSONValue?) throws -> (trackers: [TrackerRef], entries: [String: [EntryRef]]) {
        let did = "did:plc:test"
        let trackers = try JSAnalyticsFixture.rows(trackers).map { try RepoRecord(persisted: $0, defaultCollection: "the.default", did: did) }
        var entries: [String: [EntryRef]] = [:]
        for (uri, list) in try F.object(entriesByTracker) { entries[uri] = try JSAnalyticsFixture.entries(list) }
        return (trackers, entries)
    }

    private static func fixture(_ name: String) throws -> JSONObject {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try F.object(try TrackerJSON.decode(Data(contentsOf: url)))
    }

    @Test func twoWholeAccounts() throws {
        let answers = try JSAnalyticsFixture.load("js-analytics-accounts")
        var m = Mismatches()

        let models = try Self.fixture("models-fixture")
        try Self.check(&m, "models", try Self.account(models["trackers"], models["entriesByTracker"]), try F.object(answers["models"]))

        let preview = try F.object(try Self.fixture("preview-london-2026-10-18T2020")["variants"])
        for (variant, answer) in try F.object(answers["preview"]) {
            let snapshot = try F.object(preview[variant]?.objectValue?["snapshot"])
            try Self.check(&m, "preview \(variant)", try Self.account(snapshot["trackers"], snapshot["entriesByTracker"]),
                           try F.object(answer))
        }
        m.report("metrics.js and analytics.js over whole accounts")
        JSAnalyticsFixture.note("metrics.js and analytics.js over whole accounts", m)
        #expect(m.checked > 900, "the accounts fixture has lost rows (\(m.checked) checked)")
    }

    private static func check(_ m: inout Mismatches, _ account: String, _ data: (trackers: [TrackerRef], entries: [String: [EntryRef]]),
                              _ answers: JSONObject) throws {
        let now = JSCoreFixture.date(ms: try F.int(answers["now"]))
        let metrics = Metrics(cal: cal)
        let a = analytics
        let byURI = try F.object(answers["trackers"])
        #expect(byURI.count == data.trackers.count, "\(account): the fixture and the account hold different trackers")

        for tracker in data.trackers {
            let want = try F.object(byURI[tracker.uri])
            let entries = data.entries[tracker.uri] ?? []
            let days = entries.map(\.dayValue)
            let counts = Analytics.dailyItemCounts(entries)
            let name = "\(account) \(tracker.tracker.name)"
            let period = Metrics.habitPeriod(tracker)
            let target = Metrics.habitTarget(tracker)
            let scale = tracker.tracker.scale ?? 0

            m.check(period, try F.string(want["period"]), "\(name) habitPeriod")
            m.check(target, try F.int(want["target"]), "\(name) habitTarget")
            m.checkNumber(Metrics.habitRate(tracker), try JSAnalyticsFixture.num(want["rate"]), "\(name) habitRate")
            m.check(Metrics.habitMultiPerDay(tracker), try F.bool(want["multi"]), "\(name) habitMultiPerDay")
            m.check(Metrics.habitPerDayMax(tracker), try F.int(want["perDayMax"]), "\(name) habitPerDayMax")
            m.check(Metrics.goalReached(tracker, days), try F.bool(want["reached"]), "\(name) goalReached")
            m.check(metrics.habitStreak(days, period: period, target: target, now: now), try F.int(want["streak"]), "\(name) habitStreak")
            m.check(metrics.habitStreak(counts, period: period, target: target, now: now), try F.int(want["dayStreak"]),
                    "\(name) habitStreak over the days")
            m.check(metrics.successCount(days, period: period, target: target), try F.int(want["success"]), "\(name) successCount")
            m.check(metrics.loggedPeriodCount(days, period: period), try F.int(want["logged"]), "\(name) loggedPeriodCount")
            let progress = metrics.periodProgress(days, period: period, target: target, now: now)
            let wantProgress = try F.list(want["progress"])
            m.checkNumber(progress.count, try JSAnalyticsFixture.num(wantProgress[0]), "\(name) periodProgress count")
            m.check(progress.met, try F.bool(wantProgress[1]), "\(name) periodProgress met")
            m.checkNumber(Metrics.targetCurrentScaled(days, aggregation: "sum"), try JSAnalyticsFixture.num(want["sum"]), "\(name) sum")
            m.checkNumber(Metrics.targetCurrentScaled(days, aggregation: "latest"), try JSAnalyticsFixture.num(want["latest"]), "\(name) latest")
            m.checkNumber(Metrics.meanScaled(days), try JSAnalyticsFixture.num(want["mean"]), "\(name) meanScaled")
            m.checkNumber(Metrics.allTimeMaxScaled(days), try JSAnalyticsFixture.num(want["max"]), "\(name) allTimeMaxScaled")
            m.check(metrics.entriesInScope(days, period: "week", scope: "current", rollingWindowDays: nil, now: now).count,
                    try F.int(want["week"]), "\(name) entriesInScope this week")

            m.checkLines(JSAnalyticsFixture.pairs(counts), try JSAnalyticsFixture.pairs(want["counts"]), "\(name) dailyItemCounts")
            m.checkLines(JSAnalyticsFixture.pairs(Analytics.dailyDurationTotals(entries)), try JSAnalyticsFixture.pairs(want["durations"]),
                         "\(name) dailyDurationTotals")

            let points = a.series(days, rangeDays: 14, scale: scale, now: now)
            m.checkLines(points.map { line($0.key, $0.date, $0.value, $0.empty) },
                         try JSAnalyticsFixture.lists(want["series"]).map { try line($0, flag: nil) }, "\(name) series")
            let filled = a.series(counts, rangeDays: 14, fill: true, empty: 0, now: now)
            m.checkLines(filled.map { line($0.key, $0.date, $0.value, $0.empty) },
                         try JSAnalyticsFixture.lists(want["filled"]).map { try line($0, flag: 3) }, "\(name) series of the counts, filled")
            let bars = a.buckets(days, period: .week, aggregation: .sum, rangeDays: 56, scale: scale, fill: true, empty: nil, now: now)
            let wantBars = try JSAnalyticsFixture.lists(want["bars"])
            m.checkLines(bars.map { line($0.key, $0.date, $0.value, $0.empty) }, try wantBars.map { try line($0, flag: 4) }, "\(name) weeks")
            m.check(bars.map { JSCoreFixture.loose($0.label) }, wantBars.map { JSCoreFixture.loose($0[3].stringValue ?? "") }, "\(name) week labels")
            let months = a.buckets(counts, period: .month, aggregation: .mean, now: now)
            let wantMonths = try JSAnalyticsFixture.lists(want["months"])
            m.checkLines(months.map { line($0.key, $0.date, $0.value, $0.empty) }, try wantMonths.map { try line($0, flag: nil) }, "\(name) months")
            m.check(months.map { JSCoreFixture.loose($0.label) }, wantMonths.map { JSCoreFixture.loose($0[3].stringValue ?? "") }, "\(name) month labels")
            m.checkLines(a.calendarCells(days, weeks: 2, scale: scale, now: now).map(cellLine),
                         try F.list(want["cells"]).compactMap(\.stringValue), "\(name) calendarCells")

            m.checkLines(lines(Analytics.distributionByChoice(entries)), try shares(want["choices"]), "\(name) distributionByChoice")
            m.checkLines(lines(a.durationByCategory(entries, rangeDays: 7, now: now)), try categories(want["categories"]),
                         "\(name) durationByCategory")
            m.checkLines(lines(a.sessionsForDay(entries, cal.dayKey(now))), try sessions(want["sessions"]), "\(name) sessionsForDay")

            if let fields = want["fields"] {
                let defs = tracker.tracker.fields ?? []
                var fieldScales: [String: Int] = [:]
                for def in defs { fieldScales[def.key ?? ""] = def.scale ?? 0 }
                for (def, answer) in zip(defs, try JSAnalyticsFixture.lists(fields)) {
                    m.check(def.key, answer[0].stringValue, "\(name) field")
                    m.checkLines(JSAnalyticsFixture.pairs(Analytics.fieldSeries(entries, fieldKey: def.key ?? "", scale: def.scale ?? 0)),
                                 try JSAnalyticsFixture.pairs(answer[1]), "\(name) fieldSeries(\(def.key ?? ""))")
                }
                for (def, answer) in zip(tracker.tracker.rollups ?? [], try JSAnalyticsFixture.lists(want["rollups"])) {
                    m.check(def.key, answer[0].stringValue, "\(name) rollup")
                    m.checkLines(JSAnalyticsFixture.pairs(Analytics.rollupSeries(entries, rollup: def, fieldScales: fieldScales)),
                                 try JSAnalyticsFixture.pairs(answer[1]), "\(name) rollupSeries(\(def.key ?? ""))")
                }
            }

            if let game = want["game"]?.objectValue {
                let scoring = tracker.tracker.scoring
                let roundScale = try F.int(game["scale"])
                for (entry, total) in zip(entries, try JSAnalyticsFixture.lists(game["totals"])) {
                    let match = "\(name) match \(entry.rkey)"
                    m.checkNumber(GameAnalytics.sessionTotal(entry.entry, scoring: scoring, side: .mine, scale: roundScale),
                                  try JSAnalyticsFixture.num(total[0]), "\(match) mine")
                    m.checkNumber(GameAnalytics.sessionTotal(entry.entry, scoring: scoring, side: .opp, scale: roundScale),
                                  try JSAnalyticsFixture.num(total[1]), "\(match) opp")
                    m.check(GameAnalytics.deriveResult(entry.entry, scoring: scoring, scale: roundScale)?.rawValue, total[2].stringValue,
                            "\(match) result")
                    m.check(GameAnalytics.isFinishedMatch(entry.entry), try F.bool(total[3]), "\(match) finished")
                }
                m.checkLines(GameAnalytics.winLossRecord(entries).map { "\($0.label.rawValue)|\($0.count)|\(JSAnalyticsFixture.text($0.pct))" },
                             try shares(game["record"]), "\(name) winLossRecord")
                m.checkLines(GameAnalytics.headToHead(entries).map { "\($0.opponent)|\($0.wins)|\($0.losses)|\($0.draws)|\($0.games)" },
                             try JSAnalyticsFixture.lists(game["headToHead"]).map { cells in
                                 "\(try F.string(cells[0]))|" + cells.dropFirst().compactMap(\.intValue).map(String.init).joined(separator: "|")
                             }, "\(name) headToHead")
                m.checkLines(JSAnalyticsFixture.pairs(GameAnalytics.sessionScoreSeries(entries, scoring: scoring, scale: roundScale)),
                             try JSAnalyticsFixture.pairs(game["scores"]), "\(name) sessionScoreSeries")
            }
        }
        // The JS walks the account's map in the order it was filled, the port by URI.
        m.checkLines(lines(Analytics.findSessionConflicts(data.entries)), try conflicts(answers["conflicts"]).sorted(),
                     "\(account) findSessionConflicts")
    }
}
