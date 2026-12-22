// JSCalendar: JS `Date`'s local-time arithmetic (docs/ios/port/04-utils-core.md
// §2.0.1, §3.2, vectors §5.1; 00-conventions §3.10). The zone rows past §5.1
// were computed by Node 22 (`new Date(y, m0, d, h, mi)`, `setHours(0,0,0,0)`,
// `setDate(getDate() + 1)`) with TZ set to each zone.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct JSCalendarTests {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)

    static func cal(_ zone: String) -> JSCalendar { JSCalendar(timeZone: TimeZone(identifier: zone)!) }
    func iso(_ date: Date) -> String { ISOTime.string(date) }

    // MARK: 04 §5.1

    @Test func makeAcrossTheSpringGap() {
        let cal = Self.london
        let date = cal.make(2026, 2, 29, 1, 30)
        #expect(iso(date) == "2026-03-29T01:30:00.000Z")
        #expect(cal.parts(of: date).hour == 2)
        #expect(iso(cal.make(2026, 2, 29, 0, 90)) == "2026-03-29T01:30:00.000Z")
    }

    @Test func makeInTheRepeatedHourTakesTheEarlierInstant() {
        let cal = Self.london
        #expect(iso(cal.make(2026, 9, 25, 1, 30)) == "2026-10-25T00:30:00.000Z")
        #expect(iso(cal.make(2026, 9, 25, 0, 0)) == "2026-10-24T23:00:00.000Z")
        #expect(iso(cal.make(2026, 9, 25, 2, 0)) == "2026-10-25T02:00:00.000Z")
    }

    @Test func makeOverflowsLikeMakeDay() {
        let cal = Self.london
        #expect(iso(cal.make(2026, 0, 32, 12)) == "2026-02-01T12:00:00.000Z")
        #expect(iso(cal.make(2026, 1, 30)) == "2026-03-02T00:00:00.000Z")
        #expect(iso(cal.make(2026, 11, 31, 23, 60)) == "2027-01-01T00:00:00.000Z")
    }

    @Test func addingDaysKeepsTheWallClock() {
        let cal = Self.london
        #expect(iso(cal.addingDays(1, to: cal.make(2026, 2, 28, 1, 30))) == "2026-03-29T01:30:00.000Z")
        #expect(iso(cal.addingDays(1, to: cal.make(2026, 9, 24, 1, 30))) == "2026-10-25T00:30:00.000Z")
    }

    @Test func startOfDayIsLocalMidnight() {
        let cal = Self.london
        #expect(iso(cal.startOfDay(cal.make(2026, 9, 25, 12))) == "2026-10-24T23:00:00.000Z")
    }

    @Test func santiagoMidnightGap() {
        let cal = Self.cal("America/Santiago")
        let date = cal.make(2026, 8, 6)
        #expect(iso(date) == "2026-09-06T04:00:00.000Z")
        #expect(cal.parts(of: date).hour == 1)
    }

    @Test func parseLocalRollsAnImpossibleDay() {
        let cal = Self.london
        #expect(cal.parseLocal(day: "2026-02-31").map(iso) == "2026-03-03T00:00:00.000Z")
        #expect(cal.parseLocal(day: "2026-04-31").map(iso) == "2026-04-30T23:00:00.000Z")
    }

    @Test(arguments: ["2026-13-01", "2026-01-32", "2026-01-00", "2026-00-10"])
    func parseLocalRefusesOutOfRangeFields(_ key: String) {
        #expect(Self.london.parseLocal(day: key) == nil)
    }

    // MARK: Node 22 rows (zones with half-hour and 45-minute shifts)

    /// (zone, make arguments, the instant, its local hour, startOfDay, addingDays(1)).
    static let zoneRows: [(String, [Int], String, Int, String, String)] = [
        ("Australia/Lord_Howe", [2026, 9, 4, 2, 0], "2026-10-03T15:30:00.000Z", 2, "2026-10-03T13:30:00.000Z", "2026-10-04T15:30:00.000Z"),
        ("Australia/Lord_Howe", [2026, 9, 4, 2, 15], "2026-10-03T15:45:00.000Z", 2, "2026-10-03T13:30:00.000Z", "2026-10-04T15:45:00.000Z"),
        ("Australia/Lord_Howe", [2026, 9, 4, 2, 30], "2026-10-03T15:30:00.000Z", 2, "2026-10-03T13:30:00.000Z", "2026-10-04T15:30:00.000Z"),
        ("Australia/Lord_Howe", [2026, 3, 5, 1, 45], "2026-04-04T14:45:00.000Z", 1, "2026-04-04T13:00:00.000Z", "2026-04-05T15:15:00.000Z"),
        ("Australia/Lord_Howe", [2026, 3, 5, 2, 0], "2026-04-04T15:30:00.000Z", 2, "2026-04-04T13:00:00.000Z", "2026-04-05T15:30:00.000Z"),
        ("Asia/Kathmandu", [2026, 9, 20, 0, 0], "2026-10-19T18:15:00.000Z", 0, "2026-10-19T18:15:00.000Z", "2026-10-20T18:15:00.000Z"),
        ("Asia/Kathmandu", [1985, 11, 31, 23, 59], "1985-12-31T18:29:00.000Z", 23, "1985-12-30T18:30:00.000Z", "1986-01-01T18:14:00.000Z"),
        ("Asia/Kathmandu", [1986, 0, 1, 0, 0], "1985-12-31T18:30:00.000Z", 0, "1985-12-31T18:30:00.000Z", "1986-01-01T18:30:00.000Z"),
        ("Pacific/Chatham", [2026, 8, 27, 2, 45], "2026-09-26T14:00:00.000Z", 3, "2026-09-26T11:15:00.000Z", "2026-09-27T14:00:00.000Z"),
        ("Pacific/Chatham", [2026, 8, 27, 3, 45], "2026-09-26T14:00:00.000Z", 3, "2026-09-26T11:15:00.000Z", "2026-09-27T14:00:00.000Z"),
        ("Pacific/Chatham", [2026, 3, 5, 2, 45], "2026-04-04T13:00:00.000Z", 2, "2026-04-04T10:15:00.000Z", "2026-04-05T14:00:00.000Z"),
        ("America/Santiago", [2026, 8, 6, 0, 30], "2026-09-06T04:30:00.000Z", 1, "2026-09-06T04:00:00.000Z", "2026-09-07T04:30:00.000Z"),
        ("America/Santiago", [2026, 3, 4, 23, 30], "2026-04-05T02:30:00.000Z", 23, "2026-04-04T03:00:00.000Z", "2026-04-06T03:30:00.000Z"),
        ("America/Santiago", [2026, 3, 5, 0, 0], "2026-04-05T04:00:00.000Z", 0, "2026-04-05T04:00:00.000Z", "2026-04-06T04:00:00.000Z"),
        ("America/St_Johns", [2026, 2, 8, 2, 0], "2026-03-08T05:30:00.000Z", 3, "2026-03-08T03:30:00.000Z", "2026-03-09T05:30:00.000Z"),
        ("America/St_Johns", [2026, 10, 1, 1, 30], "2026-11-01T04:00:00.000Z", 1, "2026-11-01T02:30:00.000Z", "2026-11-02T05:00:00.000Z"),
    ]

    @Test func zonesMatchNode() {
        for (zone, a, instant, hour, midnight, tomorrow) in Self.zoneRows {
            let cal = Self.cal(zone)
            let date = cal.make(a[0], a[1], a[2], a[3], a[4])
            #expect(iso(date) == instant, "\(zone) \(a)")
            #expect(cal.parts(of: date).hour == hour, "\(zone) \(a)")
            #expect(iso(cal.startOfDay(date)) == midnight, "\(zone) \(a)")
            #expect(iso(cal.addingDays(1, to: date)) == tomorrow, "\(zone) \(a)")
        }
    }

    /// `new Date(`${key}T${hh}:${mm}:00`)` in London (Node 22).
    static let parseLocalRows: [(String, Int, Int, String?)] = [
        ("2026-10-20", 24, 0, "2026-10-20T23:00:00.000Z"),
        ("2026-10-20", 23, 59, "2026-10-20T22:59:00.000Z"),
        ("2026-10-20", 10, 60, nil),
        ("2026-10-20", 24, 30, nil),
        ("2026-02-29", 12, 0, "2026-03-01T12:00:00.000Z"),
        ("2026-03-29", 1, 30, "2026-03-29T01:30:00.000Z"),
        ("2026-10-25", 1, 30, "2026-10-25T00:30:00.000Z"),
        ("999-01-01", 0, 0, nil),
        ("2026-1-01", 0, 0, nil),
        ("\u{FF12}\u{FF10}\u{FF12}\u{FF16}-10-20", 0, 0, nil),
    ]

    @Test func parseLocalMatchesNode() {
        for (key, hour, minute, want) in Self.parseLocalRows {
            #expect(Self.london.parseLocal(day: key, hour: hour, minute: minute).map(iso) == want, "\(key) \(hour):\(minute)")
        }
    }

    // MARK: Parts, weeks, months, keys

    @Test func partsOfAnInstant() {
        let cal = Self.london
        let parts = cal.parts(of: JSEpoch.date(ms: 1_792_497_600_123)) // 2026-10-20T12:00:00.123Z, a Tuesday
        #expect(parts == JSDateParts(year: 2026, month0: 9, day: 20, hour: 13, minute: 0, second: 0, millisecond: 123, weekday0: 2))
    }

    @Test func startOfWeekIsMonday() {
        let cal = Self.london
        #expect(iso(cal.startOfWeek(cal.make(2026, 9, 20, 15))) == "2026-10-18T23:00:00.000Z")
        #expect(iso(cal.startOfWeek(cal.make(2026, 9, 25, 23))) == "2026-10-18T23:00:00.000Z") // Sunday
        #expect(iso(cal.startOfWeek(cal.make(2026, 9, 26, 0))) == "2026-10-26T00:00:00.000Z") // Monday, after the clocks change
    }

    @Test func addingMonthsAndYearsOverflowLikeSetMonth() {
        let cal = Self.london
        #expect(iso(cal.addingMonths(1, to: cal.make(2026, 0, 31))) == "2026-03-03T00:00:00.000Z")
        #expect(iso(cal.addingMonths(-1, to: cal.make(2026, 2, 31, 12))) == "2026-03-03T12:00:00.000Z")
        #expect(iso(cal.addingYears(1, to: cal.make(2028, 1, 29))) == "2029-03-01T00:00:00.000Z")
    }

    /// The constructor's MakeFullYear reads 0…99 as 1900 + y; the setters and
    /// the ISO parse don't (London, Node 22: `new Date(50, 0, 1, 12)`,
    /// `new Date("0050-01-01T00:00")`, then `setDate`, `setHours(0,0,0,0)`,
    /// `setMonth`, `setFullYear`).
    @Test func makeReadsATwoDigitYearAsTheConstructorDoes() {
        let cal = Self.london
        #expect(iso(cal.make(50, 0, 1, 12)) == "1950-01-01T12:00:00.000Z")
        #expect(iso(cal.make(99, 0, 1)) == "1999-01-01T00:00:00.000Z")
        #expect(iso(cal.make(0, 0, 1)) == "1900-01-01T00:00:00.000Z")
        #expect(iso(cal.make(100, 0, 1)) == "0100-01-01T00:01:15.000Z")
        #expect(iso(cal.make(-1, 0, 1)) == "-000001-01-01T00:01:15.000Z")
        let fifty = cal.parseLocal(day: "0050-01-01")!
        #expect(iso(fifty) == "0050-01-01T00:01:15.000Z")
        #expect(cal.parts(of: fifty).year == 50)
        #expect(iso(cal.addingDays(1, to: fifty)) == "0050-01-02T00:01:15.000Z")
        #expect(iso(cal.startOfDay(cal.addingDays(0, to: fifty))) == "0050-01-01T00:01:15.000Z")
        #expect(iso(cal.addingMonths(1, to: fifty)) == "0050-02-01T00:01:15.000Z")
        #expect(iso(cal.addingYears(1, to: fifty)) == "0051-01-01T00:01:15.000Z")
        #expect(iso(cal.addingYears(-1900, to: cal.make(1950, 0, 1))) == "0050-01-01T00:01:15.000Z")
    }

    /// A jump as long as JS's whole range (Node 22, London), where a clamp on
    /// the day of the month at 10⁸ gave another day.
    @Test func jumpsAcrossTheWholeRange() {
        let cal = Self.london
        let from = JSDate.parse("2026-10-20T12:30:00Z", cal: cal)!
        #expect(iso(cal.addingDays(-100_020_630, to: from)) == "-271821-08-14T13:31:15.000Z")
        #expect(iso(cal.addingDays(-100_020_631, to: from)) == "-271821-08-13T13:31:15.000Z")
        let last = JSDate.parse("+275760-09-12T12:00:00Z", cal: cal)!
        #expect(iso(cal.addingDays(-199_999_999, to: last)) == "-271821-04-20T13:01:15.000Z")
        let first = JSDate.parse("-271821-05-01T12:00:00Z", cal: cal)!
        #expect(iso(cal.addingMonths(6_570_964, to: first)) == "+275759-09-01T10:58:45.000Z")
        #expect(iso(cal.addingYears(547_580, to: first)) == "+275759-05-01T10:58:45.000Z")
    }

    /// Past the range JS has an Invalid Date; here a date outside it, and no trap.
    @Test(arguments: [Int.min, -200_000_001, 200_000_001, Int.max])
    func jumpsPastTheRange(_ n: Int) {
        let cal = Self.london
        let from = cal.make(2026, 9, 20, 12)
        for date in [cal.addingDays(n, to: from), cal.addingMonths(n, to: from), cal.addingYears(n, to: from)] {
            #expect(abs(date.timeIntervalSince1970) > 8.64e12)
            #expect((date.timeIntervalSince1970 < 0) == (n < 0))
        }
    }

    @Test func dayKeyLeavesTheYearUnpadded() {
        let cal = Self.london
        #expect(cal.dayKey(cal.make(2026, 9, 20, 23, 59)) == "2026-10-20")
        #expect(cal.dayKey(cal.make(999, 0, 1)) == "999-01-01")
    }

    @Test func gregorianIsGregorianInTheZone() {
        let cal = Self.cal("Asia/Tokyo")
        #expect(cal.gregorian.identifier == .gregorian)
        #expect(cal.gregorian.timeZone.identifier == "Asia/Tokyo")
    }

    // MARK: Epoch milliseconds

    @Test func epochMillisecondsSnapAndTruncate() {
        #expect(JSEpoch.ms(Date(timeIntervalSince1970: 1_792_497_600.123)) == 1_792_497_600_123)
        #expect(JSEpoch.ms(Date(timeIntervalSince1970: 1_792_497_600.9999)) == 1_792_497_600_999)
        #expect(JSEpoch.ms(Date(timeIntervalSince1970: -0.0005)) == 0) // TimeClip truncates toward zero
        #expect(JSEpoch.ms(Date(timeIntervalSince1970: -1.0015)) == -1001)
        #expect(JSEpoch.ms(Date.distantFuture) == 64_092_211_200_000) // 4001-01-01
        #expect(JSEpoch.ms(Date(timeIntervalSince1970: 1e13)) == 8_640_000_000_000_000) // past TimeClip's range
        #expect(JSEpoch.ms(JSEpoch.date(ms: -62_198_755_200_000)) == -62_198_755_200_000)
    }
}
