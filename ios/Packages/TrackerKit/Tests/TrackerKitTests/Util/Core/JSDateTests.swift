// LocalDay, ISOTime and JSDate.parse (docs/ios/port/01-model.md §3.6, §4.13,
// vectors §6.6, there named LocalDayTests; 00-conventions §3.10, §4.6). The
// rows marked V8 were computed by Node 22 (`Date.parse`, London). The
// millisecond forms, the extended year (C-115) and `JSDate.Forms`
// (C-116) take 01 §4.13's tables, each checked with Node 22 at 2ac5180,
// `TZ=Europe/London`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct JSDateTests {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)

    func instant(_ iso: String) -> Date { JSDate.parse(iso, cal: Self.london)! }

    // MARK: LocalDay (01 §6.6)

    static let zones = ["America/Los_Angeles", "Europe/London", "Asia/Tokyo", "Pacific/Kiritimati", "Australia/Lord_Howe"]
    static let dayRows: [(String, [String])] = [
        ("2026-10-20T23:30:00.000Z", ["2026-10-20", "2026-10-21", "2026-10-21", "2026-10-21", "2026-10-21"]),
        ("2026-03-29T00:30:00.000Z", ["2026-03-28", "2026-03-29", "2026-03-29", "2026-03-29", "2026-03-29"]),
        ("2026-10-25T00:59:59.999Z", ["2026-10-24", "2026-10-25", "2026-10-25", "2026-10-25", "2026-10-25"]),
        ("2026-01-01T00:00:00.000Z", ["2025-12-31", "2026-01-01", "2026-01-01", "2026-01-01", "2026-01-01"]),
    ]

    @Test func localDayAcrossZones() {
        for (iso, days) in Self.dayRows {
            for (zone, want) in zip(Self.zones, days) {
                let cal = JSCalendar(timeZone: TimeZone(identifier: zone)!)
                #expect(LocalDay.string(from: instant(iso), cal: cal) == want, "\(iso) in \(zone)")
            }
        }
    }

    @Test func localDayOfLocalTimes() {
        let cal = Self.london
        #expect(LocalDay.string(from: cal.make(2026, 0, 5), cal: cal) == "2026-01-05")
        #expect(LocalDay.string(from: cal.make(2026, 11, 31, 23, 59, 59), cal: cal) == "2026-12-31")
        #expect(LocalDay.string(from: cal.make(999, 0, 1), cal: cal) == "999-01-01")
    }

    /// 01 §6.6's Gregorian guard: no helper reads `Calendar.current`; a
    /// Japanese or Buddhist process calendar cannot reach the arithmetic, and
    /// the calendar `JSCalendar` hands out is Gregorian.
    @Test func gregorianWhateverTheProcessCalendar() {
        let cal = Self.london
        #expect(cal.gregorian.identifier == .gregorian)
        var japanese = Calendar(identifier: .japanese)
        japanese.timeZone = cal.timeZone
        let date = cal.make(2026, 9, 20)
        #expect(japanese.component(.year, from: date) == 8) // Reiwa 8: what a non-Gregorian helper would print
        #expect(LocalDay.string(from: date, cal: cal) == "2026-10-20")
        #expect(cal.gregorian.component(.year, from: date) == 2026)
    }

    @Test(arguments: [("2026-10-20", true), ("2026-13-45", true), ("999-01-01", false), ("2026-1-01", false),
                      ("2026-10-20T00:00", false), ("\u{FF12}026-10-20", false), ("2026-10-2\u{0660}", false), ("", false)])
    func localDayShape(_ s: String, _ valid: Bool) {
        #expect(LocalDay.isValid(s) == valid)
    }

    // MARK: ISOTime (01 §6.6)

    @Test func isoTimeTruncatesToMilliseconds() {
        #expect(ISOTime.string(Date(timeIntervalSince1970: 1_792_497_600.0)) == "2026-10-20T12:00:00.000Z")
        #expect(ISOTime.string(Date(timeIntervalSince1970: 1_792_497_600.9999)) == "2026-10-20T12:00:00.999Z")
        #expect(ISOTime.string(Date(timeIntervalSince1970: 0)) == "1970-01-01T00:00:00.000Z")
    }

    /// V8: `new Date(t).toISOString()` outside years 0…9999.
    @Test func isoTimeExpandedYears() {
        #expect(ISOTime.string(JSEpoch.date(ms: -62_198_755_200_000)) == "-000001-01-01T00:00:00.000Z")
        #expect(ISOTime.string(JSEpoch.date(ms: 253_402_300_800_000)) == "+010000-01-01T00:00:00.000Z")
        #expect(ISOTime.string(JSEpoch.date(ms: -1)) == "1969-12-31T23:59:59.999Z")
    }

    /// 01 §4.13's `ISOTime.string(ms:)` rows (C-115): `new Date(ms).toISOString()`,
    /// nil where the JS throws a RangeError.
    static let isoMsRows: [(Double, String?)] = [
        (300_631_065_600_000, "+011496-08-14T05:20:00.000Z"),
        (-98_207_520_400_000, "-001143-12-04T21:13:20.000Z"),
        (-62_198_755_200_000, "-000001-01-01T00:00:00.000Z"),
        (253_402_300_800_000, "+010000-01-01T00:00:00.000Z"),
        (8.64e15, "+275760-09-13T00:00:00.000Z"),
        (-8.64e15, "-271821-04-20T00:00:00.000Z"),
        (8_640_000_000_000_001, nil),
        (-8_640_000_000_000_001, nil),
        (.nan, nil),
        (.infinity, nil),
        (-.infinity, nil),
        (1.9, "1970-01-01T00:00:00.001Z"),
        (-1.9, "1969-12-31T23:59:59.999Z"),
        (-0.0, "1970-01-01T00:00:00.000Z"),
        (-0.5, "1970-01-01T00:00:00.000Z"),
        (1_792_479_600_123, "2026-10-20T07:00:00.123Z"),
    ]

    @Test func isoTimeFromMilliseconds() {
        for (ms, want) in Self.isoMsRows {
            #expect(ISOTime.string(ms: ms) == want, "\(ms)")
        }
    }

    // MARK: JSDate.parse (01 §6.6, London)

    static let parseRows: [(String, String?)] = [
        ("2026-10-20", "2026-10-20T00:00:00.000Z"),
        ("2026-10-20T00:00:00", "2026-10-19T23:00:00.000Z"),
        ("2026-10-20T12:00:00.123456Z", "2026-10-20T12:00:00.123Z"),
        ("2026-10-20T12:00:00+02:00", "2026-10-20T10:00:00.000Z"),
        ("2026-10-20T12:00Z", "2026-10-20T12:00:00.000Z"),
        ("2026-10-20T12:00:00.5Z", "2026-10-20T12:00:00.500Z"),
        ("2026-10-20T12:00:00z", "2026-10-20T12:00:00.000Z"),
        ("nope", nil),
        ("2026-02-30", nil), // Swift choice: V8 rolls it to 2026-03-02
        // V8 parity past 01 §6.6
        ("2026-10-20t12:00:00Z", "2026-10-20T12:00:00.000Z"),
        ("2026-10-20T24:00:00", "2026-10-20T23:00:00.000Z"),
        ("2026-10-20T24:00:00.000Z", "2026-10-21T00:00:00.000Z"),
        ("2026-10-20T24:00:01Z", nil),
        ("2026-10-20T12:00:00.Z", nil),
        ("2026-10-20T12:00:00+24:00", nil),
        ("2026-10-20T12:00:00-23:59", "2026-10-21T11:59:00.000Z"),
        ("2026-03-29T01:30:00", "2026-03-29T01:30:00.000Z"), // in the spring gap
        ("2026-10-25T01:30:00", "2026-10-25T00:30:00.000Z"), // the earlier of the repeated hour
        ("999-01-01T00:00:00Z", nil),
        // V8's extended year (C-115)
        ("+002026-10-20", "2026-10-20T00:00:00.000Z"),
        ("+002026-10-20T07:00:00", "2026-10-20T06:00:00.000Z"),
        // Forms V8's legacy parser takes that no writer of this app makes (Swift choice: nil)
        ("2026-10-20T12:00:00+0200", nil),
        ("2026-10-20 12:00:00", nil), // `.gpx` reads it (C-116)
        ("2026-10", nil),
        ("Tue, 20 Oct 2026 07:00:00 GMT", nil), // `.gpx` reads it (C-116)
    ]

    @Test func parseMatchesTheSpecAndV8() {
        for (s, want) in Self.parseRows {
            #expect(JSDate.parse(s, cal: Self.london).map(ISOTime.string) == want, "\(s)")
        }
        #expect(JSDate.parse(nil, cal: Self.london) == nil)
        #expect(JSDate.parse("", cal: Self.london) == nil)
    }

    @Test func parseReadsLocalTimeInTheCalendarZone() {
        let tokyo = JSCalendar(timeZone: TimeZone(identifier: "Asia/Tokyo")!)
        #expect(JSDate.parse("2026-10-20T09:00:00", cal: tokyo).map(ISOTime.string) == "2026-10-20T00:00:00.000Z")
        #expect(JSDate.parse("2026-10-20", cal: tokyo).map(ISOTime.string) == "2026-10-20T00:00:00.000Z") // date-only is UTC
    }

    // MARK: JSDate.parseMs and the extended year (C-115, 01 §4.13)

    /// Read the same with either `forms` (01 §4.13's "either" rows).
    static let extendedRows: [(String, Double?)] = [
        ("+002026-10-20", 1_792_454_400_000),
        ("+002026-10-20T07:00:00", 1_792_476_000_000),
        ("+011496-08-14T05:20:00.000Z", 300_631_065_600_000),
        ("-001143-12-04T21:13:20.000Z", -98_207_520_400_000),
        ("-000001-01-01T00:00:00.000Z", -62_198_755_200_000),
        ("+010000-01-01T00:00:00.000Z", 253_402_300_800_000),
        ("+002026-10-20t07:00:00z", 1_792_479_600_000),
        ("+275760-09-13T00:00:00.000Z", 8.64e15),
        ("-271821-04-20T00:00:00.000Z", -8.64e15),
        ("+275760-09-13", 8.64e15),
        ("-271821-04-20", -8.64e15),
        ("+275760-09-12T24:00:00Z", 8.64e15),
        ("+275760-09-13T01:00:00+01:00", 8.64e15),
        ("+275760-09-13T00:00:00.001Z", nil),
        ("-271821-04-19T23:59:59.999Z", nil),
        ("-271821-04-19", nil),
        ("+275760-09-13T24:00:00Z", nil),
        ("-000000-01-01T00:00:00Z", nil),
        ("-000000-01-01", nil), // V8's legacy parser reads it as 2001-01-01; refused
        ("+2026-10-20T07:00:00Z", nil),
        ("+0002026-10-20T07:00:00Z", nil),
        ("+002026-02-30T07:00:00Z", nil), // V8 rolls it to March 2
        ("20/10/2026", nil),
        ("nope", nil),
    ]

    @Test func parseMsExtendedYears() {
        for (s, want) in Self.extendedRows {
            #expect(JSDate.parseMs(s, cal: Self.london) == want, "\(s)")
            #expect(JSDate.parseMs(s, cal: Self.london, forms: .gpx) == want, "\(s) .gpx")
        }
        #expect(JSDate.parseMs(nil, cal: Self.london) == nil)
    }

    /// `parse` is `parseMs` as a `Date`, and `parseMs` keeps the millisecond.
    @Test func parseMsKeepsTheMillisecond() throws {
        #expect(JSDate.parseMs("2026-10-20T07:00:00.123Z", cal: Self.london) == 1_792_479_600_123)
        let date = try #require(JSDate.parse("2026-10-20T07:00:00.123Z", cal: Self.london))
        #expect(JSEpoch.ms(date) == 1_792_479_600_123)
        #expect(JSDate.parse("+011496-08-14T05:20:00.000Z", cal: Self.london).map(ISOTime.string)
            == "+011496-08-14T05:20:00.000Z")
    }

    /// Whatever `ISOTime` prints reads back (C-115).
    @Test func isoTimeReadsBack() {
        let samples: [Double] = [0, -1, 1_792_479_600_123, -62_198_755_200_000, 253_402_300_800_000,
                                 300_631_065_600_000, -98_207_520_400_000, 8.64e15, -8.64e15,
                                 -62_167_219_200_001, 4_102_444_799_999]
        for ms in samples {
            let iso = ISOTime.string(ms: ms)
            #expect(iso.flatMap { JSDate.parseMs($0, cal: Self.london) } == ms, "\(ms) → \(iso ?? "nil")")
        }
    }

    // MARK: JSDate.Forms (C-116, 01 §4.13)

    static let gpxRows: [(String, String)] = [
        ("2026-10-20 07:00:00", "2026-10-20T06:00:00.000Z"),
        ("2026-10-20 07:00", "2026-10-20T06:00:00.000Z"),
        ("2026-10-20 07:00:00.123456", "2026-10-20T06:00:00.123Z"),
        ("2026-10-20 07:00:00.9999", "2026-10-20T06:00:00.999Z"),
        ("2026-10-20 07:00:00Z", "2026-10-20T07:00:00.000Z"),
        ("2026-10-20 07:00:00+02:00", "2026-10-20T05:00:00.000Z"),
        ("2026-10-20 24:00:00", "2026-10-20T23:00:00.000Z"),
        ("+002026-10-20 07:00:00", "2026-10-20T06:00:00.000Z"),
        ("-000001-10-20 07:00:00Z", "-000001-10-20T07:00:00.000Z"),
        ("0100-10-20 07:00:00Z", "0100-10-20T07:00:00.000Z"),
        ("Tue, 20 Oct 2026 07:00:00 GMT", "2026-10-20T07:00:00.000Z"),
        ("Mon, 20 Oct 2026 07:00:00 GMT", "2026-10-20T07:00:00.000Z"), // the weekday isn't checked
        ("tue, 20 oct 2026 07:00:00 gmt", "2026-10-20T07:00:00.000Z"),
        ("20 Oct 2026 07:00:00 GMT", "2026-10-20T07:00:00.000Z"),
        ("Tue, 20 Oct 2026 07:00 UTC", "2026-10-20T07:00:00.000Z"),
        ("Tue, 20 Oct 2026 07:00:00 z", "2026-10-20T07:00:00.000Z"),
        ("Tue, 20 Oct 2026 07:00:00 +0200", "2026-10-20T05:00:00.000Z"),
        ("Tue, 20 Oct 2026 07:00:00 -2359", "2026-10-21T06:59:00.000Z"),
        ("Tue, 5 Oct 2026 07:00:00 GMT", "2026-10-05T07:00:00.000Z"),
        ("Tue, 05 Oct 2026 07:00:00 GMT", "2026-10-05T07:00:00.000Z"),
        ("Tue, 20 Oct 2026 24:00 GMT", "2026-10-21T00:00:00.000Z"),
        ("Tue, 20 Oct 0100 07:00:00 GMT", "0100-10-20T07:00:00.000Z"),
    ]

    @Test func gpxFormsMatchV8() {
        for (s, want) in Self.gpxRows {
            #expect(JSDate.parseMs(s, cal: Self.london, forms: .gpx).flatMap { ISOTime.string(ms: $0) } == want, "\(s)")
            #expect(JSDate.parse(s, cal: Self.london) == nil, "\(s) is not a record form")
        }
        #expect(JSDate.parseMs("2026-10-20 07:00:00", cal: Self.london, forms: .gpx) == 1_792_476_000_000)
        #expect(JSDate.parseMs("Tue, 20 Oct 2026 07:00:00 GMT", cal: Self.london, forms: .gpx) == 1_792_479_600_000)
    }

    /// Refused with `.gpx` too: 01 §4.13's list of forms V8 reads (or NaN in
    /// V8 as well), and the space form's year 0…99, which V8 reads as
    /// 1950…2049 (`0049-10-20 07:00:00Z` is 2049-10-20T07:00:00.000Z there).
    static let gpxRefused = [
        "2026-10-20  07:00:00", "2026-10-20 7:00:00", "2026-10-20 07:00:00 GMT", "2026-10-20 07:00:00+0200",
        "2026-10-20 07:00:00+24:00", "2026-10-20 24:00:01", "2026-02-30 07:00:00", "2026-10-20 ",
        "0049-10-20 07:00:00Z", "0099-10-20 07:00:00", "0000-10-20 07:00:00Z", "+000000-10-20 07:00:00Z",
        "Tue, 20 Oct 2026 07:00:00", "Tue,20 Oct 2026 07:00:00 GMT", "Tue, 20 Oct 26 07:00:00 GMT",
        "Tue, 20 Oct 0026 07:00:00 GMT", "Tue, 20 Oct 0099 07:00:00 GMT", "Tue, 20 Oct 2026 07:00:00.5 GMT",
        "Tue, 20 Oct 2026 07:00:00 +2400", "Tue, 20 Oct 2026 07:00:00 +0260", "Tue, 31 Sep 2026 07:00:00 GMT",
        "Tue, 20 Oct 2026 24:00:01 GMT", "Tue 20 Oct 2026 07:00:00 GMT", "Tuesday, 20 Oct 2026 07:00:00 GMT",
        "Tue, 20 October 2026 07:00:00 GMT", "Tue, 20 Oct 2026 7:00:00 GMT", "Tue, 20 Oct 2026 07:00:00 EST",
        "Tue, 20 Oct 2026 07:00:00 GMT+0200", "Tue, 20 Oct 2026 07:00:00 +02:00", "20/10/2026", "nope",
    ]

    @Test func gpxRefusals() {
        for s in Self.gpxRefused {
            #expect(JSDate.parseMs(s, cal: Self.london, forms: .gpx) == nil, "\(s)")
        }
    }
}
