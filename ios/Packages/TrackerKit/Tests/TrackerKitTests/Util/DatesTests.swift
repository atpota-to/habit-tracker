import Foundation
import Testing
import TrackerKit

/// utils/dates.js (04 §2.12.1): the date rows of 04 §5.12, which are
/// check-tracker-models' `dates` group, then every row of the five
/// `js-small-dates-<zone>.json` fixtures.
@Suite struct DatesTests {
    let london = JSCoreFixture.london
    let dates = Dates(cal: JSCoreFixture.london, locale: JSCoreFixture.enUS)
    /// The bench's pinned moment: Saturday 19 September 2026, 14:32 in London.
    var now2: Date { london.make(2026, 8, 19, 14, 32) }

    /// The bench's `day(n)`: `NOW2` moved by `setDate`, as a day key.
    func day(_ n: Int) -> String { london.dayKey(london.addingDays(n, to: now2)) }
    /// The bench's `at(n, h, m)`: that day at a wall time, as an ISO stamp.
    func at(_ n: Int, _ h: Int, _ m: Int = 0) -> String {
        let p = london.parts(of: london.addingDays(n, to: now2))
        return ISOTime.string(london.make(p.year, p.month0, p.day, h, m))
    }

    // MARK: 04 §5.12

    @Test func dayKeyAndDayName() {
        #expect(dates.dayKey(now2) == "2026-09-19")
        #expect(dates.dayName(now2) == "Sat 19")
        #expect(dates.dayName("2026-09-14") == "Mon 14")
        #expect(Dates.dayShort == ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"])
        #expect(Dates.dayLong == ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"])
    }

    @Test func isoWeekWithA53WeekYear() {
        #expect(dates.isoWeek(now2) == 38)
        #expect(dates.isoWeek(london.make(2027, 0, 1)) == 53)
        #expect(dates.isoWeek(london.make(2026, 0, 1)) == 1)
        #expect(dates.isoWeek(london.make(2026, 11, 31)) == 53)
        #expect(dates.isoWeek(london.make(2026, 9, 18)) == 42)
    }

    @Test func parseDayKeyIsLocalMidnight() {
        #expect(dates.parseDayKey("2026-09-19") == london.make(2026, 8, 19))
        #expect(dates.parseDayKey("2026-13-01") == nil)
        #expect(dates.parseDayKey("x") == nil)
    }

    @Test func shiftWeekMovesWholeWeeks() {
        #expect([-1, 0, 2].map { dates.dayKey(dates.shiftWeek(now2, by: $0)) } == ["2026-09-12", "2026-09-19", "2026-10-03"])
        // The wall time is kept across the change of clocks.
        #expect(dates.hhmm(dates.shiftWeek(now2, by: 6)) == "14:32")
        // Any Int: past the range a JS Date holds, the date stops at its end.
        #expect(dates.shiftWeek(now2, by: .max) == Date(timeIntervalSince1970: 8.64e12))
        #expect(dates.shiftWeek(now2, by: .min) == Date(timeIntervalSince1970: -8.64e12))
    }

    @Test func hhmmOfAStampAndOfNothing() {
        #expect(dates.hhmm(at(0, 9, 5)) == "09:05")
        #expect(dates.hhmm("") == "")
        #expect(dates.hhmm(nil as String?) == "")
        #expect(dates.hhmm("nonsense") == "")
        #expect(dates.hhmm(london.make(2026, 0, 1, 7, 3)) == "07:03")
    }

    @Test func shortDateInTheLocalesWords() {
        #expect(JSCoreFixture.loose(dates.shortDate(at(0, 9, 5))) == "Sep 19")
        #expect(dates.shortDate("") == "")
        #expect(dates.shortDate(nil) == "")
        #expect(JSCoreFixture.loose(dates.shortDate("2026-08-20")) == "Aug 20")
        // The locale is the one handed in.
        let british = Dates(cal: london, locale: Locale(identifier: "en_GB"))
        #expect(JSCoreFixture.loose(british.shortDate("2026-08-20")) == "20 Aug")
        #expect(british.words.locale == Locale(identifier: "en_GB"))
        #expect(british.words.cal == london)
    }

