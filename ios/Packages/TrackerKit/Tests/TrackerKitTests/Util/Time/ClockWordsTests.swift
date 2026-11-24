import Foundation
import Testing
import TrackerKit

/// 12 §1.4, §13: the clock's toast words, `ClockWords.stopped`,
/// `.startedOver` and `.armedStopped`, against the spec's words and what the
/// web's own `useTrackerClock` and `useArmedClock` toasted
/// (`js-page-state-clock.json`).
@Suite struct ClockWordsTests {
    private typealias X = JSPageStateFixture
    private typealias F = JSAnalyticsFixture

    // MARK: - 12 §1.4

    @Test func stoppedNamesTheTracker() {
        // `Logged {1h 06m} of {name}` (success, 2.5 s).
        #expect(ClockWords.stopped(seconds: 3965, name: "Reading") == ToastWords("Logged 1h 06m of Reading", .success, ttl: .milliseconds(2500)))
        #expect(ClockWords.stopped(seconds: 2520, name: "Reading").message == "Logged 42m of Reading")
    }

    @Test func stoppedFallsBackToTheOtherTracker() {
        #expect(ClockWords.stopped(seconds: 3965, name: nil).message == "Logged 1h 06m of the other tracker")
        #expect(ClockWords.stopped(seconds: 3965, name: "").message == "Logged 1h 06m of the other tracker")
        // Not trimmed: `name || fallback` takes any text but "".
        #expect(ClockWords.stopped(seconds: 60, name: " ").message == "Logged 1m of  ")
    }

    @Test func startedOverSaysBothClocks() {
        // `Logged {1h 06m} of {other}. {name} is running now.` (success, 3.5 s).
        #expect(ClockWords.startedOver(seconds: 3965, other: "Reading", name: "Run")
            == ToastWords("Logged 1h 06m of Reading. Run is running now.", .success, ttl: .milliseconds(3500)))
        #expect(ClockWords.startedOver(seconds: 3965, other: nil, name: nil).message
            == "Logged 1h 06m of the other tracker. This tracker is running now.")
        #expect(ClockWords.startedOver(seconds: 30, other: "", name: "").message == "Logged 30s of the other tracker. This tracker is running now.")
    }

    @Test func armedStopHasNoName() {
        // check-tracker-models' useArmedClock: 66 minutes, `Logged 1h 06m` (info, 2.5 s).
        #expect(ClockWords.armedStopped(seconds: 66 * 60) == ToastWords("Logged 1h 06m", .info, ttl: .milliseconds(2500)))
        #expect(ClockWords.armedStopped(seconds: 0).message == "Logged 0m")
    }

    @Test func theFigureIsPadded() {
        // formatDurationPadded: 1h, 1h 06m, 42m, 59s, 0m.
        #expect(ClockWords.armedStopped(seconds: 3600).message == "Logged 1h")
        #expect(ClockWords.armedStopped(seconds: 3660).message == "Logged 1h 01m")
        #expect(ClockWords.armedStopped(seconds: 59).message == "Logged 59s")
        #expect(ClockWords.armedStopped(seconds: 360_000).message == "Logged 100h")
    }

    // MARK: - The web's own

    @Test func stopsAsTheWeb() throws {
        let fixture = try X.load("js-page-state-clock")
        var rows = Mismatches()
        for row in try F.rows(fixture["stop"]) {
            guard let want = try X.toast(row["toast"]) else { continue }
            let got = ClockWords.stopped(seconds: try F.int(row["seconds"]), name: row["name"]?.stringValue)
            rows.check(X.line(got), X.line(want), "stop \(row)")
        }
        rows.report("stopClockWithToast")
        X.note("stopClockWithToast", rows)
    }

    @Test func startsAsTheWeb() throws {
        let fixture = try X.load("js-page-state-clock")
        var rows = Mismatches()
        for row in try F.rows(fixture["start"]) {
            guard let want = try X.toast(row["toast"]) else { continue }
            let got = ClockWords.startedOver(seconds: try F.int(row["seconds"]), other: row["other"]?.stringValue, name: row["name"]?.stringValue)
            rows.check(X.line(got), X.line(want), "start \(row)")
        }
        rows.report("startClockWithToast")
        X.note("startClockWithToast", rows)
    }

    @Test func armedStopsAsTheWeb() throws {
        let fixture = try X.load("js-page-state-clock")
        var rows = Mismatches()
        for row in try F.rows(fixture["armed"]) {
            guard let want = try X.toast(row["toast"]) else { continue }
            rows.check(X.line(ClockWords.armedStopped(seconds: try F.int(row["seconds"]))), X.line(want), "armed \(row)")
        }
        rows.report("useArmedClock.stop")
        X.note("useArmedClock.stop", rows)
    }
}
