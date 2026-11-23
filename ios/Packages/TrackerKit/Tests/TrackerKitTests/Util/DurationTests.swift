import Foundation
import Testing
import TrackerKit

/// utils/duration.js (04 §2.12.2): the duration rows of 04 §5.12, which are
/// check-tracker-models' own, then every row of `js-small-duration.json`.
@Suite struct DurationTests {
    // MARK: 04 §5.12

    @Test func formatDurationPaddedVectors() {
        let rows: [(Double?, String)] = [
            (0, "0m"), (nil, "0m"), (30, "30s"), (60, "1m"), (2700, "45m"), (3600, "1h"), (3960, "1h 06m"), (7200, "2h"),
            (8100, "2h 15m"), (18300, "5h 05m"),
        ]
        for (seconds, want) in rows {
            #expect(DurationText.formatDurationPadded(seconds) == want, "formatDurationPadded(\(String(describing: seconds)))")
        }
    }

    @Test func formatDurationIsUnpadded() {
        #expect(DurationText.formatDuration(3960) == "1h 6m")
        // 04 §2.12.2: null and undefined both read 0m, and so does NaN.
        #expect(DurationText.formatDuration(nil) == "0m")
        #expect(DurationText.formatDuration(.nan) == "0m")
        #expect(DurationText.formatDuration(0) == "0m")
        #expect(DurationText.formatDuration(8100) == "2h 15m")
        #expect(DurationText.formatDuration(7200) == "2h")
        #expect(DurationText.formatDuration(2700) == "45m")
        #expect(DurationText.formatDuration(30) == "30s")
        // Fact 9: the goal engine's time labels use this voice.
        #expect(DurationText.formatDuration(7560) + " / " + DurationText.formatDuration(1800) == "2h 6m / 30m")
    }