    /// JS words every date in the Gregorian calendar, the years before 15
    /// October 1582 too, where a formatter left as ICU makes it writes the
    /// Julian day (20 February for 1 March 1500). Node's answers, in London.
    @Test func shortDateIsGregorianInEveryYear() {
        let rows = [
            // A day key, read as a local day.
            ("1582-10-15", "Oct 15"), ("1582-10-14", "Oct 14"), ("1582-10-05", "Oct 5"), ("1582-10-04", "Oct 4"),
            ("1500-03-01", "Mar 1"), ("1000-01-01", "Jan 1"), ("0050-06-15", "Jun 15"), ("0026-10-31", "Oct 31"),
            ("0020-10-18", "Oct 18"), ("0001-01-01", "Jan 1"), ("0000-06-15", "Jun 15"),
            // 1500 has no 29 February in the Gregorian calendar, so the key rolls on; it has one in the Julian.
            ("1500-02-29", "Mar 1"), ("1500-02-28", "Feb 28"), ("0004-02-29", "Feb 29"),
            // An instant.
            ("1582-10-20T12:00:00Z", "Oct 20"), ("1582-10-10T12:00:00Z", "Oct 10"), ("1500-03-01T12:00:00Z", "Mar 1"),
            ("0099-12-31T12:00:00Z", "Dec 31"), ("0050-06-15T12:00:00Z", "Jun 15"),
        ]
        for (iso, want) in rows {
            #expect(JSCoreFixture.loose(dates.shortDate(iso)) == want, "shortDate(\(iso))")
        }
        // The words and the English names agree about the day.
        #expect(dates.dayName("1500-03-01") == "Thu 1")
        #expect(dates.dayName("0026-10-31") == "Sat 31")
        let british = Dates(cal: london, locale: Locale(identifier: "en_GB"))
        #expect(JSCoreFixture.loose(british.shortDate("1500-03-01")) == "1 Mar")
    }

    @Test func aWeekRunsMondayToSunday() {
        let week = dates.weekWindow(anchor: now2, now: now2)
        #expect(week.cols.count == 7)
        #expect(week.cols[0].short == "Mon")
        #expect(week.cols.filter(\.today).count == 1)
        #expect(week.cols[5].today)                              // Saturday is today
        #expect(week.cols[6].future)                             // Sunday is still to come
        #expect(!week.cols[4].future)
        #expect(week.cols.map(\.label) == ["Mon 14", "Tue", "Wed", "Thu", "Fri", "Sat 19", "Sun"])
        #expect(week.cols.map(\.long) == ["Mon 14", "Tue 15", "Wed 16", "Thu 17", "Fri 18", "Sat 19", "Sun 20"])
        #expect(week.start == london.make(2026, 8, 14))
        #expect(week.end == london.make(2026, 8, 21))
    }

    /// The week the clocks go back (Sunday 25 October 2026 in London):
    /// seven columns, local midnights.
    @Test func theWeekOfAChangeOfClocksKeepsSevenLocalDays() {
        let week = dates.weekWindow(anchor: london.make(2026, 9, 21, 12), now: now2)
        #expect(week.cols.map(\.key) == ["2026-10-19", "2026-10-20", "2026-10-21", "2026-10-22", "2026-10-23", "2026-10-24", "2026-10-25"])
        let end = london.parts(of: week.end)
        #expect(end.hour == 0)
        #expect(end.day == 26)
        // 169 hours long, not 168.
        #expect(week.end.timeIntervalSince(week.start) == 169 * 3600)
    }

    @Test func weekDaysEndToday() {
        let days = dates.weekDays(now: now2)
        #expect(days.count == 7)
        #expect(days[6].today)
        #expect(days[0].key == day(-6))
        #expect(days.map(\.today) == [false, false, false, false, false, false, true])
        #expect(days[6].date == london.make(2026, 8, 19))
        #expect(days[6].label == "Sat 19")
    }

