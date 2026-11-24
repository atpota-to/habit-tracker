import Foundation
import Testing
import TrackerKit

/// 01 §6.6 (was `LocalDayTests`), then every `parts` and `parse` row of the
/// seven `js-core-date-<zone>.json` fixtures.
@Suite struct JSDateTests {
    let london = JSCoreFixture.london

    private func cal(_ zone: String) throws -> JSCalendar {
        JSCalendar(timeZone: try #require(TimeZone(identifier: zone)))
    }

    @Test func localDayAcrossZones() throws {
        // instant (ms since 1970), then the day in Los Angeles, London, Tokyo, Kiritimati and Lord Howe.
        let rows: [(Int, [String])] = [
            (1_792_539_000_000, ["2026-10-20", "2026-10-21", "2026-10-21", "2026-10-21", "2026-10-21"]),   // 2026-10-20T23:30:00.000Z
            (1_774_744_200_000, ["2026-03-28", "2026-03-29", "2026-03-29", "2026-03-29", "2026-03-29"]),   // 2026-03-29T00:30:00.000Z
            (1_792_889_999_999, ["2026-10-24", "2026-10-25", "2026-10-25", "2026-10-25", "2026-10-25"]),   // 2026-10-25T00:59:59.999Z
            (1_767_225_600_000, ["2025-12-31", "2026-01-01", "2026-01-01", "2026-01-01", "2026-01-01"]),   // 2026-01-01T00:00:00.000Z
        ]
        let zones = ["America/Los_Angeles", "Europe/London", "Asia/Tokyo", "Pacific/Kiritimati", "Australia/Lord_Howe"]
        for (ms, days) in rows {
            for (zone, day) in zip(zones, days) {
                #expect(LocalDay.string(from: JSCoreFixture.date(ms: ms), cal: try cal(zone)) == day, "\(ms) in \(zone)")
            }
        }
    }

    @Test func localDayOfLocalTimes() {
        #expect(LocalDay.string(from: london.make(2026, 0, 5), cal: london) == "2026-01-05")
        #expect(LocalDay.string(from: london.make(2026, 11, 31, 23, 59, 59), cal: london) == "2026-12-31")
        #expect(LocalDay.string(from: london.make(999, 0, 1), cal: london) == "999-01-01")   // unpadded
    }

    @Test func localDayIsValid() {
        #expect(LocalDay.isValid("2026-10-20"))
        #expect(LocalDay.isValid("2026-13-45"))                 // the shape, not the calendar
        #expect(!LocalDay.isValid("٢٠٢٦-١٠-٢٠"))                 // a JS \d is an ASCII digit
        #expect(!LocalDay.isValid("2026-1-05"))
        #expect(!LocalDay.isValid("2026-10-20\n"))
        #expect(!LocalDay.isValid(" 2026-10-20"))
        #expect(!LocalDay.isValid("2026/10/20"))
        #expect(!LocalDay.isValid("2026-10-20T00:00:00.000Z"))
        #expect(!LocalDay.isValid(""))
    }

    @Test func isoTimeVectors() {
        #expect(ISOTime.string(Date(timeIntervalSince1970: 1_792_497_600.0)) == "2026-10-20T12:00:00.000Z")
        #expect(ISOTime.string(Date(timeIntervalSince1970: 1_792_497_600.9999)) == "2026-10-20T12:00:00.999Z")   // never rounded up
        #expect(ISOTime.string(Date(timeIntervalSince1970: 0)) == "1970-01-01T00:00:00.000Z")
        // Years outside 0...9999, as toISOString writes them.
        #expect(ISOTime.string(JSCoreFixture.date(ms: 253_402_300_800_000)) == "+010000-01-01T00:00:00.000Z")
        #expect(ISOTime.string(JSCoreFixture.date(ms: -62_198_755_200_001)) == "-000002-12-31T23:59:59.999Z")
    }

    @Test func isoTimeOfADateMadeFromWholeMilliseconds() {
        // A Date stores seconds as a Double from 2001: one made from whole
        // milliseconds comes back a hair under or over. It still reads as
        // that millisecond, at every millisecond of a second.
        for ms in 0..<1000 {
            let date = JSCoreFixture.date(ms: 1_792_497_600_000 + ms)
            let want = "2026-10-20T12:00:00." + String(ms + 1000).dropFirst() + "Z"
            #expect(ISOTime.string(date) == want)
        }
    }

    @Test func parseVectors() {
        func parsed(_ s: String?) -> String? { JSDate.parse(s, cal: london).map(ISOTime.string) }
        #expect(parsed("2026-10-20") == "2026-10-20T00:00:00.000Z")                       // a bare date is UTC
        #expect(parsed("2026-10-20T00:00:00") == "2026-10-19T23:00:00.000Z")              // no offset is local (BST)
        #expect(parsed("2026-10-20T12:00:00.123456Z") == "2026-10-20T12:00:00.123Z")
        #expect(parsed("2026-10-20T12:00:00+02:00") == "2026-10-20T10:00:00.000Z")
        #expect(parsed("2026-10-20T12:00Z") == "2026-10-20T12:00:00.000Z")
        #expect(parsed("2026-10-20T12:00:00.5Z") == "2026-10-20T12:00:00.500Z")
        #expect(parsed("2026-10-20T12:00:00z") == "2026-10-20T12:00:00.000Z")
        #expect(parsed("nope") == nil)
        #expect(parsed(nil) == nil)
        #expect(parsed("") == nil)
    }

    @Test func parseReadsOtherAppsTimestamps() {
        // connection.js#recordLocalDate hands Date.parse the date field of
        // any record in the user's repo. Two forms other writers use, as V8
        // reads them (TZ=Europe/London): an offset with no colon (strftime's
        // %z) and a space where the T is (Python, Postgres).
        func parsed(_ s: String) -> String? { JSDate.parse(s, cal: london).map(ISOTime.string) }
        #expect(parsed("2024-05-01T10:00:00+0000") == "2024-05-01T10:00:00.000Z")
        #expect(parsed("2024-05-01T10:00:00.123+0200") == "2024-05-01T08:00:00.123Z")
        #expect(parsed("2024-05-01T10:00-0330") == "2024-05-01T13:30:00.000Z")
        #expect(parsed("2024-05-01 10:00:00") == "2024-05-01T09:00:00.000Z")              // no offset is local (BST)
        #expect(parsed("2024-05-01 10:00") == "2024-05-01T09:00:00.000Z")
        #expect(parsed("2024-05-01 10:00:00Z") == "2024-05-01T10:00:00.000Z")
        #expect(parsed("2024-05-01 10:00:00.123456+00") == "2024-05-01T10:00:00.123Z")
        #expect(parsed("2024-05-01 10:00:00.123456+00:00") == "2024-05-01T10:00:00.123Z")
        #expect(parsed("2024-05-01 10:00:00+0200") == "2024-05-01T08:00:00.000Z")
        #expect(parsed("2024-05-01 10:00:00-08") == "2024-05-01T18:00:00.000Z")
        // The hours alone are an offset only after a space, and a colon-less one has four digits.
        #expect(parsed("2024-05-01T10:00:00+02") == nil)
        #expect(parsed("2024-05-01T10:00:00+020") == nil)
        #expect(parsed("2024-05-01T10:00:00+2400") == nil)
        #expect(parsed("2024-05-01T10:00:00+0060") == nil)
    }

    @Test func midnightAs24TakesNoFraction() {
        // After a T, V8 refuses 24:00:00 with any fraction digit that is not
        // 0, however far along: the first three alone do not decide.
        func parsed(_ s: String) -> String? { JSDate.parse(s, cal: london).map(ISOTime.string) }
        #expect(parsed("2026-10-20T24:00:00Z") == "2026-10-21T00:00:00.000Z")
        #expect(parsed("2026-10-20T24:00:00.000Z") == "2026-10-21T00:00:00.000Z")
        #expect(parsed("2026-10-20T24:00:00.0000000Z") == "2026-10-21T00:00:00.000Z")
        #expect(parsed("2026-10-20T24:00:00.0001Z") == nil)
        #expect(parsed("2026-10-20T24:00:00.0009Z") == nil)
        #expect(parsed("2026-10-20T24:00:00.00000000001") == nil)
        #expect(parsed("2026-10-20T24:00:00.001Z") == nil)
        // After a space V8 looks at the milliseconds only.
        #expect(parsed("2026-10-20 24:00:00.0001") == "2026-10-20T23:00:00.000Z")          // 21 October, 00:00 BST
        #expect(parsed("2026-10-20 24:00:00.001") == nil)
    }

    @Test func parseRefusesWhatOnlyV8sFallbackTakes() {
        // 01 §3.6: nil is a Swift choice for these; V8 reads each of them.
        for s in ["2026-02-30", "2026-02-29", "2026-04-31T10:00:00Z", "+002026-10-20", "2026-10", "2026", "2026-10-20Z",
                  " 2026-10-20", "2026-10-20 ",
                  // around the form with a space
                  "2026-02-30 12:00:00", "2026-10-20  12:00:00", "2026-10-20\t12:00:00", "2026-10-20 12:00:00 ",
                  "2026-10-20 12:00:00 +0200", "2026-10-20 12:00:00 Z", "2026-10-20 1:00", "2026-10-20 12:0", "2026-10-20 12:00:0",
                  "2026-10-20 12:00:00+24:00", "2026-10-20 12:00:00+99", "2026-10-20 12:00:00+2", "2026-10-20 12:00:00+020",
                  "2026-10-20 12:00:00+02:0", "2026-10-20 12:00:00+1260", "2026-10-20 12:",
                  // a year below 100 before a space: V8 reads 0010-10-16 as 10 October 2016
                  "0010-10-16 17:00:00", "0050-05-01 10:00:00", "0099-12-31 23:59:59"] {
            #expect(JSDate.parse(s, cal: london) == nil, "\(s)")
        }
        // The same years after a T are taken as written.
        #expect(JSDate.parse("0050-05-01T10:00:00Z", cal: london).map(ISOTime.string) == "0050-05-01T10:00:00.000Z")
    }

    /// `JSDate.newDate`, the one `new Date(x)` of a record's value (Project's
    /// span, Challenge's bounds and dates); each answer is Node 22's
    /// `new Date(x).getTime()` with TZ=Europe/London.
    @Test func newDateOfARecordsValue() {
        // Whole milliseconds, as `Date` holds them (a `Date` counts from 2001, so its ms since 1970 carry rounding).
        func ms(_ x: JSONValue?) -> Int? { JSDate.newDate(x, cal: london).map(JSCoreFixture.ms) }
        #expect(ms(.null) == 0)
        #expect(ms(.bool(true)) == 1)
        #expect(ms(.bool(false)) == 0)
        #expect(ms(.double(1.9)) == 1)
        #expect(ms(.double(-1.9)) == -1, "TimeClip cuts toward zero")
        #expect(ms(.double(-0.5)) == 0)
        #expect(ms(.int(8_640_000_000_000_000)) == 8_640_000_000_000_000)
        #expect(ms(.int(-8_640_000_000_000_000)) == -8_640_000_000_000_000)
        #expect(ms(.int(8_640_000_000_000_001)) == nil, "past TimeClip")
        #expect(ms(.double(.infinity)) == nil)
        #expect(ms(.double(.nan)) == nil)
        #expect(ms(.string("2026-10-01")) == 1_790_812_800_000, "a date alone is midnight UTC")
        #expect(ms(.string("2026-10-01T12:00")) == 1_790_852_400_000, "no offset is local time")
        #expect(ms(.array([.string("2026-10-01")])) == 1_790_812_800_000, "a list through its text")
        #expect(ms(.array([.string("2026-10-01T09:30:00Z")])) == 1_790_847_000_000)
        #expect(ms(.array([])) == nil)
        #expect(ms(.object([:])) == nil)
        #expect(ms(nil) == nil, "undefined")
        #expect(ms(.string("nope")) == nil)
        // As narrow as `parse` (01 §3.6): V8 reads "2026,10" as 1 October 2026 and rolls 30 February into March.
        #expect(ms(.array([.string("2026"), .string("10")])) == nil)
        #expect(ms(.string("2026-02-30")) == nil)
    }

    // MARK: The machine's time zone database

    @Test func aRowIsJudgedOnlyWhereTheMachineAndTheFixtureAgreeAboutTheZone() throws {
        // The fixtures hold Node's time zone database; the machine has its
        // own. Read London's fixture against Lisbon's rules, which differ in
        // known years: Lisbon was an hour ahead of London from 1992 to 1996
        // and kept summer time all year from 1968 to 1976. A row there is
        // put down to the data; a row in a year both agree on is not.
        let (fixture, _) = try JSDateFixture.load("london")
        #expect(fixture.tz.count >= 5)                                    // "2026e"
        #expect(fixture.offsets.changes.count > 100)
        let lisbon = fixture.zoneData(try #require(TimeZone(identifier: "Europe/Lisbon")))
        #expect(!lisbon.disagreements.isEmpty)
        #expect(lisbon.differs(near: 740_000_000_000))                     // June 1993
        #expect(lisbon.differs(near: 100_000_000_000))                     // March 1973
        #expect(!lisbon.differs(near: 1_792_351_200_000))                  // October 2026: the same clocks
        #expect(!lisbon.differs(near: nil))
        #expect(!lisbon.differs(near: -1_000_000_000_000))                 // 1938: before the years the fixture lists

        var rows = Mismatches()
        rows.check(1, 2, "a row in 1993", zoneDataDiffers: lisbon.differs(near: 740_000_000_000))
        rows.check(1, 1, "a row that matches", zoneDataDiffers: true)
        #expect(rows.checked == 2)
        #expect(rows.otherZoneData.count == 1)
    }

    // MARK: Against JS

    @Test(arguments: JSCoreFixture.dateZones)
    func toISOStringMatchesJS(_ name: String) throws {
        let (fixture, _) = try JSDateFixture.load(name)
        var rows = Mismatches()
        for row in fixture.parts {
            rows.check(ISOTime.string(JSCoreFixture.date(ms: row.t)), row.iso, "toISOString of \(row.t)")
        }
        rows.report("ISOTime in \(fixture.zone)")
    }

    @Test(arguments: JSCoreFixture.dateZones)
    func dateParseMatchesJS(_ name: String) throws {
        let (fixture, cal) = try JSDateFixture.load(name)
        let zone = fixture.zoneData(cal.timeZone)
        var rows = Mismatches()
        for row in fixture.parse {
            rows.check(JSDate.parse(row.s, cal: cal).map(JSCoreFixture.ms), row.t, "Date.parse(\"\(row.s)\")",
                       zoneDataDiffers: zone.differs(near: row.t))
        }
        rows.report("JSDate.parse in \(fixture.zone)", tz: fixture.tz)
    }
}
