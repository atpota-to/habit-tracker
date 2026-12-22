// A session typed by hand: `src/utils/timeEntry.js`
// (docs/ios/port/04-utils-core.md §2.16.3, §3.8, vectors §5.15;
// check-tracker-models' time entry rows). Europe/London unless a test names
// another zone. The rows marked Node were computed by Node 22 with TZ set to
// the zone and the web module imported as it is (K2.4's differential run).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TimeEntryTests {
    static func form(_ zone: String) -> TimeEntryForm {
        TimeEntryForm(cal: JSCalendar(timeZone: TimeZone(identifier: zone)!))
    }
    static let f = form("Europe/London")
    /// The bench's NOW: Saturday 19 September 2026, 14:32 BST.
    static let now = f.cal.make(2026, 8, 19, 14, 32)
    static func iso(_ d: Date) -> String { ISOTime.string(d) }
    static func rec(_ value: JSONObject) -> EntryRef {
        EntryRef(uri: "at://did:plc:me/to.atpota.tracker.entry/r", rkey: "r", collection: "to.atpota.tracker.entry",
                 value: value)
    }

    @Test func minutesAsATime() {
        #expect(TimeEntryForm.dayMin == 1440 && TimeEntryForm.minStep == 5)
        for (v, want) in [(0, "00:00"), (450, "07:30"), (1440, "00:00"), (-30, "23:30"), (-1440, "00:00"),
                          (2885, "00:05"), (449.5, "07:30"), (1439.5, "00:00"), (-0.5, "00:00"),
                          (Double.nan, "NaN:NaN"), (.infinity, "NaN:NaN")] {
            #expect(TimeEntryForm.fmtMin(v) == want, "\(v)")
        }
    }

    @Test func aTimeAsMinutes() {
        for (raw, want) in [("7:30", 450), ("07:30", 450), ("730", 450), ("7h30", 450), ("7", 420), ("24", 1440),
                            ("7:61", nil), ("x", nil), ("", nil), ("99:00", 1440),
                            // Node
                            ("1234", 754), ("123", 83), ("161", nil), ("7H30", 450), ("7.30", 450), (" 7 : 30 ", 450),
                            ("7 30", 450), ("12:", 720), ("7h", 420), ("7:3", nil), ("12345", nil), ("7::30", nil),
                            ("7:30pm", nil), ("-7:30", nil), ("٧:٣٠", nil), ("23:59", 1439), ("24:30", 1440),
                            ("\u{FEFF}8:00\u{2028}", 480)] as [(String, Int?)] {
            #expect(TimeEntryForm.parseMin(raw) == want, "\(raw)")
        }
        #expect(TimeEntryForm.parseMin(nil) == nil)
    }

    @Test func spans() {
        #expect(TimeEntryForm.spanMinutes(1380, 60) == 120)
        #expect(TimeEntryForm.spanMinutes(60, 60) == 0)
        #expect(TimeEntryForm.spanMinutes(60, 1500) == 0)
        #expect(TimeEntryForm.spanMinutes(1500, 60) == 0)
        #expect(TimeEntryForm.crossesMidnight(1380, 60))
        #expect(!TimeEntryForm.crossesMidnight(60, 120))
        #expect(!TimeEntryForm.crossesMidnight(60, 60))
    }

    @Test func theDayBefore() {
        #expect(Self.f.dayBefore("2026-03-01") == "2026-02-28")
        #expect(Self.f.dayBefore("2026-10-26") == "2026-10-25") // the clocks go back
        #expect(Self.f.dayBefore("2027-01-01") == "2026-12-31")
        #expect(Self.f.dayBefore("nope") == "NaN-NaN-NaN") // Node
    }

    // MARK: The seed

    @Test func aNewSession() {
        #expect(Self.f.seed(entry: nil, today: "2026-09-19", now: Self.now)
            == TimeEntrySeed(date: "2026-09-19", startMin: 14 * 60 + 2, endMin: 14 * 60 + 32, category: "", note: ""))
        // Never before midnight.
        #expect(Self.f.seed(entry: nil, today: "2026-09-19", now: Self.f.cal.make(2026, 8, 19, 0, 12))
            == TimeEntrySeed(date: "2026-09-19", startMin: 0, endMin: 12, category: "", note: ""))
    }

    @Test func anEditedSession() {
        let fiction = Self.rec(["date": "2026-09-19", "value": 1500, "choice": "Fiction",
                                "startedAt": .string(Self.iso(Self.f.cal.make(2026, 8, 19, 7, 20))),
                                "endedAt": .string(Self.iso(Self.f.cal.make(2026, 8, 19, 7, 45)))])
        #expect(Self.f.seed(entry: fiction, today: "2026-09-20", now: Self.now)
            == TimeEntrySeed(date: "2026-09-19", startMin: 440, endMin: 465, category: "Fiction", note: ""))
        // Node: past midnight the end passes 1440; seconds round to minutes;
        // `createdAt` stands in for a missing start, and its day for a
        // missing date.
        let late = Self.rec(["value": 5430, "createdAt": "2026-09-19T22:30:00.000Z", "note": "Bus"])
        #expect(Self.f.seed(entry: late, today: "2026-09-20", now: Self.now)
            == TimeEntrySeed(date: "2026-09-19", startMin: 1410, endMin: 1501, category: "", note: "Bus"))
        // No times at all: now, and nothing long.
        #expect(Self.f.seed(entry: Self.rec([:]), today: "2026-09-20", now: Self.now)
            == TimeEntrySeed(date: "2026-09-19", startMin: 872, endMin: 872, category: "", note: ""))
        // A start that isn't a date reads now (the JS's hours are NaN).
        #expect(Self.f.seed(entry: Self.rec(["startedAt": "junk", "date": "2026-09-01"]), today: "x", now: Self.now)
            == TimeEntrySeed(date: "2026-09-01", startMin: 872, endMin: 872, category: "", note: ""))
    }

    // MARK: Saving

    @Test func locksAndSaves() {
        #expect(TimeEntryForm.timeLocked(editing: true, touched: false))
        #expect(!TimeEntryForm.timeLocked(editing: true, touched: true))
        #expect(!TimeEntryForm.timeLocked(editing: false, touched: false))
        #expect(!TimeEntryForm.canSaveSession(date: "2026-09-19", startMin: 60, endMin: 60))
        #expect(TimeEntryForm.canSaveSession(date: "2026-09-19", locked: true, startMin: 60, endMin: 60))
        #expect(TimeEntryForm.canSaveSession(date: "2026-09-19", startMin: 60, endMin: 65))
        #expect(!TimeEntryForm.canSaveSession(hasTracker: false, date: "2026-09-19", startMin: 60, endMin: 65))
        #expect(!TimeEntryForm.canSaveSession(date: "2026-09-19", busy: true, startMin: 60, endMin: 65))
        #expect(!TimeEntryForm.canSaveSession(date: nil, startMin: 60, endMin: 65))
        #expect(!TimeEntryForm.canSaveSession(date: "", startMin: 60, endMin: 65))
    }

    @Test func theInstantsWritten() {
        #expect(Self.f.sessionTimes(date: "2026-09-19", startMin: 1380, endMin: 0)
            == TypedSessionTimes(startedAt: Self.iso(Self.f.cal.make(2026, 8, 19, 23, 0)),
                                 endedAt: Self.iso(Self.f.cal.make(2026, 8, 20, 0, 0)), durationSeconds: 3600))
        #expect(Self.f.sessionTimes(date: "nope", startMin: 0, endMin: 10) == nil)
        #expect(Self.f.sessionTimes(date: "", startMin: 0, endMin: 10) == nil)
    }

    /// Node, TZ=Europe/London: a start the clocks skip moves on an hour, the
    /// repeated hour is its first pass, and the end is real minutes later.
    /// 1440 is the same day's midnight, and a day past the month's end rolls.
    @Test func clockChanges() {
        let cases: [(String, Int, Int, String, String, Int)] = [
            ("2026-03-29", 90, 150, "2026-03-29T01:30:00.000Z", "2026-03-29T02:30:00.000Z", 3600),
            ("2026-03-29", 30, 180, "2026-03-29T00:30:00.000Z", "2026-03-29T03:00:00.000Z", 9000),
            ("2026-10-25", 90, 150, "2026-10-25T00:30:00.000Z", "2026-10-25T01:30:00.000Z", 3600),
            ("2026-10-18", 1440, 30, "2026-10-17T23:00:00.000Z", "2026-10-17T23:30:00.000Z", 1800),
            ("2026-02-31", 0, 5, "2026-03-03T00:00:00.000Z", "2026-03-03T00:05:00.000Z", 300),
        ]
        for (date, start, end, from, to, seconds) in cases {
            #expect(Self.f.sessionTimes(date: date, startMin: start, endMin: end)
                == TypedSessionTimes(startedAt: from, endedAt: to, durationSeconds: seconds), "\(date) \(start)")
        }
    }

    @Test func categoriesKept() {
        #expect(TimeEntryForm.categoryOptions(["A", "B"], current: "Old") == ["Old", "A", "B"])
        #expect(TimeEntryForm.categoryOptions(["A"], current: "A") == ["A"])
        #expect(TimeEntryForm.categoryOptions(["A"], current: nil) == ["A"])
        #expect(TimeEntryForm.categoryOptions(["A"], current: "") == ["A"])
    }
}
