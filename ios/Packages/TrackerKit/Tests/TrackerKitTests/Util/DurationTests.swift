// DurationText: `src/utils/duration.js` (docs/ios/port/04-utils-core.md
// §2.12.2, §3.3, vectors §5.12; check-tracker-models' duration group,
// check-workouts' `clockText`/`parseClock` row). The rows marked Node were
// computed by Node 22 from the web module as it is (K2.1's differential run).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct DurationTests {
    // MARK: The duration voices (04 §5.12)

    @Test func formatDurationPaddedRows() {
        let rows: [(Double?, String)] = [
            (0, "0m"), (nil, "0m"), (30, "30s"), (60, "1m"), (2700, "45m"), (3600, "1h"), (3960, "1h 06m"),
            (7200, "2h"), (8100, "2h 15m"), (18300, "5h 05m"),
            // Node
            (3660, "1h 01m"), (3659.99, "1h"), (36000, "10h"), (36060, "10h 01m"),
            (1e21, "277777777777777800h 46m"),
        ]
        for (s, want) in rows {
            #expect(DurationText.formatDurationPadded(s) == want, "formatDurationPadded(\(String(describing: s)))")
        }
    }

    @Test func formatDurationRows() {
        #expect(DurationText.formatDuration(3960) == "1h 6m")
        let rows: [(Double?, String)] = [
            (8100, "2h 15m"), (7200, "2h"), (2700, "45m"), (30, "30s"), (nil, "0m"), (-5, "0m"), (.nan, "0m"),
            // Node
            (59.9, "59s"), (60, "1m"), (3599.99, "59m"), (3600, "1h"), (3659.99, "1h"),
            (1e21, "277777777777777800h 46m"), (-0.0, "0m"), (0.5, "0m"), (.infinity, "0m"), (-.infinity, "0m"),
        ]
        for (s, want) in rows {
            #expect(DurationText.formatDuration(s) == want, "formatDuration(\(String(describing: s)))")
        }
    }

    @Test func hoursMinsRows() {
        let rows: [(Double?, String)] = [
            (0, "0:00"), (59, "0:01"), (2520, "0:42"), (3600, "1:00"), (5520, "1:32"), (86399, "24:00"), (-5, "0:00"),
            (nil, "0:00"),
            // Node: rounded to the minute, ties up; never negative; NaN as 0
            (29.9, "0:00"), (30, "0:01"), (89.9, "0:01"), (90, "0:02"), (-30, "0:00"), (-31, "0:00"), (.nan, "0:00"),
            (.infinity, "Infinity:NaN"), (1e21, "277777777777777760:24"),
        ]
        for (s, want) in rows {
            #expect(DurationText.hoursMins(s) == want, "hoursMins(\(String(describing: s)))")
        }
    }

    @Test func hoursSpacedRows() {
        let rows: [(Double?, String)] = [
            (0, "0 min"), (59, "1 min"), (2520, "42 min"), (3600, "1 h"), (3660, "1 h 01"), (3959, "1 h 06"),
            (7200, "2 h"), (nil, "0 min"),
            // Node
            (29.9, "0 min"), (30, "1 min"), (3570, "1 h"), (3629.9, "1 h"), (3630, "1 h 01"),
            (.infinity, "Infinity h"),
        ]
        for (s, want) in rows {
            #expect(DurationText.hoursSpaced(s) == want, "hoursSpaced(\(String(describing: s)))")
        }
    }

    /// The ticking clock: zero-padded, hours only when there are some.
    @Test func formatClockRows() {
        let rows: [(Double?, String)] = [
            (330, "05:30"), (3725, "1:02:05"), (0, "00:00"), (nil, "00:00"), (-5, "00:00"), (36000, "10:00:00"),
            // Node
            (.infinity, "Infinity:NaN:NaN"), (-.infinity, "00:00"), (.nan, "00:00"), (59.9, "00:59"),
            (3599.9, "59:59"), (1e21, "277777777777777800:46:40"), (-0.0, "00:00"),
        ]
        for (s, want) in rows {
            #expect(DurationText.formatClock(s) == want, "formatClock(\(String(describing: s)))")
        }
    }

    // MARK: hmsToSeconds

    @Test func hmsToSecondsRows() {
        #expect(DurationText.hmsToSeconds(hours: "1", minutes: "30") == 5400)
        #expect(DurationText.hmsToSeconds(hours: "", minutes: "", seconds: "") == 0)
        #expect(DurationText.hmsToSeconds(hours: nil, minutes: "45", seconds: "30") == 2730)
        // Node: each field `Math.floor(Number(x)) || 0`, the total never negative
        #expect(DurationText.hmsToSeconds(hours: " 2 ", minutes: "1.9", seconds: "-0.5") == 7259)
        #expect(DurationText.hmsToSeconds(hours: "abc", minutes: "0x10", seconds: "") == 960)
        #expect(DurationText.hmsToSeconds(hours: "-1", minutes: "30", seconds: "15") == 0)
        #expect(DurationText.hmsToSeconds(hours: "1e3", minutes: "", seconds: nil) == 3_600_000)
        #expect(DurationText.hmsToSeconds(hours: nil, minutes: nil, seconds: nil) == 0)
        #expect(DurationText.hmsToSeconds(hours: "-0", minutes: "-0", seconds: "1") == 1)
    }

    /// The JS gives NaN, ∞ or a number past `Int` here; no form sends these,
    /// and 0 is what reads back (K2.1's documented choice).
    @Test func hmsToSecondsOutOfRangeIsZero() {
        #expect(DurationText.hmsToSeconds(hours: "Infinity", minutes: "-Infinity") == 0)
        #expect(DurationText.hmsToSeconds(hours: "Infinity", minutes: "") == 0)
        #expect(DurationText.hmsToSeconds(hours: "1e20", minutes: "") == 0)
    }

    // MARK: clockText and parseClock (P8.5)

    @Test func clockTextRows() {
        let rows: [(Double?, String)] = [
            (3130, "52:10"), (330, "5:30"), (3725, "1:02:05"), (3600, "1:00:00"), (59, "0:59"), (60, "1:00"),
            (36000, "10:00:00"), (59.6, "1:00"), (3599.5, "1:00:00"), (jsNumber(string: "90"), "1:30"),
            (0, ""), (-5, ""), (-1, ""), (.nan, ""), (nil, ""),
            // Node: `Math.round` ties up
            (0.4, ""), (0.5, "0:01"), (1.5, "0:02"), (3599.4, "59:59"), (359_999.5, "100:00:00"),
            (1e15, "277777777777:46:40"), (1e21, "277777777777777800:46:40"), (.infinity, ""), (-.infinity, ""),
        ]
        for (s, want) in rows {
            #expect(DurationText.clockText(s) == want, "clockText(\(String(describing: s)))")
        }
    }

    @Test func parseClockRows() {
        let rows: [(String?, Int?)] = [
            ("52:10", 3130), ("5:30", 330), ("1:02:05", 3725), (" 52:10 ", 3130), ("60:00", 3600), ("00:30", 30),
            ("1:2", 62), ("10:5", 605), ("1:02:5", 3725), ("2:3:4", 7384),
            // minutes
            ("52", 3120), ("5", 300), ("52.5", 3150), ("0.01", 1), ("0.004", 0),
            // nothing
            ("0", nil), ("0:00", nil), ("5:75", nil), ("1:60:00", nil), ("1:00:60", nil), ("100:00", nil),
            ("5:30 /km", nil), ("abc", nil), ("", nil), (nil, nil),
        ]
        for (text, want) in rows {
            #expect(DurationText.parseClock(text) == want, "parseClock(\(text ?? "nil"))")
        }
    }

    /// Node: JS `trim` (no-break, ideographic and BOM spaces, never a zero
    /// width space), ASCII digits only (JS `\d`), leading zeros, and the
    /// limits on each part.
    @Test func parseClockAsTheJSReads() {
        let rows: [(String, Int?)] = [
            ("\u{A0}52:10\u{3000}", 3130), ("52:10\u{200B}", nil), ("\u{FEFF}52:10", 3130), ("\u{665}", nil),
            ("\u{FF15}", nil), ("+5", nil), (".5", nil), ("5.", nil), ("1e3", nil), ("0x10", nil), ("0012", 720),
            ("007.50", 450), ("0.0083", 0), ("0.00833", 0), ("000:59:59", 3599), ("0001:00:00", 3600),
            ("24:00:00", 86400), ("00:60:00", nil), ("1:59", 119), ("0:60", nil), ("99:59:59", 359_999),
            ("1234567:00:00", 4_444_441_200),
        ]
        for (text, want) in rows {
            #expect(DurationText.parseClock(text) == want, "parseClock(\(text.unicodeScalars.map { String($0.value, radix: 16) }))")
        }
    }

    /// The JS returns 9223372036854776000 (2^63, a double); past `Int`, so nil
    /// (K2.1's documented choice: 09's `parseMoving` refuses it anyway).
    @Test func parseClockPastIntIsNil() {
        #expect(DurationText.parseClock("153722867280912929") == nil)
        #expect(DurationText.parseClock(String(repeating: "9", count: 30) + ":00:00") == nil)
    }

    /// check-workouts.mjs: `[clockText(3130), clockText(-1), parseClock('5:30'),
    /// parseClock('5'), parseClock('5:30 /km'), parseClock('0')]`.
    @Test func checkWorkoutsRow() {
        #expect(DurationText.clockText(3130) == "52:10")
        #expect(DurationText.clockText(-1) == "")
        #expect(DurationText.parseClock("5:30") == 330)
        #expect(DurationText.parseClock("5") == 300)
        #expect(DurationText.parseClock("5:30 /km") == nil)
        #expect(DurationText.parseClock("0") == nil)
    }

    /// `parseClock` reads back what `clockText` and `formatClock` print.
    @Test func parseClockReadsTheClocksBack() {
        for s in [1, 59, 60, 61, 330, 599, 3130, 3599, 3600, 3725, 36000, 86399, 359_999] {
            #expect(DurationText.parseClock(DurationText.clockText(Double(s))) == s, "clockText(\(s))")
            #expect(DurationText.parseClock(DurationText.formatClock(Double(s))) == s, "formatClock(\(s))")
        }
    }
}
