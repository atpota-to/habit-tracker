import Foundation
import Testing
@testable import TrackerKit              // `DateWords.unpaddedHour`

/// The format rows of 04 §5.12 and the date words of §2.0.3, then every
/// format row of `js-core-format.json` and every `words` row of the seven
/// `js-core-date-<zone>.json` fixtures.
@Suite struct JSFormatTests {
    let london = JSCoreFixture.london
    let enUS = JSCoreFixture.enUS
    let enGB = Locale(identifier: "en_GB")
    /// Sunday 18 October 2026, 20:20 in London.
    var now: Date { london.make(2026, 9, 18, 20, 20) }

    @Test func formatNumVectors() {
        let rows: [(Double?, String)] = [
            (0, "0"), (1, "1"), (12, "12"), (1234.5678, "1,234.568"), (1250, "1,250"), (-3.14159, "-3.142"), (0.0004, "0"),
            (1e21, "1,000,000,000,000,000,000,000"), (.nan, "0"), (nil, "0"), (2.5, "2.5"), (100_000, "100,000"),
            // Half away from zero on the shortest decimal, not the binary value.
            (1.0005, "1.001"), (2.0015, "2.002"), (1.0004999, "1"), (0.0005, "0.001"), (-0.0005, "-0.001"), (-1.0005, "-1.001"),
            (1_234_567.891, "1,234,567.891"), (0.1 + 0.2, "0.3"), (1e-7, "0"), (-0.0, "-0"), (-0.0004, "-0"),
        ]
        for (n, want) in rows { #expect(JSFormat.formatNum(n, locale: enUS) == want, "formatNum(\(String(describing: n)))") }
        #expect(JSFormat.formatNum(1234.5, locale: Locale(identifier: "de_DE")) == "1.234,5")
        #expect(JSFormat.formatNum(1234.5, locale: Locale(identifier: "fr_FR")) == "1\u{202F}234,5")
        // 06 §2.0.2: referrals' countWords in the device locale.
        #expect(JSFormat.formatNum(1200, locale: enGB) == "1,200")
        #expect(JSFormat.formatNum(1200, locale: Locale(identifier: "de_DE")) == "1.200")
    }

    @Test func formatCompactVectors() {
        let rows: [(Double?, String)] = [
            (1234.5678, "1.2k"), (1250, "1.3k"), (1e21, "1000000000000B"), (100_000, "100k"), (-3.14159, "-3.142"), (12000, "12k"),
            (nil, "0"), (.nan, "0"),
        ]
        for (n, want) in rows { #expect(JSFormat.formatCompact(n, locale: enUS) == want, "formatCompact(\(String(describing: n)))") }
    }

    @Test func formatReadingAndPluralizeVectors() {
        #expect(JSFormat.formatReading(2000, unit: "ml", locale: enUS) == "2,000 ml")
        #expect(JSFormat.formatReading(nil, unit: "ml", locale: enUS) == "—")               // the JS's ''
        #expect(JSFormat.formatReading(nil, unit: "", dash: "", locale: enUS) == "")
        #expect(JSFormat.pluralize(3, "chart") == "3 charts")
        #expect(JSFormat.pluralize(1, "chart") == "1 chart")
        #expect(JSFormat.pluralize(2, "entry", "entries") == "2 entries")
    }

    @Test func dateWordsVectors() {
        // 04 §2.0.3's table: en-GB, then en-US. ICU versions differ in
        // commas and in the kind of space, so both sides are read loosely.
        func words(_ date: Date, _ template: DateTemplate, _ locale: Locale) -> String {
            JSCoreFixture.loose(DateWords(locale: locale, cal: london).string(date, template))
        }
        let rows: [(Date, DateTemplate, String, String)] = [
            (now, .weekdayLong, "Sunday", "Sunday"),
            (now, .weekdayDayMonth, "Sunday 18 October", "Sunday October 18"),
            (london.make(2027, 0, 4), .weekdayDayMonthYear, "Monday 4 January 2027", "Monday January 4 2027"),
            (london.make(2026, 9, 12), .dayMonthLong, "12 October", "October 12"),
            (now, .monthLong, "October", "October"),
            (london.make(2026, 7, 20), .monthDayShort, "20 Aug", "Aug 20"),
            (london.make(2026, 9, 31), .dayMonthShort, "31 Oct", "Oct 31"),
            (now, .monthYear2, "Oct 26", "Oct 26"),
            (london.make(2026, 5, 30), .weekdayMonthDayShort, "Tue 30 Jun", "Tue Jun 30"),
            // 05 §2.0.5 (youSettings.js#shortDay in another year) and 06 §2.0.3 (challengeView.js#fmtDate with a year).
            (london.make(2027, 0, 4), .weekdayMonthDayYearShort, "Mon 4 Jan 2027", "Mon Jan 4 2027"),
            (london.make(2026, 9, 1), .monthDayYearShort, "1 Oct 2026", "Oct 1 2026"),
            (now, .hourMinute, "20:20", "8:20 PM"),
            // `hour: 'numeric'` never pads the hour, where the locale's own pattern would (en-GB HH:mm).
            (london.make(2026, 9, 18, 9, 5), .hourMinute, "9:05", "9:05 AM"),
            (london.make(2026, 9, 18, 0, 0), .hourMinute, "0:00", "12:00 AM"),
        ]
        for (date, template, british, american) in rows {
            #expect(words(date, template, enGB) == british, "\(template) en-GB")
            #expect(words(date, template, enUS) == american, "\(template) en-US")
        }
        #expect(DateTemplate.allCases == [
            .weekdayLong, .weekdayDayMonth, .weekdayDayMonthYear, .dayMonthLong, .monthLong, .monthDayShort, .dayMonthShort,
            .monthYear2, .weekdayMonthDayShort, .weekdayMonthDayYearShort, .monthDayYearShort, .hourMinute,
        ])
        // The same in other locales with a 24-hour clock (Node's answers).
        for (id, want) in [("de_DE", "9:05"), ("fr_FR", "9:05"), ("es_ES", "9:05"), ("ja_JP", "9:05"), ("da_DK", "9.05")] {
            let words = DateWords(locale: Locale(identifier: id), cal: london)
            #expect(words.string(london.make(2026, 9, 18, 9, 5), .hourMinute) == want, "\(id)")
        }
        // The zone is the calendar's: 20:20 in London is 12:20 in Los Angeles.
        let losAngeles = JSCalendar(timeZone: TimeZone(identifier: "America/Los_Angeles")!)
        #expect(JSCoreFixture.loose(DateWords(locale: enUS, cal: losAngeles).string(now, .hourMinute)) == "12:20 PM")
        #expect(DateWords(locale: enUS, cal: losAngeles).timeZone == losAngeles.timeZone)
    }

