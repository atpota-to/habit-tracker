import Foundation
import Testing
import TrackerKit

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
            (now, .hourMinute, "20:20", "8:20 PM"),
        ]
        for (date, template, british, american) in rows {
            #expect(words(date, template, enGB) == british, "\(template) en-GB")
            #expect(words(date, template, enUS) == american, "\(template) en-US")
        }
        #expect(DateTemplate.allCases.count == 10)
        // The zone is the calendar's: 20:20 in London is 12:20 in Los Angeles.
        let losAngeles = JSCalendar(timeZone: TimeZone(identifier: "America/Los_Angeles")!)
        #expect(JSCoreFixture.loose(DateWords(locale: enUS, cal: losAngeles).string(now, .hourMinute)) == "12:20 PM")
        #expect(DateWords(locale: enUS, cal: losAngeles).timeZone == losAngeles.timeZone)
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

    @Test(arguments: JSCoreFixture.dateZones)
    func dateWordsMatchJS(_ name: String) throws {
        let (fixture, cal) = try JSDateFixture.load(name)
        let words = DateWords(locale: enUS, cal: cal)
        var rows = Mismatches()
        for row in fixture.words {
            let template = try #require(DateTemplate(rawValue: row.template), "no template \(row.template)")
            rows.check(JSCoreFixture.loose(words.string(JSCoreFixture.date(ms: row.t), template)), JSCoreFixture.loose(row.s),
                       "\(row.template) of \(row.t)")
        }
        rows.report("DateWords in \(fixture.zone)")
    }
}
