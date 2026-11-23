import Foundation
import Testing
import TrackerKit

/// 04 §5.1 (and §2.0.1's table), then every `make`, `parts`, `arith` and
/// `parseLocal` row of the seven `js-core-date-<zone>.json` fixtures.
@Suite struct JSCalendarTests {
    let london = JSCoreFixture.london
    let santiago = JSCalendar(timeZone: TimeZone(identifier: "America/Santiago")!)

    @Test func makeVectors() {
        // new Date(y, m0, d, h, mi) → toISOString()
        #expect(ISOTime.string(london.make(2026, 2, 29, 1, 30)) == "2026-03-29T01:30:00.000Z")   // the spring gap
        #expect(london.parts(of: london.make(2026, 2, 29, 1, 30)).hour == 2)                    // reads 02:30
        #expect(ISOTime.string(london.make(2026, 2, 29, 0, 90)) == "2026-03-29T01:30:00.000Z")
        #expect(ISOTime.string(london.make(2026, 9, 25, 1, 30)) == "2026-10-25T00:30:00.000Z")   // the repeated hour: the earlier
        #expect(ISOTime.string(london.make(2026, 9, 25, 0, 0)) == "2026-10-24T23:00:00.000Z")
        #expect(ISOTime.string(london.make(2026, 9, 25, 2, 0)) == "2026-10-25T02:00:00.000Z")
        #expect(ISOTime.string(london.make(2026, 0, 32, 12)) == "2026-02-01T12:00:00.000Z")      // day overflow
        #expect(ISOTime.string(london.make(2026, 1, 30)) == "2026-03-02T00:00:00.000Z")          // 30 February rolls
        #expect(ISOTime.string(london.make(2026, 11, 31, 23, 60)) == "2027-01-01T00:00:00.000Z") // minute overflow
        // America/Santiago: midnight is skipped on 6 September 2026.
        #expect(ISOTime.string(santiago.make(2026, 8, 6)) == "2026-09-06T04:00:00.000Z")
        #expect(santiago.parts(of: santiago.make(2026, 8, 6)).hour == 1)
    }

    @Test func dayArithmeticVectors() {
        // x = new Date(2026, 2, 28, 1, 30); x.setDate(29): lands in the gap, 02:30 BST.
        #expect(ISOTime.string(london.addingDays(1, to: london.make(2026, 2, 28, 1, 30))) == "2026-03-29T01:30:00.000Z")
        #expect(ISOTime.string(london.addingDays(1, to: london.make(2026, 9, 24, 1, 30))) == "2026-10-25T00:30:00.000Z")
        #expect(ISOTime.string(london.startOfDay(london.make(2026, 9, 25, 12))) == "2026-10-24T23:00:00.000Z")
    }

    @Test func parseLocalVectors() {
        #expect(london.parseLocal(day: "2026-02-31").map(ISOTime.string) == "2026-03-03T00:00:00.000Z")
        for key in ["2026-13-01", "2026-01-32", "2026-01-00", "2026-00-10"] {
            #expect(london.parseLocal(day: key) == nil, "\(key)")
        }
        #expect(london.parseLocal(day: "2026-04-31").map(ISOTime.string) == "2026-04-30T23:00:00.000Z")   // 1 May 00:00 BST
        // 06 §2.0.3: a key at local noon.
        #expect(london.parseLocal(day: "2026-10-18", hour: 12).map(ISOTime.string) == "2026-10-18T11:00:00.000Z")
        #expect(london.parseLocal(day: "2026-10-18", hour: 20, minute: 20) == london.make(2026, 9, 18, 20, 20))
        // Only a day key, and only a time of day.
        for key in ["", "2026-1-5", "2026-10-18T", "20261018", "٢٠٢٦-١٠-٢٠", "2026-10-18 ", "+002026-10-18"] {
            #expect(london.parseLocal(day: key) == nil, "\(key)")
        }
        #expect(london.parseLocal(day: "2026-10-18", hour: 24, minute: 1) == nil)
        #expect(london.parseLocal(day: "2026-10-18", hour: 12, minute: 60) == nil)
        #expect(london.parseLocal(day: "2026-10-18", hour: -1) == nil)
        #expect(london.parseLocal(day: "2026-10-18", hour: 24) == london.make(2026, 9, 19))
    }

