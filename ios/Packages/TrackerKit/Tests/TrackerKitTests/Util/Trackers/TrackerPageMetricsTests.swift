// The figure a head or a row prints, a tracker's metric tiles and what yields
// to them (docs/ios/port/05-utils-trackers.md §5.5.1; check-trackers.mjs'
// "metrics on a page and in the list (P8.2)", and the workout groups' share of
// it; 12 §7.3's tiles). UTC, Sunday 18 October 2026, 20:20.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerPageMetricsTests {
    typealias B = PageBench
    private let bench = PageBench.metric

    private func fs(_ aggregation: MetricAggregation?, _ period: MetricPeriod) -> [FigureSpec] {
        [FigureSpec(basis: .value, aggregation: aggregation.map(FigureAggregation.metric) ?? .perDay, period: .metric(period))]
    }
    private static func with(_ t: TrackerRef, _ extra: JSONObject) -> TrackerRef {
        var t = t
        t.value.merge(extra) { $1 }
        return t
    }
    private static func with(_ t: TrackerRef, metrics: [MetricDef]) -> TrackerRef {
        with(t, ["metrics": .array(metrics.map(\.json))])
    }

    // MARK: figureSpec

    @Test func whatTheHeadAndTheRowPrint() throws {
        let a = try PageAccount.load("default")
        for place in FigureWhere.allCases {
            #expect(try bench.spec(a.t("Run"), a.e("Run"), place) == fs(.sum, .week))
            #expect(try bench.spec(a.t("Water"), a.e("Water"), place) == fs(nil, .day), "a counter, a per-day benchmark")
            #expect(try bench.spec(a.t("Weight"), a.e("Weight"), place) == fs(.latest, .all))
            for name in ["Strength", "Garden log", "Mood", "Meditate", "Stretch", "Kitchen reno"] {
                #expect(try bench.spec(a.t(name), a.e(name), place) == nil, "\(name): no amount")
            }
        }
    }

    @Test func aClocksFigure() throws {
        let a = try PageAccount.load("default")
        let reading = try a.t("Reading"), entries = try a.e("Reading")
        let past = entries.filter { $0.value["date"] != "2026-10-18" }
        let clock = RunningClock(trackerUri: reading.uri, startedAt: "2026-10-18T19:38:00.000Z", category: "Fiction")
        let other = RunningClock(trackerUri: try a.t("Run").uri, startedAt: "2026-10-18T19:38:00.000Z")
        #expect(bench.spec(reading, entries) == fs(.sum, .week))
        #expect(bench.spec(reading, entries, .row) == fs(.sum, .day), "1h 06m today")
        #expect(bench.spec(reading, past, .row) == fs(.sum, .week), "none today: the row reads the week")
        #expect(bench.spec(reading, nil, .row) == fs(.sum, .week))
        #expect(bench.spec(reading, entries, .row, running: clock) == nil, "the row says Running")
        #expect(bench.spec(reading, entries, .row, running: other) == fs(.sum, .day))
        #expect(bench.spec(reading, entries, .head, running: clock) == fs(.sum, .week), "clock or not")
    }

    @Test func eachGoalsFigure() throws {
        let counter = B.record("number", "c", ["name": "Coffee", "inputMethod": "counter", "unit": "cups", "scale": 0])
        #expect(bench.spec(counter, []) == fs(nil, .day) && bench.spec(counter, [], .row) == fs(nil, .day))
        let weekly: JSONValue = ["type": "reach", "aggregation": "sum", "targetValue": 20, "period": "week", "scope": "current",
                                 "cadence": ["frequency": "weekly"]]
        let summed = Self.with(counter, ["goal": weekly])
        #expect(bench.spec(summed, []) == fs(.sum, .week), "the head reads the goal first")
        #expect(bench.spec(summed, [], .row) == fs(nil, .day), "the row reads today first")

        let pages = B.record("number", "a", ["name": "Pages", "inputMethod": "value", "unit": "pages", "scale": 0])
        let daily: JSONValue = ["frequency": "daily"]
        let rows: [(JSONValue, FigureWhere, [FigureSpec]?)] = [
            (["type": "reach", "aggregation": "mean", "targetValue": 30, "period": "week", "scope": "current"], .head, fs(.mean, .week)),
            (["type": "reach", "aggregation": "sum", "targetValue": 3000], .row, fs(.sum, .all)),
            (["type": "reach", "aggregation": "latest", "direction": "decrease", "targetValue": 70, "cadence": daily], .head,
             fs(.latest, .all)),
            (["type": "reach", "aggregation": "latest", "targetValue": 8, "cadence": daily], .row, fs(nil, .day)),
            (["type": "streak", "cadence": daily], .head, nil), (["type": "streak", "cadence": daily], .row, fs(.latest, .all)),
            (["type": "limit", "targetValue": 10, "cadence": ["frequency": "weekly"]], .head, fs(.sum, .week)),
            (["type": "limit", "targetValue": 10, "cadence": ["frequency": "weekly"]], .row, fs(.latest, .all)),
            (["type": "limit", "targetValue": 10, "cadence": ["frequency": "yearly"]], .head, fs(.sum, .year)),
            (["type": "limit", "targetValue": 10], .head, fs(.sum, .day)),
            (["type": "limit", "targetValue": 0, "cadence": daily], .head, nil),
            (["type": "range", "min": 5, "max": 7], .head, fs(.latest, .all)),
            // No target: the goal says nothing, so the head reads as an open one.
            (["type": "reach", "aggregation": "sum"], .head, fs(.latest, .all)),
            // An aggregation this build doesn't know is no metric's.
            (["type": "reach", "aggregation": "median", "targetValue": 5], .head, nil),
        ]
        for (goal, place, want) in rows {
            #expect(bench.spec(Self.with(pages, ["goal": goal]), [], place) == want, "\(goal) \(place)")
        }
        let connected = try PageAccount.load("connected").t("Posts")
        #expect(bench.spec(connected, []) == fs(nil, .day) && bench.spec(connected, [], .row) == fs(nil, .day))
    }

    // MARK: repeatsFigure

    @Test func whichMetricRepeats() throws {
        let a = try PageAccount.load("default")
        let run = try bench.spec(a.t("Run"), a.e("Run"))
        #expect(TrackerPage.repeatsFigure(run, B.m("value", "sum", "week")))
        #expect(!TrackerPage.repeatsFigure(run, B.m("value", "sum", "month")))
        #expect(!TrackerPage.repeatsFigure(run, B.m("value", "max", "week")))
        #expect(!TrackerPage.repeatsFigure(run, B.m("count", "count", "week")))
        let reading = try bench.spec(a.t("Reading"), a.e("Reading"))
        #expect(!TrackerPage.repeatsFigure(reading, B.m("value", "sum", "week", ["choice": "Fiction"])))
        #expect(TrackerPage.repeatsFigure(reading, B.m("value", "sum", "week")))
        #expect(TrackerPage.repeatsFigure(reading, B.m("value", "sum", "week", ["choice": "  "])), "a blank choice is none")
        let day = try bench.spec(a.t("Water"), a.e("Water"))
        for aggregation in ["sum", "max", "min", "mean", "latest"] {
            #expect(TrackerPage.repeatsFigure(day, B.m("value", aggregation, "day")), "one value a day: \(aggregation)")
        }
        #expect(!TrackerPage.repeatsFigure(day, B.m("value", "count", "day")))
        #expect(!TrackerPage.repeatsFigure(nil, B.m("value", "sum", "week")))
        #expect(!TrackerPage.repeatsFigure([], B.m("value", "sum", "week")))
    }

    @Test func theNothingWords() {
        let rows: [(String, MetricPeriod, String)] = [
            ("This month", .month, "Nothing yet"), ("This week’s volume", .week, "Nothing yet"),
            ("Volume", .week, "Nothing this week"), ("Steps", .day, "Nothing today"), ("Longest day", .all, "Nothing yet"),
            ("Distance", .year, "Nothing this year"), ("THIS WEEK total", .week, "Nothing yet"), ("Longest", .all, "Nothing yet"),
        ]
        for (label, period, want) in rows { #expect(TrackerPage.metricNothingWords(label, period) == want, "\(label)") }
    }

    // MARK: The tiles on hand-made metrics

    private static let month = B.m("value", "sum", "month", ["key": "month", "label": "This month"])
    private static let week = B.m("value", "sum", "week", ["key": "week", "label": "This week"])
    private static let longest = B.m("value", "max", "all", [
        "key": "longest", "label": "Longest day", "goal": ["type": "reach", "targetValue": 100, "direction": "increase"],
    ])

    @Test func theTilesAPageShows() throws {
        let a = try PageAccount.load("default")
        let run = try a.t("Run"), entries = try a.e("Run")
        let run3 = Self.with(run, metrics: [Self.month, Self.week, Self.longest])
        let shown = bench.pageTiles(run3, entries)
        #expect(shown.map(\.key) == ["month", "longest"], "the head's own figure is left out")
        #expect(bench.tiles(run3, entries).count == 3)
        #expect(TrackerPage.metricYields(run3, shown) == MetricYields(monthTotal: true, weekRows: []))

        let weekly = bench.tiles(Self.with(run, metrics: [Self.week, B.m("value", "max", "week"), B.m("count", "count", "week")]),
                                 entries)
        #expect(TrackerPage.metricYields(run, weekly).weekRows == [.total, .bestDay, .daysLogged])
        let weight = try a.t("Weight")
        let weightTiles = try bench.tiles(Self.with(weight, metrics: [B.m("value", "mean", "week"), B.m("value", "sum", "month")]),
                                          a.e("Weight"))
        #expect(TrackerPage.metricYields(weight, weightTiles) == MetricYields(monthTotal: false, weekRows: [.average]))
        let reading = try a.t("Reading"), sessions = try a.e("Reading")
        let fiction = bench.tiles(Self.with(reading, metrics: [B.m("value", "sum", "month", ["choice": "Fiction"])]), sessions)
        #expect(!fiction.isEmpty && TrackerPage.metricYields(reading, fiction) == MetricYields(), "a category is a breakdown")
        let whole = bench.tiles(Self.with(reading, metrics: [B.m("value", "sum", "month")]), sessions)
        #expect(TrackerPage.metricYields(reading, whole).monthTotal)
        #expect(TrackerPage.metricYields(run, []) == MetricYields())

        // One naming a column that is gone computes nothing and shows nowhere.
        let gone = try Self.with(a.t("Strength"), metrics: [
            B.m("field", "max", "all", ["key": "gone", "label": "Heaviest", "field": "gone"]),
            B.m("count", "count", "week", ["key": "rows", "label": "Rows this week"]),
        ])
        #expect(try bench.tiles(gone, a.e("Strength")).map(\.key) == ["rows"])
        // Two with one key, and one with none, keep keys of their own.
        let twins = Self.with(run, metrics: [Self.month, Self.month, B.m("value", "max", "month", ["key": ""])])
        #expect(bench.tiles(twins, entries).map(\.key) == ["month", "month-1", "metric-2"])
    }

    @Test func tilesNotLoadedYet() throws {
        let a = try PageAccount.load("default")
        let entries = try a.e("Run")
        let run3 = try Self.with(a.t("Run"), metrics: [Self.month, Self.week, Self.longest])
        let pending = bench.tiles(run3, nil)
        #expect(pending.count == 3)
        for tile in pending {
            #expect(tile.pending && tile.empty && tile.reading.isEmpty && tile.bar == nil && tile.figure.isEmpty, "\(tile.key)")
        }
        #expect(pending.map(\.note) == ["", "", "All time · at least 10 km"], "its period and its target, from the record")

        let all = bench.tiles(run3, entries)
        let waited = bench.tiles(run3, entries, wait: { $0.key == "week" })
        #expect(waited.map(\.pending) == [false, true, false])
        #expect(waited[1] == pending[1], "a waiting tile reads as an unloaded one")
        #expect(waited[0] == all[0] && waited[2] == all[2])
        #expect(bench.tiles(run3, nil, wait: { _ in true }) == pending)
        #expect(bench.tiles(run3, entries, wait: { _ in false }) == all)
    }

    @Test func tilesLeftOutOfAView() throws {
        let a = try PageAccount.load("default")
        let entries = try a.e("Run")
        let run3 = try Self.with(a.t("Run"), metrics: [Self.month, Self.week, Self.longest])
        let all = bench.tiles(run3, entries)
        let hid = bench.tiles(run3, entries, hide: { $0.key == "week" })
        #expect(hid == [all[0], all[2]], "each keeps its own metric's figure")
        #expect(hid[1].metric == Self.longest)
        let both = bench.tiles(run3, entries, hide: { $0.key == "month" }, wait: { $0.key == "longest" })
        #expect(both.map { "\($0.key):\($0.pending)" } == ["week:false", "longest:true"] && both[0] == all[1])
        #expect(bench.tiles(run3, entries, hide: { _ in false }) == all)
        #expect(bench.tiles(run3, entries, hide: { _ in true }).isEmpty)
        var asked: [String?] = []
        _ = bench.tiles(run3, entries, skip: bench.spec(run3, entries), hide: { asked.append($0.key); return false })
        #expect(asked == ["month", "longest"], "never of a repeat of the head")
    }

    @Test func tilesThisDeviceCantRead() throws {
        let a = try PageAccount.load("default")
        let entries = try a.e("Run")
        let run3 = try Self.with(a.t("Run"), metrics: [Self.month, Self.week, Self.longest])
        let all = bench.tiles(run3, entries)
        let off = bench.tiles(run3, entries, unavailable: { $0.key == "week" })
        #expect(off.map { "\($0.key):\($0.pending):\($0.unavailable)" }
            == ["month:false:false", "week:false:true", "longest:false:false"], "never a wait that can't end")
        #expect(off[1].figure.isEmpty && off[1].unit.isEmpty && off[1].text.isEmpty && off[1].reading.isEmpty && off[1].bar == nil)
        let lock = "Kept in your private space, which isn’t available here."
        #expect(off[1].note == lock && off[1].subNote == lock)
        #expect(off[0] == all[0] && off[2] == all[2])
        #expect(bench.tiles(run3, entries, unavailable: { _ in false }) == all)
        let waits = bench.tiles(run3, entries, wait: { _ in true }, unavailable: { _ in true })
        #expect(waits.allSatisfy { $0.pending && !$0.unavailable }, "a wait wins")
        #expect(bench.tiles(run3, nil, unavailable: { _ in true }).allSatisfy { $0.pending && !$0.unavailable })
    }

    @Test(arguments: ["default", "measured"]) func noMetricsNoTiles(_ variant: String) throws {
        let a = try PageAccount.load(variant)
        for t in a.trackers { #expect(bench.tiles(t, a.entriesByTracker[t.uri] ?? []).isEmpty, "\(t.uri)") }
    }

    // MARK: The metrics account (METRIC_PINS.fixture)

    private static func said(_ t: MetricTile) -> String {
        let bar = t.bar.map { jsNumberString(jsRound($0.value * 1000) / 1000) } ?? "-"
        return "\(t.label): \(t.figure)|\(t.unit)|\(t.note)|\(t.reading)|\(t.subNote)|\(bar)"
    }

    @Test func theFixturesTiles() throws {
        let a = try PageAccount.load("metrics")
        func said(_ name: String, _ b: PageBench) throws -> [String] { try b.pageTiles(a.t(name), a.e(name)).map(Self.said) }
        #expect(try said("Run", bench) == [
            "This month: 47.6|km||47.6 km||-", "Longest day: 10.0|km|All time · at least 10 km|10.0 km|All time · at least 10 km|1",
        ])
        #expect(try said("Strength", bench) == [
            "This week’s volume: 6,625|kg||6,625 kg||-", "Heaviest: 107.5|kg|All time|107.5 kg|All time|-",
        ])
        #expect(try said("Reading", bench) == ["Fiction this week: 2h 37m|||2h 37m||-"])
        #expect(try said("Ride", bench) == [
            "This week’s distance: 57.50|km|At least 60 km|57.50 km|At least 60 km|0.958",
            "Longest ride: 44.30|km|All time|44.30 km|All time|-",
            "Speed: 22.5|km/h|All time · at least 25 km/h|22.5 km/h|All time · at least 25 km/h|0.901",
            "Pace: 2:35|/km|This month · at most 2:30 /km|2:35 /km|This month · at most 2:30 /km|-",
        ])
        #expect(try said("Ride", .imperial) == [
            "This week’s distance: 35.73|mi|At least 37.28 mi|35.73 mi|At least 37.28 mi|0.958",
            "Longest ride: 27.53|mi|All time|27.53 mi|All time|-",
            "Speed: 14.0|mph|All time · at least 15.5 mph|14.0 mph|All time · at least 15.5 mph|0.901",
            "Pace: 4:10|/mi|This month · at most 4:01 /mi|4:10 /mi|This month · at most 4:01 /mi|-",
        ])
        // Free text never converts.
        #expect(try said("Strength", .imperial).last == "Heaviest: 107.5|kg|All time|107.5 kg|All time|-")
        #expect(try said("Run", .imperial) == said("Run", bench))
        #expect(try bench.pageTiles(a.t("Reading"), a.e("Reading"))[0].valueSize == .md, "2h 37m is six long")
        #expect(try bench.pageTiles(a.t("Ride"), a.e("Ride")).map(\.valueSize) == [.md, .md, .md, .md])
    }

    @Test func whatTheFixturesPagesLeaveOut() throws {
        let a = try PageAccount.load("metrics")
        let run = try a.t("Run"), ride = try a.t("Ride"), rides = try a.e("Ride")
        #expect(try TrackerPage.metricYields(run, bench.pageTiles(run, a.e("Run"))) == MetricYields(monthTotal: true))
        #expect(try TrackerPage.metricYields(a.t("Reading"), bench.pageTiles(a.t("Reading"), a.e("Reading"))) == MetricYields())
        #expect(TrackerPage.metricYields(ride, bench.pageTiles(ride, rides)) == MetricYields())
        // A form's Best: a column's line yields to a "most, all time" tile on it.
        #expect(bench.formBests(ride, rides, bench.pageTiles(ride, rides)) == ["Moving time 128 min"])
        #expect(bench.formBests(ride, rides).contains { $0.hasPrefix("Distance ") })
        for (aggregation, period) in [("max", "week"), ("min", "all")] {
            let t = Self.with(ride, metrics: [B.m("field", aggregation, period, ["label": "Week best", "field": "distance"])])
            let tiles = bench.pageTiles(t, rides)
            #expect(tiles.count == 1 && bench.formBests(t, rides, tiles).contains { $0.hasPrefix("Distance ") }, "\(aggregation) \(period)")
        }
        let strength = try a.t("Strength"), lifts = try a.e("Strength")
        let named = bench.formBests(strength, lifts)
        #expect(!named.isEmpty && bench.formBests(strength, lifts, bench.pageTiles(strength, lifts)) == named, "by exercise stays whole")
    }

    @Test func aMeasuredRunsTile() throws {
        let entries = try B.scaled(PageAccount.load("default").e("Run"), by: 100_000)
        let run = B.mRun(["metrics": [["key": "longest-day", "label": "Longest day", "basis": "value", "aggregation": "max",
                                       "period": "all", "goal": ["type": "reach", "targetValue": 10_000_000, "direction": "increase"]]]])
        let tile = try #require(PageBench.imperial.pageTiles(run, entries).first)
        #expect("\(tile.figure) \(tile.unit)|\(tile.note)" == "6.21 mi|All time · at least 6.21 mi")
        let mx = try PageAccount.load("metrics,measured")
        let longest = try #require(PageBench.imperial.pageTiles(mx.t("Run"), mx.e("Run")).first { $0.label == "Longest day" })
        #expect(longest.derived.targetWords == "at least 6.21 mi")
    }

    // MARK: Workouts

    private let distance = [FigureSpec(basis: .field, field: "distance", aggregation: .metric(.sum), period: .metric(.week))]
    private let count = [FigureSpec(basis: .count, aggregation: .metric(.count), period: .metric(.week))]

    @Test func aWorkoutsFigures() throws {
        let run = B.workout(), runs = B.runs
        #expect(bench.spec(run, runs) == distance + count)
        #expect(bench.spec(run, runs, .row) == distance)
        #expect(bench.spec(B.timed, B.undistanced) == count && bench.spec(B.timed, B.undistanced, .row) == count)
        #expect(bench.spec(B.reach, B.half) == distance, "its note says what is left")
        #expect(bench.spec(B.three, runs) == count && bench.spec(B.three, runs, .row) == count)
        #expect(bench.spec(B.priv, B.undistanced) == count, "held: the distance tile says why")
        #expect(bench.spec(B.priv, B.undistanced, .row) == distance)
        #expect(bench.spec(B.priv, B.undistanced, .head, B.read) == distance + count)

        let head = bench.spec(run, runs)
        func metric(_ key: String) throws -> MetricDef { try #require(run.tracker.metrics?.first { $0.key == key }) }
        #expect(try TrackerPage.repeatsFigure(head, metric("this-weeks-distance")))
        #expect(try TrackerPage.repeatsFigure(head, metric("runs-this-week")))
        #expect(try !TrackerPage.repeatsFigure(head, metric("pace-this-month")))
        #expect(try !TrackerPage.repeatsFigure(head, metric("longest-run")))
        #expect(!TrackerPage.repeatsFigure(head, B.m("field", "sum", "week", ["field": "moving"])))
        #expect(!TrackerPage.repeatsFigure(distance, B.m("field", "sum", "week", ["field": "elevation"])))
        #expect(!TrackerPage.repeatsFigure(distance, B.m("field", "max", "week", ["field": "distance"])))
        #expect(TrackerPage.repeatsFigure(count, B.m("count", "sum", "week")), "a count whatever it says it aggregates")
    }

    @Test func aWorkoutsTiles() throws {
        let run = B.workout(), runs = B.runs
        let tiles = bench.pageTiles(run, runs)
        #expect(tiles.map(\.key) == ["pace-this-month", "longest-run"])
        #expect(tiles.map(\.text) == [tiles[0].derived.text, "21.1 km"] && tiles[0].text == "5:10 /km")
        #expect(bench.pageTiles(B.reach, B.half).map(\.key) == ["pace-this-month", "longest-run", "runs-this-week"])
        #expect(bench.pageTiles(B.three, runs).map(\.key) == ["this-weeks-distance", "pace-this-month", "longest-run"])
        #expect(bench.tiles(run, runs).count == 4, "someone else's view has no head: all four")

        #expect(TrackerPage.metricYields(run, tiles) == MetricYields())
        let defaults = run.value["metrics"]?.arrayValue ?? []
        let monthly = B.workout("run", "Running", ["metrics": .array(defaults + [
            ["key": "this-months-distance", "label": "This month’s distance", "basis": "field", "field": "distance",
             "aggregation": "sum", "period": "month"],
        ])])
        #expect(TrackerPage.metricYields(monthly, bench.pageTiles(monthly, runs)).monthTotal)
        let moving = B.workout("run", "Running", ["metrics": [["key": "m", "label": "Moving this month", "basis": "field",
                                                              "field": "moving", "aggregation": "sum", "period": "month"]]])
        #expect(!TrackerPage.metricYields(moving, bench.pageTiles(moving, runs)).monthTotal)
    }

    @Test func aWorkoutsBest() throws {
        let run = B.workout(), runs = B.runs
        #expect(bench.best(run, runs, bench.pageTiles(run, runs)) == "Fastest 4:52 /km (Oct 3)", "the Longest run tile takes the longest")
        #expect(bench.best(run, runs) == "Longest 21.1 km (Sep 27) / Fastest 4:52 /km (Oct 3)")
        // A pace tile printing the same figure takes the fastest.
        var twin = try #require(bench.tiles(run, runs).first { $0.key == "pace-this-month" })
        twin.metric = B.m("ratio", "sum", "all", ["field": "moving", "over": "distance"])
        twin.text = "4:52 /km"
        #expect(bench.best(run, runs, [twin]) == "Longest 21.1 km (Sep 27)")
        twin.text = ""
        #expect(bench.best(run, runs, [twin]) == "Longest 21.1 km (Sep 27) / Fastest 4:52 /km (Oct 3)")
        #expect(bench.best(run, []) == "" && bench.best(B.priv, B.undistanced) == "", "held: none over a private distance")
        #expect(bench.formBests(run, runs).isEmpty, "never a column's maximum")
        let a = try PageAccount.load("default")
        #expect(try bench.best(a.t("Strength"), a.e("Strength")) == "")
        #expect(try !bench.formBests(a.t("Strength"), a.e("Strength")).isEmpty)
        let rides = [B.row(1, "2026-10-13", 31.2, 3600, ["cadence": 88]), B.row(2, "2026-10-16", 40, 6000)]
        #expect(bench.best(B.workout("ride", "Cycling"), rides) == "Longest 40 km (Oct 16) / Fastest 31.2 km/h (Oct 13)")
        let swims = [B.row(1, "2026-10-14", 1.5, 1680), B.row(2, "2026-10-16", 1, 1200)]
        #expect(bench.best(B.workout("swim", "Pool swims"), swims) == "Longest 1,500 m (Oct 14) / Fastest 1:52 /100 m (Oct 14)")
    }

    @Test func aWorkoutWithNothingLogged() throws {
        let fresh = B.workout()
        var plain = fresh
        plain.value.removeValue(forKey: "entryMode")
        plain.value.removeValue(forKey: "sport")
        let one = [B.row(1, "2026-10-17", 10, 3000)]
        #expect(fresh.tracker.metrics?.count == 4)
        #expect(TrackerPage.noWorkoutsYet(fresh, []))
        #expect(!TrackerPage.noWorkoutsYet(fresh, nil), "not loaded is not none")
        #expect(!TrackerPage.noWorkoutsYet(fresh, one) && !TrackerPage.noWorkoutsYet(plain, []))
        #expect(bench.tiles(fresh, []).isEmpty && bench.tiles(fresh, [], skip: count).isEmpty)
        let pending = bench.tiles(fresh, nil)
        #expect(pending.count == 4 && pending.allSatisfy(\.pending))
        #expect(!bench.tiles(fresh, one).isEmpty, "the first run brings them")
        let form = bench.tiles(plain, [])
        #expect(form.count == 4 && form.allSatisfy(\.empty), "a plain form keeps its empty tiles")
    }

    // MARK: The goal's figure on its plan (§5.5.2)

    @Test func whatThePlanPrints() throws {
        typealias G = GoalPaceTests
        func spec(_ t: TrackerRef) -> FigureSpec? { TrackerPage.planFigureSpec(t, cal: G.london) }
        let dated: JSONObject = ["deadline": G.stamp("2026-12-31")]
        let fromStart: JSONObject = ["countFrom": "start", "startDate": G.stamp("2026-06-01")]
        func goal(_ base: JSONObject, _ more: JSONObject...) -> JSONObject { more.reduce(base) { $0.merging($1) { $1 } } }
        let notes: JSONObject = ["type": "reach", "basis": "count", "targetValue": 30]
        let rows = { (period: FigurePeriod) in FigureSpec(basis: .count, aggregation: .metric(.count), period: period) }
        #expect(spec(G.books(G.booksGoal())) == nil, "the head carries it")
        #expect(spec(G.journalOf(notes)) == nil, "no plan")
        #expect(spec(G.journalOf(goal(notes, dated))) == rows(.metric(.all)))
        #expect(spec(G.journalOf(goal(notes, dated, fromStart))) == rows(.since))
        let pages: JSONObject = ["type": "reach", "basis": "field", "key": "pages", "aggregation": "sum", "targetValue": 500]
        let read = { (aggregation: FigureAggregation, period: FigurePeriod) in
            FigureSpec(basis: .field, field: "pages", aggregation: aggregation, period: period)
        }
        #expect(spec(Self.pagesOf(goal(pages, dated, ["startDate": G.stamp("2026-06-01")]))) == read(.metric(.sum), .metric(.all)))
        #expect(spec(Self.pagesOf(goal(notes, dated, ["targetValue": 10]))) == rows(.metric(.all)))
        let volume: JSONObject = ["rollups": [["key": "vol", "label": "Volume", "expr": "pages * 2"]]]
        #expect(spec(Self.pagesOf(goal(pages, dated, ["basis": "rollup", "key": "vol"]), volume))
            == FigureSpec(basis: .rollup, field: "vol", aggregation: .metric(.sum), period: .metric(.all)))
        let hours: JSONObject = ["type": "reach", "aggregation": "sum", "targetValue": 36000]
        #expect(spec(G.clockOf(goal(hours, dated))) == FigureSpec(basis: .value, aggregation: .metric(.sum), period: .metric(.all)))
        #expect(spec(G.clockOf(goal(hours, dated, fromStart))) == FigureSpec(basis: .value, aggregation: .metric(.sum), period: .since))
        // An aggregation that isn't one is no figure a metric could repeat.
        for odd: JSONValue in [["sum"], 5] {
            #expect(spec(Self.pagesOf(goal(pages, dated, fromStart, ["aggregation": odd]))) == nil, "\(odd)")
        }
        #expect(spec(Self.pagesOf(goal(pages, dated, fromStart, ["aggregation": "*"]))) == read(.perDay, .metric(.all)))
        #expect(spec(G.clockOf(goal(hours, dated, fromStart, ["aggregation": ["sum"]]))) == nil)

        // The page's tiles leave it to the plan.
        let bench = PageBench(viewer: G.viewer, now: G.NOW, cal: G.london, locale: G.en)
        let metrics: JSONObject = ["metrics": [
            ["key": "all", "label": "Pages in all", "basis": "field", "field": "pages", "aggregation": "sum", "period": "all"],
            ["key": "wk", "label": "Pages this week", "basis": "field", "field": "pages", "aggregation": "sum", "period": "week"],
            ["key": "rows", "label": "Books", "basis": "count", "aggregation": "count", "period": "all"],
        ]]
        func shown(_ g: JSONObject) -> [String] {
            let t = Self.pagesOf(g, metrics)
            let skip = (bench.spec(t, Self.pageRows) ?? []) + [spec(t)].compactMap(\.self)
            return bench.tiles(t, Self.pageRows, skip: skip).map(\.key)
        }
        #expect(shown(goal(pages, dated)) == ["wk", "rows"])
        #expect(shown(goal(notes, dated)) == ["all", "wk"])
        #expect(shown(goal(pages, dated, fromStart)) == ["all", "wk", "rows"])
        #expect(shown(pages) == ["all", "wk", "rows"])
        #expect(shown(goal(pages, dated, ["aggregation": ["sum"]])) == ["all", "wk", "rows"])
        #expect(shown(goal(pages, dated, ["aggregation": "*"])) == ["wk", "rows"])
    }

    /// check-goal-pace's Reading, a form of pages and titles.
    static func pagesOf(_ goal: JSONObject, _ more: JSONObject = [:]) -> TrackerRef {
        GoalPaceTests.record("dataset", ([
            "name": "Reading", "inputMethod": "form", "createdAt": "2026-01-01T10:00:00Z", "goal": .object(goal),
            "fields": [["key": "pages", "label": "Pages", "type": "number", "unit": "pages", "scale": 0],
                       ["key": "title", "label": "Title", "type": "text"]],
        ] as JSONObject).merging(more) { $1 })
    }
    static let pageRows = [("2026-02-01", 100), ("2026-05-01", 50), ("2026-07-01", 60), ("2026-09-01", 40)].map { day, pages in
        PageBench.entry(["date": .string(day), "fields": [["key": "pages", "value": .int(pages)]]], rkey: day)
    }
}