    @Test func aDayBeforeOctober1582IsAGregorianDay() {
        // A JS date is counted in the Gregorian calendar all the way back, and so are its words. A
        // formatter left alone turns Julian before 15 October 1582: 1 January 1000 read "Wednesday,
        // December 27". Each row is Node's answer, en-GB then en-US.
        func words(_ date: Date, _ template: DateTemplate, _ locale: Locale) -> String {
            JSCoreFixture.loose(DateWords(locale: locale, cal: london).string(date, template))
        }
        let rows: [(Date, DateTemplate, String, String)] = [
            (london.make(1000, 0, 1, 12), .weekdayDayMonthYear, "Wednesday 1 January 1000", "Wednesday January 1 1000"),
            (london.make(1000, 0, 1, 12), .monthDayYearShort, "1 Jan 1000", "Jan 1 1000"),
            (london.make(1000, 0, 1, 12), .weekdayLong, "Wednesday", "Wednesday"),
            (london.make(100, 2, 1, 12), .weekdayMonthDayYearShort, "Mon 1 Mar 100", "Mon Mar 1 100"),
            // The ten days the change of calendar skipped are days like any other, and the 15th is where the two counts meet.
            (london.make(1582, 9, 4, 12), .weekdayDayMonthYear, "Monday 4 October 1582", "Monday October 4 1582"),
            (london.make(1582, 9, 14, 12), .weekdayDayMonth, "Thursday 14 October", "Thursday October 14"),
            (london.make(1582, 9, 14, 12), .dayMonthLong, "14 October", "October 14"),
            (london.make(1582, 9, 15, 12), .weekdayDayMonthYear, "Friday 15 October 1582", "Friday October 15 1582"),
            // 1400 was a leap year by the Julian count only: its sixtieth day is 1 March.
            (london.make(1400, 1, 29, 12), .weekdayDayMonthYear, "Saturday 1 March 1400", "Saturday March 1 1400"),
        ]
        for (date, template, british, american) in rows {
            #expect(words(date, template, enGB) == british, "\(template) en-GB")
            #expect(words(date, template, enUS) == american, "\(template) en-US")
        }
    }