    @Test func hoursMinsVectors() {
        let rows: [(Double?, String)] = [
            (0, "0:00"), (59, "0:01"), (2520, "0:42"), (3600, "1:00"), (5520, "1:32"), (86399, "24:00"), (-5, "0:00"), (nil, "0:00"),
        ]
        for (seconds, want) in rows { #expect(DurationText.hoursMins(seconds) == want, "hoursMins(\(String(describing: seconds)))") }
    }

    @Test func hoursSpacedVectors() {
        let rows: [(Double?, String)] = [
            (0, "0 min"), (59, "1 min"), (2520, "42 min"), (3600, "1 h"), (3660, "1 h 01"), (3959, "1 h 06"), (7200, "2 h"), (nil, "0 min"),
        ]
        for (seconds, want) in rows { #expect(DurationText.hoursSpaced(seconds) == want, "hoursSpaced(\(String(describing: seconds)))") }
    }

    // MARK: 04 §2.12.2

    @Test func formatClockIsPadded() {
        let rows: [(Double?, String)] = [
            (0, "00:00"), (nil, "00:00"), (.nan, "00:00"), (-5, "00:00"), (5, "00:05"), (65, "01:05"), (2520, "42:00"), (3599, "59:59"),
            (3600, "1:00:00"), (3661, "1:01:01"), (86399, "23:59:59"), (360_000, "100:00:00"), (59.9, "00:59"),
        ]
        for (seconds, want) in rows { #expect(DurationText.formatClock(seconds) == want, "formatClock(\(String(describing: seconds)))") }
    }

    @Test func hmsToSecondsReadsFormFields() {
        #expect(DurationText.hmsToSeconds(hours: "1", minutes: "30") == 5400)
        #expect(DurationText.hmsToSeconds(hours: "0", minutes: "30") == 1800)
        #expect(DurationText.hmsToSeconds(hours: nil, minutes: nil) == 0)
        #expect(DurationText.hmsToSeconds(hours: "", minutes: "abc") == 0)
        // Each field is floor(Number(x)) || 0.
        #expect(DurationText.hmsToSeconds(hours: "1.9", minutes: " 30 ", seconds: "0x10") == 5416)
        // Never negative.
        #expect(DurationText.hmsToSeconds(hours: "-1", minutes: nil) == 0)
        #expect(DurationText.hmsToSeconds(hours: "1", minutes: "-30") == 1800)
        // Where the JS answers a double an Int cannot hold.
        #expect(DurationText.hmsToSeconds(hours: "Infinity", minutes: nil) == .max)
        #expect(DurationText.hmsToSeconds(hours: "1e30", minutes: nil) == .max)
        #expect(DurationText.hmsToSeconds(hours: "Infinity", minutes: "-Infinity") == 0)             // NaN in JS
        #expect(DurationText.hmsToSeconds(hours: "-Infinity", minutes: nil, seconds: "5") == 0)
    }

    /// An input no clock produces answers as it does in JS.
    @Test func numbersNoClockProduces() {
        #expect(DurationText.formatDuration(.infinity) == "0m")
        #expect(DurationText.formatDuration(1e25) == "2.777777777777778e+21h 1m")
        #expect(DurationText.formatClock(.infinity) == "Infinity:NaN:NaN")
        #expect(DurationText.formatClock(-.infinity) == "00:00")
        #expect(DurationText.hoursMins(.infinity) == "Infinity:NaN")
        #expect(DurationText.hoursSpaced(.infinity) == "Infinity h")
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var formatDuration: [Row]
        var formatDurationPadded: [Row]
        var formatClock: [Row]
        var hoursMins: [Row]
        var hoursSpaced: [Row]
        var hmsToSeconds: [Fields]
        /// `x`: the bits of the seconds, nil for null and undefined.
        struct Row: Decodable { var x: String?; var s: String }
        /// `r`: the bits of the JS's answer, which can be an infinity or NaN.
        struct Fields: Decodable { var h: String?; var m: String?; var s: String?; var r: String }
    }

    @Test func wordsMatchJS() throws {
        let fixture: Fixture = try JSSmallFixture.load("js-small-duration")
        var rows = Mismatches()
        let tables: [(String, [Fixture.Row], (Double?) -> String)] = [
            ("formatDuration", fixture.formatDuration, DurationText.formatDuration),
            ("formatDurationPadded", fixture.formatDurationPadded, DurationText.formatDurationPadded),
            ("formatClock", fixture.formatClock, DurationText.formatClock),
            ("hoursMins", fixture.hoursMins, DurationText.hoursMins),
            ("hoursSpaced", fixture.hoursSpaced, DurationText.hoursSpaced),
        ]
        for (name, table, function) in tables {
            #expect(table.count >= 300, "\(name)")
            for row in table {
                let x = try row.x.map(JSCoreFixture.double)
                rows.checkText(function(x), row.s, "\(name)(\(String(describing: x)))")
            }
        }
        rows.report("DurationText")
    }

    @Test func hmsToSecondsMatchesJS() throws {
        let fixture: Fixture = try JSSmallFixture.load("js-small-duration")
        var rows = Mismatches()
        var beyondInt = 0
        for row in fixture.hmsToSeconds {
            let js = try JSCoreFixture.double(row.r)
            // The JS answers a double. Past what an Int holds it is Int.max here, and NaN is 0.
            let want: Int
            if js.isNaN {
                want = 0
                beyondInt += 1
            } else if js >= 0x1p63 {
                want = .max
                beyondInt += 1
            } else {
                want = Int(js)
            }
            rows.check(DurationText.hmsToSeconds(hours: row.h, minutes: row.m, seconds: row.s), want,
                       "hmsToSeconds(\(row.h ?? "-"), \(row.m ?? "-"), \(row.s ?? "-"))")
        }
        #expect(fixture.hmsToSeconds.count >= 200)
        #expect(beyondInt >= 4)
        rows.report("DurationText.hmsToSeconds")
    }
}