    @Test func groupByDayMarksToday() throws {
        let water = try Self.modelsEntries(of: "water")
        #expect(water.count == 3)
        let blocks = dates.groupByDay(water, now: now2)
        #expect(blocks.map(\.sub) == ["", "", "today"])
        #expect(blocks.map(\.date) == ["2026-09-17", "2026-09-18", "2026-09-19"])
        #expect(blocks.map(\.label) == ["Thu 17", "Fri 18", "Sat 19"])
        #expect(blocks.map(\.count) == [1, 1, 1])
        #expect(blocks.map(\.items) == water.map { [$0] })
    }

    @Test func dateToIsoIsLocalMidnight() {
        #expect(dates.dateToIso("2026-10-31") == ISOTime.string(london.make(2026, 9, 31)))
        #expect(dates.dateToIso("2026-10-31") == "2026-10-31T00:00:00.000Z")
        #expect(dates.dateToIso("2026-1-31") == nil)
        #expect(dates.dateToIso("") == nil)
        #expect(dates.dateToIso("2026-02-31x") == nil)
        #expect(dates.dateToIso(nil) == nil)
        // In summer time the instant is the evening before, in UTC.
        #expect(dates.dateToIso("2026-07-01") == "2026-06-30T23:00:00.000Z")
        // The text is trimmed as JS trims; a day its month lacks rolls on.
        #expect(dates.dateToIso(" 2026-10-31\n") == "2026-10-31T00:00:00.000Z")
        #expect(dates.dateToIso("2026-02-31") == "2026-03-03T00:00:00.000Z")
        #expect(dates.dateToIso("2026-13-01") == nil)
    }

    @Test func isoToDateReadsTheLocalDayBack() {
        #expect(dates.isoToDate(ISOTime.string(london.make(2026, 9, 31))) == "2026-10-31")
        #expect(dates.isoToDate("") == "")
        #expect(dates.isoToDate("x") == "")
        #expect(dates.isoToDate(nil) == "")
        // A deadline written as local midnight reads back its own day, west of Greenwich too.
        let losAngeles = Dates(cal: JSCalendar(timeZone: TimeZone(identifier: "America/Los_Angeles")!), locale: JSCoreFixture.enUS)
        #expect(losAngeles.isoToDate(losAngeles.dateToIso("2026-10-31")) == "2026-10-31")
        // The day alone is midnight UTC, the day before there.
        #expect(losAngeles.isoToDate("2026-10-31") == "2026-10-30")
    }

    @Test func plusDaysCountsLocalDays() {
        #expect(dates.plusDays(30, from: now2) == day(30))
        #expect(dates.plusDays(30, from: now2) == "2026-10-19")
        #expect(dates.plusDays(0, from: now2) == day(0))
        #expect(dates.plusDays(-1, fromDay: "2026-03-01") == "2026-02-28")
    }

    @Test func weekdayNameIsEnglish() {
        #expect(dates.weekdayName("2026-09-19") == "Saturday")
        #expect(dates.weekdayName(now2) == "Saturday")
        let german = Dates(cal: london, locale: Locale(identifier: "de_DE"))
        #expect(german.weekdayName("2026-09-19") == "Saturday")
        #expect(german.dayName("2026-09-19") == "Sat 19")
    }

    // MARK: What the JS makes of text that is no day

    @Test func aKeyThatIsNoDayReadsAsItDoesInJS() {
        // `${DAY_SHORT[NaN]} ${NaN}`, and dayKey of an Invalid Date.
        #expect(dates.dayName("x") == "undefined NaN")
        #expect(dates.dayName("2026-13-01") == "undefined NaN")
        #expect(dates.plusDays(1, fromDay: "x") == "NaN-NaN-NaN")
        // The JS answers undefined: nothing to draw.
        #expect(dates.weekdayName("x") == "")
        // A day its month lacks rolls on, as V8 rolls it.
        #expect(dates.dayName("2026-02-31") == "Tue 3")
        #expect(dates.plusDays(1, fromDay: "2026-02-31") == "2026-03-04")
        #expect(JSCoreFixture.loose(dates.shortDate("2026-02-31")) == "Mar 3")
        #expect(dates.shortDate("2026-13-01") == "")
        #expect(dates.shortDate("nonsense") == "")
    }