    /// `Intl.DateTimeFormat` words every date in the Gregorian calendar: V8
    /// moves ICU's change from the Julian calendar (15 October 1582) to the
    /// start of time, and `DateWords` does the same. Left as ICU makes it, a
    /// formatter writes 1 March 1500 as 20 February. Node's answers, in London.
    @Test func dateWordsAreGregorianInEveryYear() {
        func words(_ ms: Int, _ template: DateTemplate, _ locale: Locale) -> String {
            JSCoreFixture.loose(DateWords(locale: locale, cal: london).string(JSCoreFixture.date(ms: ms), template))
        }
        let march1500 = -14_826_628_800_000                         // 1500-03-01T12:00:00Z
        let rows: [(Int, DateTemplate, String, String)] = [
            (march1500, .weekdayLong, "Thursday", "Thursday"),
            (march1500, .weekdayDayMonth, "Thursday 1 March", "Thursday March 1"),
            (march1500, .weekdayDayMonthYear, "Thursday 1 March 1500", "Thursday March 1 1500"),
            (march1500, .dayMonthLong, "1 March", "March 1"),
            (march1500, .monthLong, "March", "March"),
            (march1500, .monthDayShort, "1 Mar", "Mar 1"),
            (march1500, .dayMonthShort, "1 Mar", "Mar 1"),
            (march1500, .monthYear2, "Mar 00", "Mar 00"),
            (march1500, .weekdayMonthDayShort, "Thu 1 Mar", "Thu Mar 1"),
            (march1500, .weekdayMonthDayYearShort, "Thu 1 Mar 1500", "Thu Mar 1 1500"),
            (march1500, .monthDayYearShort, "1 Mar 1500", "Mar 1 1500"),
            // The two days on either side of ICU's change follow each other: no ten days are skipped.
            (-12_219_336_000_000, .weekdayDayMonthYear, "Thursday 14 October 1582", "Thursday October 14 1582"),
            (-12_219_249_600_000, .weekdayDayMonthYear, "Friday 15 October 1582", "Friday October 15 1582"),
            (-12_220_200_000_000, .monthDayShort, "4 Oct", "Oct 4"),
            // A year below 100, and the first instant a JS Date holds.
            (-60_574_996_800_000, .monthDayYearShort, "15 Jun 50", "Jun 15 50"),
            (-60_574_996_800_000, .weekdayMonthDayShort, "Wed 15 Jun", "Wed Jun 15"),
            (-8_640_000_000_000_000, .monthDayYearShort, "19 Apr 271822", "Apr 19 271822"),
            (-8_640_000_000_000_000, .weekdayLong, "Monday", "Monday"),
        ]
        for (ms, template, british, american) in rows {
            #expect(words(ms, template, enGB) == british, "\(template) of \(ms) en-GB")
            #expect(words(ms, template, enUS) == american, "\(template) of \(ms) en-US")
        }
        #expect(words(march1500, .dayMonthLong, Locale(identifier: "de_DE")) == "1 März")
        #expect(words(march1500, .monthDayShort, Locale(identifier: "ja_JP")) == "3月1日")
        // Only the plain Gregorian calendar is moved, in V8 and here: a locale
        // whose calendar is another one keeps ICU's (th-TH counts Buddhist
        // years on the Julian days before 1582, so this is 20 February).
        #expect(words(march1500, .dayMonthLong, Locale(identifier: "th_TH")) == "20 กุมภาพันธ์")

        // format.js through the same words.
        func day(_ key: String) -> String { JSCoreFixture.loose(JSFormat.dayLabel(key, now: now, cal: london, locale: enUS)) }
        #expect(day("1500-03-01") == "Thu Mar 1")
        #expect(day("1582-10-14") == "Thu Oct 14")
        #expect(day("1582-10-04") == "Mon Oct 4")
        #expect(day("0099-12-31") == "Thu Dec 31")
        #expect(day("0026-10-31") == "Sat Oct 31")
        func relative(_ iso: String) -> String { JSCoreFixture.loose(JSFormat.relativeTime(iso, now: now, locale: enUS, cal: london)) }
        #expect(relative("1500-03-01T12:00:00Z") == "Mar 1")
        #expect(relative("0099-12-31T12:00:00Z") == "Dec 31")
        // Midnight UTC is 23:58:45 the evening before by London's local mean
        // time, and the Gregorian 1500 has no 29 February.
        #expect(relative("1500-03-01") == "Feb 28")
        #expect(relative("1582-10-15") == "Oct 14")
    }

