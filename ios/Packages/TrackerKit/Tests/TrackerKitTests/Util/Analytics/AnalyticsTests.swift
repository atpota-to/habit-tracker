// Analytics: `src/utils/analytics.js` without the rollup engine and the
// games part (docs/ios/port/04-utils-core.md §2.8.1, §3.4, vectors §5.10;
// check-timeprojgame's double stops). Europe/London and en_US unless a test
// names another zone. The rows marked Node were computed by Node 22 with TZ
// set to the zone and the web module imported as it is (K2.2c's
// differential run); where the Swift port differs on purpose, the test says
// what the JS does.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AnalyticsTests {
    static func zone(_ id: String) -> JSCalendar { JSCalendar(timeZone: TimeZone(identifier: id)!) }
    static func analytics(_ cal: JSCalendar) -> Analytics {
        Analytics(cal: cal, words: DateWords(locale: Locale(identifier: "en_US"), cal: cal))
    }

    static let london = zone("Europe/London")
    static let a = analytics(london)

    /// `new Date(y, m0, d, h, mi)` in London.
    static func D(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date {
        london.make(y, m0, d, h, mi)
    }

    /// 04 §5's NOW: Sunday 18 October 2026, 20:20 BST.
    static let now = D(2026, 9, 18, 20, 20)

    static func dv(_ date: String?, _ value: Double?) -> DayValue { DayValue(date: date, value: value) }
    static func rec(_ value: JSONObject, _ rkey: String = "r") -> EntryRef {
        EntryRef(uri: "at://did:plc:me/to.atpota.tracker.entry/\(rkey)", rkey: rkey,
                 collection: "to.atpota.tracker.entry", value: value)
    }
    static func iso(_ d: Date?) -> String { d.map { ISOTime.string($0) } ?? "Invalid" }

    /// 04 §5.10's `ents`.
    static let ents = [dv("2026-10-12", 3), dv("2026-10-14", 5), dv("2026-10-18", 2), dv("2026-09-30", 7)]

    // MARK: 04 §5.10

    @Test func seriesInAWindow() {
        let s = Self.a.series(Self.ents, rangeDays: 7, now: Self.now)
        #expect(s.map(\.key) == ["2026-10-12", "2026-10-14", "2026-10-18"])
        #expect(s.map(\.value) == [3, 5, 2])
        #expect(s.map { Self.iso($0.date) }
            == ["2026-10-11T23:00:00.000Z", "2026-10-13T23:00:00.000Z", "2026-10-17T23:00:00.000Z"])
        #expect(s.allSatisfy { !$0.empty })
    }

    @Test func seriesFilledWithGaps() {
        let s = Self.a.series(Self.ents, rangeDays: 7, fill: true, empty: nil, now: Self.now)
        #expect(s.map(\.key) == (12 ... 18).map { "2026-10-\($0)" })
        #expect(s.map(\.value) == [3, nil, 5, nil, nil, nil, 2])
        #expect(s.map(\.empty) == [false, true, false, true, true, true, false])
    }

    @Test func fillDaysFillsWithZero() {
        let pts = Self.a.series([Self.dv("2026-10-14", 1), Self.dv("2026-10-16", 2)], now: Self.now)
        let f = Self.a.fillDays(pts, now: Self.now)
        #expect(f.map(\.key) == ["2026-10-14", "2026-10-15", "2026-10-16"])
        #expect(f.map(\.value) == [1, 0, 2])
        #expect(f.map(\.empty) == [false, true, false])
        #expect(Self.iso(f[1].date) == "2026-10-14T23:00:00.000Z")
    }

    @Test func weeksSummed() {
        let b = Self.a.buckets(Self.ents, period: .week, aggregation: .sum, now: Self.now)
        #expect(b.map(\.key) == ["2026-09-28", "2026-10-12"])
        #expect(b.map(\.value) == [7, 10])
        #expect(b.map(\.label) == ["Sep 28", "Oct 12"])
        #expect(Self.iso(b[0].date) == "2026-09-27T23:00:00.000Z")
    }

    @Test func monthsAveraged() {
        let b = Self.a.buckets(Self.ents, period: .month, aggregation: .mean, now: Self.now)
        #expect(b.map(\.key) == ["2026-09-01", "2026-10-01"])
        #expect(b.map(\.value) == [7, 3.3333333333333335])
        #expect(b.map(\.label) == ["Sep 26", "Oct 26"])
    }

    @Test func weeksFilledInAWindow() {
        let b = Self.a.buckets(Self.ents, period: .week, aggregation: .max, rangeDays: 28, fill: true, now: Self.now)
        #expect(b.map(\.key) == ["2026-09-21", "2026-09-28", "2026-10-05", "2026-10-12"])
        #expect(b.map(\.value) == [0, 7, 0, 5])
        #expect(b.map(\.empty) == [true, false, true, false])
        #expect(b.map(\.label) == ["Sep 21", "Sep 28", "Oct 5", "Oct 12"])
    }

    @Test func calendarOfTwoWeeks() {
        let cells = Self.a.calendarCells(Self.ents, weeks: 2, now: Self.now)
        #expect(cells.map(\.key) == (5 ... 18).map { "2026-10-\($0 < 10 ? "0" : "")\($0)" })
        #expect(cells.map(\.value) == [nil, nil, nil, nil, nil, nil, nil, 3, nil, 5, nil, nil, nil, 2])
        #expect(cells.map(\.today) == Array(repeating: false, count: 13) + [true])
        #expect(cells.allSatisfy { !$0.future })
        #expect(cells.map(\.weekday) == [0, 1, 2, 3, 4, 5, 6, 0, 1, 2, 3, 4, 5, 6])
    }

    @Test func choicesShared() {
        let e = ["Curry", "Soup", "Curry", "", "Apple", "Soup"].map { Self.rec(["choice": .string($0)]) }
        let d = Analytics.distributionByChoice(e)
        #expect(d == [ChoiceShare(label: "Curry", count: 2, pct: 0.4), ChoiceShare(label: "Soup", count: 2, pct: 0.4),
                      ChoiceShare(label: "Apple", count: 1, pct: 0.2)])
    }

    @Test func timeByCategory() {
        let e = [Self.rec(["value": 1500, "choice": "Fiction"]), Self.rec(["value": 3960]),
                 Self.rec(["value": 2100, "choice": "Papers"]), Self.rec(["value": 600, "choice": ""])]
        let d = Self.a.durationByCategory(e, now: Self.now)
        #expect(d == [CategoryTime(label: nil, seconds: 4560, count: 2, pct: 0.5588235294117647),
                      CategoryTime(label: "Papers", seconds: 2100, count: 1, pct: 0.25735294117647056),
                      CategoryTime(label: "Fiction", seconds: 1500, count: 1, pct: 0.18382352941176472)])
    }

    @Test func itemsPerDay() {
        let e = [Self.rec(["date": "2026-10-18"]), Self.rec(["date": "2026-10-16"]), Self.rec(["date": "2026-10-18"]),
                 Self.rec([:])]
        #expect(Analytics.dailyItemCounts(e) == [Self.dv("2026-10-16", 1), Self.dv("2026-10-18", 2)])
    }

    @Test func secondsPerDay() {
        let e = [Self.rec(["date": "2026-10-18", "value": 1500]), Self.rec(["date": "2026-10-16", "value": .null]),
                 Self.rec(["date": "2026-10-18", "value": 60])]
        #expect(Analytics.dailyDurationTotals(e) == [Self.dv("2026-10-18", 1560)])
    }

    @Test func aDaysSessions() {
        let e = [
            Self.rec(["date": "2026-10-18", "value": 600, "startedAt": "2026-10-18T09:00:00.000Z"], "b"),
            Self.rec(["date": "2026-10-18", "value": 60, "createdAt": "2026-10-18T08:00:00.000Z", "choice": "X",
                      "note": "n"], "a"),
        ]
        let s = Self.a.sessionsForDay(e, "2026-10-18")
        #expect(s.map(\.rkey) == ["a", "b"])
        #expect(s[0].startedAt == "2026-10-18T08:00:00.000Z" && s[0].endedAt == "2026-10-18T08:01:00.000Z")
        #expect(s[0].seconds == 60 && s[0].category == "X" && s[0].note == "n")
        #expect(s[1].startedAt == "2026-10-18T09:00:00.000Z" && s[1].endedAt == "2026-10-18T09:10:00.000Z")
        #expect(s[1].seconds == 600 && s[1].category == nil && s[1].note == nil)
        #expect(s[1].entry == e[0])
    }

    static let S = "2026-10-18T19:05:00.000Z"

    @Test func doubleStops() {
        let list = [
            Self.rec(["startedAt": .string(Self.S), "endedAt": "2026-10-18T19:52:00.000Z", "value": 2820], "x"),
            Self.rec(["startedAt": .string(Self.S), "endedAt": "2026-10-18T19:40:00.000Z", "value": 2100], "y"),
            Self.rec(["startedAt": "2026-10-18T19:06:00.000Z"], "z"),
        ]
        #expect(Analytics.findSessionConflicts(["u": list]) == [SessionConflict(
            trackerUri: "u", startedAt: Self.S,
            sessions: [.init(rkey: "y", endedAt: "2026-10-18T19:40:00.000Z", seconds: 2100),
                       .init(rkey: "x", endedAt: "2026-10-18T19:52:00.000Z", seconds: 2820)])])
    }

    // MARK: check-timeprojgame: a double stop is two time sessions (P8.6)

    static func stop(_ rkey: String, _ end: String, _ seconds: Int, _ extra: JSONObject = [:]) -> EntryRef {
        var v: JSONObject = ["date": "2026-10-18", "value": .int(seconds), "startedAt": .string(S), "endedAt": .string(end)]
        v.merge(extra) { $1 }
        return rec(v, rkey)
    }

    @Test func doubleStopsAreTimeSessions() {
        let s40 = Self.stop("x", "2026-10-18T19:40:00.000Z", 35 * 60)
        let s52 = Self.stop("y", "2026-10-18T19:52:00.000Z", 47 * 60)
        let both = Analytics.findSessionConflicts(["at://r": [s40, s52]])
        #expect(both.count == 1 && both[0].sessions.map(\.rkey) == ["x", "y"])
        let kinded = Analytics.findSessionConflicts(["at://r": [
            Self.stop("x", "2026-10-18T19:40:00.000Z", 35 * 60, ["trackerKind": "time"]),
            Self.stop("y", "2026-10-18T19:52:00.000Z", 47 * 60, ["trackerKind": "time"]),
        ]])
        #expect(kinded.count == 1 && kinded[0].sessions.count == 2)
        let row: (String) -> EntryRef = {
            Self.stop($0, "2026-10-18T19:57:00.000Z", 0, ["trackerKind": "dataset", "auto": true,
                                                         "fields": [["key": "distance", "value": 10_200_000]]])
        }
        #expect(Analytics.findSessionConflicts(["at://w": [row("a"), row("b")]]).isEmpty)
        let bare: (String) -> EntryRef = { Self.stop($0, "2026-10-18T19:57:00.000Z", 0, ["fields": []]) }
        #expect(Analytics.findSessionConflicts(["at://w": [bare("a"), bare("b")]]).isEmpty)
        let match: (String) -> EntryRef = {
            Self.stop($0, "2026-10-18T20:05:00.000Z", 0, ["trackerKind": "game", "rounds": []])
        }
        #expect(Analytics.findSessionConflicts(["at://g": [match("m"), match("n")]]).isEmpty)
        #expect(Analytics.findSessionConflicts(["at://g": [s40, match("n")]]).isEmpty)
    }

    // MARK: Node-pinned edges

    /// Node: a DST day is one day; each date is its local midnight.
    @Test func fillAcrossTheClocksGoingBack() {
        let s = Self.a.series([Self.dv("2026-10-24", 1), Self.dv("2026-10-27", 2)], fill: true, now: Self.now)
        #expect(s.map(\.key) == ["2026-10-24", "2026-10-25", "2026-10-26", "2026-10-27"])
        #expect(s.map { Self.iso($0.date) } == ["2026-10-23T23:00:00.000Z", "2026-10-24T23:00:00.000Z",
                                               "2026-10-26T00:00:00.000Z", "2026-10-27T00:00:00.000Z"])
        #expect(s.map(\.value) == [1, 0, 0, 2])
    }

    /// Node (America/Santiago): a skipped midnight is 01:00, and the walk
    /// keeps that wall time, so it passes the last day's midnight and drops
    /// it, as the JS does.
    @Test func aSkippedMidnightEndsTheWalkEarly() {
        let santiago = Self.analytics(Self.zone("America/Santiago"))
        #expect(Self.iso(santiago.parseDay("2026-09-06")) == "2026-09-06T04:00:00.000Z")
        let now = Self.zone("America/Santiago").make(2026, 8, 7, 12, 0)
        let s = santiago.series([Self.dv("2026-09-05", 1), Self.dv("2026-09-07", 2)], fill: true, now: now)
        #expect(s.map(\.key) == ["2026-09-05", "2026-09-06"])
        #expect(s.map(\.value) == [1, 0])
        let b = santiago.buckets([Self.dv("2026-09-06", 1)], period: .day, now: now)
        #expect(b.map(\.key) == ["2026-09-06"] && b.map(\.label) == ["Sep 6"])
    }

    /// Node (America/Santiago, verify's sweep): on the morning after the
    /// skipped midnight, today starts at 01:00, and every step from it keeps
    /// that wall time: the calendar's week and a day fill walked back from it
    /// sit at 01:00 (-04), while a month's first day is its own midnight.
    @Test func theMorningAfterASkippedMidnight() {
        let cal = Self.zone("America/Santiago")
        let santiago = Self.analytics(cal)
        let now = Date(timeIntervalSince1970: 1_788_669_000) // 2026-09-06T04:30:00Z, 01:30 local
        let cells = santiago.calendarCells([Self.dv("2026-09-06", 4)], weeks: 1, now: now)
        #expect(cells.map(\.key) == ["2026-08-31", "2026-09-01", "2026-09-02", "2026-09-03", "2026-09-04",
                                     "2026-09-05", "2026-09-06"])
        #expect(cells.map { Self.iso($0.date) } == ["2026-08-31T05:00:00.000Z", "2026-09-01T05:00:00.000Z",
                                                   "2026-09-02T05:00:00.000Z", "2026-09-03T05:00:00.000Z",
                                                   "2026-09-04T05:00:00.000Z", "2026-09-05T05:00:00.000Z",
                                                   "2026-09-06T04:00:00.000Z"])
        #expect(cells.map(\.value) == [nil, nil, nil, nil, nil, nil, 4])
        #expect(cells.map(\.today) == [false, false, false, false, false, false, true])
        #expect(cells.map(\.weekday) == [0, 1, 2, 3, 4, 5, 6] && cells.allSatisfy { !$0.future })
        let days = santiago.buckets([Self.dv("2026-08-15", 1), Self.dv("2026-09-06", 2)], period: .day, rangeDays: 3,
                                    fill: true, now: now)
        #expect(days.map(\.key) == ["2026-09-04", "2026-09-05", "2026-09-06"])
        #expect(days.map { Self.iso($0.date) } == ["2026-09-04T05:00:00.000Z", "2026-09-05T05:00:00.000Z",
                                                  "2026-09-06T04:00:00.000Z"])
        #expect(days.map(\.value) == [0, 0, 2] && days.map(\.empty) == [true, true, false])
        let months = santiago.buckets([Self.dv("2026-08-15", 1)], period: .month, rangeDays: 60, fill: true, now: now)
        #expect(months.map { Self.iso($0.date) } == ["2026-07-01T04:00:00.000Z", "2026-08-01T04:00:00.000Z",
                                                    "2026-09-01T04:00:00.000Z"])
        #expect(months.map(\.label) == ["Jul 26", "Aug 26", "Sep 26"] && months.map(\.empty) == [true, false, true])
        let window = santiago.withinRange([Self.rec(["date": "2026-09-05"], "a"), Self.rec(["date": "2026-09-04"], "b")],
                                          rangeDays: 2, now: now)
        #expect(window.map(\.rkey) == ["a"])
    }

    /// Node (Pacific/Apia): 30 December 2011 never happened. The forward walk
    /// skips it; stepping back from the 31st lands on the 31st again, so the
    /// fill repeats that bar until `maxDenseBuckets`, as the JS does.
    @Test func theDayApiaSkipped() {
        let cal = Self.zone("Pacific/Apia")
        let apia = Self.analytics(cal)
        let now = cal.make(2012, 0, 1, 12, 0)
        let s = apia.series([Self.dv("2011-12-29", 1), Self.dv("2012-01-01", 2)], fill: true, now: now)
        #expect(s.map(\.key) == ["2011-12-29", "2011-12-31", "2012-01-01"])
        #expect(s.map { Self.iso($0.date) }
            == ["2011-12-29T10:00:00.000Z", "2011-12-30T10:00:00.000Z", "2011-12-31T10:00:00.000Z"])
        let b = apia.buckets([Self.dv("2011-12-29", 1), Self.dv("2011-12-31", 2)], period: .day, fill: true, now: now)
        #expect(b.count == Analytics.maxDenseBuckets)
        #expect(b.allSatisfy { $0.key == "2011-12-31" && $0.value == 2 && !$0.empty })
        #expect(apia.calendarCells([], weeks: 1, now: now).map(\.key)
            == ["2011-12-26", "2011-12-27", "2011-12-28", "2011-12-29", "2011-12-31", "2012-01-01"])
    }

    /// Node (Australia/Lord_Howe): a half-hour change moves each midnight.
    @Test func aHalfHourChange() {
        let cal = Self.zone("Australia/Lord_Howe")
        let s = Self.analytics(cal).series([Self.dv("2026-10-03", 1), Self.dv("2026-10-06", 2)], fill: true,
                                           now: cal.make(2026, 9, 6, 12, 0))
        #expect(s.map { Self.iso($0.date) } == ["2026-10-02T13:30:00.000Z", "2026-10-03T13:30:00.000Z",
                                               "2026-10-04T13:00:00.000Z", "2026-10-05T13:00:00.000Z"])
    }

    /// Node: a day no parse takes is an Invalid Date: its key, its label, and
    /// a fill that never starts.
    @Test func aDayThatDoesNotRead() {
        let week = Self.a.buckets([Self.dv("junk", 4), Self.dv("2026-10-12", 1)], period: .week, now: Self.now)
        #expect(week.map(\.key) == ["2026-10-12", Analytics.invalidKey])
        #expect(week.map(\.label) == ["Oct 12", "Invalid Date"])
        #expect(week[1].date == nil && week[1].value == 4)
        let year = Self.a.buckets([Self.dv("junk", 4)], period: .year, now: Self.now)
        #expect(year.map(\.label) == ["NaN"])
        #expect(Self.a.buckets([Self.dv("junk", 4)], fill: true, now: Self.now).isEmpty)
        #expect(Self.a.parseDay("2026-13-01") == nil)
        #expect(Self.iso(Self.a.parseDay("2026-02-30")) == "2026-03-02T00:00:00.000Z")
    }

    /// Node: the dense caps keep the newest end.
    @Test func denseCaps() {
        let s = Self.a.series([Self.dv("2026-10-18", 1)], rangeDays: 5000, fill: true, now: Self.now)
        #expect(s.count == Analytics.maxDenseDays && s.first?.key == "2021-10-15" && s.last?.key == "2026-10-18")
        let b = Self.a.buckets([Self.dv("2026-10-18", 1)], rangeDays: 5000, fill: true, now: Self.now)
        #expect(b.count == Analytics.maxDenseBuckets && b.first?.key == "2016-10-31" && b.last?.key == "2026-10-12")
    }

    /// Node: days compare as strings, so an undated entry stays, and a window
    /// past JS's dates (an Invalid Date, "NaN-NaN-NaN") keeps only what sorts
    /// after "N".
    @Test func windowsCompareStrings() {
        let e = [Self.rec(["date": "2026-10-12"]), Self.rec(["date": "2026-10-11"]), Self.rec([:]),
                 Self.rec(["date": "2026-10-30"])]
        #expect(Self.a.withinRange(e, rangeDays: 7, now: Self.now) == [e[0], e[2], e[3]])
        #expect(Self.a.withinRange(e, rangeDays: 0, now: Self.now) == e)
        let far = [Self.rec(["date": "2026-10-18"]), Self.rec([:]), Self.rec(["date": "junk"]), Self.rec(["date": "Zed"])]
        #expect(Self.a.withinRange(far, rangeDays: 1_000_000_000, now: Self.now) == Array(far.dropFirst()))
    }

    /// Node: `new Date(y, m, 1)` reads a year 0…99 as 1900 + y; a week keeps
    /// the year, its key unpadded.
    @Test func twoDigitYears() {
        let month = Self.a.buckets([Self.dv("0050-03-15", 2)], period: .month, now: Self.now)
        #expect(month.map(\.key) == ["1950-03-01"] && month.map(\.label) == ["Mar 50"])
        let year = Self.a.buckets([Self.dv("0050-03-15", 2)], period: .year, now: Self.now)
        #expect(year.map(\.key) == ["1950-01-01"] && year.map(\.label) == ["1950"])
        let week = Self.a.buckets([Self.dv("0050-03-15", 2)], period: .week, now: Self.now)
        #expect(week.map(\.key) == ["50-03-14"])
        #expect(Self.iso(week[0].date) == "0050-03-14T00:01:15.000Z")
    }

    /// Node: near ±8.64e15 ms a step past the range is an Invalid Date.
    @Test func theEndsOfJSTime() {
        let nearMax = Date(timeIntervalSince1970: (8.64e15 - 2 * 864e5) / 1000)
        #expect(Self.a.localKey(nearMax) == "275760-09-11")
        #expect(Self.iso(Self.a.parseDay("+275760-09-13")) == "+275760-09-12T23:00:00.000Z")
        #expect(Self.a.parseDay("+275760-09-14") == nil)
        let fill = Self.a.series([Self.dv("+275760-09-12", 1)], fill: true, now: nearMax)
        #expect(fill.map(\.key) == ["275760-09-12"] && fill.map(\.empty) == [true])
        #expect(Self.a.calendarCells([], weeks: 1, now: nearMax).isEmpty)
        let e = [Self.rec(["date": "275760-09-12"]), Self.rec(["date": "2026-10-18"])]
        #expect(Self.a.withinRange(e, rangeDays: -2, now: nearMax).isEmpty)
        let nearMin = Date(timeIntervalSince1970: (-8.64e15 + 2 * 864e5) / 1000)
        #expect(Self.a.calendarCells([], weeks: 1, now: nearMin).isEmpty)
        let year = Self.a.buckets([Self.dv("-271821-04-22", 1)], period: .year, now: nearMin)
        #expect(year.map(\.key) == [Analytics.invalidKey] && year.map(\.label) == ["NaN"] && year[0].date == nil)
        #expect(Self.a.addingDays(Analytics.maxDayStep + 1, Self.now) == nil)
        #expect(Self.a.addingDays(-100_100_000, Self.now) == nil)
        #expect(Self.a.addingDays(-100_000_000, Self.now) != nil)
    }

    /// Node: the calendar's days after today are `future`.
    @Test func calendarFuture() {
        let cells = Self.a.calendarCells([Self.dv("2026-10-14", 5)], weeks: 1, now: Self.D(2026, 9, 14, 9))
        #expect(cells.map(\.key) == (12 ... 18).map { "2026-10-\($0)" })
        #expect(cells.map(\.value) == [nil, nil, 5, nil, nil, nil, nil])
        #expect(cells.map(\.today) == [false, false, true, false, false, false, false])
        #expect(cells.map(\.future) == [false, false, false, true, true, true, true])
        #expect(Self.a.calendarCells([], weeks: 0, now: Self.now).isEmpty)
        #expect(Self.a.calendarCells([], weeks: -1, now: Self.now).isEmpty)
    }

    /// Node: the reductions, on real values.
    @Test func reductions() {
        let inf = [Self.dv("2026-10-12", .infinity), Self.dv("2026-10-13", -.infinity)]
        #expect(Self.a.buckets(inf, aggregation: .mean, now: Self.now)[0].value!.isNaN)
        #expect(Self.a.buckets(inf, aggregation: .max, now: Self.now)[0].value == .infinity)
        #expect(Self.a.buckets([Self.dv("2026-10-12", nil)], aggregation: .min, now: Self.now)[0].value == 0)
        let scaled = Self.a.buckets([Self.dv("2026-10-12", 125), Self.dv("2026-10-13", 250)], aggregation: .last,
                                    scale: 2, now: Self.now)
        #expect(scaled[0].value == 2.5)
        #expect(Analytics.reduce([], .max) == 0)
        #expect(Analytics.reduce([1, 2, 4], .count) == 3)
        #expect(Analytics.reduce([-0.0, 0], .max).sign == .plus)
        #expect(Analytics.reduce([0, -0.0], .min).sign == .minus)
        #expect(Analytics.reduce([1, .nan], .max).isNaN)
        // -0 never reaches a bar: `Number(x) || 0` reads it as +0.
        #expect(Self.a.buckets([Self.dv("2026-10-12", -0.0)], aggregation: .min, now: Self.now)[0].value!.sign == .plus)
    }

    @Test func maxValue() {
        #expect(Analytics.maxValue([nil, .nan, .infinity, -5, 3]) == 3)
        #expect(Analytics.maxValue([-5]) == 0)
        #expect(Analytics.maxValue([]) == 0)
    }

    /// Node: a JS `Map` tells strings apart by code units; ICU's order calls
    /// canonical equivalents equal, so they keep the order first seen.
    @Test func choicesByCodeUnit() {
        let e = ["E\u{301}clair", "\u{C9}clair", "\u{C9}clair", "Apple", "E\u{301}clair"].map { Self.rec(["choice": .string($0)]) }
            + [Self.rec(["choice": .null])]
        let d = Analytics.distributionByChoice(e)
        #expect(d.map { Array($0.label.utf8) } == [Array("E\u{301}clair".utf8), Array("\u{C9}clair".utf8), Array("Apple".utf8)])
        #expect(d.map(\.count) == [2, 2, 1] && d.map(\.pct) == [0.4, 0.4, 0.2])
        let days = Analytics.dailyItemCounts([Self.rec(["date": "E\u{301}"]), Self.rec(["date": "\u{C9}"])])
        #expect(days.map { Array($0.date!.utf8) } == [Array("E\u{301}".utf8), Array("\u{C9}".utf8)])
    }

    /// Port choice: a date or a choice that isn't a string is skipped, where
    /// the JS keeps it and its `localeCompare` sort throws once two compare.
    @Test func nonStringDaysAndChoicesSkipped() {
        let e = [Self.rec(["date": 5]), Self.rec(["date": "2026-10-18"]), Self.rec(["date": 0])]
        #expect(Analytics.dailyItemCounts(e) == [Self.dv("2026-10-18", 1)])
        #expect(Analytics.distributionByChoice([Self.rec(["choice": 5]), Self.rec(["choice": "a"])])
            == [ChoiceShare(label: "a", count: 1, pct: 1)])
    }

    /// Node: values read as `Number(x) || 0`; days in key order (digits
    /// compare as ICU does: "2026-10-10" < "2026-10-18" < "2026-10-9").
    @Test func valuesAndDayOrder() {
        let totals = Analytics.dailyDurationTotals([Self.rec(["date": "2026-10-18", "value": "60"]),
                                                    Self.rec(["date": "2026-10-18", "value": true]),
                                                    Self.rec(["date": "2026-10-18", "value": "x"])])
        #expect(totals == [Self.dv("2026-10-18", 61)])
        let items = Analytics.dailyItemCounts([Self.rec(["date": "2026-10-18"]), Self.rec(["date": "2026-10-9"]),
                                               Self.rec(["date": "2026-10-10"])])
        #expect(items.map(\.date) == ["2026-10-10", "2026-10-18", "2026-10-9"])
        #expect(Analytics.keyOrder("-5-01-01", "1950-01-01") < 0)
        #expect(Analytics.keyOrder("2026-10-18", "2026-10-18") == 0)
    }

    /// Node: categories are JS `Map` keys: the number 5 and "5" are two, the
    /// string "null" isn't the uncategorized group; no seconds is 0 %.
    @Test func categoriesAsMapKeys() {
        let d = Self.a.durationByCategory([Self.rec(["choice": 5, "value": 60]), Self.rec(["choice": "5", "value": 60]),
                                           Self.rec(["choice": "null", "value": 30]), Self.rec(["value": 30])],
                                          now: Self.now)
        #expect(d.map(\.label) == ["5", "5", "null", nil])
        #expect(d.map(\.pct) == [0.3333333333333333, 0.3333333333333333, 0.16666666666666666, 0.16666666666666666])
        let window = Self.a.durationByCategory([Self.rec(["date": "2026-10-18", "choice": "A", "value": 60]),
                                                Self.rec(["date": "2026-10-01", "choice": "B", "value": 600]),
                                                Self.rec(["choice": "C", "value": 6])], rangeDays: 7, now: Self.now)
        #expect(window.map(\.label) == ["A", "C"] && window.map(\.pct) == [0.9090909090909091, 0.09090909090909091])
        let zero = Self.a.durationByCategory([Self.rec(["choice": "A"]), Self.rec(["choice": "B", "value": 0])],
                                             now: Self.now)
        #expect(zero.map(\.pct) == [0, 0] && zero.map(\.label) == ["A", "B"])
    }

    /// SameValueZero (verify): every NaN is one `Map` key, as `-0` and `+0`
    /// are, and an array or an object is a key of its own. No decoded record
    /// holds a NaN; one built in code may.
    @Test func mapKeysAreSameValueZero() {
        let d = Self.a.durationByCategory([Self.rec(["choice": .double(.nan), "value": 60]),
                                           Self.rec(["choice": .double(-0.0), "value": 5]),
                                           Self.rec(["choice": .double(.nan), "value": 30]),
                                           Self.rec(["choice": 0, "value": 5]),
                                           Self.rec(["choice": ["x"], "value": 1]),
                                           Self.rec(["choice": ["x"], "value": 1])],
                                          now: Self.now)
        #expect(d.map(\.label) == ["NaN", "0", "x", "x"])
        #expect(d.map(\.seconds) == [90, 10, 1, 1] && d.map(\.count) == [2, 2, 1, 1])
    }

    /// Node, and two port choices: a start with no offset is local time; a
    /// start V8's legacy parser reads (C-180), or an end past JS's dates
    /// (where the JS throws a RangeError), leaves `endedAt` nil.
    @Test func sessionTimes() {
        let local = Self.a.sessionsForDay([Self.rec(["date": "2026-10-18", "value": 90,
                                                     "startedAt": "2026-10-18T10:00:00"])], "2026-10-18")
        #expect(local[0].endedAt == "2026-10-18T09:01:30.000Z")
        let legacy = Self.a.sessionsForDay([Self.rec(["date": "2026-10-18", "value": 60,
                                                      "startedAt": "Oct 18 2026 10:00"])], "2026-10-18")
        #expect(legacy[0].startedAt == "Oct 18 2026 10:00" && legacy[0].endedAt == nil) // JS: 09:01:00.000Z
        let far = Self.a.sessionsForDay([Self.rec(["date": "2026-10-18", "value": 1e13,
                                                   "startedAt": "2026-10-18T10:00:00Z"])], "2026-10-18")
        #expect(far[0].endedAt == nil) // JS: throws RangeError
        let none = Self.a.sessionsForDay([Self.rec(["date": "2026-10-18", "value": 60]),
                                          Self.rec(["date": "2026-10-18 ", "value": 60])], "2026-10-18")
        #expect(none.count == 1 && none[0].startedAt == nil && none[0].endedAt == nil)
        let typed = Self.a.sessionsForDay([Self.rec(["date": "2026-10-18", "value": "90", "choice": 5, "note": 7,
                                                     "startedAt": "2026-10-18T10:00:00Z"])], "2026-10-18")
        #expect(typed[0].seconds == 90 && typed[0].category == "5" && typed[0].note == "7")
        #expect(typed[0].endedAt == "2026-10-18T10:01:30.000Z")
    }

    /// Node: a `trackerKind` other than exactly "time", or `fields` as an
    /// array, is skipped; a falsy kind counts. Starts group as `Map` keys.
    @Test func doubleStopKinds() {
        let e = [Self.stop("a", "2026-10-18T19:40:00.000Z", 60, ["trackerKind": "Time"]),
                 Self.stop("b", "2026-10-18T19:40:00.000Z", 60, ["trackerKind": "Time"]),
                 Self.stop("c", "2026-10-18T19:40:00.000Z", 60, ["trackerKind": 0]),
                 Self.stop("d", "2026-10-18T19:40:00.000Z", 60, ["trackerKind": ""]),
                 Self.stop("e", "2026-10-18T19:40:00.000Z", 60, ["fields": .null]),
                 Self.stop("f", "2026-10-18T19:40:00.000Z", 60, ["fields": []])]
        #expect(Analytics.findSessionConflicts(["u": e]).map { $0.sessions.map(\.rkey) } == [["c", "d", "e"]])
        let numbers = [Self.rec(["startedAt": 5, "endedAt": "b", "value": "60"], "a"),
                       Self.rec(["startedAt": "5", "endedAt": "a"], "b"), Self.rec(["startedAt": 5, "endedAt": "a"], "c")]
        #expect(Analytics.findSessionConflicts(["u": numbers]) == [SessionConflict(
            trackerUri: "u", startedAt: "5", sessions: [.init(rkey: "c", endedAt: "a", seconds: 0),
                                                        .init(rkey: "a", endedAt: "b", seconds: 60)])])
        let ends = [Self.stop("x", "b", 60), Self.stop("y", "B", 60), Self.stop("z", "a", 60), Self.stop("w", "2026", 60)]
        #expect(Analytics.findSessionConflicts(["u": ends])[0].sessions.map(\.rkey) == ["w", "z", "x", "y"])
    }

    /// Port choice (C-19): trackers come in URI code-unit order; the JS goes
    /// in the object's insertion order (["at://b", "at://a", "at://B"] here).
    @Test func doubleStopTrackerOrder() {
        let pair = [Self.stop("x", "2026-10-18T19:40:00.000Z", 60), Self.stop("y", "2026-10-18T19:52:00.000Z", 60)]
        let uris = Analytics.findSessionConflicts(["at://b": pair, "at://a": pair, "at://B": pair]).map(\.trackerUri)
        #expect(uris == ["at://B", "at://a", "at://b"])
    }

    @Test func conflictsRoundTripAsJSON() throws {
        let c = SessionConflict(trackerUri: "u", startedAt: Self.S, sessions: [.init(rkey: "y", endedAt: "e", seconds: 60)])
        let data = try JSONEncoder().encode(c)
        #expect(try JSONDecoder().decode(SessionConflict.self, from: data) == c)
    }

    /// Node: a column's first field with its key, real at its scale.
    @Test func columnSeries() {
        let e = [
            Self.rec(["date": "2026-10-13", "fields": [["key": "w", "value": 805], ["key": "w", "value": 1]]]),
            Self.rec(["date": "2026-10-12", "fields": [["key": "w", "value": .null], ["key": "w", "value": 9]]]),
            Self.rec(["date": "2026-10-11", "fields": [["key": "w", "value": "42"]]]),
            Self.rec(["date": "2026-10-10"]),
            Self.rec(["fields": [["key": "w", "value": 1]]]),
            Self.rec(["date": "2026-10-09", "fields": "w"]), // JS: throws TypeError
        ]
        #expect(Analytics.fieldSeries(e, fieldKey: "w", scale: 1) == [Self.dv("2026-10-11", 4.2), Self.dv("2026-10-13", 80.5)])
        let kelvin = [Self.rec(["date": "2026-10-13", "fields": [["key": "\u{212A}", "value": 5], ["key": "K", "value": 7]]])]
        #expect(Analytics.fieldSeries(kelvin, fieldKey: "K") == [Self.dv("2026-10-13", 7)])
    }

    /// Node: a total per row through `Rollup`, a missing column reading 0.
    @Test func totalSeries() {
        let e = [Self.rec(["date": "2026-10-13", "fields": [["key": "reps", "value": 5]]]),
                 Self.rec(["date": "2026-10-12", "fields": [["key": "reps", "value": 5], ["key": "weight", "value": 805]]])]
        #expect(Analytics.rollupSeries(e, rollup: RollupDef(raw: ["expr": "reps * weight"]),
                                       fieldScales: ["reps": 0, "weight": 1])
            == [Self.dv("2026-10-12", 402.5), Self.dv("2026-10-13", 0)])
        let proto = [Self.rec(["date": "2026-10-12", "fields": [["key": "__proto__", "value": 5], ["key": "a", "value": 2]]])]
        #expect(Analytics.rollupSeries(proto, rollup: RollupDef(raw: ["expr": "a + 1"]), fieldScales: ["a": 0])
            == [Self.dv("2026-10-12", 3)])
        let kelvin = [Self.rec(["date": "2026-10-13", "fields": [["key": "\u{212A}", "value": 5]]])]
        #expect(Analytics.rollupSeries(kelvin, rollup: RollupDef(raw: ["expr": "K + 1"])) == [Self.dv("2026-10-13", 1)])
        let plain = [Self.rec(["date": "2026-10-13", "fields": []]), Self.rec(["date": "2026-10-12"])]
        #expect(Analytics.rollupSeries(plain, rollup: RollupDef(raw: ["expr": 5]))
            == [Self.dv("2026-10-12", 5), Self.dv("2026-10-13", 5)])
        #expect(Analytics.rollupSeries(plain, rollup: RollupDef(raw: ["expr": "reps *"])).isEmpty)
        #expect(Analytics.rollupSeries(plain, rollup: RollupDef(raw: ["expr": "foo"]), fieldScales: ["reps": 0]).isEmpty)
        #expect(Analytics.rollupSeries(plain, rollup: RollupDef(raw: ["expr": ""])).isEmpty)
        #expect(Analytics.rollupSeries(plain, rollup: RollupDef()).isEmpty)
        let text = [Self.rec(["date": "2026-10-13", "fields": "abc"])]
        #expect(Analytics.rollupSeries(text, rollup: RollupDef(raw: ["expr": "a + 2"])) == [Self.dv("2026-10-13", 2)])
        let object = [Self.rec(["date": "2026-10-13", "fields": ["key": "a"]])] // JS: throws TypeError
        #expect(Analytics.rollupSeries(object, rollup: RollupDef(raw: ["expr": "a + 2"])).isEmpty)
    }

    /// Node (verify): a count of days past any date is an Invalid Date, never
    /// a trap. `Int.min` and `Int.max` days give the window "NaN-NaN-NaN"
    /// (only what sorts after it stays), and a calendar that many weeks back
    /// has no cells, `weeks * 7` overflowing or not.
    @Test func countsPastAnyDate() {
        let e = [Self.rec(["date": "2026-10-18"]), Self.rec([:]), Self.rec(["date": "junk"]), Self.rec(["date": "Zed"]),
                 Self.rec(["date": "NaN-NaN-NaN"]), Self.rec(["date": "N"])]
        #expect(Self.a.withinRange(e, rangeDays: .min, now: Self.now) == [e[1], e[2], e[3], e[4]])
        #expect(Self.a.withinRange(e, rangeDays: .max, now: Self.now) == [e[1], e[2], e[3], e[4]])
        for weeks in [-1_317_624_576_693_539_401, .max, .min, 200_000_000] {
            #expect(Self.a.calendarCells([], weeks: weeks, now: Self.now).isEmpty)
        }
        let d = Self.a.durationByCategory([Self.rec(["choice": "A", "value": 5]),
                                           Self.rec(["date": "2026-10-18", "choice": "B", "value": 7])],
                                          rangeDays: .min, now: Self.now)
        #expect(d == [CategoryTime(label: "A", seconds: 5, count: 1, pct: 1)])
        let pts = Self.a.series([Self.dv("2026-10-16", 1)], now: Self.now)
        #expect(Self.a.fillDays(pts, rangeDays: .min, now: Self.now) == pts)
        let bars = Self.a.buckets([Self.dv("2026-10-16", 1)], rangeDays: .min, fill: true, now: Self.now)
        #expect(bars.map(\.key) == ["2026-10-12"] && bars.map(\.value) == [0] && bars.map(\.empty) == [true])
    }

    /// Node (verify): `fillBuckets` finds a bar by its key, whatever its
    /// date, and walks the period it is given: week bars filled by month
    /// match no month and are lost, as in the JS.
    @Test func fillFindsBarsByKey() {
        let weeks = Self.a.buckets([Self.dv("2026-08-03", 2), Self.dv("2026-09-30", 7), Self.dv("2026-10-12", 3)],
                                   now: Self.now)
        #expect(weeks.map(\.key) == ["2026-08-03", "2026-09-28", "2026-10-12"])
        let months = Self.a.fillBuckets(weeks, period: .month, rangeDays: 120, empty: nil, now: Self.now)
        #expect(months.map(\.key) == ["2026-06-01", "2026-07-01", "2026-08-01", "2026-09-01", "2026-10-01"])
        #expect(months.map(\.label) == ["Jun 26", "Jul 26", "Aug 26", "Sep 26", "Oct 26"])
        #expect(months.allSatisfy { $0.value == nil && $0.empty })
        let odd = [Bucket(key: "2026-10-01", date: Self.a.parseDay("2026-09-15"), value: 9, label: "X")]
        let alone = Self.a.fillBuckets(odd, period: .month, now: Self.now)
        #expect(alone.map(\.key) == ["2026-09-01"] && alone.map(\.value) == [0] && alone.map(\.empty) == [true])
        let window = Self.a.fillBuckets(odd, period: .month, rangeDays: 60, now: Self.now)
        #expect(window.map(\.key) == ["2026-08-01", "2026-09-01", "2026-10-01"])
        #expect(window[2] == odd[0] && Self.iso(window[2].date) == "2026-09-14T23:00:00.000Z")
    }

    /// Node (verify): a start with no offset in London's clock changes: the
    /// repeated 01:30 is the earlier instant (BST), the skipped one moves on
    /// to 02:30 BST; a fraction of a second is kept to the millisecond.
    @Test func sessionStartsInTheClockChanges() {
        let back = Self.a.sessionsForDay([Self.rec(["date": "2026-10-25", "value": 60, "startedAt": "2026-10-25T01:30:00"], "a"),
                                          Self.rec(["date": "2026-10-25", "value": 60, "startedAt": "2026-10-25T01:30:00Z"], "b")],
                                         "2026-10-25")
        #expect(back.map(\.rkey) == ["a", "b"])
        #expect(back.map(\.endedAt) == ["2026-10-25T00:31:00.000Z", "2026-10-25T01:31:00.000Z"])
        let on = Self.a.sessionsForDay([Self.rec(["date": "2026-03-29", "value": 90.9, "startedAt": "2026-03-29T01:30:00"])],
                                       "2026-03-29")
        #expect(on[0].endedAt == "2026-03-29T01:31:30.900Z")
    }

    /// The labels' locale: en_US words, the year as JS `String()` prints it.
    @Test func labels() {
        #expect(Self.a.bucketLabel(Self.D(2026, 9, 12), .week) == "Oct 12")
        #expect(Self.a.bucketLabel(Self.D(2026, 9, 12), .day) == "Oct 12")
        #expect(Self.a.bucketLabel(Self.D(2026, 9, 1), .month) == "Oct 26")
        #expect(Self.a.bucketLabel(Self.D(2026, 0, 1), .year) == "2026")
    }
}