    /// `groupByDay` keeps what the JS keeps: the order the days first
    /// appear in, an entry with no date left out, a date that is no day
    /// under its own block.
    @Test func groupByDayKeepsFirstAppearanceOrder() {
        func entry(_ n: Int, _ value: JSONObject) -> RepoRecord { JSSmallFixture.record(.entry, rkey: "e\(n)", value: value) }
        let entries = [
            entry(0, [:]), entry(1, ["date": ""]), entry(2, ["date": "x"]), entry(3, ["date": "2026-09-19"]),
            entry(4, ["date": "2026-09-17", "value": 2]), entry(5, ["date": "x"]), entry(6, ["date": "2026-09-19"]),
            // Not a string: the lens reads no date. (The JS makes a block of a number.)
            entry(7, ["date": 20_260_919]), entry(8, ["date": .null]),
            // The JS throws for these two (its blocks are keys of a plain object); here each is a block.
            entry(9, ["date": "constructor"]), entry(10, ["date": "__proto__"]),
        ]
        let blocks = dates.groupByDay(entries, now: now2)
        #expect(blocks.map(\.date) == ["x", "2026-09-19", "2026-09-17", "constructor", "__proto__"])
        #expect(blocks.map(\.label) == ["undefined NaN", "Sat 19", "Thu 17", "undefined NaN", "undefined NaN"])
        #expect(blocks.map(\.sub) == ["", "today", "", "", ""])
        #expect(blocks.map(\.count) == [2, 2, 1, 1, 1])
        #expect(blocks.map { $0.items.map(\.rkey) } == [["e2", "e5"], ["e3", "e6"], ["e4"], ["e9"], ["e10"]])
        #expect(dates.groupByDay([], now: now2).isEmpty)
        // Two dates that are one String to Swift and two to JS stay two blocks.
        let twice = dates.groupByDay([entry(0, ["date": "\u{E9}"]), entry(1, ["date": "e\u{301}"])], now: now2)
        #expect(twice.count == 2)
    }

    /// The bench's own week, whole: `models-fixture.json` holds
    /// `dates.weekWindow(NOW, NOW)` as the JS answered it.
    @Test func theModelsFixtureWeekMatches() throws {
        let models = try Self.models()
        let week = try #require(models["week"]?.objectValue)
        #expect(models["now"]?.stringValue == ISOTime.string(now2))
        let got = dates.weekWindow(anchor: now2, now: now2)
        #expect(ISOTime.string(got.start) == week["start"]?.stringValue)
        #expect(ISOTime.string(got.end) == week["end"]?.stringValue)
        let cols = try #require(week["cols"]?.arrayValue)
        #expect(cols.count == 7)
        for (col, want) in zip(got.cols, cols) {
            let json: JSONValue = [
                "key": .string(col.key), "label": .string(col.label), "long": .string(col.long), "short": .string(col.short),
                "today": .bool(col.today), "future": .bool(col.future),
            ]
            #expect(json == want, "\(col.key)")
        }
    }

    // MARK: Against JS

    @Test(arguments: JSSmallFixture.dateZones)
    func namesAndWeeksMatchJS(_ name: String) throws {
        let (fixture, cal, zone) = try JSSmallDates.load(name)
        let dates = Dates(cal: cal, locale: JSCoreFixture.enUS)
        var rows = Mismatches()
        for row in fixture.dayName {
            if let t = row.t {
                rows.check(dates.dayName(JSCoreFixture.date(ms: t)), row.s, "dayName(\(t))", zoneDataDiffers: zone.differs(near: t))
            } else {
                let key = try #require(row.key)
                rows.check(dates.dayName(key), row.s, "dayName(\"\(key)\")", zoneDataDiffers: Self.differs(zone, nearDay: key))
            }
        }
        for row in fixture.weekdayName {
            if let t = row.t {
                rows.check(dates.weekdayName(JSCoreFixture.date(ms: t)), row.s, "weekdayName(\(t))", zoneDataDiffers: zone.differs(near: t))
            } else {
                // No `s`: the JS answered undefined, and Swift an empty string.
                let key = try #require(row.key)
                rows.check(dates.weekdayName(key), row.s ?? "", "weekdayName(\"\(key)\")", zoneDataDiffers: Self.differs(zone, nearDay: key))
            }
        }
        for row in fixture.isoWeek {
            rows.check(dates.isoWeek(JSCoreFixture.date(ms: row.t)), row.w, "isoWeek(\(row.t))", zoneDataDiffers: zone.differs(near: row.t))
        }
        #expect(fixture.dayName.count >= 80)
        #expect(fixture.isoWeek.count >= 150)
        rows.report("Dates names and weeks in \(fixture.zone)", tz: fixture.tz)
    }