    @Test func theHourFieldIsCutToOneLetter() {
        // What DateWords does to a locale's time pattern, so the hour reads
        // as `hour: 'numeric'` does. Text between apostrophes is literal.
        let rows = [
            ("HH:mm", "H:mm"), ("H:mm", "H:mm"), ("hh:mm a", "h:mm a"), ("h:mm a", "h:mm a"), ("a hh:mm", "a h:mm"),
            ("HH.mm", "H.mm"), ("kk:mm", "k:mm"), ("KK:mm a", "K:mm a"), ("HH 'h' mm", "H 'h' mm"), ("HH'h'mm", "H'h'mm"),
            ("HH 'HH' mm", "H 'HH' mm"), ("HH 'o''clock'", "H 'o''clock'"), ("", ""),
        ]
        for (pattern, want) in rows { #expect(DateWords.unpaddedHour(pattern) == want, "\(pattern)") }
    }

    @Test func relativeTimeTimeLabelAndDayLabel() {
        func ago(_ seconds: Double) -> String { ISOTime.string(now.addingTimeInterval(-seconds)) }
        func relative(_ iso: String?) -> String { JSFormat.relativeTime(iso, now: now, locale: enUS, cal: london) }
        #expect(relative(ago(30)) == "now")
        #expect(relative(ago(44)) == "now")
        #expect(relative(ago(45)) == "0m")                       // the JS's own edge: 45 to 59 seconds read 0m
        #expect(relative(ago(600)) == "10m")
        #expect(relative(ago(3 * 3600)) == "3h")
        #expect(relative(ago(2 * 86_400)) == "2d")
        #expect(JSCoreFixture.loose(relative(ago(8 * 86_400))) == "Oct 10")
        #expect(relative(ago(-60)) == "now")                     // the future reads "now"
        #expect(relative(nil) == "")
        #expect(relative("") == "")
        #expect(relative("nope") == "Invalid Date")

        #expect(JSCoreFixture.loose(JSFormat.timeLabel(ISOTime.string(now), locale: enUS, cal: london)) == "8:20 PM")
        #expect(JSFormat.timeLabel(ISOTime.string(now), locale: enGB, cal: london) == "20:20")
        #expect(JSFormat.timeLabel("2026-10-18T08:05:00.000Z", locale: enGB, cal: london) == "9:05")     // not 09:05
        #expect(JSFormat.timeLabel("", locale: enUS, cal: london) == "")
        #expect(JSFormat.timeLabel(nil, locale: enUS, cal: london) == "")

        func day(_ key: String) -> String { JSCoreFixture.loose(JSFormat.dayLabel(key, now: now, cal: london, locale: enUS)) }
        #expect(day("2026-10-18") == "Today")
        #expect(day("2026-10-17") == "Yesterday")
        #expect(day("2026-06-30") == "Tue Jun 30")
        #expect(day("2026-10-19") == "Mon Oct 19")
        #expect(day("x") == "Invalid Date")
        // Yesterday is setDate(-1), not 24 hours: at 00:30 on the day the clocks went back.
        let afterChange = london.make(2026, 9, 26, 0, 30)
        #expect(JSFormat.dayLabel("2026-10-25", now: afterChange, cal: london, locale: enUS) == "Yesterday")
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var locale: String
        var formatNum: [Number]
        var formatCompact: [Number]
        var formatReading: [Reading]
        var pluralize: [Plural]
        var relative: [Relative]
        var max3: [LocaleNumber]
        struct Number: Decodable { var x: String?; var s: String }
        struct Reading: Decodable { var x: String?; var unit: String; var dash: String?; var s: String }
        struct Plural: Decodable { var n: Int; var one: String; var many: String?; var s: String }
        struct Relative: Decodable { var iso: String?; var now: Int; var s: String }
        struct LocaleNumber: Decodable { var l: String; var x: String; var s: String }
    }

    @Test func formatJSMatchesJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-format")
        let locale = Locale(identifier: fixture.locale)
        var rows = Mismatches()
        for row in fixture.formatNum {
            let x = try row.x.map(JSCoreFixture.double)
            rows.checkText(JSFormat.formatNum(x, locale: locale), row.s, "formatNum(\(String(describing: x)))")
        }
        for row in fixture.formatCompact {
            let x = try row.x.map(JSCoreFixture.double)
            rows.checkText(JSFormat.formatCompact(x, locale: locale), row.s, "formatCompact(\(String(describing: x)))")
        }
        for row in fixture.formatReading {
            let x = try row.x.map(JSCoreFixture.double)
            let got = row.dash.map { JSFormat.formatReading(x, unit: row.unit, dash: $0, locale: locale) }
                ?? JSFormat.formatReading(x, unit: row.unit, locale: locale)
            rows.checkText(got, row.s, "formatReading(\(String(describing: x)), \(row.unit))")
        }
        for row in fixture.pluralize {
            rows.checkText(JSFormat.pluralize(row.n, row.one, row.many), row.s, "pluralize(\(row.n), \(row.one))")
        }
        for row in fixture.relative {
            let got = JSFormat.relativeTime(row.iso, now: JSCoreFixture.date(ms: row.now), locale: locale, cal: london)
            rows.checkText(got, row.s, "relativeTime(\(row.iso ?? "null"))")
        }
        rows.report("JSFormat")
    }