    @Test func partsAndKeys() {
        let now = london.make(2026, 9, 18, 20, 20)                                   // Sunday 18 October 2026, 20:20
        #expect(london.parts(of: now) == JSDateParts(year: 2026, month0: 9, day: 18, hour: 20, minute: 20, weekday0: 0))
        #expect(london.dayKey(now) == "2026-10-18")
        #expect(london.dayKey(london.make(999, 0, 1)) == "999-01-01")                 // the year is not padded
        #expect(ISOTime.string(london.startOfWeek(now)) == "2026-10-11T23:00:00.000Z")   // Monday 12 October, 00:00 BST
        #expect(london.startOfWeek(london.make(2026, 9, 19, 7, 30)) == london.make(2026, 9, 19))   // a Monday is its own
        #expect(london.addingMonths(1, to: london.make(2026, 0, 31, 9)) == london.make(2026, 2, 3, 9))   // 31 January + 1 month
        #expect(london.addingYears(1, to: london.make(2024, 1, 29)) == london.make(2025, 2, 1))
        #expect(london.addingDays(-1, to: london.make(2026, 2, 1, 8)) == london.make(2026, 1, 28, 8))
    }

    @Test func aStepOfAnySizeStopsAtTheLimit() {
        // n is often a number read from a record. JS adds it in floating
        // point and gives an Invalid Date past ±8.64e15 ms; here the result
        // stops at that limit, as make's does, and nothing overflows.
        let now = london.make(2026, 9, 18, 20, 20)
        let last = JSCoreFixture.date(ms: 8_640_000_000_000_000)
        let first = JSCoreFixture.date(ms: -8_640_000_000_000_000)
        #expect(london.addingDays(.max, to: now) == last)
        #expect(london.addingDays(.min, to: now) == first)
        #expect(london.addingMonths(.max, to: now) == last)
        #expect(london.addingMonths(.min, to: now) == first)
        #expect(london.addingYears(.max, to: now) == last)
        #expect(london.addingYears(.min, to: now) == first)
        #expect(london.addingDays(.max - 100, to: now) == last)
        #expect(london.addingDays(-9_223_372_036_854_775_800, to: now) == first)
        #expect(london.make(.max, .max, .max, .max, .max, .max, .max) == last)
        #expect(london.make(.min, .min, .min, .min, .min, .min, .min) == first)
        // An ordinary large step is still exact: 100,000 days from 18 October 2026 (Node's answers).
        #expect(london.dayKey(london.addingDays(100_000, to: now)) == "2300-08-03")
        #expect(london.dayKey(london.addingDays(-100_000, to: now)) == "1753-01-02")
    }

    @Test func aYearFrom0To99Is1900Based() {
        // new Date(99, 0, 1) is 1999; setFullYear and a parsed key take the year as written.
        #expect(london.make(99, 0, 1) == london.make(1999, 0, 1))
        #expect(london.make(0, 0, 1) == london.make(1900, 0, 1))
        #expect(london.parts(of: london.make(100, 0, 1)).year == 100)
        #expect(london.parseLocal(day: "0050-06-15").map { london.parts(of: $0).year } == 50)
        #expect(london.parts(of: london.addingYears(-1950, to: london.make(2000, 5, 15))).year == 50)
    }

    @Test func theCalendarIsGregorianWhateverTheDeviceUses() {
        // 01 §6.6's guard: a day key is a Gregorian day. A Buddhist or
        // Japanese calendar would name another year.
        let now = london.make(2026, 9, 18, 20, 20)
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = london.timeZone
        #expect(buddhist.component(.year, from: now) == 2569)
        #expect(london.dayKey(now) == "2026-10-18")
        #expect(london.gregorian.identifier == .gregorian)
        #expect(london.gregorian.timeZone == london.timeZone)
        #expect(london.gregorian.component(.day, from: now) == 18)
        #expect(JSCalendar(timeZone: london.timeZone) == london)
        #expect(JSCalendar.current.timeZone == TimeZone.current)
    }

