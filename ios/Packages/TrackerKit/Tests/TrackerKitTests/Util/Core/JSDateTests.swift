// LocalDay, ISOTime and JSDate.parse (docs/ios/port/01-model.md §3.6, §4.13,
// vectors §6.6, there named LocalDayTests; 00-conventions §3.10, §4.6). The
// rows marked V8 were computed by Node 22 (`Date.parse`, London).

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
        // Forms V8's legacy parser takes that no writer of this app makes (Swift choice: nil)
        ("2026-10-20T12:00:00+0200", nil),
        ("2026-10-20 12:00:00", nil),
        ("2026-10", nil),
        ("+002026-10-20", nil),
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
}
