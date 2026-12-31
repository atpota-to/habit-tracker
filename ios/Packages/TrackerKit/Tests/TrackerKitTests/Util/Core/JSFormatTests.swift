// JSFormat and DateWords: `src/utils/format.js` (docs/ios/port/04-utils-core.md
// §2.0.2, §2.0.3, §3.2, vectors §5.12; 00-conventions §3.10). The rows marked
// Node were computed by Node 22 with TZ=Europe/London, LC_ALL set to the
// locale and `Date` fixed at NOW (2026-10-18T19:20:00Z, 20:20 BST, a Sunday).
//
// Date words come from DateFormatter, whose ICU differs from V8's in
// punctuation (U+202F or a space before PM; en-GB `Tuesday, 20 October 2026`
// or without the comma; 00 §6.4 pitfall 12): they are compared loosely.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct JSFormatTests {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let enUS = Locale(identifier: "en_US")
    static let enGB = Locale(identifier: "en_GB")
    static let now = JSEpoch.date(ms: 1_792_351_200_000) // 2026-10-18T19:20:00.000Z

    /// Spaces of any width count as one space, and commas are ignored.
    static func loose(_ s: String) -> String {
        let spaced = s.unicodeScalars.map { $0.properties.isWhitespace ? " " : String($0) }.joined()
        return spaced.replacingOccurrences(of: ",", with: "").split(separator: " ").joined(separator: " ")
    }

    // MARK: Numbers (04 §5.12)

    @Test func formatNumRows() {
        let rows: [(Double?, String)] = [
            (0, "0"), (1, "1"), (12, "12"), (1234.5678, "1,234.568"), (1250, "1,250"), (-3.14159, "-3.142"),
            (0.0004, "0"), (1e21, "1,000,000,000,000,000,000,000"), (.nan, "0"), (nil, "0"), (2.5, "2.5"),
            (100_000, "100,000"), (1.0005, "1.001"), (2.0015, "2.002"), (1.0004999, "1"), (0.0005, "0.001"),
            (-0.0005, "-0.001"), (-1.0005, "-1.001"), (1_234_567.891, "1,234,567.891"), (0.1 + 0.2, "0.3"),
            (1e-7, "0"), (-0.0, "-0"),
            // Node
            (-0.0004, "-0"), (999.9995, "1,000"), (.infinity, "∞"), (-.infinity, "-∞"),
        ]
        for (n, want) in rows {
            #expect(JSFormat.formatNum(n, locale: Self.enUS) == want, "formatNum(\(String(describing: n)))")
        }
    }

    @Test func formatNumGroupsByLocale() {
        #expect(JSFormat.formatNum(1234.5, locale: Locale(identifier: "de_DE")) == "1.234,5")
        #expect(JSFormat.formatNum(1234.5, locale: Locale(identifier: "fr_FR")) == "1\u{202F}234,5")
        // Node: Spanish, Polish and Portuguese group from five digits
        #expect(JSFormat.formatNum(1234.5, locale: Locale(identifier: "es_ES")) == "1234,5")
        #expect(JSFormat.formatNum(12345.5, locale: Locale(identifier: "es_ES")) == "12.345,5")
        #expect(JSFormat.formatNum(12345.5, locale: Locale(identifier: "pl_PL")) == "12\u{00A0}345,5")
        #expect(JSFormat.formatNum(1234.5, locale: Locale(identifier: "ar_EG")) == "١٬٢٣٤٫٥")
    }

    @Test func formatCompactRows() {
        let rows: [(Double?, String)] = [
            (1234.5678, "1.2k"), (1250, "1.3k"), (1e21, "1000000000000B"), (100_000, "100k"), (-3.14159, "-3.142"),
            // Node
            (999_950, "1000k"), (-1500, "-1.5k"), (2_300_000, "2.3M"),
            (12_000, "12k"), (nil, "0"), (.nan, "0"),
        ]
        for (n, want) in rows {
            #expect(JSFormat.formatCompact(n, locale: Self.enUS) == want, "formatCompact(\(String(describing: n)))")
        }
        // In the reader's signs on either side of 1,000.
        #expect(JSFormat.formatCompact(1250, locale: Locale(identifier: "de_DE")) == "1,3k")
        #expect(JSFormat.formatCompact(999.5, locale: Locale(identifier: "de_DE")) == "999,5")
    }

    @Test func formatReadingAndPluralize() {
        #expect(JSFormat.formatReading(2000, unit: "ml", locale: Self.enUS) == "2,000 ml")
        #expect(JSFormat.formatReading(nil, unit: "ml", locale: Self.enUS) == "—") // JS '' reads as no value
        #expect(JSFormat.formatReading(nil, unit: "", dash: "", locale: Self.enUS) == "")
        #expect(JSFormat.formatReading(.nan, unit: "ml", locale: Self.enUS) == "—")
        #expect(JSFormat.formatReading(1250.5, unit: "", locale: Self.enUS) == "1,250.5")
        #expect(JSFormat.pluralize(3, "chart") == "3 charts")
        #expect(JSFormat.pluralize(1, "chart") == "1 chart")
        #expect(JSFormat.pluralize(0, "person", "people") == "0 people")
        #expect(JSFormat.pluralize(-1, "run") == "-1 runs")
        #expect(JSFormat.pluralize(2, "box", "") == "2 boxs") // `many || …`: an empty plural falls back
    }

    // MARK: namesWords (P8.4; 04 §5.12, check-spaces.mjs)

    @Test func namesWordsRows() {
        let rows: [([String?], String)] = [
            ([], ""), (["A"], "A"), (["A", "B"], "A and B"), (["A", "B", "C"], "A, B and C"),
            (["A", "B", "C", "D"], "A, B, C and 1 more"), (["A", "B", "C", "D", "E"], "A, B, C and 2 more"),
            ([" A ", "", nil, "B"], "A and B"),
            // Node: JS trim drops U+00A0 and U+FEFF, not U+0085
            (["\u{00A0}x\u{00A0}", "\u{FEFF}"], "x"), (["Heart rate", " Power "], "Heart rate and Power"),
        ]
        for (names, want) in rows {
            #expect(JSFormat.namesWords(names) == want, "\(names)")
        }
    }

    // MARK: Relative and clock words (Node)

    static let relativeRows: [(String?, String, String)] = [
        ("2026-10-18T19:19:30.000Z", "now", "now"), ("2026-10-18T19:19:15Z", "0m", "0m"),
        ("2026-10-18T19:20:30Z", "now", "now"), ("2026-10-18T18:21:00Z", "59m", "59m"),
        ("2026-10-18T18:20:00Z", "1h", "1h"), ("2026-10-17T19:20:01Z", "23h", "23h"),
        ("2026-10-17T19:20:00Z", "1d", "1d"), ("2026-10-11T19:20:01Z", "6d", "6d"),
        ("2026-10-11T19:20:00Z", "Oct 11", "11 Oct"), ("2025-12-25", "Dec 25", "25 Dec"),
        ("2026-10-18T20:00:00", "20m", "20m"), ("nope", "Invalid Date", "Invalid Date"), ("", "", ""), (nil, "", ""),
    ]

    @Test func relativeTimeRows() {
        for (iso, us, gb) in Self.relativeRows {
            #expect(JSFormat.relativeTime(iso, now: Self.now, locale: Self.enUS, cal: Self.london) == us, "\(String(describing: iso))")
            #expect(JSFormat.relativeTime(iso, now: Self.now, locale: Self.enGB, cal: Self.london) == gb, "\(String(describing: iso))")
        }
    }

    static let timeRows: [(String?, String, String)] = [
        ("2026-10-18T19:20:00Z", "8:20 PM", "20:20"), ("2026-10-18T07:05:00Z", "8:05 AM", "8:05"),
        ("2026-03-29T01:30:00Z", "2:30 AM", "2:30"), ("2026-10-18", "1:00 AM", "1:00"),
        ("nope", "Invalid Date", "Invalid Date"), ("", "", ""), (nil, "", ""),
    ]

    @Test func timeLabelRows() {
        for (iso, us, gb) in Self.timeRows {
            #expect(Self.loose(JSFormat.timeLabel(iso, locale: Self.enUS, cal: Self.london)) == Self.loose(us), "\(String(describing: iso))")
            #expect(JSFormat.timeLabel(iso, locale: Self.enGB, cal: Self.london) == gb, "\(String(describing: iso))")
        }
    }

    static let dayRows: [(String, String, String)] = [
        ("2026-10-18", "Today", "Today"), ("2026-10-17", "Yesterday", "Yesterday"),
        ("2026-10-16", "Fri, Oct 16", "Fri 16 Oct"), ("2026-10-19", "Mon, Oct 19", "Mon 19 Oct"),
        ("2026-02-30", "Mon, Mar 2", "Mon 2 Mar"), ("2025-12-31", "Wed, Dec 31", "Wed 31 Dec"),
        ("x", "Invalid Date", "Invalid Date"),
    ]

    @Test func dayLabelRows() {
        for (key, us, gb) in Self.dayRows {
            #expect(Self.loose(JSFormat.dayLabel(key, now: Self.now, cal: Self.london, locale: Self.enUS)) == Self.loose(us), "\(key)")
            #expect(Self.loose(JSFormat.dayLabel(key, now: Self.now, cal: Self.london, locale: Self.enGB)) == Self.loose(gb), "\(key)")
        }
        let late = JSEpoch.date(ms: 1_792_366_200_000) // 2026-10-18T23:30Z, 00:30 BST on the 19th
        #expect(JSFormat.dayLabel("2026-10-19", now: late, cal: Self.london, locale: Self.enUS) == "Today")
        #expect(JSFormat.dayLabel("2026-10-18", now: late, cal: Self.london, locale: Self.enUS) == "Yesterday")
    }

    // MARK: DateWords (04 §2.0.3)

    @Test func dateWordsTemplates() {
        let date = Self.london.make(2026, 9, 20, 20, 20) // Tuesday 20 October 2026, 20:20 BST
        let us = DateWords(locale: Self.enUS, cal: Self.london)
        let gb = DateWords(locale: Self.enGB, cal: Self.london)
        let rows: [(DateTemplate, String, String)] = [
            (.weekdayLong, "Tuesday", "Tuesday"),
            (.weekdayDayMonth, "Tuesday, October 20", "Tuesday 20 October"),
            (.weekdayDayMonthYear, "Tuesday, October 20, 2026", "Tuesday 20 October 2026"),
            (.dayMonthLong, "October 20", "20 October"),
            (.dayMonthLongYear, "October 20, 2026", "20 October 2026"),
            (.monthLong, "October", "October"),
            (.monthLongYear, "October 2026", "October 2026"),
            (.monthDayShort, "Oct 20", "20 Oct"),
            (.monthDayYearShort, "Oct 20, 2026", "20 Oct 2026"),
            (.dayMonthShort, "Oct 20", "20 Oct"),
            (.monthYear2, "Oct 26", "Oct 26"),
            (.weekdayMonthDayShort, "Tue, Oct 20", "Tue 20 Oct"),
            (.weekdayMonthDayYearShort, "Tue, Oct 20, 2026", "Tue 20 Oct 2026"),
            (.hourMinute, "8:20 PM", "20:20"),
        ]
        for (template, usWords, gbWords) in rows {
            #expect(Self.loose(us.string(date, template)) == Self.loose(usWords), "\(template) en_US")
            #expect(Self.loose(gb.string(date, template)) == Self.loose(gbWords), "\(template) en_GB")
        }
        #expect(DateTemplate.allCases.count == 14)
        #expect(us.timeZone.identifier == "Europe/London")
    }

    @Test func dateWordsReadTheirZone() {
        let date = Self.london.make(2026, 9, 20, 20, 20) // 19:20Z
        let tokyo = JSCalendar(timeZone: TimeZone(identifier: "Asia/Tokyo")!)
        #expect(DateWords(locale: Self.enGB, cal: tokyo).string(date, .weekdayMonthDayShort) == "Wed 21 Oct")
        #expect(DateWords(locale: Self.enGB, cal: tokyo).string(date, .hourMinute) == "4:20")
    }

    /// JS dates are Gregorian all the way back; ICU's turn Julian before
    /// 15 October 1582 unless told not to (Node 22).
    @Test func dateWordsAreGregorianBefore1582() throws {
        let utc = JSCalendar(timeZone: .gmt)
        let words = DateWords(locale: Self.enUS, cal: utc)
        let rows = [
            ("1582-10-15T12:00:00Z", "Oct 15, 1582"), ("1582-10-14T12:00:00Z", "Oct 14, 1582"),
            ("1500-02-28T12:00:00Z", "Feb 28, 1500"), ("0050-06-15T12:00:00Z", "Jun 15, 50"),
            ("-000100-03-01T12:00:00Z", "Mar 1, 101"), ("-271821-04-21T12:00:00Z", "Apr 21, 271822"),
        ]
        for (iso, want) in rows {
            #expect(words.string(try #require(JSDate.parse(iso, cal: utc)), .monthDayYearShort) == want, "\(iso)")
        }
        // A Buddhist year turns Julian in V8 too: 28 September 1582.
        let thai = DateWords(locale: Locale(identifier: "th_TH"), cal: utc)
        #expect(thai.string(try #require(JSDate.parse("1582-09-28T12:00:00Z", cal: utc)), .monthDayYearShort) == "18 ก.ย. 2125")
    }

    /// Zones under names tzdata keeps only as links to their new ones, which
    /// Linux's `DateFormatter` traps on where the system has no file for them
    /// (Node 22, each as `timeZone`).
    @Test(arguments: [
        ("America/Godthab", "Oct 18, 2026", "6:20 PM"), ("Asia/Calcutta", "Oct 19, 2026", "12:50 AM"),
        ("US/Pacific", "Oct 18, 2026", "12:20 PM"), ("Asia/Saigon", "Oct 19, 2026", "2:20 AM"),
    ])
    func dateWordsUnderAnOldZoneName(_ zone: String, _ day: String, _ time: String) throws {
        let cal = JSCalendar(timeZone: try #require(TimeZone(identifier: zone)))
        let words = DateWords(locale: Self.enUS, cal: cal)
        #expect(words.string(Self.now, .monthDayYearShort) == day)
        #expect(Self.loose(words.string(Self.now, .hourMinute)) == time)
    }

    /// JS prints in the calendar of the locale `navigator.language` names,
    /// which never carries the iOS Calendar setting (Node 22: th-TH
    /// `ตุลาคม 2569`, `en-US` `October 2026`).
    @Test func dateWordsUseTheCalendarABrowserWould() {
        let date = Self.london.make(2026, 9, 20, 20, 20)
        for id in ["en_US@calendar=japanese", "en-US-u-ca-buddhist", "ja_JP@calendar=japanese"] {
            let words = DateWords(locale: Locale(identifier: id), cal: Self.london).string(date, .monthLongYear)
            #expect(words.contains("2026"), "\(id): \(words)")
        }
        let thai = DateWords(locale: Locale(identifier: "th_TH"), cal: Self.london).string(date, .monthLongYear)
        #expect(thai.contains("2569"), "th_TH: \(thai)")
        #expect(DateWords.webLocale(Locale(identifier: "ar_EG@numbers=latn;calendar=islamic")).identifier == "ar_EG@numbers=latn")
        #expect(DateWords.webLocale(Locale(identifier: "en_US@calendar=japanese")).identifier == "en_US")
        // Darwin spells the numbering system `Latn`; BCP 47 ignores case.
        let subtagged = DateWords.webLocale(Locale(identifier: "ja-JP-u-ca-japanese-nu-latn-x-foo")).identifier
        #expect(subtagged.lowercased() == "ja-jp-u-nu-latn-x-foo")
        #expect(DateWords.webLocale(Locale(identifier: "en-US-u-ca-buddhist")).identifier == "en-US")
        #expect(DateWords.webLocale(Self.enGB).identifier == "en_GB")
    }

    /// The words and number symbols are a function of the locale's identifier,
    /// as the web's `navigator.language` is: on Darwin `Locale.current` carries
    /// user preferences (a 24-hour override, custom separators) its identifier
    /// doesn't show, and whichever `Locale` value filled a cache first used to
    /// win. Each cached answer must equal an uncached build from the identifier
    /// alone. (Linux has no user preferences, so only a Mac with such a setting
    /// can tell the two apart; the builders now take an identifier, not a
    /// `Locale`, so they cannot read one.)
    @Test func dateWordsReadTheLocaleIdentifierAlone() {
        let date = Self.london.make(2026, 9, 20, 20, 5)
        let wall = JSCalendar(timeZone: .gmt).make(2026, 9, 20, 20, 5) // a formatter reads the wall time as GMT
        for current in [Locale.current, Locale.autoupdatingCurrent, Self.enGB, Locale(identifier: "de_DE")] {
            let id = DateWords.webLocaleIdentifier(current.identifier)
            for template in DateTemplate.allCases {
                let cached = DateWords(locale: current, cal: Self.london).string(date, template)
                let fresh = DateWords.makeFormatter(identifier: id, template: template).string(from: wall)
                #expect(cached == fresh, "\(current.identifier) \(template)")
            }
            #expect(NumberSymbols.of(current) == NumberSymbols.make(identifier: current.identifier), "\(current.identifier)")
        }
    }

    /// `orWords` of `Profile.jsx` and `Challenge.jsx`, run in Node.
    @Test func orWords() {
        #expect(JSFormat.orWords(["report", "block", "invite to a challenge", "open on Bluesky"])
            == "report, block, invite to a challenge or open on Bluesky")
        #expect(JSFormat.orWords(["block", "invite to a challenge", "open on Bluesky"])
            == "block, invite to a challenge or open on Bluesky")
        #expect(JSFormat.orWords(["unblock", "open on Bluesky"]) == "unblock or open on Bluesky")
        #expect(JSFormat.orWords(["open on Bluesky"]) == "open on Bluesky")
        #expect(JSFormat.orWords([]).isEmpty)
    }

    /// `formatToParts` (Node 22, `{ day: 'numeric', month: 'long' }`, 20 November 2026).
    @Test func dateWordsInTheirParts() {
        let date = Self.london.make(2026, 10, 20, 12)
        func parts(_ id: String, _ template: DateTemplate = .dayMonthLong) -> [DatePart] {
            DateWords(locale: Locale(identifier: id), cal: Self.london).parts(date, template)
        }
        func day(_ v: String) -> DatePart { DatePart(kind: .day, value: v) }
        func month(_ v: String) -> DatePart { DatePart(kind: .month, value: v) }
        func text(_ v: String) -> DatePart { DatePart(kind: .literal, value: v) }
        #expect(parts("en_GB") == [day("20"), text(" "), month("November")])
        #expect(parts("en_US") == [month("November"), text(" "), day("20")])
        #expect(parts("es_ES") == [day("20"), text(" de "), month("noviembre")])
        #expect(parts("ja_JP") == [month("11"), text("月"), day("20"), text("日")])
        #expect(parts("en_GB", .monthLong) == [month("November")])
        // Joined, the parts are the words.
        for id in ["en_GB", "en_US", "es_ES", "ja_JP", "de_DE", "fa_IR", "th_TH", "ko_KR", "hu_HU"] {
            let words = DateWords(locale: Locale(identifier: id), cal: Self.london)
            for template in DateTemplate.allCases {
                #expect(words.parts(date, template).map(\.value).joined() == words.string(date, template), "\(id) \(template)")
            }
        }
    }

    @Test func patternPieces() {
        func pieces(_ pattern: String) -> [String] { DateWords.pieces(pattern).map { ($0.field.map(String.init) ?? "-") + ":" + $0.text } }
        #expect(pieces("d MMMM") == ["d:d", "-: ", "M:MMMM"])
        #expect(pieces("d 'de' MMMM") == ["d:d", "-: de ", "M:MMMM"])
        #expect(pieces("M月d日") == ["M:M", "-:月", "d:d", "-:日"])
        #expect(pieces("MMMM d 'd'.") == ["M:MMMM", "-: ", "d:d", "-: d."])
        #expect(pieces("h 'o''clock' a") == ["h:h", "-: o'clock ", "a:a"])
        #expect(pieces("EEEE, d MMMM") == ["E:EEEE", "-:, ", "d:d", "-: ", "M:MMMM"])
        #expect(pieces("") == [])
    }

    @Test func numericHourKeepsOneLetter() {
        #expect(DateWords.numericHour("HH:mm") == "H:mm")
        #expect(DateWords.numericHour("hh:mm a") == "h:mm a")
        #expect(DateWords.numericHour("H:mm 'HH'") == "H:mm 'HH'")
        #expect(DateWords.numericHour("H.mm") == "H.mm")
    }
}