    // MARK: Against JS

    @Test(arguments: JSCoreFixture.dateZones)
    func makeMatchesJS(_ name: String) throws {
        let (fixture, cal) = try JSDateFixture.load(name)
        let zone = fixture.zoneData(cal.timeZone)
        var rows = Mismatches()
        for row in fixture.make {
            let a = row.a + [Int](repeating: 0, count: 7 - row.a.count)
            // A missing day is 1 in JS; every row here has at least a year, a month and a day.
            let got = JSCoreFixture.ms(cal.make(a[0], a[1], a[2], a[3], a[4], a[5], a[6]))
            rows.check(got, try #require(row.t), "new Date(\(row.a))", zoneDataDiffers: zone.differs(near: row.t))
        }
        rows.report("make in \(fixture.zone)", tz: fixture.tz)
    }

    @Test(arguments: JSCoreFixture.dateZones)
    func partsMatchJS(_ name: String) throws {
        let (fixture, cal) = try JSDateFixture.load(name)
        let zone = fixture.zoneData(cal.timeZone)
        var rows = Mismatches()
        for row in fixture.parts {
            let date = JSCoreFixture.date(ms: row.t)
            let p = cal.parts(of: date)
            rows.check([p.year, p.month0, p.day, p.hour, p.minute, p.second, p.millisecond, p.weekday0], row.p, "getters of \(row.t)",
                       zoneDataDiffers: zone.differs(near: row.t))
            rows.check(cal.dayKey(date), row.key, "dayKey of \(row.t)", zoneDataDiffers: zone.differs(near: row.t))
            rows.check(LocalDay.string(from: date, cal: cal), row.key, "LocalDay of \(row.t)", zoneDataDiffers: zone.differs(near: row.t))
        }
        rows.report("parts in \(fixture.zone)", tz: fixture.tz)
    }

    @Test(arguments: JSCoreFixture.dateZones)
    func arithmeticMatchesJS(_ name: String) throws {
        let (fixture, cal) = try JSDateFixture.load(name)
        let zone = fixture.zoneData(cal.timeZone)
        var rows = Mismatches()
        for row in fixture.arith {
            let date = JSCoreFixture.date(ms: row.t)
            let got: Date
            switch row.op {
            case "days": got = cal.addingDays(row.n, to: date)
            case "months": got = cal.addingMonths(row.n, to: date)
            case "years": got = cal.addingYears(row.n, to: date)
            case "startOfDay": got = cal.startOfDay(date)
            case "startOfWeek": got = cal.startOfWeek(date)
            default:
                Issue.record("unknown op \(row.op)")
                continue
            }
            rows.check(JSCoreFixture.ms(got), try #require(row.r), "\(row.op) \(row.n) from \(row.t)",
                       zoneDataDiffers: zone.differs(near: row.t) || zone.differs(near: row.r))
        }
        rows.report("arithmetic in \(fixture.zone)", tz: fixture.tz)
    }

    @Test(arguments: JSCoreFixture.dateZones)
    func parseLocalMatchesJS(_ name: String) throws {
        let (fixture, cal) = try JSDateFixture.load(name)
        let zone = fixture.zoneData(cal.timeZone)
        var rows = Mismatches()
        for row in fixture.parseLocal {
            let got = cal.parseLocal(day: row.key, hour: row.h, minute: row.mi).map(JSCoreFixture.ms)
            rows.check(got, row.t, "\(row.key)T\(row.h):\(row.mi):00", zoneDataDiffers: zone.differs(near: row.t))
        }
        rows.report("parseLocal in \(fixture.zone)", tz: fixture.tz)
    }
}
