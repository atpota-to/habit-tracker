// GoalEngine: `src/utils/goals.js` (docs/ios/port/04-utils-core.md §1.6,
// §2.6, §3.5, vectors §5.8; check-goal-pace's countFrom groups and
// check-trackers' goal rows). Europe/London, a metric viewer that is the
// owner unless a row says otherwise. Every expected status is whole: Node 22
// printed it from the web module as it is (TZ=Europe/London). The rows
// marked Node come from K2.2d's differential run.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GoalEngineTests {
    static let london = MetricsTests.london
    static let me = "did:plc:me"
    static let them = "did:plc:them"
    static let metric = UnitsViewer(system: .metric, did: me)
    static let imperial = UnitsViewer(system: .imperial, did: me)
    static let engine = GoalEngine(cal: london, viewer: metric)

    static func D(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date {
        MetricsTests.D(y, m0, d, h, mi)
    }

    /// 04 §5's NOW: Sunday 18 October 2026, 20:20 BST.
    static let now = D(2026, 9, 18, 20, 20)

    static func oct(_ day: Int) -> String { MetricsTests.oct(day) }

    /// A tracker of this substrate (`substrateOf` reads the collection).
    static func t(_ substrate: String, _ value: JSONObject, did: String = me, rkey: String = "t") -> TrackerRef {
        TrackerRef(uri: "at://\(did)/to.atpota.tracker.\(substrate)/\(rkey)", rkey: rkey,
                   collection: "to.atpota.tracker.\(substrate)", value: value)
    }

    /// `e(date, value, extra)`: an entry with a day and a figure.
    static func e(_ date: String?, _ value: JSONValue?, _ extra: JSONObject = [:]) -> EntryRef {
        var v = extra
        if let date { v["date"] = .string(date) }
        if let value { v["value"] = value }
        return EntryRef(uri: "at://\(me)/to.atpota.tracker.entry/e", rkey: "e", collection: "to.atpota.tracker.entry",
                        value: v)
    }

    /// A form row: its columns' values by key, in order.
    static func row(_ date: String, _ fields: KeyValuePairs<String, JSONValue>) -> EntryRef {
        e(date, nil, ["fields": .array(fields.map { pair -> JSONValue in ["key": .string(pair.key), "value": pair.value] })])
    }

    static func status(_ tracker: TrackerRef?, _ entries: [EntryRef]?, now: Date = now,
                       engine: GoalEngine = engine) -> GoalStatus {
        engine.deriveGoalStatus(tracker, entries: entries, now: now)
    }

    // MARK: 04 §5.8: no goal and nothing to read

    @Test func openAndUnresolved() {
        #expect(Self.status(Self.t("number", ["unit": "kg", "scale": 1]), [Self.e(Self.oct(17), 718)])
            == GoalStatus(current: 71.8, unit: "kg"))
        #expect(Self.status(Self.t("number", ["goal": ["cadence": ["frequency": "daily"]]]), [Self.e(Self.oct(17), 3)])
            == GoalStatus(current: 3))
        #expect(Self.status(Self.t("number", ["goal": ["type": "reach", "targetValue": 5]]), nil)
            == GoalStatus(type: "reach", indeterminate: true))
        #expect(Self.status(nil, []) == GoalStatus(indeterminate: true))
        #expect(GoalStatus.shape(indeterminate: true) == GoalStatus(indeterminate: true))
        #expect(GoalStatus.shape(type: "reach") == GoalStatus(type: "reach"))
        #expect(Self.status(Self.t("number", ["goal": ["type": "weird"]]), [Self.e(Self.oct(17), 3)])
            == GoalStatus(type: "weird", indeterminate: true))
    }

    // MARK: Reach

    static func weight(_ extra: JSONObject = [:]) -> TrackerRef {
        let goal: JSONObject = ["type": "reach", "aggregation": "latest", "direction": "decrease", "targetValue": 700]
        return t("number", ["unit": "kg", "scale": 1, "goal": .object(goal.merging(extra) { $1 })])
    }

    @Test func reachLatestComingDown() {
        let base = GoalStatus(type: "reach", met: false, progress: 1, current: 71.8, target: 70, unit: "kg",
                              direction: "decrease", label: "71.8 / 70 kg")
        #expect(Self.status(Self.weight(), [Self.e(Self.oct(17), 718)]) == base)
        var started = base
        started.progress = 0.8200000000000003
        #expect(Self.status(Self.weight(["startValue": 800]), [Self.e(Self.oct(17), 718)]) == started)
        #expect(Self.status(Self.weight(["startValue": 800]), [])
            == GoalStatus(type: "reach", met: false, progress: 0, current: 80, target: 70, unit: "kg",
                          direction: "decrease", label: "80 / 70 kg"))
    }

    @Test func reachSumsAndMeans() {
        let km = { (g: JSONObject) in Self.t("number", ["unit": "km", "scale": 1, "goal": .object(g)]) }
        let runs = [Self.e(Self.oct(9), 75), Self.e(Self.oct(15), 80), Self.e(Self.oct(17), 61)]
        #expect(Self.status(km(["type": "reach", "aggregation": "sum", "targetValue": 200, "period": "week",
                                "scope": "current"]), runs)
            == GoalStatus(type: "reach", met: false, progress: 0.705, current: 14.1, target: 20, unit: "km",
                          direction: "increase", label: "14.1 / 20 km"))
        #expect(Self.status(km(["type": "reach", "aggregation": "sum", "targetValue": 200]), runs)
            == GoalStatus(type: "reach", met: true, progress: 1, current: 21.6, target: 20, unit: "km",
                          direction: "increase", label: "21.6 / 20 km"))
        let four = GoalStatus(type: "reach", met: true, progress: 1, current: 4, target: 4, direction: "increase",
                              label: "4 / 4")
        #expect(Self.status(Self.t("number", ["goal": ["type": "reach", "aggregation": "mean", "targetValue": 4,
                                                       "period": "week", "scope": "current"]]),
                            [Self.e(Self.oct(11), 1), Self.e(Self.oct(12), 3), Self.e(Self.oct(13), 4),
                             Self.e(Self.oct(14), 5)]) == four)
        #expect(Self.status(Self.t("number", ["goal": ["type": "reach", "aggregation": "mean", "targetValue": 4,
                                                       "period": "rolling", "rollingWindowDays": 3,
                                                       "scope": "current"]]),
                            [Self.e(Self.oct(14), 1), Self.e(Self.oct(16), 3), Self.e(Self.oct(17), 4),
                             Self.e(Self.oct(18), 5)]) == four)
        #expect(Self.status(Self.t("number", ["goal": ["type": "reach", "aggregation": "latest", "targetValue": 0]]),
                            [Self.e(Self.oct(18), 0)])
            == GoalStatus(type: "reach", met: true, progress: 1, current: 0, target: 0, direction: "increase",
                          label: "0 / 0"))
    }

    // MARK: Range

    @Test func ranges() {
        let h = { (g: JSONObject) in Self.t("number", ["unit": "h", "scale": 1, "goal": .object(g)]) }
        #expect(Self.status(h(["type": "range", "min": 70, "max": 90]), [Self.e(Self.oct(17), 75), Self.e(Self.oct(18), 62)])
            == GoalStatus(type: "range", met: false, progress: 0, current: 6.2, min: 7, max: 9, unit: "h",
                          label: "6.2 h (7\u{2013}9)"))
        #expect(Self.status(h(["type": "range", "min": 70]), [Self.e(Self.oct(17), 75)])
            == GoalStatus(type: "range", met: true, progress: 1, current: 7.5, min: 7, unit: "h", label: "7.5 h (7\u{2013})"))
        #expect(Self.status(h(["type": "range", "min": 70, "max": 90]), [])
            == GoalStatus(type: "range", min: 7, max: 9, unit: "h", label: "h (7\u{2013}9)", indeterminate: true))
    }

    // MARK: Limit

    @Test func limits() {
        let lim = { (g: JSONObject) in Self.t("number", ["goal": .object(g.merging(["type": "limit"]) { $1 })]) }
        let daily: JSONValue = ["frequency": "daily"]
        #expect(Self.status(lim(["targetValue": 2, "cadence": daily]), [Self.e(Self.oct(17), 3), Self.e(Self.oct(18), 1)])
            == GoalStatus(type: "limit", met: true, progress: 0.5, current: 1, target: 2, direction: "decrease",
                          label: "1 / 2"))
        #expect(Self.status(lim(["targetValue": 5, "cadence": ["frequency": "weekly"]]),
                            [Self.e(Self.oct(12), 3), Self.e(Self.oct(18), 4)])
            == GoalStatus(type: "limit", met: false, progress: 1, current: 7, target: 5, direction: "decrease",
                          label: "7 / 5"))
        // A cap of 0 is a quit: the days since the last positive day.
        let quit = lim(["targetValue": 0, "cadence": daily])
        #expect(Self.status(quit, [Self.e(Self.oct(10), 2), Self.e(Self.oct(15), 0)])
            == GoalStatus(type: "limit", met: true, current: 8, target: 0, unit: "days", direction: "decrease",
                          label: "8 days clean"))
        #expect(Self.status(quit, [])
            == GoalStatus(type: "limit", met: true, target: 0, unit: "days", direction: "decrease", label: "no logs yet"))
        #expect(Self.status(quit, [Self.e(Self.oct(18), 1)])
            == GoalStatus(type: "limit", met: false, current: 0, target: 0, unit: "days", direction: "decrease",
                          label: "0 days clean"))
    }

    // MARK: Streak

    @Test func streaks() {
        let st = { (c: JSONObject, sub: String) in Self.t(sub, ["goal": ["type": "streak", "cadence": .object(c)]]) }
        let ones = { (days: [Int]) in days.map { Self.e(Self.oct($0), 1) } }
        #expect(Self.status(st(["frequency": "daily"], "number"), ones(Array(13 ... 17)))
            == GoalStatus(type: "streak", met: false, progress: 0, current: 5, label: "5 day streak"))
        #expect(Self.status(st(["frequency": "daily"], "number"), ones(Array(14 ... 18)))
            == GoalStatus(type: "streak", met: true, progress: 1, current: 5, label: "5 day streak"))
        #expect(Self.status(st(["frequency": "weekly", "timesPerPeriod": 3], "number"), ones([5, 6, 8, 12, 13, 14, 16]))
            == GoalStatus(type: "streak", met: true, progress: 1, current: 2, label: "2 week streak"))
        let forgiving = [(14, 1), (15, 0), (16, 1), (17, 1), (18, 1)].map { Self.e(Self.oct($0.0), .int($0.1)) }
        #expect(Self.status(st(["frequency": "daily", "rate": 80], "number"), forgiving)
            == GoalStatus(type: "streak", met: true, progress: 1, current: 80, target: 80, unit: "%",
                          label: "80% of days (goal 80%)"))
        // A list counts entries per day: two on the 16th are one day.
        #expect(Self.status(st(["frequency": "daily"], "list"), ones([16, 16, 17]))
            == GoalStatus(type: "streak", met: false, progress: 0, current: 2, label: "2 day streak"))
    }

    // MARK: Time, list, game, form, project

    @Test func time() {
        let clock = { (g: JSONObject) in Self.t("time", ["inputMethod": "clock", "goal": .object(g)]) }
        let sessions = [Self.e(Self.oct(17), 2100), Self.e(Self.oct(18), 1500), Self.e(Self.oct(18), 3960)]
        #expect(Self.status(clock(["type": "reach", "aggregation": "sum", "targetValue": 1800,
                                   "cadence": ["frequency": "daily"]]), sessions)
            == GoalStatus(type: "reach", met: true, progress: 1, current: 7560, target: 1800, direction: "increase",
                          label: "2h 6m / 30m"))
        #expect(Self.status(clock(["type": "reach", "aggregation": "sum", "targetValue": 36000, "period": "week",
                                   "scope": "current"]), Array(sessions.prefix(2)))
            == GoalStatus(type: "reach", met: false, progress: 0.1, current: 3600, target: 36000,
                          direction: "increase", label: "1h / 10h"))
        #expect(Self.status(clock(["type": "limit", "targetValue": 3600, "cadence": ["frequency": "daily"]]),
                            Array(sessions.suffix(2)))
            == GoalStatus(type: "limit", met: false, progress: 1, current: 5460, target: 3600, direction: "decrease",
                          label: "1h 31m / 1h"))
    }

    @Test func countsOfEntries() {
        let note = { (g: JSONObject) in Self.t("list", ["inputMethod": "note", "goal": .object(g)]) }
        #expect(Self.status(note(["type": "reach", "basis": "count", "targetValue": 10]),
                            [16, 17, 18].map { Self.e(Self.oct($0), 1) })
            == GoalStatus(type: "reach", met: false, progress: 0.3, current: 3, target: 10, unit: "items",
                          direction: "increase", label: "3 / 10 items"))
        #expect(Self.status(note(["type": "reach", "basis": "count", "targetValue": 10, "period": "month",
                                  "scope": "current"]),
                            [Self.e("2026-09-30", 1), Self.e(Self.oct(16), 1), Self.e(Self.oct(17), 1)])
            == GoalStatus(type: "reach", met: false, progress: 0.2, current: 2, target: 10, unit: "items",
                          direction: "increase", label: "2 / 10 items"))
        #expect(Self.status(Self.t("game", ["goal": ["type": "reach", "targetValue": 3]]),
                            [Self.e(Self.oct(16), 12), Self.e(Self.oct(17), 9)])
            == GoalStatus(type: "reach", met: false, progress: 0.6666666666666666, current: 2, target: 3,
                          unit: "games", direction: "increase", label: "2 / 3 games"))
    }

    static func lifts(_ goal: JSONObject) -> TrackerRef {
        t("dataset", [
            "inputMethod": "form",
            "fields": [["key": "reps", "type": "number", "scale": 0],
                       ["key": "weight", "type": "number", "unit": "kg", "scale": 1]],
            "rollups": [["key": "volume", "expr": "reps * weight"]],
            "goal": .object(goal),
        ])
    }

    @Test func forms() {
        #expect(Self.status(Self.lifts(["type": "reach", "basis": "field", "key": "weight", "aggregation": "latest",
                                        "targetValue": 1000]),
                            [Self.row(Self.oct(16), ["reps": 5, "weight": 800]),
                             Self.row(Self.oct(17), ["reps": 5, "weight": 850])])
            == GoalStatus(type: "reach", met: false, progress: 0.85, current: 85, target: 100, unit: "kg",
                          direction: "increase", label: "85 / 100 kg"))
        #expect(Self.status(Self.lifts(["type": "reach", "basis": "rollup", "key": "volume", "aggregation": "sum",
                                        "targetValue": 1000]),
                            [Self.row(Self.oct(16), ["reps": 5, "weight": 800]), Self.row(Self.oct(17), ["reps": 8])])
            == GoalStatus(type: "reach", met: false, progress: 0.4, current: 400, target: 1000, direction: "increase",
                          label: "400 / 1000"))
        #expect(Self.status(Self.lifts(["type": "reach", "basis": "count", "targetValue": 3]),
                            [Self.row(Self.oct(16), ["reps": 5]), Self.row(Self.oct(17), ["reps": 8])])
            == GoalStatus(type: "reach", met: false, progress: 0.6666666666666666, current: 2, target: 3, unit: "rows",
                          direction: "increase", label: "2 / 3 rows"))
        #expect(Self.status(Self.lifts(["type": "reach", "basis": "field", "key": "gone", "targetValue": 3]),
                            [Self.row(Self.oct(16), ["reps": 5])])
            == GoalStatus(type: "reach", indeterminate: true))
        #expect(Self.status(Self.lifts(["type": "reach", "targetValue": 3]), [Self.row(Self.oct(16), ["reps": 5])])
            == GoalStatus(type: "reach", indeterminate: true))
    }

    @Test func project() {
        #expect(Self.status(Self.t("project", ["goal": ["type": "reach", "targetValue": 1]]), [])
            == GoalStatus(type: "reach", met: false, progress: 0, current: 0, target: 1, direction: "increase",
                          label: "0 / 1"))
    }

    // MARK: check-trackers' rows

    @Test func latestComingDownWithACadenceOrADay() {
        let morning = Self.D(2026, 9, 18, 7, 0)
        let extras: [JSONObject] = [
            ["cadence": ["frequency": "daily"]],
            ["period": "day", "scope": "current"],
            ["cadence": ["frequency": "daily"], "period": "day", "scope": "current"],
        ]
        for extra in extras {
            let w = Self.weight(extra)
            #expect(Self.status(w, [Self.e(Self.oct(17), 718)], now: morning)
                == GoalStatus(type: "reach", met: false, progress: 1, current: 71.8, target: 70, unit: "kg",
                              direction: "decrease", label: "71.8 / 70 kg"))
            #expect(Self.status(w, [Self.e(Self.oct(17), 718), Self.e(Self.oct(18), 699)], now: morning)
                == GoalStatus(type: "reach", met: true, progress: 0.9985714285714287, current: 69.9, target: 70,
                              unit: "kg", direction: "decrease", label: "69.9 / 70 kg"))
        }
        let water = Self.t("number", ["inputMethod": "counter", "unit": "glasses",
                                      "goal": ["type": "reach", "aggregation": "sum", "targetValue": 8, "period": "day",
                                               "scope": "current", "cadence": ["frequency": "daily"]]])
        #expect(Self.status(water, [Self.e(Self.oct(18), 9)])
            == GoalStatus(type: "reach", met: true, progress: 1, current: 9, target: 8, unit: "glasses",
                          direction: "increase", label: "9 / 8 glasses"))
    }

    // MARK: Measured goals (P8.1)

    static let runGoal: JSONObject = ["type": "reach", "aggregation": "sum", "targetValue": 20_000_000,
                                      "period": "week", "scope": "current", "cadence": ["frequency": "weekly"]]

    static func mRun(_ goal: JSONObject = runGoal, did: String = me, _ extra: JSONObject = [:]) -> TrackerRef {
        let value: JSONObject = ["inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3,
                                 "goal": .object(goal)]
        return t("number", value.merging(extra) { $1 }, did: did, rkey: "run")
    }

    static let runs = [e(oct(12), 3_000_000), e(oct(14), 5_000_000), e(oct(17), 6_100_000)]

    @Test func measuredLabelsReadInTheViewersUnits() {
        let imperial = GoalEngine(cal: Self.london, viewer: Self.imperial)
        let reach = GoalStatus(type: "reach", met: false, progress: 0.705, current: 14100, target: 20000, unit: "m",
                               direction: "increase", label: "14.10 / 20 km")
        #expect(Self.status(Self.mRun(), Self.runs) == reach)
        var miles = reach
        miles.label = "8.76 / 12.43 mi"
        #expect(Self.status(Self.mRun(), Self.runs, engine: imperial) == miles)

        let limit = Self.mRun(["type": "limit", "targetValue": 10_000_000, "cadence": ["frequency": "weekly"]])
        let capped = GoalStatus(type: "limit", met: false, progress: 1, current: 14100, target: 10000, unit: "m",
                                direction: "decrease", label: "14.10 / 10 km")
        #expect(Self.status(limit, Self.runs) == capped)
        #expect(Self.status(limit, Self.runs, engine: imperial).label == "8.76 / 6.21 mi")

        let range = Self.mRun(["type": "range", "min": 5_000_000, "max": 7_000_000])
        #expect(Self.status(range, Self.runs)
            == GoalStatus(type: "range", met: true, progress: 1, current: 6100, min: 5000, max: 7000, unit: "m",
                          label: "6.10 km (5\u{2013}7)"))
        #expect(Self.status(range, Self.runs, engine: imperial).label == "3.79 mi (3.11\u{2013}4.35)")
        #expect(Self.status(range, [])
            == GoalStatus(type: "range", min: 5000, max: 7000, unit: "m", label: "(5\u{2013}7)", indeterminate: true))
        // Node: the bounds alone, in miles.
        #expect(Self.status(range, [], engine: imperial).label == "(3.11\u{2013}4.35)")

        #expect(Self.status(Self.mRun(), [])
            == GoalStatus(type: "reach", met: false, progress: 0, current: 0, target: 20000, unit: "m",
                          direction: "increase", label: "0.00 / 20 km"))
        // Node: an empty reach in miles.
        #expect(Self.status(Self.mRun(), [], engine: imperial).label == "0.00 / 12.43 mi")
        #expect(Self.status(Self.mRun(["type": "limit", "targetValue": 0, "cadence": ["frequency": "daily"]]), [])
            == GoalStatus(type: "limit", met: true, target: 0, unit: "days", direction: "decrease", label: "no logs yet"))
        #expect(Self.status(Self.mRun(["type": "streak", "cadence": ["frequency": "daily"]]),
                            [Self.e(Self.oct(18), 3_000_000)])
            == GoalStatus(type: "streak", met: true, progress: 1, current: 1, label: "1 day streak"))
    }

    @Test func aPinReadsOnlyForItsOwner() {
        let pinnedMine = Self.mRun(did: Self.me, ["unitOverride": "mi"])
        let pinnedTheirs = Self.mRun(did: Self.them, ["unitOverride": "mi"])
        #expect(Self.status(pinnedMine, Self.runs).label == "8.76 / 12.43 mi")
        #expect(Self.status(pinnedTheirs, Self.runs).label == "14.10 / 20 km")
        #expect(Self.status(pinnedTheirs, Self.runs, engine: GoalEngine(cal: Self.london, viewer: Self.imperial)).label
            == "8.76 / 12.43 mi")
        // Free text: untouched in either system.
        let free = Self.t("number", ["inputMethod": "value", "unit": "km", "scale": 1,
                                     "goal": ["type": "reach", "aggregation": "sum", "targetValue": 200]])
        let freeRuns = [Self.e(Self.oct(12), 30), Self.e(Self.oct(14), 50), Self.e(Self.oct(17), 61)]
        let expected = GoalStatus(type: "reach", met: false, progress: 0.705, current: 14.1, target: 20, unit: "km",
                                  direction: "increase", label: "14.1 / 20 km")
        #expect(Self.status(free, freeRuns) == expected)
        #expect(Self.status(free, freeRuns, engine: GoalEngine(cal: Self.london, viewer: Self.imperial)) == expected)
    }

    static func massLifts(_ goal: JSONObject) -> TrackerRef {
        t("dataset", [
            "inputMethod": "form",
            "fields": [["key": "reps", "type": "number", "scale": 0],
                       ["key": "weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1]],
            "rollups": [["key": "volume", "expr": "reps * weight", "dimension": "mass", "unit": "g"]],
            "goal": .object(goal),
        ], rkey: "l")
    }

    @Test func measuredFormColumnsAndTotals() {
        let imperial = GoalEngine(cal: Self.london, viewer: Self.imperial)
        let rows = [Self.row(Self.oct(17), ["reps": 5, "weight": 800_000]),
                    Self.row(Self.oct(18), ["reps": 5, "weight": 825_000])]
        let field = Self.massLifts(["type": "reach", "basis": "field", "key": "weight", "aggregation": "latest",
                                    "targetValue": 1_000_000])
        #expect(Self.status(field, rows)
            == GoalStatus(type: "reach", met: false, progress: 0.825, current: 82500, target: 100_000, unit: "g",
                          direction: "increase", label: "82.5 / 100 kg"))
        #expect(Self.status(field, rows, engine: imperial).label == "181.9 / 220.5 lb")
        let total = Self.massLifts(["type": "reach", "basis": "rollup", "key": "volume", "aggregation": "sum",
                                    "targetValue": 1_000_000])
        #expect(Self.status(total, rows)
            == GoalStatus(type: "reach", met: false, progress: 0.8125, current: 812_500, target: 1_000_000,
                          direction: "increase", label: "812.5 / 1,000 kg"))
        #expect(Self.status(total, rows, engine: imperial).label == "1,791.3 / 2,204.6 lb")
    }

    // MARK: Counting from the start (P9.3) and the series by day (P9.2)

    /// 04 §5.8's second NOW: Thursday 17 December 2026, noon in London.
    static let december = Date(timeIntervalSince1970: 1_797_508_800)

    static func numberTracker(_ goal: JSONObject, _ over: JSONObject = [:]) -> TrackerRef {
        let value: JSONObject = ["name": "Books", "inputMethod": "value", "unit": "books", "scale": 0,
                                 "createdAt": "2025-06-01T10:00:00Z", "goal": .object(goal)]
        return t("number", value.merging(over) { $1 }, rkey: "t1")
    }

    static let bookDays: [EntryRef] = [e("2025-09-01", 3)]
        + (1 ... 12).map { e("2026-\($0 < 10 ? "0" : "")\($0)-10", .int($0 <= 8 ? 2 : 1)) }

    /// `booksGoal(over)`: its dates are `dateToIso`'s local midnights in London.
    static func booksGoal(_ over: JSONObject = [:], without: [String] = []) -> JSONObject {
        let goal: JSONObject = [
            "type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24,
            "deadline": "2026-12-31T00:00:00.000Z", "startDate": "2026-01-01T00:00:00.000Z",
            "checkpoints": [["value": 10, "date": "2026-06-29T23:00:00.000Z"], ["value": 20, "name": "Almost there"]],
        ]
        return goal.merging(over) { $1 }.filter { !without.contains($0.key) }
    }

    static func stamp(_ key: String) -> JSONValue { .string(Dates.dayStamp(key)!) }

    static func journalOf(_ goal: JSONObject) -> TrackerRef {
        t("list", ["name": "Sketches", "inputMethod": "note", "createdAt": "2026-10-20T10:00:00Z", "goal": .object(goal)],
          rkey: "j")
    }

    static let notes = ["2026-10-25", "2026-10-28", "2026-11-02", "2026-11-05", "2026-12-01"].map { e($0, 1) }

    static func pagesOf(_ goal: JSONObject) -> TrackerRef {
        t("dataset", ["name": "Reading", "createdAt": "2026-01-01T10:00:00Z",
                      "fields": [["key": "pages", "label": "Pages", "type": "number", "unit": "pages", "scale": 0],
                                 ["key": "title", "label": "Title", "type": "text"]],
                      "goal": .object(goal)], rkey: "d")
    }

    static let pageRows = [("2026-02-01", 100), ("2026-05-01", 50), ("2026-07-01", 60), ("2026-09-01", 40)]
        .map { row($0.0, ["pages": .int($0.1)]) }

    static func clockOf(_ goal: JSONObject) -> TrackerRef {
        t("time", ["name": "Practice", "inputMethod": "clock", "createdAt": "2026-01-01T10:00:00Z", "goal": .object(goal)],
          rkey: "c")
    }

    static let sessions = [("2026-03-01", 3600), ("2026-06-30", 1800), ("2026-07-01", 1800), ("2026-07-01", 600),
                           ("2026-12-01", 3600)].map { e($0.0, .int($0.1), ["startedAt": .string("\($0.0)T10:00:00Z")]) }

    @Test func countFromDays() {
        let eng = Self.engine
        let sum: JSONObject = ["type": "reach", "aggregation": "sum", "targetValue": 24, "countFrom": "start",
                               "startDate": Self.stamp("2026-03-01")]
        let g = { (over: JSONObject, without: [String]) in Goal(raw: sum.merging(over) { $1 }.filter { !without.contains($0.key) }) }
        #expect(eng.countFromDay(g([:], [])) == "2026-03-01")
        #expect(eng.countFromDay(g(["countFrom": "all"], [])) == "")
        #expect(eng.countFromDay(g([:], ["countFrom"])) == "")
        #expect(eng.countFromDay(g(["aggregation": "latest"], [])) == "")
        #expect(eng.countFromDay(g(["aggregation": "mean"], [])) == "")
        #expect(eng.countFromDay(g(["scope": "current", "period": "week"], [])) == "")
        #expect(eng.countFromDay(Goal(raw: ["type": "streak", "countFrom": "start",
                                            "startDate": Self.stamp("2026-03-01")]), agg: "sum") == "")
        #expect(eng.countFromDay(nil) == "")
        let count = Goal(raw: ["type": "reach", "basis": "count", "targetValue": 30, "countFrom": "start",
                               "startDate": Self.stamp("2026-11-01")])
        #expect(eng.countFromDay(count, agg: "sum") == "2026-11-01")
        #expect(eng.countFromDay(count) == "")
        #expect(eng.countFromDay(g([:], ["startDate"]), agg: "sum", tracker: Self.numberTracker([:])) == "2025-06-01")
        #expect(eng.countFromDay(g([:], ["startDate"]), agg: "sum") == "")
        // An older local-midnight start reads as its own day.
        #expect(eng.countFromDay(g(["startDate": "2026-05-31T23:00:00.000Z"], [])) == "2026-06-01")
    }

    @Test func theEngineCountsFromThatDay() {
        let current = { (t: TrackerRef, entries: [EntryRef]) in
            Self.status(t, entries, now: Self.december).current
        }
        let books = { (over: JSONObject, without: [String]) in
            Self.numberTracker(Self.booksGoal(over.merging(["countFrom": "start"]) { a, _ in a }, without: without))
        }
        #expect(current(books([:], []), Self.bookDays) == 20)
        #expect(current(books(["countFrom": "all"], []), Self.bookDays) == 23)
        #expect(current(books([:], ["countFrom"]), Self.bookDays) == 23)
        #expect(current(books([:], ["startDate"]), Self.bookDays) == 23)

        let jg: JSONObject = ["type": "reach", "basis": "count", "targetValue": 10, "countFrom": "start",
                              "startDate": Self.stamp("2026-11-01"), "deadline": Self.stamp("2026-12-31")]
        #expect(current(Self.journalOf(jg), Self.notes) == 3)
        #expect(current(Self.journalOf(jg.filter { $0.key != "countFrom" }), Self.notes) == 5)
        #expect(current(Self.journalOf(jg.filter { $0.key != "startDate" }), [Self.e("2026-10-19", 1)] + Self.notes) == 5)
        #expect(Self.engine.goalSeriesDays(Self.journalOf(jg), entries: Self.notes)?.days
            == [.init(date: "2026-11-02", value: 1), .init(date: "2026-11-05", value: 1),
                .init(date: "2026-12-01", value: 1)])

        let rowsGoal: JSONObject = ["type": "reach", "basis": "count", "targetValue": 10, "countFrom": "start",
                                    "startDate": Self.stamp("2026-06-01"), "deadline": Self.stamp("2026-12-31")]
        #expect(current(Self.pagesOf(rowsGoal), Self.pageRows) == 2)
        #expect(current(Self.pagesOf(rowsGoal.merging(["countFrom": "all"]) { $1 }), Self.pageRows) == 4)
        let fieldGoal: JSONObject = ["type": "reach", "basis": "field", "key": "pages", "aggregation": "sum",
                                     "targetValue": 500, "countFrom": "start", "startDate": Self.stamp("2026-06-01"),
                                     "deadline": Self.stamp("2026-12-31")]
        #expect(current(Self.pagesOf(fieldGoal), Self.pageRows) == 100)
        #expect(current(Self.pagesOf(fieldGoal.filter { $0.key != "countFrom" }), Self.pageRows) == 250)

        let timeGoal: JSONObject = ["type": "reach", "aggregation": "sum", "targetValue": 36000, "countFrom": "start",
                                    "startDate": Self.stamp("2026-07-01"), "deadline": Self.stamp("2026-12-31")]
        #expect(current(Self.clockOf(timeGoal), Self.sessions) == 6000)
        #expect(current(Self.clockOf(timeGoal.filter { $0.key != "countFrom" }), Self.sessions) == 11400)
        #expect(Self.engine.goalSeriesDays(Self.clockOf(timeGoal), entries: Self.sessions)?.days
            == [.init(date: "2026-07-01", value: 2400), .init(date: "2026-12-01", value: 3600)])

        // A latest reading ignores it: the reading is the reading.
        let weight = Self.numberTracker(["type": "reach", "aggregation": "latest", "direction": "decrease",
                                         "targetValue": 750, "countFrom": "start", "startDate": Self.stamp("2026-10-01"),
                                         "deadline": Self.stamp("2026-12-31")], ["unit": "kg", "scale": 1])
        #expect(current(weight, [Self.e("2026-09-28", 820)]) == 82)
    }

    @Test func seriesByDay() {
        let eng = Self.engine
        let books = eng.goalSeriesDays(Self.numberTracker(Self.booksGoal()), entries: Self.bookDays)
        #expect(books?.agg == "sum")
        #expect(books?.targetScale == 0)
        #expect(books?.days.count == 13)
        #expect(books?.days.first == .init(date: "2025-09-01", value: 3))
        #expect(books?.days.last == .init(date: "2026-12-10", value: 1))
        let fromStart = eng.goalSeriesDays(Self.numberTracker(Self.booksGoal(["countFrom": "start"])), entries: Self.bookDays)
        #expect(fromStart?.days.count == 12)
        #expect(fromStart?.days.first == .init(date: "2026-01-10", value: 2))

        let wg: JSONObject = ["type": "reach", "aggregation": "latest", "direction": "decrease", "targetValue": 750,
                              "deadline": Self.stamp("2026-12-31"), "startDate": Self.stamp("2026-10-01")]
        let weights = [Self.e("2026-09-28", 820), Self.e("2026-10-15", 800), Self.e("2026-10-15", 805),
                       Self.e("2026-11-15", 790)]
        #expect(eng.goalSeriesDays(Self.numberTracker(wg, ["unit": "kg", "scale": 1]), entries: weights)
            == GoalSeries(agg: "latest", days: [.init(date: "2026-09-28", value: 82),
                                                .init(date: "2026-10-15", value: 80.5),
                                                .init(date: "2026-11-15", value: 79)], targetScale: 1))

        #expect(eng.goalSeriesDays(Self.numberTracker(["type": "reach", "aggregation": "mean", "targetValue": 3]),
                                   entries: Self.bookDays) == nil)
        #expect(eng.goalSeriesDays(Self.numberTracker(["type": "streak"]), entries: Self.bookDays) == nil)
        #expect(eng.goalSeriesDays(Self.numberTracker(Self.booksGoal()), entries: nil) == nil)
        #expect(eng.goalSeriesDays(Self.t("dataset", ["fields": [],
                                                      "goal": ["type": "reach", "basis": "field", "key": "gone"]]),
                                   entries: []) == nil)
        #expect(eng.goalSeriesDays(nil, entries: []) == nil)

        let unsorted = [Self.e("2026-03-02", 1), Self.e("2026-03-01", 2), Self.e("2026-03-02", 4), Self.e(nil, 9)]
        #expect(eng.goalSeriesDays(Self.numberTracker(["type": "reach", "aggregation": "sum", "targetValue": 10]),
                                   entries: unsorted)
            == GoalSeries(agg: "sum", days: [.init(date: "2026-03-01", value: 2), .init(date: "2026-03-02", value: 5)],
                          targetScale: 0))
        let latest = eng.goalSeriesDays(Self.numberTracker(["type": "reach", "aggregation": "latest", "targetValue": 10],
                                                           ["scale": 1]),
                                        entries: [Self.e("2026-03-02", 11), Self.e("2026-03-01", 25),
                                                  Self.e("2026-03-02", 14)])
        #expect(latest == GoalSeries(agg: "latest", days: [.init(date: "2026-03-01", value: 2.5),
                                                           .init(date: "2026-03-02", value: 1.4)], targetScale: 1))
        // The goal given wins over the tracker's own.
        let other = Goal(raw: ["type": "reach", "aggregation": "latest", "targetValue": 10])
        #expect(eng.goalSeriesDays(Self.numberTracker(["type": "reach", "aggregation": "sum"]), entries: unsorted,
                                   goal: other)?.agg == "latest")
        #expect(eng.goalSeriesDays(Self.numberTracker(["type": "reach", "aggregation": "sum"]), entries: unsorted,
                                   goal: nil) == nil)
    }

    // MARK: The differential's rows (K2.2d; Node 22, London unless named)

    static let quit = t("number", ["goal": ["type": "limit", "targetValue": 0, "cadence": ["frequency": "daily"]]])

    @Test func quitsCountWholeLocalDays() {
        // Across the October change (a 25-hour day) and the March one (23 hours): two days.
        #expect(Self.status(Self.quit, [Self.e("2026-10-24", 2)], now: Self.D(2026, 9, 26, 8))
            == GoalStatus(type: "limit", met: true, current: 2, target: 0, unit: "days", direction: "decrease",
                          label: "2 days clean"))
        #expect(Self.status(Self.quit, [Self.e("2026-03-28", 1)], now: Self.D(2026, 2, 30, 0, 30)).label == "2 days clean")
        // A key V8 reads as a month reads its 1st.
        #expect(Self.status(Self.quit, [Self.e("2026-10", 1)]).current == 17)
        // The greatest key as a string, not the last entry: "junk" sorts after
        // every day and reads no day, so NaN (`Math.max(0, NaN)`).
        let junk = Self.status(Self.quit, [Self.e("junk", 1), Self.e("2026-10-01", 1)])
        #expect(junk.current?.isNaN == true)
        #expect(junk.label == "NaN days clean")
        #expect(junk.met == true)
        #expect(Self.status(Self.quit, [Self.e(Self.oct(17), 1), Self.e(Self.oct(10), 3)]).label == "1 days clean")
    }

    /// Santiago's 6 September 2026 starts at 01:00: the day is 23 hours long.
    @Test func santiagoSkipsAMidnight() {
        let cal = JSCalendar(timeZone: TimeZone(identifier: "America/Santiago")!)
        let eng = GoalEngine(cal: cal, viewer: Self.metric)
        #expect(Self.status(Self.quit, [Self.e("2026-09-05", 1)], now: cal.make(2026, 8, 7, 12), engine: eng).current == 2)
        #expect(Self.status(Self.quit, [Self.e("2026-09-06", 1)], now: cal.make(2026, 8, 7, 0, 30), engine: eng).label
            == "1 days clean")
        let streak = Self.t("number", ["goal": ["type": "streak", "cadence": ["frequency": "daily"]]])
        #expect(Self.status(streak, ["2026-09-04", "2026-09-05", "2026-09-06", "2026-09-07"].map { Self.e($0, 1) },
                            now: cal.make(2026, 8, 7, 20), engine: eng)
            == GoalStatus(type: "streak", met: true, progress: 1, current: 4, label: "4 day streak"))
        let sum: JSONObject = ["type": "reach", "aggregation": "sum", "countFrom": "start"]
        #expect(eng.countFromDay(Goal(raw: sum.merging(["startDate": "2026-09-06T04:00:00.000Z"]) { $1 })) == "2026-09-06")
        #expect(eng.countFromDay(Goal(raw: sum), agg: "sum",
                                 tracker: Self.t("number", ["createdAt": "2026-09-06T03:30:00Z"])) == "2026-09-05")
    }

    @Test func rawCadences() {
        let st = { (c: JSONValue) in Self.t("number", ["goal": ["type": "streak", "cadence": c]]) }
        let ones = (14 ... 18).map { Self.e(Self.oct($0), 1) }
        let five = GoalStatus(type: "streak", met: true, progress: 1, current: 5, label: "5 day streak")
        // C-179: the words table reads own keys only (the JS prints
        // "5 function toString() { [native code] } streak").
        #expect(Self.status(st(["frequency": "toString"]), ones) == five)
        // An array reads as its string for the word, but walks days.
        var weeks = five
        weeks.label = "5 week streak"
        #expect(Self.status(st(["frequency": ["weekly"]]), ones) == weeks)
        #expect(Self.status(st(["frequency": 5, "timesPerPeriod": 2]), ones)
            == GoalStatus(type: "streak", met: false, progress: 0.5, current: 0, label: "0 day streak"))
        #expect(Self.status(st(["frequency": "daily", "timesPerPeriod": "Infinity"]), ones)
            == GoalStatus(type: "streak", met: false, progress: 0, current: 0, label: "0 day streak"))
        #expect(Self.status(st(["frequency": "weekly", "timesPerPeriod": 2.7]), ones)
            == GoalStatus(type: "streak", met: true, progress: 1, current: 1, label: "1 week streak"))
        #expect(Self.status(st(["frequency": "daily", "rate": "Infinity"]), ones)
            == GoalStatus(type: "streak", met: false, progress: 0, current: 100, target: .infinity, unit: "%",
                          label: "100% of days (goal Infinity%)"))
        #expect(Self.status(st(["frequency": "weekly", "rate": 70.9, "timesPerPeriod": 3]), ones)
            == GoalStatus(type: "streak", met: true, progress: 1, current: 100, target: 70, unit: "%",
                          label: "100% of weeks (goal 70%)"))
        // A cadence that isn't an object is none: daily.
        #expect(Self.status(st("weekly"), ones) == five)
        // A time streak counts sessions, a 0 and a null among them.
        #expect(Self.status(Self.t("time", ["goal": ["type": "streak", "cadence": ["frequency": "daily"]]]),
                            [Self.e(Self.oct(17), 1), Self.e(Self.oct(18), 0), Self.e(Self.oct(18), .null)])
            == GoalStatus(type: "streak", met: true, progress: 1, current: 2, label: "2 day streak"))
    }

    @Test func rawGoalFields() {
        let km = { (g: JSONObject) in Self.t("number", ["unit": "km", "scale": 1, "goal": .object(g)]) }
        let runs = [Self.e(Self.oct(9), 75), Self.e(Self.oct(15), 80), Self.e(Self.oct(17), 61)]
        // An aggregation that isn't exactly 'sum' or 'mean' is a latest
        // reading, though not 'latest' itself, so the week still windows it.
        let thisWeek = GoalStatus(type: "reach", met: false, progress: 0.305, current: 6.1, target: 20, unit: "km",
                                  direction: "increase", label: "6.1 / 20 km")
        for agg: JSONValue in [["sum"], "avg"] {
            #expect(Self.status(km(["type": "reach", "aggregation": agg, "targetValue": 200, "period": "week",
                                    "scope": "current"]), runs) == thisWeek)
        }
        #expect(Self.status(km(["type": 5, "targetValue": 200]), runs) == GoalStatus(type: "5", indeterminate: true))
        // Anything but 'increase' comes down; the shape echoes it as text.
        #expect(Self.status(Self.t("number", ["unit": 5, "goal": ["type": "reach", "direction": 1, "targetValue": 70]]), runs)
            == GoalStatus(type: "reach", met: true, progress: 0.8714285714285714, current: 61, target: 70, unit: "5",
                          direction: "1", label: "61 / 70 5"))
        #expect(Self.status(km(["type": "reach", "aggregation": "sum", "targetValue": "200", "startValue": "x"]), runs)
            == GoalStatus(type: "reach", met: true, progress: 1, current: 21.6, target: 20, unit: "km",
                          direction: "increase", label: "21.6 / 20 km"))
        let badMin = Self.status(km(["type": "range", "min": "x", "max": "90"]), runs)
        #expect(badMin.min?.isNaN == true)
        #expect(badMin.max == 9)
        #expect(badMin.met == false)
        #expect(badMin.progress == 0)
        #expect(badMin.label == "6.1 km (\u{2013}9)")
        // The last entry only: null reads 0, absent reads no reading.
        #expect(Self.status(km(["type": "range", "min": 0]), runs + [Self.e(Self.oct(18), .null)])
            == GoalStatus(type: "range", met: true, progress: 1, current: 0, min: 0, unit: "km", label: "0 km (0\u{2013})"))
        #expect(Self.status(km(["type": "range", "min": 0]), runs + [Self.e(Self.oct(18), nil)])
            == GoalStatus(type: "range", min: 0, unit: "km", label: "km (0\u{2013})", indeterminate: true))
        #expect(Self.status(Self.t("number", ["scale": 1]), runs + [Self.e(Self.oct(18), .null)]) == GoalStatus(current: 0))
        #expect(Self.status(Self.t("list", [:]), runs) == GoalStatus())
        // A negative cap; negative values never count.
        let below = Self.t("number", ["goal": ["type": "limit", "targetValue": -5]])
        #expect(Self.status(below, [Self.e(Self.oct(18), 3)])
            == GoalStatus(type: "limit", met: false, progress: 0, current: 3, target: -5, direction: "decrease",
                          label: "3 / -5"))
        #expect(Self.status(below, [Self.e(Self.oct(18), -3)])
            == GoalStatus(type: "limit", met: false, progress: 1, current: 0, target: -5, direction: "decrease",
                          label: "0 / -5"))
        let clock = { (g: JSONObject) in Self.t("time", ["goal": .object(g)]) }
        #expect(Self.status(clock(["type": "reach", "aggregation": "sum", "targetValue": 90]),
                            [Self.e(Self.oct(18), 1.5), Self.e(Self.oct(18), 59)])
            == GoalStatus(type: "reach", met: false, progress: 0.6722222222222223, current: 60.5, target: 90,
                          direction: "increase", label: "1m / 1m"))
        #expect(Self.status(clock(["type": "reach", "aggregation": "mean", "targetValue": 3600]),
                            [Self.e(Self.oct(17), 1800), Self.e(Self.oct(18), 3600), Self.e(Self.oct(18), 600)])
            == GoalStatus(type: "reach", met: false, progress: 0.8333333333333334, current: 3000, target: 3600,
                          direction: "increase", label: "50m / 1h"))
        let lifts = { (g: JSONObject, fields: JSONValue) in
            Self.t("dataset", ["fields": fields, "goal": .object(g),
                               "rollups": [["key": "volume", "expr": "reps * weight"], ["key": "broken", "expr": "reps *"]]])
        }
        let liftFields: JSONValue = [["key": "reps", "type": "number"], ["key": "weight", "type": "number", "scale": 1, "unit": "kg"]]
        let rows = [Self.row(Self.oct(17), ["reps": 5, "weight": 800]), Self.row(Self.oct(18), ["reps": 3])]
        // A total that doesn't parse is no series: 0.
        #expect(Self.status(lifts(["type": "reach", "basis": "rollup", "key": "broken", "aggregation": "sum",
                                   "targetValue": 10], liftFields), rows)
            == GoalStatus(type: "reach", met: false, progress: 0, current: 0, target: 10, direction: "increase",
                          label: "0 / 10"))
        // A string scale is 0.
        #expect(Self.status(lifts(["type": "reach", "basis": "field", "key": "weight", "aggregation": "latest",
                                   "targetValue": 1000], [["key": "weight", "type": "number", "scale": "1", "unit": "kg"]]), rows)
            == GoalStatus(type: "reach", met: false, progress: 0.8, current: 800, target: 1000, unit: "kg",
                          direction: "increase", label: "800 / 1000 kg"))
    }

    @Test func rawSeries() {
        let eng = Self.engine
        // JS echoes the column's raw scale (2.7); every reader clamps it.
        #expect(eng.goalSeriesDays(Self.t("dataset", ["fields": [["key": "weight", "type": "number", "scale": 2.7]],
                                                      "goal": ["type": "reach", "basis": "field", "key": "weight",
                                                               "aggregation": "sum", "targetValue": 1000]]),
                                   entries: [Self.row(Self.oct(17), ["reps": 5, "weight": 800]), Self.row(Self.oct(18), ["reps": 3])])
            == GoalSeries(agg: "sum", days: [.init(date: Self.oct(17), value: 8)], targetScale: 2))
        let km = { (agg: JSONValue) in
            Self.t("number", ["unit": "km", "scale": 1, "goal": ["type": "reach", "aggregation": agg, "targetValue": 10]])
        }
        let runs = [Self.e(Self.oct(9), 75), Self.e(Self.oct(15), 80), Self.e(Self.oct(17), 61)]
        let days: [GoalSeries.Day] = [.init(date: Self.oct(9), value: 7.5), .init(date: Self.oct(15), value: 8),
                                      .init(date: Self.oct(17), value: 6.1)]
        #expect(eng.goalSeriesDays(km("avg"), entries: runs) == GoalSeries(agg: "avg", days: days, targetScale: 1))
        // A latest day reads its last value, a null one 0.
        var zero = days
        zero[2].value = 0
        #expect(eng.goalSeriesDays(km(5), entries: runs + [Self.e(Self.oct(17), .null)])
            == GoalSeries(agg: "5", days: zero, targetScale: 1))
        #expect(eng.goalSeriesDays(Self.t("project", ["scale": 2, "goal": ["type": "reach", "targetValue": 10]]),
                                   entries: [Self.e("2026-10-02", 150), Self.e("", 3), Self.e("2026-10-01", "x")])
            == GoalSeries(agg: "latest", days: [.init(date: "2026-10-01", value: 0), .init(date: "2026-10-02", value: 1.5)],
                          targetScale: 2))
    }

    @Test func countFromRawStarts() {
        let sum: JSONObject = ["type": "reach", "aggregation": "sum", "countFrom": "start"]
        let g = { (start: JSONValue) in Goal(raw: sum.merging(["startDate": start]) { $1 }) }
        // A number isn't a date here (JS: "2001-05-01", V8's legacy parse of
        // "5"; `Dates.isoToDate` refuses the forms 01's `JSDate` does, 04 §2.12.1).
        #expect(Self.engine.countFromDay(g(5)) == "")
        #expect(Self.engine.countFromDay(g(["2026-10-01T12:00:00.000Z"])) == "2026-10-01")
        #expect(Self.engine.countFromDay(g("2026-02-31T12:00:00Z")) == "2026-02-31")
        #expect(Self.engine.countFromDay(g("junk"), tracker: Self.t("number", ["createdAt": "2026-10-15T23:30:00Z"]))
            == "2026-10-16")
        #expect(Self.engine.countFromDay(g("2026-10-01T12:00:00.000Z"), agg: "") == "")
    }

    @Test func moreMeasuredLabels() {
        let eng = GoalEngine(cal: Self.london, viewer: Self.imperial)
        let swimFields: JSONValue = [["key": "distance", "type": "number", "dimension": "distance", "unit": "m", "scale": 3],
                                     ["key": "moving", "type": "duration", "unit": "s", "scale": 0]]
        let swim = { (g: JSONObject) in
            Self.t("dataset", ["entryMode": "workout", "sport": "swim", "fields": swimFields, "goal": .object(g)])
        }
        let swims = [Self.row(Self.oct(17), ["distance": 1_500_000, "moving": 1800]),
                     Self.row(Self.oct(18), ["distance": 1_000_000, "moving": 1500])]
        // A swim reads yards in imperial (its sport's units, not a pin).
        #expect(Self.status(swim(["type": "reach", "basis": "field", "key": "distance", "aggregation": "sum",
                                  "targetValue": 5_000_000]), swims, engine: eng)
            == GoalStatus(type: "reach", met: false, progress: 0.5, current: 2500, target: 5000, unit: "m",
                          direction: "increase", label: "2,734 / 5,468 yd"))
        // Moving time is a duration column: never measured.
        #expect(Self.status(swim(["type": "reach", "basis": "field", "key": "moving", "aggregation": "sum",
                                  "targetValue": 18000]), swims, engine: eng)
            == GoalStatus(type: "reach", met: false, progress: 0.18333333333333332, current: 3300, target: 18000,
                          unit: "s", direction: "increase", label: "3300 / 18000 s"))
        let amount = { (dim: String, unit: String, scale: Int, extra: JSONObject, g: JSONObject) -> TrackerRef in
            let value: JSONObject = ["inputMethod": "value", "dimension": .string(dim), "unit": .string(unit),
                                     "scale": .int(scale), "goal": .object(g)]
            return Self.t("number", value.merging(extra) { $1 })
        }
        #expect(Self.status(amount("volume", "ml", 1, [:], ["type": "limit", "targetValue": 20000,
                                                            "cadence": ["frequency": "daily"]]),
                            [Self.e(Self.oct(18), 5000)], engine: eng)
            == GoalStatus(type: "limit", met: true, progress: 0.25, current: 500, target: 2000, unit: "ml",
                          direction: "decrease", label: "16.9 / 67.6 fl oz"))
        #expect(Self.status(amount("temperature", "\u{B0}C", 2, [:], ["type": "range", "min": 3650, "max": 3750]),
                            [Self.e(Self.oct(18), 3690)], engine: eng)
            == GoalStatus(type: "range", met: true, progress: 1, current: 36.9, min: 36.5, max: 37.5, unit: "\u{B0}C",
                          label: "98.4 \u{B0}F (97.7\u{2013}99.5)"))
        let badMin = Self.status(amount("distance", "m", 3, [:], ["type": "range", "min": "x", "max": 7_000_000]),
                                 [Self.e(Self.oct(18), 6_100_000)], engine: eng)
        #expect(badMin.min?.isNaN == true)
        #expect(badMin.label == "3.79 mi (\u{2013}4.35)")
        // A connected amount and a counter never measure.
        let sum: JSONObject = ["type": "reach", "aggregation": "sum", "targetValue": 20_000_000]
        let plain = GoalStatus(type: "reach", met: false, progress: 0.305, current: 6100, target: 20000, unit: "m",
                               direction: "increase", label: "6100 / 20000 m")
        #expect(Self.status(amount("distance", "m", 3, ["connection": ["collection": "x.y"]], sum),
                            [Self.e(Self.oct(18), 6_100_000)], engine: eng) == plain)
        #expect(Self.status(amount("distance", "m", 3, ["inputMethod": "counter"], sum),
                            [Self.e(Self.oct(18), 6_100_000)], engine: eng) == plain)
    }

    // MARK: Node, from the verify pass's differential run

    @Test func signedZeros() {
        let reach = { (direction: String, target: Int) in
            Self.t("number", ["scale": 1, "goal": ["type": "reach", "aggregation": "latest", "direction": .string(direction),
                                                    "targetValue": .int(target)]])
        }
        // `0 / -3.6` is -0 before the clamp; `Math.max(0, -0)` is +0. (`==`
        // can't tell the two apart, so the sign is read.)
        let down = Self.status(reach("decrease", 36), [Self.e(Self.oct(18), 0)])
        #expect(down == GoalStatus(type: "reach", met: true, progress: 0, current: 0, target: 3.6,
                                   direction: "decrease", label: "0 / 3.6"))
        #expect(down.progress?.sign == .plus)
        let up = Self.status(reach("increase", -36), [Self.e(Self.oct(18), 0)])
        #expect(up == GoalStatus(type: "reach", met: true, progress: 0, current: 0, target: -3.6,
                                 direction: "increase", label: "0 / -3.6"))
        #expect(up.progress?.sign == .plus)
        // A -0 built in code stays -0 in the shape, as the JS keeps a parsed
        // one (a -0 decoded from JSON is `.int(0)` here, 01 §4.2).
        let range = Self.status(Self.t("number", ["scale": 1, "goal": ["type": "range", "min": .double(-0.0), "max": 5]]),
                                [Self.e(Self.oct(18), .double(-0.0))])
        #expect(range == GoalStatus(type: "range", met: true, progress: 1, current: 0, min: 0, max: 0.5,
                                    label: "0  (0\u{2013}0.5)"))
        #expect(range.min?.sign == .minus)
        #expect(range.current?.sign == .minus)
        // C-179: prototype members are no words (the JS prints
        // "2 [object Object] streak" and "2 function Object() { [native code] } streak").
        for word in ["__proto__", "constructor", "hasOwnProperty"] {
            let st = Self.t("number", ["goal": ["type": "streak", "cadence": ["frequency": .string(word)]]])
            #expect(Self.status(st, [Self.e(Self.oct(17), 1), Self.e(Self.oct(18), 1)])
                == GoalStatus(type: "streak", met: true, progress: 1, current: 2, label: "2 day streak"))
        }
    }
}
