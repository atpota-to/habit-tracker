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

    @Test func parseRefusesWhatOnlyV8sFallbackTakes() {
        // 01 §3.6: nil is a Swift choice for these; V8 reads each of them.
        for s in ["2026-02-30", "2026-02-29", "2026-04-31T10:00:00Z", "2026-10-20 12:00:00", "2026-10-20T12:00:00+0200",
                  "+002026-10-20", "2026-10", "2026", "2026-10-20Z", " 2026-10-20", "2026-10-20 "] {
            #expect(JSDate.parse(s, cal: london) == nil, "\(s)")
        }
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
        var rows = Mismatches()
        for row in fixture.parse {
            rows.check(JSDate.parse(row.s, cal: cal).map(JSCoreFixture.ms), row.t, "Date.parse(\"\(row.s)\")")
        }
        rows.report("JSDate.parse in \(fixture.zone)")
    }
}
