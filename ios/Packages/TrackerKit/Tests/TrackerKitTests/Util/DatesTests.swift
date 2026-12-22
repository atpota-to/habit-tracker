// Dates: `src/utils/dates.js` (docs/ios/port/04-utils-core.md §2.12.1, §3.3,
// vectors §5.12; check-tracker-models' dates group, check-friends'
// `routeDayWords`). Europe/London and en_US unless a row names another zone.
// The rows marked Node were computed by Node 22 with TZ set to the zone and
// the web module imported as it is (K2.1's differential run).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct DatesTests {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let enUS = Locale(identifier: "en_US")
    static let dates = Dates(cal: london, words: DateWords(locale: enUS, cal: london))

    /// `new Date(y, m0, d, h, mi)` in London.
    static func D(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date {
        london.make(y, m0, d, h, mi)
    }

    /// check-tracker-models' NOW: Saturday 19 September 2026, 14:32 BST.
    static let now2 = D(2026, 8, 19, 14, 32)
    /// check-friends' NOW: Sunday 18 October 2026, 20:20 BST.
    static let now = D(2026, 9, 18, 20, 20)

    /// check-tracker-models' `day(n)`: NOW2's key `n` days on (`setDate`).
    static func day(_ n: Int) -> String {
        dates.dayKey(london.addingDays(n, to: now2))
    }

    /// check-tracker-models' `at(n, h, m)`: the ISO instant of day `n` at `h:m`.
    static func at(_ n: Int, _ h: Int, _ m: Int = 0) -> String {
        let p = london.parts(of: london.addingDays(n, to: now2))
        return ISOTime.string(london.make(p.year, p.month0, p.day, h, m))
    }

    static func zone(_ id: String) -> Dates {
        let cal = JSCalendar(timeZone: TimeZone(identifier: id)!)
        return Dates(cal: cal, words: DateWords(locale: enUS, cal: cal))
    }

    /// Spaces of any width are one space and commas are ignored (Linux and
    /// Darwin ICU differ in punctuation; 00 §6.4 pitfall 12).
    static func loose(_ s: String) -> String {
        let spaced = s.unicodeScalars.map { $0.properties.isWhitespace ? " " : String($0) }.joined()
        return spaced.replacingOccurrences(of: ",", with: "").split(separator: " ").joined(separator: " ")
    }

    static func entry(_ id: Int, _ date: JSONValue?) -> EntryRef {
        var value: JSONObject = ["trackerKind": .string("number")]
        if let date { value["date"] = date }
        return EntryRef(uri: "at://did:plc:me/to.atpota.tracker.entry/e\(id)", rkey: "e\(id)",
                        collection: "to.atpota.tracker.entry", value: value)
    }

    // MARK: Days and names (04 §5.12)

    @Test func dayKeyAndNames() {
        let d = Self.dates
        #expect(d.dayKey(Self.now2) == "2026-09-19")
        #expect(d.dayName(Self.now2) == "Sat 19")
        #expect(d.dayName("2026-09-14") == "Mon 14")
        #expect(d.weekdayName("2026-09-19") == "Saturday")
        #expect(d.weekdayName(Self.now2) == "Saturday")
    }

    @Test func isoWeekRows() {
        let rows: [(Date, Int)] = [
            (Self.now2, 38), (Self.D(2027, 0, 1), 53), (Self.D(2026, 0, 1), 1), (Self.D(2026, 11, 31), 53),
            (Self.D(2026, 9, 18), 42),
            // Node
            (Self.D(2020, 11, 31), 53), (Self.D(2021, 0, 3), 53), (Self.D(2021, 0, 4), 1), (Self.D(2015, 11, 31), 53),
            (Self.D(2016, 0, 1), 53), (Self.D(2024, 11, 30), 1), (Self.D(2026, 2, 29, 0, 30), 13),
            (Self.D(2026, 9, 25, 23, 59), 43),
        ]
        for (date, want) in rows {
            #expect(Self.dates.isoWeek(date) == want, "isoWeek(\(ISOTime.string(date)))")
        }
    }

    /// Node: the JS builds 1 January with the constructor, which reads year
    /// 50 as 1950, so a date in year 50 has week -99113. Kept as the JS has it.
    @Test func isoWeekTwoDigitYear() {
        let d = Self.london.parseLocal(day: "0050-06-15", hour: 12)!
        #expect(Self.dates.isoWeek(d) == -99113)
    }

    @Test func parseDayKeyIsLocalMidnight() {
        #expect(Self.dates.parseDayKey("2026-09-19") == Self.D(2026, 8, 19))
    }

    /// Node: V8 reads `${key}T00:00:00` and rolls, takes the short ECMAScript
    /// forms and the extended year, and refuses the rest.
    @Test func parseDayKeyAsV8ReadsIt() {
        let rows: [(String, String?)] = [
            ("2026-02-31", "2026-03-03T00:00:00.000Z"),
            ("2026-10", "2026-09-30T23:00:00.000Z"),
            ("2026", "2026-01-01T00:00:00.000Z"),
            ("+002026-10-18", "2026-10-17T23:00:00.000Z"),
            ("0050-01-01", "0050-01-01T00:01:15.000Z"),
            ("2026-13-01", nil),
            ("2026-10-18 ", nil),
            ("nope", nil),
            ("", nil),
        ]
        for (key, want) in rows {
            #expect(Self.dates.parseDayKey(key).map(ISOTime.string) == want, "parseDayKey(\(key))")
        }
    }

    /// Node: what the JS prints for a key no date parse takes.
    @Test func invalidKeysReadAsTheJSPrintsThem() {
        let d = Self.dates
        #expect(d.dayName("2026-13-01") == "undefined NaN")
        #expect(d.dayName("x") == "undefined NaN")
        #expect(d.dayName("2026-02-31") == "Tue 3")
        #expect(d.weekdayName("2026-13-01") == "undefined")
        #expect(d.weekdayName("2026-02-31") == "Tuesday")
        #expect(d.weekdayName("2026") == "Thursday")
        #expect(d.plusDays(1, fromDay: "x") == "NaN-NaN-NaN")
    }

    /// verify-K2.1 (Node, London): V8 reads every ECMAScript date-only form
    /// before the added `T00:00:00` or `T12:00:00`, the extended year with a
    /// month or alone too, within ±8.64e15 ms; the key's day, weekday, the
    /// days either side and its route words all follow.
    @Test func extendedYearKeysAsV8ReadsThem() {
        let d = Self.dates
        // key, parseDayKey, dayName, weekdayName, plusDays(1), plusDays(-1), routeDayWords(NOW)
        let rows: [(String, String?, String, String, String, String, String)] = [
            ("+002026-10", "2026-09-30T23:00:00.000Z", "Thu 1", "Thursday", "2026-10-02", "2026-09-30", "1 Oct"),
            ("+002026", "2026-01-01T00:00:00.000Z", "Thu 1", "Thursday", "2026-01-02", "2025-12-31", "1 Jan"),
            ("-000001", "-000001-01-01T00:01:15.000Z", "Fri 1", "Friday", "-1-01-02", "-2-12-31", "1 Jan -1"),
            ("+275760", "+275760-01-01T00:00:00.000Z", "Tue 1", "Tuesday", "275760-01-02", "275759-12-31", "1 Jan 275760"),
            ("+275760-09", "+275760-08-31T23:00:00.000Z", "Mon 1", "Monday", "275760-09-02", "275760-08-31", "1 Sep 275760"),
            ("+275760-09-13", "+275760-09-12T23:00:00.000Z", "Sat 13", "Saturday", "NaN-NaN-NaN", "275760-09-12", ""),
            ("+275760-09-14", nil, "undefined NaN", "undefined", "NaN-NaN-NaN", "NaN-NaN-NaN", ""),
            ("-271821-04-20", "-271821-04-20T00:01:15.000Z", "Tue 20", "Tuesday", "-271821-04-21", "NaN-NaN-NaN",
             "20 Apr -271821"),
            ("-271821-04-19", nil, "undefined NaN", "undefined", "NaN-NaN-NaN", "NaN-NaN-NaN", ""),
            ("+002026-02-31", "2026-03-03T00:00:00.000Z", "Tue 3", "Tuesday", "2026-03-04", "2026-03-02", "3 Mar"),
            ("-000000-01-01", nil, "undefined NaN", "undefined", "NaN-NaN-NaN", "NaN-NaN-NaN", ""),
            ("2026-00-10", nil, "undefined NaN", "undefined", "NaN-NaN-NaN", "NaN-NaN-NaN", ""),
            ("2026-10-00", nil, "undefined NaN", "undefined", "NaN-NaN-NaN", "NaN-NaN-NaN", ""),
            ("-000001-12-31", "-000001-12-31T00:01:15.000Z", "Fri 31", "Friday", "0-01-01", "-1-12-30", "31 Dec -1"),
            ("+010000-01-01", "+010000-01-01T00:00:00.000Z", "Sat 1", "Saturday", "10000-01-02", "9999-12-31",
             "1 Jan 10000"),
        ]
        for (key, iso, name, weekday, next, before, route) in rows {
            #expect(d.parseDayKey(key).map(ISOTime.string) == iso, "parseDayKey(\(key))")
            #expect(d.dayName(key) == name, "dayName(\(key))")
            #expect(d.weekdayName(key) == weekday, "weekdayName(\(key))")
            #expect(d.plusDays(1, fromDay: key) == next, "plusDays(1, \(key))")
            #expect(d.plusDays(-1, fromDay: key) == before, "plusDays(-1, \(key))")
            #expect(d.routeDayWords(key, now: Self.now) == route, "routeDayWords(\(key))")
        }
        // No legacy form survives the added time (V8 gives Invalid Date for each).
        for key in ["2026-1-2", "2026-10-1", "2026/10/18", "Oct 18 2026", "2026-10-18Z", " 2026-10-18", "2026-10-18\n",
                    "+2026-10-18", "10000-01-01", "20261018", "2026-W42", "1", "12345", "2026-10-18T07:05"] {
            #expect(d.parseDayKey(key) == nil, "parseDayKey(\(key))")
        }
    }

    /// verify-K2.1 (Node, London): `setDate` past ±8.64e15 ms is an Invalid
    /// Date, so `plusDays` gives `"NaN-NaN-NaN"` there (JSCalendar alone
    /// would hold the day at the range's end).
    @Test func plusDaysPastTheRange() {
        let rows: [(String, [String])] = [
            ("+275760-09-12T00:00:00Z", ["275760-09-10", "275760-09-11", "275760-09-12", "275760-09-13", "NaN-NaN-NaN"]),
            ("+275760-09-12T12:00:00Z", ["275760-09-10", "275760-09-11", "275760-09-12", "NaN-NaN-NaN", "NaN-NaN-NaN"]),
            ("+275760-09-13T00:00:00Z", ["275760-09-11", "275760-09-12", "275760-09-13", "NaN-NaN-NaN", "NaN-NaN-NaN"]),
            ("-271821-04-20T12:00:00Z", ["NaN-NaN-NaN", "NaN-NaN-NaN", "-271821-04-20", "-271821-04-21", "-271821-04-22"]),
            ("-271821-04-21T00:00:00Z", ["NaN-NaN-NaN", "-271821-04-19", "-271821-04-20", "-271821-04-21", "-271821-04-22"]),
        ]
        for (iso, want) in rows {
            let from = JSDate.parse(iso, cal: Self.london)!
            #expect([-2, -1, 0, 1, 2].map { Self.dates.plusDays($0, from: from) } == want, "plusDays(n, \(iso))")
        }
    }

    /// Node (Europe/London): a jump of about 10⁸ days lands where V8's
    /// `setDate` puts it, a day of the month past ±10⁸ included (where
    /// `JSCalendar.addingDays` would clamp), and a `from` past the range is
    /// an Invalid Date.
    @Test func plusDaysFarJumps() {
        let ns = [-100_010_000, -100_020_800, 99_979_000, 100_000_000, -99_979_257, -99_979_256, 99_979_258,
                  -1_000_000_000, Int.min, Int.max]
        let rows: [(Double, [String])] = [
            (1_792_321_200_000, ["-271792-09-19", "NaN-NaN-NaN", "275760-01-01", "NaN-NaN-NaN", "-271708-11-20",
                                 "-271708-11-21", "NaN-NaN-NaN", "NaN-NaN-NaN", "NaN-NaN-NaN", "NaN-NaN-NaN"]),
            (-8_639_999_999_925_000, ["NaN-NaN-NaN", "NaN-NaN-NaN", "1912-07-04", "1970-01-01", "NaN-NaN-NaN",
                                      "NaN-NaN-NaN", "1913-03-19", "NaN-NaN-NaN", "NaN-NaN-NaN", "NaN-NaN-NaN"]),
            (8_639_999_996_400_000, ["1942-08-16", "1913-01-20", "NaN-NaN-NaN", "NaN-NaN-NaN", "2026-10-17",
                                     "2026-10-18", "NaN-NaN-NaN", "NaN-NaN-NaN", "NaN-NaN-NaN", "NaN-NaN-NaN"]),
            (-1_800_000, ["NaN-NaN-NaN", "NaN-NaN-NaN", "275703-03-17", "275760-09-13", "-271764-02-04",
                          "-271764-02-05", "275703-11-30", "NaN-NaN-NaN", "NaN-NaN-NaN", "NaN-NaN-NaN"]),
        ]
        for (ms, want) in rows {
            let from = Date(timeIntervalSince1970: ms / 1000)
            #expect(ns.map { Self.dates.plusDays($0, from: from) } == want, "plusDays(n, \(ms))")
        }
        for ms in [8_640_000_000_001_000.0, -8_640_000_000_001_000, .nan, .infinity] {
            #expect(Self.dates.plusDays(0, from: Date(timeIntervalSince1970: ms / 1000)) == "NaN-NaN-NaN", "\(ms)")
        }
    }

    // MARK: Weeks

    @Test func shiftWeekRows() {
        let d = Self.dates
        #expect(d.dayKey(d.shiftWeek(Self.now2, by: -1)) == "2026-09-12")
        #expect(d.dayKey(d.shiftWeek(Self.now2, by: 0)) == "2026-09-19")
        #expect(d.dayKey(d.shiftWeek(Self.now2, by: 2)) == "2026-10-03")
        #expect(d.shiftWeek(Self.now2, by: 2) == Self.D(2026, 9, 3, 14, 32))
    }

    /// Node: the wall time is kept across a clock change, and a wall time
    /// the spring gap skips moves on an hour.
    @Test func shiftWeekKeepsTheWallTime() {
        let d = Self.dates
        #expect(ISOTime.string(d.shiftWeek(Self.D(2026, 9, 21, 1, 30), by: -1)) == "2026-10-14T00:30:00.000Z")
        #expect(ISOTime.string(d.shiftWeek(Self.D(2026, 9, 21, 1, 30), by: 1)) == "2026-10-28T01:30:00.000Z")
        #expect(ISOTime.string(d.shiftWeek(Self.D(2026, 2, 22, 1, 30), by: 1)) == "2026-03-29T01:30:00.000Z")
    }

    /// Node: past ±14,285,714 weeks from now, still inside JS's range.
    @Test func shiftWeekAcrossTheRange() {
        let d = Self.dates
        #expect(ISOTime.string(d.shiftWeek(Self.now2, by: 14_282_050)) == "+275747-03-11T14:32:00.000Z")
        #expect(ISOTime.string(d.shiftWeek(Self.now2, by: -14_288_661)) == "-271821-07-17T14:33:15.000Z")
        #expect(ISOTime.string(d.shiftWeek(Self.now2, by: -14_285_714)) == "-271764-01-09T14:33:15.000Z")
    }

    @Test func weekWindowOfNow() {
        let w = Self.dates.weekWindow(anchor: Self.now2, now: Self.now2)
        #expect(w.cols.count == 7)
        #expect(w.cols[0].short == "Mon")
        #expect(w.cols[5].today)
        #expect(w.cols.filter(\.today).count == 1)
        #expect(w.cols[6].future)
        #expect(!w.cols[4].future)
        #expect(!w.cols[5].future)
        #expect(w.cols.map(\.label) == ["Mon 14", "Tue", "Wed", "Thu", "Fri", "Sat 19", "Sun"])
        // Node
        #expect(w.cols.map(\.key) == (14 ... 20).map { "2026-09-\($0)" })
        #expect(w.cols.map(\.long) == ["Mon 14", "Tue 15", "Wed 16", "Thu 17", "Fri 18", "Sat 19", "Sun 20"])
        #expect(w.cols.map(\.short) == ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"])
        #expect(ISOTime.string(w.start) == "2026-09-13T23:00:00.000Z")
        #expect(ISOTime.string(w.end) == "2026-09-20T23:00:00.000Z")
    }

    @Test func weekWindowOverTheAutumnChange() {
        let w = Self.dates.weekWindow(anchor: Self.D(2026, 9, 21, 12), now: Self.now2)
        #expect(w.cols.map(\.key) == (19 ... 25).map { "2026-10-\($0)" })
        let end = Self.london.parts(of: w.end)
        #expect(end.hour == 0 && end.day == 26)
        // Node: a 25-hour Sunday, every column after today
        #expect(ISOTime.string(w.start) == "2026-10-18T23:00:00.000Z")
        #expect(ISOTime.string(w.end) == "2026-10-26T00:00:00.000Z")
        #expect(w.cols.allSatisfy { $0.future && !$0.today })
        #expect(w.cols.map(\.label) == ["Mon 19", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"])
    }

    /// Node: a 23-hour Sunday that is today.
    @Test func weekWindowOverTheSpringChange() {
        let anchor = Self.D(2026, 2, 29, 12)
        let w = Self.dates.weekWindow(anchor: anchor, now: anchor)
        #expect(ISOTime.string(w.start) == "2026-03-23T00:00:00.000Z")
        #expect(ISOTime.string(w.end) == "2026-03-29T23:00:00.000Z")
        #expect(w.cols.map(\.label) == ["Mon 23", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun 29"])
        #expect(w.cols[6].today && !w.cols.contains { $0.future })
    }

    /// Node: Santiago's clocks go forward at midnight on Sunday 6 September
    /// 2026, so that day starts at 01:00.
    @Test func weekWindowWhereMidnightIsSkipped() {
        let d = Self.zone("America/Santiago")
        let w = d.weekWindow(anchor: d.cal.make(2026, 8, 9, 12), now: d.cal.make(2026, 8, 6, 12))
        #expect(ISOTime.string(w.start) == "2026-09-07T03:00:00.000Z")
        #expect(ISOTime.string(w.end) == "2026-09-14T03:00:00.000Z")
        #expect(w.cols.map(\.key) == (7 ... 13).map { "2026-09-" + ($0 < 10 ? "0" : "") + "\($0)" })
        #expect(w.cols.allSatisfy { $0.future })
    }

    /// Node: Lord Howe moves half an hour.
    @Test func weekWindowOnLordHowe() {
        let d = Self.zone("Australia/Lord_Howe")
        let w = d.weekWindow(anchor: d.cal.make(2026, 9, 7, 12), now: d.cal.make(2026, 9, 4, 12))
        #expect(ISOTime.string(w.start) == "2026-10-04T13:00:00.000Z")
        #expect(ISOTime.string(w.end) == "2026-10-11T13:00:00.000Z")
        #expect(w.cols.first?.label == "Mon 5")
    }

    @Test func weekDaysEndToday() {
        let days = Self.dates.weekDays(now: Self.now2)
        #expect(days.count == 7)
        #expect(days.last?.today == true)
        #expect(days.first?.key == Self.day(-6))
        #expect(days.filter(\.today).count == 1)
        // Node
        #expect(days.map(\.key) == (13 ... 19).map { "2026-09-\($0)" })
        #expect(days.map(\.label) == ["Sun 13", "Mon 14", "Tue 15", "Wed 16", "Thu 17", "Fri 18", "Sat 19"])
        #expect(days.map { ISOTime.string($0.date) } == (12 ... 18).map { "2026-09-\($0)T23:00:00.000Z" })
    }

    /// Node: `new Date(y, m, d - i)` lands on 01:00 where midnight is skipped.
    @Test func weekDaysWhereMidnightIsSkipped() {
        let d = Self.zone("America/Santiago")
        let days = d.weekDays(now: d.cal.make(2026, 8, 7, 12))
        #expect(days.map(\.key) == (1 ... 7).map { "2026-09-0\($0)" })
        #expect(days.map(\.label) == ["Tue 1", "Wed 2", "Thu 3", "Fri 4", "Sat 5", "Sun 6", "Mon 7"])
        #expect(days.map { ISOTime.string($0.date) } == (1 ... 6).map { "2026-09-0\($0)T04:00:00.000Z" }
            + ["2026-09-07T03:00:00.000Z"])
        #expect(d.parseDayKey("2026-09-06").map(ISOTime.string) == "2026-09-06T04:00:00.000Z")
        #expect(d.dateToIso("2026-09-06") == "2026-09-06T04:00:00.000Z")
        #expect(d.isoWeek(d.cal.make(2026, 8, 6, 12)) == 36)
    }

    // MARK: Typed dates and instants

    @Test func dateToIsoRows() {
        let d = Self.dates
        #expect(d.dateToIso("2026-10-31") == ISOTime.string(Self.D(2026, 9, 31)))
        #expect(d.dateToIso("2026-10-31") == "2026-10-31T00:00:00.000Z")
        #expect(d.dateToIso("2026-1-31") == nil)
        #expect(d.dateToIso("") == nil)
        #expect(d.dateToIso(nil) == nil)
        #expect(d.dateToIso("2026-02-31x") == nil)
        // Node
        #expect(d.dateToIso(" 2026-10-31\t") == "2026-10-31T00:00:00.000Z")
        #expect(d.dateToIso("2026-02-31") == "2026-03-03T00:00:00.000Z")
        #expect(d.dateToIso("2026-13-01") == nil)
        #expect(d.dateToIso("2026-10-32") == nil)
        #expect(d.dateToIso("0000-01-01") == "0000-01-01T00:01:15.000Z")
        #expect(d.dateToIso("\u{FF12}\u{FF10}\u{FF12}\u{FF16}-10-31") == nil)
        #expect(d.dateToIso("2026-09-19") == "2026-09-18T23:00:00.000Z")
    }

    @Test func isoToDateRows() {
        let d = Self.dates
        #expect(d.isoToDate(ISOTime.string(Self.D(2026, 9, 31))) == "2026-10-31")
        #expect(d.isoToDate("") == "")
        #expect(d.isoToDate("x") == "")
        #expect(d.isoToDate(nil) == "")
        // Node
        #expect(d.isoToDate("2026-10-18T23:30:00Z") == "2026-10-19")
        #expect(d.isoToDate("2026-10-18T23:30:00-05:00") == "2026-10-19")
        #expect(d.isoToDate("2026-10-18") == "2026-10-18")
        #expect(d.isoToDate("+002026-10-18T07:05:00Z") == "2026-10-18")
        #expect(d.isoToDate("2026-10-18T24:00:00Z") == "2026-10-19")
        // A deadline written as New York's local midnight reads back as its day there.
        let ny = Self.zone("America/New_York")
        #expect(ny.dateToIso("2026-10-31") == "2026-10-31T04:00:00.000Z")
        #expect(ny.isoToDate("2026-10-31T04:00:00.000Z") == "2026-10-31")
        #expect(Self.zone("America/Santiago").isoToDate("2026-10-31T00:00:00.000Z") == "2026-10-30")
    }

    // MARK: A goal's days (P9.2: dayStamp, stampDay)

    /// Node: a real `YYYY-MM-DD` (trimmed as JS trims) to its noon UTC, in
    /// any zone; nil for anything else.
    @Test func dayStampRows() {
        let rows: [(String?, String?)] = [
            ("2026-10-31", "2026-10-31T12:00:00.000Z"),
            (" 2026-01-05 ", "2026-01-05T12:00:00.000Z"),
            ("0000-01-01", "0000-01-01T12:00:00.000Z"),
            ("0000-02-29", "0000-02-29T12:00:00.000Z"),
            ("2000-02-29", "2000-02-29T12:00:00.000Z"),
            ("9999-12-31", "9999-12-31T12:00:00.000Z"),
            ("\u{FEFF}2026-10-31\u{3000}", "2026-10-31T12:00:00.000Z"),
            ("1900-02-29", nil), ("2026-02-31", nil), ("2026-13-01", nil), ("2026-00-10", nil), ("2026-10-00", nil),
            ("31/10/2026", nil), ("2026-1-31", nil), ("+002026-10-31", nil), ("2026-10-31T12:00:00.000Z", nil),
            ("\u{FF12}\u{FF10}\u{FF12}\u{FF16}-10-31", nil), ("\u{85}2026-10-31", nil), ("", nil), (nil, nil),
        ]
        for (key, want) in rows {
            #expect(Dates.dayStamp(key) == want, "dayStamp(\(key ?? "nil"))")
            #expect(Dates.dayStamp(raw: key.map(JSONValue.string)) == want, "dayStamp(raw: \(key ?? "nil"))")
        }
    }

    /// Node: `String(key || '')` of a raw value.
    @Test func dayStampOfRawValues() {
        let rows: [(JSONValue?, String?)] = [
            (nil, nil), (.null, nil), (true, nil), (0, nil), (20261031, nil), ([:], nil),
            (["2026-10-31"], "2026-10-31T12:00:00.000Z"),
            ([" 2026-10-31 "], "2026-10-31T12:00:00.000Z"),
            ([["2026-10-31"]], "2026-10-31T12:00:00.000Z"),
        ]
        for (raw, want) in rows {
            #expect(Dates.dayStamp(raw: raw) == want, "dayStamp(raw: \(String(describing: raw)))")
        }
    }

    /// Node: a day stamp's own day in every zone, else the local day of the
    /// instant (`isoToDate`).
    @Test func stampDayRows() {
        let rows: [(String?, [String])] = [
            // London, Kiritimati (UTC+14), Pago Pago (UTC-11), New York.
            ("2026-10-31T12:00:00Z", ["2026-10-31", "2026-10-31", "2026-10-31", "2026-10-31"]),
            ("2026-10-31T12:00:00.000Z", ["2026-10-31", "2026-10-31", "2026-10-31", "2026-10-31"]),
            ("2026-02-31T12:00:00Z", ["2026-02-31", "2026-02-31", "2026-02-31", "2026-02-31"]),
            ("0050-06-15T12:00:00.000Z", ["0050-06-15", "0050-06-15", "0050-06-15", "0050-06-15"]),
            ("2026-10-31T12:00:00.001Z", ["2026-10-31", "2026-11-01", "2026-10-31", "2026-10-31"]),
            ("2026-10-31T12:00:00.0Z", ["2026-10-31", "2026-11-01", "2026-10-31", "2026-10-31"]),
            ("2026-10-30T23:00:00.000Z", ["2026-10-30", "2026-10-31", "2026-10-30", "2026-10-30"]),
            ("2026-10-31T04:00:00.000Z", ["2026-10-31", "2026-10-31", "2026-10-30", "2026-10-31"]),
            ("2026-10-31T00:00:00.000Z", ["2026-10-31", "2026-10-31", "2026-10-30", "2026-10-30"]),
            ("0050-06-15T11:00:00.000Z", ["50-06-15", "50-06-15", "50-06-15", "50-06-15"]),
            (" 2026-10-31T12:00:00.000Z", ["", "", "", ""]),
            ("2026-10-31T12:00:00.000Z ", ["", "", "", ""]),
            ("nope", ["", "", "", ""]), ("", ["", "", "", ""]), (nil, ["", "", "", ""]),
        ]
        let zones = ["Europe/London", "Pacific/Kiritimati", "Pacific/Pago_Pago", "America/New_York"].map(Self.zone)
        for (iso, wants) in rows {
            for (d, want) in zip(zones, wants) {
                #expect(d.stampDay(iso) == want, "stampDay(\(iso ?? "nil")) in \(d.cal.timeZone.identifier)")
                #expect(d.stampDay(raw: iso.map(JSONValue.string)) == want)
            }
        }
        // Raw values: `if (!iso) return ''`, then `String(iso)`.
        let d = Self.dates
        for raw: JSONValue? in [nil, .null, false, 0, [:]] {
            #expect(d.stampDay(raw: raw) == "", "stampDay(raw: \(String(describing: raw)))")
        }
        #expect(d.stampDay(raw: ["2026-10-31T12:00:00.000Z"]) == "2026-10-31")
        // A full instant's day reads the platform's zone data (04 §2.0.1:
        // `TimeZone.secondsFromGMT`), as V8 reads ICU's. Morocco moved to
        // permanent +00 on 2026-09-20 (tzdata 2026c): Node 22 (2026e) reads
        // 23:30Z on 1 October as that day in Casablanca; older data (Swift
        // 6.4.1's Foundation on Linux carries 2025b) still has +01, the next
        // day. A platform that names no version (an empty string) may carry
        // either, so that one case is left unchecked there. A noon stamp
        // reads no zone.
        let casablanca = Self.zone("Africa/Casablanca")
        let tzVersion = TimeZone.timeZoneDataVersion
        if !tzVersion.isEmpty {
            let moroccoAtZero = tzVersion >= "2026c"
            #expect(casablanca.stampDay("2026-10-01T23:30:00.000Z") == (moroccoAtZero ? "2026-10-01" : "2026-10-02"))
        }
        #expect(casablanca.stampDay("2026-09-19T23:30:00.000Z") == "2026-09-20")
        #expect(casablanca.stampDay("2026-10-01T12:00:00.000Z") == "2026-10-01")
    }

    /// Node 22 gives what V8's date parse reads; 01's `JSDate` refuses those
    /// forms (C-115, C-180), so `stampDay`'s `isoToDate` half gives `""`. No
    /// writer of this app stores one (a goal's days are `dayStamp`s or
    /// `toISOString()`s): only a hand-edited record reaches them.
    @Test func stampDayWhereV8ReadsMore() {
        let d = Self.dates
        #expect(d.stampDay("2026-02-30T00:00:00.000Z") == "")   // Node: 2026-03-02 (rolled)
        #expect(d.stampDay("2026-02-30") == "")                 // Node: 2026-03-02
        #expect(d.stampDay("Oct 31 2026") == "")                // Node: 2026-10-31
        #expect(d.stampDay("2026-10") == "")                    // Node: 2026-10-01
        #expect(d.stampDay(raw: 1) == "")                       // Node: 2001-01-01 (V8 reads "1")
        #expect(d.stampDay(raw: [" 2026-10-31 "]) == "")        // Node: 2026-10-31
        #expect(d.stampDay("0001-13-01") == "")                 // Node: 2001-01-13 (V8's legacy parser)
        #expect(d.stampDay("0001-01-00") == "")                 // Node: 2000-01-01
        #expect(d.stampDay("\t2026-10-31") == "")               // Node: 2026-10-31 (JS whitespace first)
        #expect(d.stampDay("2026-10-31T12:00:00+0000") == "")   // Node: 2026-10-31 (an offset without its colon)
        #expect(d.stampDay("2026-10-31 12:00:00Z") == "")       // Node: 2026-10-31 (a space for the T)
        #expect(d.stampDay(raw: ["2026-10-31", .null]) == "")   // Node: 2026-10-31 (String() is "2026-10-31,")
    }

    /// A day stamped then read back is the day, in every zone, padded as the
    /// stamp is (`stampDay` slices it; `dayKey` would print year 50 as `50`).
    @Test func stampDayReadsBackDayStamp() {
        let zones = ["Europe/London", "Pacific/Kiritimati", "Pacific/Pago_Pago", "Australia/Lord_Howe"].map(Self.zone)
        for year in [0, 1, 50, 1582, 1900, 2000, 2026, 9999] {
            let jan1 = JSEpoch.daysFromCivil(year: year, month: 1, day: 1)
            let next = JSEpoch.daysFromCivil(year: year + 1, month: 1, day: 1)
            for day in jan1 ..< next {
                let c = JSEpoch.civil(fromDays: day)
                let key = JSEpoch.pad(c.year, 4) + "-" + JSEpoch.pad2(c.month) + "-" + JSEpoch.pad2(c.day)
                let stamp = Dates.dayStamp(key)
                #expect(stamp == key + "T12:00:00.000Z")
                for d in zones where d.stampDay(stamp) != key {
                    Issue.record("stampDay(dayStamp(\(key))) in \(d.cal.timeZone.identifier): \(d.stampDay(stamp))")
                }
            }
        }
    }

    @Test func plusDaysRows() {
        let d = Self.dates
        #expect(d.plusDays(30, from: Self.now2) == Self.day(30))
        #expect(d.plusDays(0, from: Self.now2) == Self.day(0))
        #expect(d.plusDays(-1, fromDay: "2026-03-01") == "2026-02-28")
        // Node
        #expect(d.plusDays(1, fromDay: "2026-02-31") == "2026-03-04")
        #expect(d.plusDays(-1, fromDay: "2026-03-29") == "2026-03-28")
        #expect(d.plusDays(1, fromDay: "2026-10-25") == "2026-10-26")
        #expect(d.plusDays(30, from: Self.now2) == "2026-10-19")
    }

    @Test func hhmmRows() {
        let d = Self.dates
        #expect(d.hhmm(Self.at(0, 9, 5)) == "09:05")
        #expect(d.hhmm("") == "")
        #expect(d.hhmm(nil as String?) == "")
        #expect(d.hhmm("nonsense") == "")
        #expect(d.hhmm(Self.D(2026, 0, 1, 7, 3)) == "07:03")
        // Node: the hour the autumn change repeats, the spring gap, and a
        // local date-time
        #expect(d.hhmm("2026-10-25T00:30:00Z") == "01:30")
        #expect(d.hhmm("2026-10-25T01:30:00Z") == "01:30")
        #expect(d.hhmm("2026-03-29T01:00:00Z") == "02:00")
        #expect(d.hhmm("2026-10-18T07:05") == "07:05")
        #expect(Self.zone("Australia/Lord_Howe").hhmm("2026-10-03T15:30:00Z") == "02:30")
    }

    @Test func shortDateRows() {
        let d = Self.dates
        #expect(Self.loose(d.shortDate(Self.at(0, 9, 5))) == "Sep 19")
        #expect(d.shortDate("") == "")
        #expect(d.shortDate(nil) == "")
        #expect(Self.loose(d.shortDate("2026-08-20")) == "Aug 20")
        // Node
        #expect(Self.loose(d.shortDate("2026-10-18T07:05:00Z")) == "Oct 18")
        #expect(Self.loose(d.shortDate("2026-10-18T23:30:00Z")) == "Oct 19")
        #expect(Self.loose(d.shortDate("2026-02-31")) == "Mar 3")
        #expect(Self.loose(d.shortDate("2026-10-18T07:05")) == "Oct 18")
        #expect(d.shortDate("nope") == "")
        // A bare day never slips west of Greenwich; an instant is read where you are.
        let ny = Self.zone("America/New_York")
        #expect(Self.loose(ny.shortDate("2026-08-20")) == "Aug 20")
        #expect(Self.loose(ny.shortDate("2026-08-20T00:00:00Z")) == "Aug 19")
        // The locale speaks: en_GB puts the day first.
        let gb = Dates(cal: Self.london, words: DateWords(locale: Locale(identifier: "en_GB"), cal: Self.london))
        #expect(Self.loose(gb.shortDate("2026-08-20")) == "20 Aug")
        // verify-K2.1: one zone, `cal`'s, even when `words` was built in another
        // (the key's local midnight printed in Tokyo would read Aug 21).
        let tokyo = JSCalendar(timeZone: TimeZone(identifier: "Asia/Tokyo")!)
        let mixed = Dates(cal: ny.cal, words: DateWords(locale: Self.enUS, cal: tokyo))
        #expect(Self.loose(mixed.shortDate("2026-08-20")) == "Aug 20")
        #expect(Self.loose(mixed.shortDate("2026-08-20T00:00:00Z")) == "Aug 19")
    }

    // MARK: groupByDay

    @Test func groupByDayWater() {
        // check-tracker-models' water entries: two days back, one back, today.
        let entries = [Self.entry(1, .string(Self.day(-2))), Self.entry(2, .string(Self.day(-1))),
                       Self.entry(3, .string(Self.day(0)))]
        let blocks = Self.dates.groupByDay(entries, now: Self.now2)
        #expect(blocks.map(\.sub) == ["", "", "today"])
        #expect(blocks.map(\.label) == ["Thu 17", "Fri 18", "Sat 19"])
        #expect(blocks.map(\.count) == [1, 1, 1])
    }

    /// Node: blocks in the order their days first appear, a falsy date left
    /// out, a date of another kind printed as the JS prints it.
    @Test func groupByDayAsTheJSGroups() {
        let entries = [
            Self.entry(1, .string("2026-09-17")), Self.entry(2, .string("")), Self.entry(3, nil),
            Self.entry(4, .string("2026-09-19")), Self.entry(5, .string("2026-09-17")), Self.entry(6, .int(0)),
            Self.entry(7, .int(20_260_918)), Self.entry(8, .bool(true)), Self.entry(9, .null),
            Self.entry(10, .string("2026-02-31")), Self.entry(11, .string("nope")),
        ]
        let blocks = Self.dates.groupByDay(entries, now: Self.now2)
        #expect(blocks.map(\.date) == ["2026-09-17", "2026-09-19", "20260918", "true", "2026-02-31", "nope"])
        #expect(blocks.map(\.label) == ["Thu 17", "Sat 19", "undefined NaN", "undefined NaN", "Tue 3", "undefined NaN"])
        #expect(blocks.map(\.sub) == ["", "today", "", "", "", ""])
        #expect(blocks.map(\.count) == [2, 1, 1, 1, 1, 1])
        #expect(blocks.map { $0.items.map(\.rkey) } == [["e1", "e5"], ["e4"], ["e7"], ["e8"], ["e10"], ["e11"]])
    }

    /// C-179: a prototype word is a day like any other (the JS throws on
    /// `constructor`, reading `Object.prototype`'s).
    @Test func groupByDayReadsOwnKeysOnly() {
        let entries = [Self.entry(1, .string("constructor")), Self.entry(2, .string("constructor")),
                       Self.entry(3, .string("__proto__"))]
        let blocks = Self.dates.groupByDay(entries, now: Self.now2)
        #expect(blocks.map(\.date) == ["constructor", "__proto__"])
        #expect(blocks.map(\.count) == [2, 1])
        #expect(blocks.map(\.label) == ["undefined NaN", "undefined NaN"])
    }

    /// Dates match code unit by code unit, never by canonical equivalence.
    @Test func groupByDayMatchesCodeUnits() {
        let entries = [Self.entry(1, .string("caf\u{E9}")), Self.entry(2, .string("cafe\u{301}"))]
        #expect(Self.dates.groupByDay(entries, now: Self.now2).count == 2)
    }

    // MARK: routeDayWords (P8.6)

    @Test func routeDayWordsRows() {
        let rows: [(String?, String)] = [
            ("2026-10-18", "today"), ("2026-10-17", "yesterday"), ("2026-10-16", "Friday"), ("2026-10-12", "Monday"),
            ("2026-10-11", "11 Oct"), ("2026-10-19", "19 Oct"), ("2026-10-25", "25 Oct"), ("2026-01-02", "2 Jan"),
            ("2025-12-30", "30 Dec 2025"), ("nope", ""), ("", ""), (nil, ""),
            // Node: future days read their date; a key V8 rolls or reads short
            ("2026-10-20", "20 Oct"), ("2027-10-18", "18 Oct 2027"), ("2026-10-24", "24 Oct"),
            ("2026-02-31", "3 Mar"), ("2026-10", "1 Oct"), ("2026", "1 Jan"), ("+002026-10-17", "yesterday"),
            ("2026-10-18 ", ""), ("2026-13-01", ""), ("0050-01-01", "1 Jan 50"),
        ]
        for (day, want) in rows {
            #expect(Self.dates.routeDayWords(day, now: Self.now) == want, "routeDayWords(\(day ?? "nil"))")
        }
    }

    @Test func routeDayWordsAcrossTheYear() {
        let now = Self.D(2027, 0, 2, 9)
        #expect(Self.dates.routeDayWords("2027-01-01", now: now) == "yesterday")
        #expect(Self.dates.routeDayWords("2026-12-31", now: now) == "Thursday")
        #expect(Self.dates.routeDayWords("2026-12-20", now: now) == "20 Dec 2026")
    }

    /// Node: whole days of local midnights, so a 23- or 25-hour day is one.
    @Test func routeDayWordsOverClockChanges() {
        let autumn = Self.D(2026, 9, 25, 0, 30)
        #expect(["2026-10-25", "2026-10-24", "2026-10-19", "2026-10-20"]
            .map { Self.dates.routeDayWords($0, now: autumn) } == ["today", "yesterday", "Monday", "Tuesday"])
        let spring = Self.D(2026, 2, 29, 23, 50)
        #expect(["2026-03-29", "2026-03-28", "2026-03-23", "2026-03-22"]
            .map { Self.dates.routeDayWords($0, now: spring) } == ["today", "yesterday", "Monday", "22 Mar"])
        let santiago = Self.zone("America/Santiago")
        #expect(["2026-09-06", "2026-09-05", "2026-08-31", "2026-08-30"]
            .map { santiago.routeDayWords($0, now: santiago.cal.make(2026, 8, 6, 12)) }
            == ["today", "yesterday", "Monday", "30 Aug"])
        let lordHowe = Self.zone("Australia/Lord_Howe")
        #expect(["2026-10-04", "2026-10-03", "2026-09-28"]
            .map { lordHowe.routeDayWords($0, now: lordHowe.cal.make(2026, 9, 4, 1)) }
            == ["today", "yesterday", "Monday"])
        let auckland = Self.zone("Pacific/Auckland")
        #expect(["2026-01-01", "2025-12-31", "2025-12-26", "2025-12-25"]
            .map { auckland.routeDayWords($0, now: auckland.cal.make(2026, 0, 1, 0, 5)) }
            == ["today", "yesterday", "Friday", "25 Dec 2025"])
    }

    /// English whatever the locale; only `shortDate` speaks it.
    @Test func wordsAreEnglish() {
        let de = Dates(cal: Self.london, words: DateWords(locale: Locale(identifier: "de_DE"), cal: Self.london))
        #expect(de.dayName(Self.now2) == "Sat 19")
        #expect(de.weekdayName("2026-09-19") == "Saturday")
        #expect(de.routeDayWords("2026-10-16", now: Self.now) == "Friday")
        #expect(de.routeDayWords("2026-10-11", now: Self.now) == "11 Oct")
    }
}
