// `BoardTiles.metricLines`, the lines under a tracker's row
// (docs/ios/port/05-utils-trackers.md §2.13, vectors §5.8 and §5.9):
// check-trackers.mjs' "metrics on a page and in the list" and its workout
// with nothing logged, and check-home.mjs' workout lines.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct RowMetricLinesTests {
    typealias B = PageBench
    let bench = PageBench.metric

    static func said(_ l: TrackerRowDetails.Line) -> String { "\(l.label): \(l.text)\(l.target.map { " · \($0)" } ?? "")" }
    static func words(_ d: TrackerRowDetails?) -> String? { d.map { $0.lines.map(said).joined(separator: " | ") } }
    static func with(_ t: TrackerRef, metrics: [MetricDef]) -> TrackerRef {
        BoardTilesTests.with(t, ["metrics": .array(metrics.map(\.json))])
    }

    static let month = B.m("value", "sum", "month", ["key": "month", "label": "This month"])
    static let week = B.m("value", "sum", "week", ["key": "week", "label": "This week"])
    static let longest = B.m("value", "max", "all", [
        "key": "longest", "label": "Longest day", "goal": ["type": "reach", "targetValue": 100, "direction": "increase"],
    ])

    @Test func aRowsOwnFigureIsLeftOut() throws {
        let a = try PageAccount.load("default"), entries = try a.e("Run")
        let run = try Self.with(a.t("Run"), metrics: [Self.month, Self.week, Self.longest])
        let lines = try #require(bench.lines(run, entries))
        #expect(lines.lines == [.init(id: "month", label: "This month", text: "47.6 km"),
                                .init(id: "longest", label: "Longest day", text: "10.0 km", target: "at least 10 km")])
        #expect(lines.more == nil, "nothing folded")
        #expect(bench.lines(run, nil) == nil, "none before the entries load")
        #expect(bench.lines(BoardTilesTests.with(run, ["archivedAt": "2026-10-10T10:00:00Z"]), entries) == nil)
        #expect(try bench.lines(Self.with(a.t("Run"), metrics: [Self.week]), entries) == nil, "only the row's own figure")
        // One waiting for the private parts is left out.
        #expect(bench.lines(run, entries, wait: { $0.key == "week" })?.lines.map(\.id) == lines.lines.map(\.id))
        #expect(bench.lines(run, entries, wait: { $0.key == "month" })?.lines.map(\.id) == ["longest"])
        #expect(bench.lines(run, entries, wait: { _ in false }) == lines && bench.lines(run, entries, wait: { _ in true }) == nil)
        // A column that is gone computes nothing.
        let gone = try Self.with(a.t("Strength"), metrics: [
            B.m("field", "max", "all", ["key": "gone", "label": "Heaviest", "field": "gone"]),
            B.m("count", "count", "week", ["key": "rows", "label": "Rows this week"]),
        ])
        #expect(try bench.lines(gone, a.e("Strength"))?.lines.map(\.id) == ["rows"])
        // An empty window in words, lowered.
        let today = try Self.with(a.t("Run"), metrics: [B.m("value", "sum", "day", ["key": "today", "label": "Distance"])])
        #expect(bench.lines(today, entries)?.lines.first?.text == "nothing today")
    }

    @Test func threeLinesThenHowManyMore() throws {
        let a = try PageAccount.load("default"), entries = try a.e("Run")
        let nine = try Self.with(a.t("Run"), metrics: (0 ..< 9).map {
            B.m("value", "sum", "month", ["key": .string("k\($0)"), "label": .string("Metric \($0 + 1)")])
        })
        // A record holds at most eight.
        let lines = try #require(bench.lines(nine, entries))
        #expect(lines.lines.count == 3 && lines.more == "and 5 more")
        let all = try #require(bench.lines(nine, entries, max: 8))
        #expect(all.lines.count == 8 && all.more == nil)
    }

    @Test func aClocksLines() throws {
        let a = try PageAccount.load("default"), entries = try a.e("Reading")
        let reading = try Self.with(a.t("Reading"), metrics: [
            B.m("value", "sum", "week", ["key": "wk", "label": "This week"]),
            B.m("count", "count", "week", ["key": "n", "label": "Sessions this week"]),
        ])
        #expect(bench.lines(reading, entries)?.lines.map(\.id) == ["wk", "n"], "the row reads today")
        let past = entries.filter { $0.value["date"] != "2026-10-18" }
        #expect(bench.lines(reading, past)?.lines.map(\.id) == ["n"], "the row reads the week")
        let clock = RunningClock(trackerUri: reading.uri, startedAt: "2026-10-18T19:38:00.000Z", category: "Fiction")
        let running = bench.lines(reading, entries, running: clock, live: 42 * 60)
        #expect(bench.lines(reading, entries)?.lines.first?.text == "4h 31m" && running?.lines.first?.text == "5h 13m",
                "a running clock counts toward the week")
        var other = clock
        other.trackerUri = try a.t("Run").uri
        #expect(bench.lines(reading, entries, running: other, live: 42 * 60) == bench.lines(reading, entries))
    }

    @Test(arguments: ["default", "measured"]) func noMetricsNoLines(_ variant: String) throws {
        let a = try PageAccount.load(variant)
        for t in a.trackers { #expect(bench.lines(t, a.entriesByTracker[t.uri] ?? []) == nil) }
    }

    @Test func theFixturesLines() throws {
        let a = try PageAccount.load("metrics")
        func lines(_ name: String, _ b: PageBench = .metric, running: RunningClock? = nil) throws -> TrackerRowDetails? {
            try b.lines(a.t(name), a.e(name), running: running, live: running == nil ? 0 : 42 * 60)
        }
        #expect(try Self.words(lines("Run")) == "This month: 47.6 km | Longest day: 10.0 km · at least 10 km")
        #expect(try lines("Run")?.more == nil && lines("Strength")?.lines.count == 2 && lines("Reading")?.lines.count == 1)
        let ride = try #require(try lines("Ride"))
        #expect(ride.lines.count == 3 && ride.more == "and 1 more")
        #expect(Self.words(ride) == "This week’s distance: 57.50 km · at least 60 km | Longest ride: 44.30 km"
            + " | Speed: 22.5 km/h · at least 25 km/h")
        #expect(try Self.words(lines("Ride", .imperial)) == "This week’s distance: 35.73 mi · at least 37.28 mi | Longest ride: 27.53 mi"
            + " | Speed: 14.0 mph · at least 15.5 mph")
        for t in a.trackers {
            let entries = a.entriesByTracker[t.uri] ?? [], details = bench.lines(t, entries)
            if t.value["archivedAt"] != nil || TrackerMetrics.metricsOf(t).isEmpty { #expect(details == nil) }
            // A line never repeats the row's own figure.
            let row = bench.row(t, entries)
            for l in details?.lines ?? [] { #expect(!row.contains(l.text), "\(l.text) is in \(row)") }
        }
        // A Fiction clock running counts in its line; another category's doesn't.
        let reading = try a.t("Reading").uri, still = try lines("Reading")
        func clock(_ category: String) -> RunningClock {
            RunningClock(trackerUri: reading, startedAt: "2026-10-18T19:38:00.000Z", category: category)
        }
        #expect(still?.lines.first?.text == "2h 37m")
        #expect(try lines("Reading", running: clock("Fiction"))?.lines.first?.text == "3h 19m")
        #expect(try lines("Reading", running: clock("Non-fiction")) == still)
    }

    @Test func aMeasuredRunsLines() throws {
        let entries = try B.scaled(PageAccount.load("default").e("Run"), by: 100_000)
        let run = B.mRun(["metrics": [["key": "longest-day", "label": "Longest day", "basis": "value", "aggregation": "max",
                                       "period": "all", "goal": ["type": "reach", "targetValue": 10_000_000, "direction": "increase"]]]])
        #expect(Self.words(PageBench.imperial.lines(run, entries)) == "Longest day: 6.21 mi · at least 6.21 mi")
        let mx = try PageAccount.load("metrics,measured")
        let lines = try PageBench.imperial.lines(mx.t("Run"), mx.e("Run"))
        #expect(lines?.lines.first { $0.label == "Longest day" }?.target == "at least 6.21 mi")
    }

    // MARK: A workout's

    typealias W = HomeModelTests

    @Test func aWorkoutsLines() throws {
        let bench = BoardTilesTests.board(), run = W.workout()
        // The row reads the week's distance, so its line yields.
        let lines = try #require(bench.lines(run, W.runs))
        #expect(lines.lines.map(\.id) == ["pace-this-month", "longest-run", "runs-this-week"])
        #expect(lines.lines.map(\.text) == ["5:10 /km", "10.2 km", "3"])
        // The row is the count, so that one does.
        let off = bench.lines(W.workout(keys: ["moving", "hr"]), W.runs)
        #expect(off?.lines.contains { $0.id == "runs-this-week" } != true)
        let streak = W.workout(goal: W.weekly3), first3 = Array(W.runs.prefix(3)), kept = try #require(bench.lines(streak, first3))
        #expect(bench.spec(streak, first3, .row) == [FigureSpec(basis: .count, aggregation: .metric(.count), period: .metric(.week))])
        #expect(bench.spec(run, W.runs, .row)
            == [FigureSpec(basis: .field, field: "distance", aggregation: .metric(.sum), period: .metric(.week))])
        #expect(!kept.lines.contains { $0.id == "runs-this-week" } && kept.lines.contains { $0.id == "this-weeks-distance" })
    }

    @Test func aWorkoutWithNothingLogged() {
        let fresh = B.workout()
        var plain = fresh
        plain.value["entryMode"] = nil
        plain.value["sport"] = nil
        #expect(bench.lines(fresh, []) == nil, "no lines under its row")
        #expect(bench.lines(plain, [])?.lines.isEmpty == false, "a plain form keeps its lines")
    }
}
