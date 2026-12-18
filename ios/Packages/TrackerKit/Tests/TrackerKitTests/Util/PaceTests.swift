// Pace: `src/utils/pace.js` (docs/ios/port/04-utils-core.md §1.14, §2.15,
// §3.8; vectors §5.15, "as 2.15", no bench). Every expected value is Node
// 22's from the web module in the zone the row names (K2.2f's scratch
// `pace.mjs`, `pace2.mjs` and the differential run).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct PaceTests {
    static func zone(_ id: String) -> JSCalendar { JSCalendar(timeZone: TimeZone(identifier: id)!) }
    static let london = Pace(cal: zone("Europe/London"))
    static let santiago = Pace(cal: zone("America/Santiago"))
    static let lordHowe = Pace(cal: zone("Australia/Lord_Howe"))

    static func at(_ iso: String) -> Date { JSDate.parse(iso, cal: london.cal)! }

    // MARK: daysBetween

    @Test func daysBetweenCountsLocalMidnights() {
        let p = Self.london
        #expect(p.daysBetween(Self.at("2026-03-28T12:00:00Z"), Self.at("2026-03-30T12:00:00Z")) == 2)
        #expect(p.daysBetween(Self.at("2026-10-24T12:00:00Z"), Self.at("2026-10-26T12:00:00Z")) == 2)
        // A year in London: 1 Jan to 31 Dec.
        #expect(p.daysBetween(Self.at("2026-01-01T00:00:00Z"), Self.at("2026-12-31T23:59:59Z")) == 364)
        #expect(p.daysBetween(Self.at("2026-12-31T23:59:59Z"), Self.at("2026-01-01T00:00:00Z")) == -364)
        // 00:30 and 01:30 BST on 2 May are the same local day.
        #expect(p.daysBetween(Self.at("2026-05-01T23:30:00Z"), Self.at("2026-05-02T00:30:00Z")) == 0)
    }

    @Test func daysBetweenAcrossClockChanges() {
        let p = Self.london
        // 00:30 GMT on 29 March and 00:30 BST on 30 March: one day, a 23-hour one.
        #expect(p.daysBetween(Self.at("2026-03-29T00:30:00Z"), Self.at("2026-03-29T23:30:00Z")) == 1)
        // 01:30 BST and 23:30 GMT on 25 October: the same 25-hour day.
        #expect(p.daysBetween(Self.at("2026-10-25T00:30:00Z"), Self.at("2026-10-25T23:30:00Z")) == 0)
        // Lord Howe's half-hour changes (5 April, 4 October).
        #expect(Self.lordHowe.daysBetween(Self.at("2026-04-04T12:00:00Z"), Self.at("2026-04-06T12:00:00Z")) == 2)
        #expect(Self.lordHowe.daysBetween(Self.at("2026-10-03T12:00:00Z"), Self.at("2026-10-05T12:00:00Z")) == 2)
        // The same instants a zone apart: 1 Jan 00:00 UTC is 31 Dec in Santiago.
        #expect(Self.santiago.daysBetween(Self.at("2026-01-01T00:00:00Z"), Self.at("2026-12-31T23:59:59Z")) == 365)
        #expect(Self.santiago.daysBetween(Self.at("2026-10-25T00:30:00Z"), Self.at("2026-10-25T23:30:00Z")) == 1)
    }

    @Test func daysBetweenOnADayWithNoMidnight() {
        // Santiago skips 00:00 on 6 September (its day starts at 01:00) and
        // repeats 23:00 on 4 April: each still one day from the next.
        let p = Self.santiago
        #expect(p.daysBetween(Self.at("2026-09-05T15:00:00Z"), Self.at("2026-09-06T15:00:00Z")) == 1)
        #expect(p.daysBetween(Self.at("2026-09-06T15:00:00Z"), Self.at("2026-09-07T15:00:00Z")) == 1)
        #expect(p.daysBetween(Self.at("2026-04-04T15:00:00Z"), Self.at("2026-04-05T15:00:00Z")) == 1)
        #expect(p.daysBetween(Self.at("2026-04-05T15:00:00Z"), Self.at("2026-04-06T15:00:00Z")) == 1)
        #expect(JSEpoch.ms(p.cal.startOfDay(Self.at("2026-09-06T15:00:00Z"))) == JSEpoch.ms(Self.at("2026-09-06T04:00:00Z")))
    }

    // MARK: projectPace

    static func pace(_ start: String?, _ target: String?, _ pct: Double, _ today: String,
                     in p: Pace = london) -> ProjectPaceResult {
        p.projectPace(startDate: start.map(at), targetDate: target.map(at), actualPct: pct, today: at(today))
    }

    @Test func projectPaceNeedsBothDates() {
        let none = ProjectPaceResult(hasPace: false, onPace: nil, expectedPct: nil)
        #expect(Self.pace(nil, "2026-12-31T12:00:00Z", 0.5, "2026-06-01T12:00:00Z") == none)
        #expect(Self.pace("2026-01-01T12:00:00Z", nil, 0.5, "2026-06-01T12:00:00Z") == none)
    }

    @Test func projectPaceAgainstTheDaysGone() {
        // 151 of 364 days gone on 1 June.
        let gone = 0.41483516483516486
        #expect(Self.pace("2026-01-01T12:00:00Z", "2026-12-31T12:00:00Z", 0.5, "2026-06-01T12:00:00Z")
            == ProjectPaceResult(hasPace: true, onPace: true, expectedPct: gone))
        #expect(Self.pace("2026-01-01T12:00:00Z", "2026-12-31T12:00:00Z", 0.1, "2026-06-01T12:00:00Z")
            == ProjectPaceResult(hasPace: true, onPace: false, expectedPct: gone))
        // Exactly on the line keeps up.
        #expect(Self.pace("2026-01-01T12:00:00Z", "2026-01-04T12:00:00Z", 1.0 / 3, "2026-01-02T12:00:00Z")
            == ProjectPaceResult(hasPace: true, onPace: true, expectedPct: 0.3333333333333333))
        // Across the spring change: 3 of 6 days.
        #expect(Self.pace("2026-03-27T12:00:00Z", "2026-04-02T12:00:00Z", 0.5, "2026-03-30T12:00:00Z")
            == ProjectPaceResult(hasPace: true, onPace: true, expectedPct: 0.5))
    }

    @Test func projectPaceHoldsTheShareToItsDays() {
        // Before the start: none gone.
        #expect(Self.pace("2026-06-01T12:00:00Z", "2026-12-31T12:00:00Z", 0, "2026-01-01T12:00:00Z")
            == ProjectPaceResult(hasPace: true, onPace: true, expectedPct: 0))
        // Past the finish: all gone.
        #expect(Self.pace("2026-01-01T12:00:00Z", "2026-03-01T12:00:00Z", 0.99, "2026-06-01T12:00:00Z")
            == ProjectPaceResult(hasPace: true, onPace: false, expectedPct: 1))
        // Start and finish the same day, or the wrong way round: one day in all.
        #expect(Self.pace("2026-06-01T08:00:00Z", "2026-06-01T20:00:00Z", 0, "2026-06-01T12:00:00Z")
            == ProjectPaceResult(hasPace: true, onPace: true, expectedPct: 0))
        #expect(Self.pace("2026-06-10T12:00:00Z", "2026-06-01T12:00:00Z", 0, "2026-06-05T12:00:00Z")
            == ProjectPaceResult(hasPace: true, onPace: true, expectedPct: 0))
        // Santiago's 23-hour 6 September is one day; 00:30 on the 7th is all of it.
        #expect(Self.pace("2026-09-06T15:00:00Z", "2026-09-07T15:00:00Z", 0.5, "2026-09-07T03:30:00Z", in: Self.santiago)
            == ProjectPaceResult(hasPace: true, onPace: false, expectedPct: 1))
    }

    @Test func projectPaceShareDone() {
        // `actualPct` defaults to 0, which keeps up on the first day.
        let p = Self.london.projectPace(startDate: Self.at("2026-01-01T12:00:00Z"),
                                        targetDate: Self.at("2026-01-11T12:00:00Z"), today: Self.at("2026-01-01T12:00:00Z"))
        #expect(p == ProjectPaceResult(hasPace: true, onPace: true, expectedPct: 0))
        // A NaN share done never keeps up, not even with none gone.
        #expect(Self.pace("2026-01-01T12:00:00Z", "2026-12-31T12:00:00Z", .nan, "2026-01-01T12:00:00Z")
            == ProjectPaceResult(hasPace: true, onPace: false, expectedPct: 0))
    }
}