    @Test(arguments: JSSmallFixture.dateZones)
    func weekWindowsMatchJS(_ name: String) throws {
        let (fixture, cal, zone) = try JSSmallDates.load(name)
        let dates = Dates(cal: cal, locale: JSCoreFixture.enUS)
        var rows = Mismatches()
        var repeated = 0
        for row in fixture.weekWindow {
            let week = dates.weekWindow(anchor: JSCoreFixture.date(ms: row.anchor), now: JSCoreFixture.date(ms: row.now))
            let differs = zone.differs(near: row.anchor) || zone.differs(near: row.now)
            rows.check(JSCoreFixture.ms(week.start), row.start, "weekWindow(\(row.anchor)).start", zoneDataDiffers: differs)
            rows.check(JSCoreFixture.ms(week.end), row.end, "weekWindow(\(row.anchor)).end", zoneDataDiffers: differs)
            let cols = week.cols.map { "\($0.key)|\($0.label)|\($0.long)|\($0.short)|\($0.today ? 1 : 0)|\($0.future ? 1 : 0)" }
            rows.check(cols, row.cols, "weekWindow(\(row.anchor), \(row.now)).cols", zoneDataDiffers: differs)
            if Set(row.cols.map { $0.prefix(10) }).count < 7 { repeated += 1 }
        }
        for row in fixture.shiftWeek {
            rows.check(JSCoreFixture.ms(dates.shiftWeek(JSCoreFixture.date(ms: row.t), by: row.n)), row.r, "shiftWeek(\(row.t), \(row.n))",
                       zoneDataDiffers: zone.differs(near: row.t) || zone.differs(near: row.r))
        }
        for row in fixture.weekDays {
            let days = dates.weekDays(now: JSCoreFixture.date(ms: row.now)).map {
                "\($0.key)|\(JSCoreFixture.ms($0.date))|\($0.label)|\($0.today ? 1 : 0)"
            }
            rows.check(days, row.days, "weekDays(\(row.now))", zoneDataDiffers: zone.differs(near: row.now))
        }
        // Apia skipped 30 December 2011 whole: that week has a day twice, in JS and here.
        if name == "apia" { #expect(repeated >= 2) } else { #expect(repeated == 0) }
        rows.report("Dates weeks in \(fixture.zone)", tz: fixture.tz)
    }

    @Test(arguments: JSSmallFixture.dateZones)
    func readersOfTextMatchJS(_ name: String) throws {
        let (fixture, cal, zone) = try JSSmallDates.load(name)
        let dates = Dates(cal: cal, locale: JSCoreFixture.enUS)
        var rows = Mismatches()
        for row in fixture.dateToIso {
            rows.check(dates.dateToIso(row.s), row.iso, "dateToIso(\(Self.quoted(row.s)))",
                       zoneDataDiffers: Self.differs(zone, nearDay: row.s.map(JSText.trim) ?? ""))
        }
        for row in fixture.isoToDate {
            rows.check(dates.isoToDate(row.s), row.key, "isoToDate(\(Self.quoted(row.s)))", zoneDataDiffers: Self.differs(zone, nearStamp: row.s, cal))
        }
        for row in fixture.hhmm {
            if let t = row.t {
                rows.check(dates.hhmm(JSCoreFixture.date(ms: t)), row.s, "hhmm(\(t))", zoneDataDiffers: zone.differs(near: t))
            } else {
                rows.check(dates.hhmm(row.iso), row.s, "hhmm(\(Self.quoted(row.iso)))", zoneDataDiffers: Self.differs(zone, nearStamp: row.iso, cal))
            }
        }
        for row in fixture.shortDate {
            rows.check(JSCoreFixture.loose(dates.shortDate(row.iso)), JSCoreFixture.loose(row.s), "shortDate(\(Self.quoted(row.iso)))",
                       zoneDataDiffers: Self.differs(zone, nearStamp: row.iso, cal))
        }
        for row in fixture.plusDays {
            if let t = row.t {
                rows.check(dates.plusDays(row.n, from: JSCoreFixture.date(ms: t)), row.s, "plusDays(\(row.n), \(t))", zoneDataDiffers: zone.differs(near: t))
            } else {
                let key = try #require(row.key)
                rows.check(dates.plusDays(row.n, fromDay: key), row.s, "plusDays(\(row.n), \"\(key)\")", zoneDataDiffers: Self.differs(zone, nearDay: key))
            }
        }
        #expect(fixture.dateToIso.count >= 80)
        #expect(fixture.shortDate.count >= 80)
        // The London file holds days before 15 October 1582, which JS words in the Gregorian calendar.
        if name == "london" { #expect(fixture.shortDate.filter { JSSmallDates.isBefore1582($0.iso) && !$0.s.isEmpty }.count >= 20) }
        rows.report("Dates readers in \(fixture.zone)", tz: fixture.tz)
    }

    @Test(arguments: JSSmallFixture.dateZones)
    func groupByDayMatchesJS(_ name: String) throws {
        let (fixture, cal, zone) = try JSSmallDates.load(name)
        let dates = Dates(cal: cal, locale: JSCoreFixture.enUS)
        var rows = Mismatches()
        for row in fixture.groupByDay {
            let entries = row.dates.enumerated().map { place, date in
                JSSmallFixture.record(.entry, rkey: "e\(place)", value: date.map { ["date": .string($0)] } ?? [:])
            }
            let blocks = dates.groupByDay(entries, now: JSCoreFixture.date(ms: row.now)).map { block in
                let places = block.items.map { String($0.rkey.dropFirst()) }.joined(separator: ",")
                return "\(block.date)|\(block.label)|\(block.sub)|\(block.count)|\(places)"
            }
            rows.check(blocks, row.blocks, "groupByDay(\(row.dates)) at \(row.now)", zoneDataDiffers: zone.differs(near: row.now))
        }
        #expect(fixture.groupByDay.count >= 15)
        rows.report("Dates.groupByDay in \(fixture.zone)", tz: fixture.tz)
    }

    // MARK: Helpers

    private static func quoted(_ text: String?) -> String {
        text.map { "\"\($0)\"" } ?? "null"
    }

    /// Whether this machine's time zone database differs from the fixture's
    /// around a day key (false for text that is no day).
    private static func differs(_ zone: ZoneData, nearDay key: String) -> Bool {
        guard LocalDay.isValid(key), let utc = JSDate.parse(key, cal: JSCoreFixture.london) else { return false }
        return zone.differs(near: JSCoreFixture.ms(utc))
    }

    /// The same around a timestamp.
    private static func differs(_ zone: ZoneData, nearStamp text: String?, _ cal: JSCalendar) -> Bool {
        guard let date = JSDate.parse(text, cal: cal) else { return differs(zone, nearDay: text ?? "") }
        return zone.differs(near: JSCoreFixture.ms(date))
    }

    private static func models() throws -> JSONObject {
        let url = try #require(Bundle.module.url(forResource: "models-fixture", withExtension: "json", subdirectory: "Fixtures"))
        return try #require(try TrackerJSON.decode(Data(contentsOf: url)).objectValue)
    }

    /// The entries of one of check-tracker-models' trackers, by its rkey.
    static func modelsEntries(of rkey: String) throws -> [EntryRef] {
        let models = try models()
        let tracker = try #require(models["trackers"]?.arrayValue?.first { $0.objectValue?["rkey"]?.stringValue == rkey }?.objectValue)
        let uri = try #require(tracker["uri"]?.stringValue)
        let entries = try #require(models["entriesByTracker"]?.objectValue?[uri]?.arrayValue)
        return try entries.map {
            try RepoRecord(persisted: try #require($0.objectValue), defaultCollection: TrackerCollection.entry.nsid, did: "did:plc:test")
        }
    }
}