    @Test func toLocaleStringMatchesJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-format")
        var rows = Mismatches()
        var locales: Set<String> = []
        for row in fixture.max3 {
            locales.insert(row.l)
            let x = try JSCoreFixture.double(row.x)
            // format.js sends NaN to "0" before toLocaleString sees it.
            if x.isNaN { continue }
            rows.checkText(JSFormat.formatNum(x, locale: Locale(identifier: row.l)), row.s, "(\(x)).toLocaleString(\(row.l))")
        }
        #expect(locales == ["en_US", "en_GB", "de_DE", "fr_FR", "es_ES", "en_IN", "sv_SE"])
        rows.report("JSFormat.formatNum by locale")
    }

    /// format.js where it reads a zone and the clock, in the five zones of
    /// `js-small-dates-<zone>.json` (ios/Tools/trackerkit-data/small.mjs):
    /// `dayLabel` around today, `relativeTime` from a week on, `timeLabel`.
    @Test(arguments: JSSmallFixture.dateZones)
    func theZoneReadersMatchJS(_ name: String) throws {
        let (fixture, cal, zone) = try JSSmallDates.load(name)
        let loose = JSCoreFixture.loose
        var rows = Mismatches()
        var today = 0
        var yesterday = 0
        for row in fixture.dayLabel {
            let got = JSFormat.dayLabel(row.key, now: JSCoreFixture.date(ms: row.now), cal: cal, locale: enUS)
            if row.s == "Today" { today += 1 }
            if row.s == "Yesterday" { yesterday += 1 }
            rows.check(loose(got), loose(row.s), "dayLabel(\(row.key)) at \(row.now)", zoneDataDiffers: zone.differs(near: row.now))
        }
        #expect(today >= 5)
        #expect(yesterday >= 5)
        var dated = 0
        for row in fixture.relativeTime {
            let got = JSFormat.relativeTime(row.iso, now: JSCoreFixture.date(ms: row.now), locale: enUS, cal: cal)
            if row.s.contains(" ") { dated += 1 }
            rows.check(loose(got), loose(row.s), "relativeTime(\(row.iso)) at \(row.now)", zoneDataDiffers: zone.differs(near: row.now))
        }
        #expect(dated >= 20)
        for row in fixture.timeLabel {
            let near = JSDate.parse(row.iso, cal: cal).map(JSCoreFixture.ms)
            rows.check(loose(JSFormat.timeLabel(row.iso, locale: enUS, cal: cal)), loose(row.s), "timeLabel(\(row.iso ?? "null"))",
                       zoneDataDiffers: zone.differs(near: near))
        }
        #expect(fixture.timeLabel.count >= 20)
        // The London file holds days before 15 October 1582, which JS words in the Gregorian calendar.
        if name == "london" {
            #expect(fixture.dayLabel.filter { JSSmallDates.isBefore1582($0.key) && $0.s != "Invalid Date" }.count >= 12)
            #expect(fixture.relativeTime.filter { JSSmallDates.isBefore1582($0.iso) }.count >= 9)
        }
        rows.report("JSFormat in \(fixture.zone)", tz: fixture.tz)
    }

    @Test(arguments: JSCoreFixture.dateZones)
    func dateWordsMatchJS(_ name: String) throws {
        let (fixture, cal) = try JSDateFixture.load(name)
        let zone = fixture.zoneData(cal.timeZone)
        var rows = Mismatches()
        var locales: Set<String> = []
        for row in fixture.words {
            let template = try #require(DateTemplate(rawValue: row.template), "no template \(row.template)")
            let locale = row.l ?? "en_US"
            locales.insert(locale)
            let words = DateWords(locale: Locale(identifier: locale), cal: cal)
            rows.check(JSCoreFixture.loose(words.string(JSCoreFixture.date(ms: row.t), template)), JSCoreFixture.loose(row.s),
                       "\(row.template) of \(row.t) in \(locale)", zoneDataDiffers: zone.differs(near: row.t))
        }
        #expect(locales == ["en_US", "en_GB", "de_DE", "fr_FR", "es_ES", "ja_JP", "da_DK"])
        rows.report("DateWords in \(fixture.zone)", tz: fixture.tz)
    }
}
