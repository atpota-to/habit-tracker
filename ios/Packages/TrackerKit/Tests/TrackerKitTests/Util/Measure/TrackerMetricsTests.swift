// TrackerMetrics: `src/utils/trackerMetrics.js` (docs/ios/port/07-utils-units-metrics.md
// §2.5, §3.5, vectors §5.5; check-metrics.mjs) and 09 §5.5.8's "With 07"
// rows (a sport's default metrics). Computed by Node 22, `TZ=Europe/London`,
// en-US.

import Foundation
import Testing
@testable import TrackerKit

/// check-metrics.mjs's trackers and entries.
enum MetricFixtures {
    static let me = "did:plc:me"
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let en = Locale(identifier: "en_US")
    static let now = at("2026-10-18T20:20:00Z")
    static let later = at("2026-10-20T09:00:00Z")
    static let tm = TrackerMetrics(cal: london, locale: en, words: DateWords(locale: en, cal: london))

    static func at(_ iso: String) -> Date { JSDate.parse(iso, cal: london)! }

    static func tracker(_ substrate: String, _ rkey: String, _ value: JSONObject, _ extra: JSONObject = [:]) -> TrackerRef {
        TrackerRef(uri: "at://\(me)/to.atpota.tracker.\(substrate)/\(rkey)", rkey: rkey,
                   collection: "to.atpota.tracker.\(substrate)", value: value.merging(extra) { $1 })
    }
    static func entry(_ rkey: String, _ value: JSONObject) -> EntryRef {
        EntryRef(uri: "at://\(me)/to.atpota.tracker.entry/\(rkey)", rkey: rkey, collection: "to.atpota.tracker.entry",
                 value: value)
    }
    static func day(_ date: String, _ value: JSONValue, at time: String = "07:00") -> EntryRef {
        entry(date + time, ["date": .string(date), "value": value, "createdAt": .string("\(date)T\(time):00Z")])
    }
    static func m(_ over: JSONObject = [:]) -> MetricDef {
        let base: JSONObject = ["key": "m", "label": "A metric", "basis": "value", "aggregation": "sum", "period": "week"]
        return MetricDef(raw: base.merging(over) { $1 })
    }
    /// Without the keys named.
    static func without(_ metric: MetricDef, _ keys: String...) -> MetricDef {
        MetricDef(raw: metric.raw.filter { !keys.contains($0.key) })
    }

    static let runDays: [(String, Double)] = [
        ("2025-12-31", 21.1), ("2026-09-30", 8), ("2026-10-05", 10), ("2026-10-11", 6), ("2026-10-12", 5),
        ("2026-10-14", 4.5), ("2026-10-18", 7.2),
    ]
    static func freeRun(_ extra: JSONObject = [:]) -> TrackerRef {
        tracker("number", "3krun", ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1], extra)
    }
    static let freeRuns = runDays.map { day($0.0, .int(Int(jsRound($0.1 * 10)))) }
    static func metreRun(_ extra: JSONObject = [:]) -> TrackerRef {
        tracker("number", "3krunm", ["name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3],
                extra)
    }
    static let metreRuns = runDays.map { day($0.0, .int(Int(jsRound($0.1 * 1_000_000)))) }

    static let focus = tracker("time", "3kwork", ["name": "Focus", "inputMethod": "clock", "categories": ["Deep work", "Admin"]])
    static func session(_ date: String, _ hh: String, _ secs: Int, _ choice: String) -> EntryRef {
        entry("\(date)\(hh)", [
            "date": .string(date), "value": .int(secs), "choice": .string(choice), "startedAt": .string("\(date)T\(hh):00:00Z"),
            "endedAt": .string("\(date)T\(hh):59:00Z"), "createdAt": .string("\(date)T\(hh):59:00Z"),
        ])
    }
    static let sessions = [
        session("2026-10-10", "09", 7200, "Deep work"), session("2026-10-12", "09", 3600, "Deep work"),
        session("2026-10-12", "14", 1800, "Admin"), session("2026-10-14", "10", 5400, "Deep work"),
        session("2026-10-18", "08", 2700, "Deep work"),
        entry("novalue", ["date": "2026-10-15", "choice": "Admin", "createdAt": "2026-10-15T10:00:00Z"]),
    ]

    static func strength(_ weight: JSONObject, _ total: JSONObject, rkey: String = "3kgym") -> TrackerRef {
        let w: JSONObject = ["key": "weight", "label": "Weight", "type": "number", "scale": 1]
        let v: JSONObject = ["key": "volume", "label": "Volume", "expr": "sets * reps * weight"]
        return tracker("dataset", rkey, [
            "name": "Strength", "inputMethod": "form",
            "fields": [
                ["key": "exercise", "label": "Exercise", "type": "text"],
                ["key": "sets", "label": "Sets", "type": "number", "scale": 0],
                ["key": "reps", "label": "Reps", "type": "number", "scale": 0], .object(w.merging(weight) { $1 }),
            ],
            "rollups": [.object(v.merging(total) { $1 })],
        ])
    }
    static let gym = strength(["dimension": "mass", "unit": "g"], ["dimension": "mass", "unit": "g"])
    static let gymKg = strength(["unit": "kg"], ["unit": "kg", "scale": 0], rkey: "3kgymfree")
    static func lift(_ date: String, _ hh: String, _ exercise: String, _ sets: Int, _ reps: Int, _ kg: Int?,
                     by factor: Int) -> EntryRef {
        var fields: [JSONValue] = [
            ["key": "exercise", "text": .string(exercise)], ["key": "sets", "value": .int(sets)],
            ["key": "reps", "value": .int(reps)],
        ]
        if let kg { fields.append(["key": "weight", "value": .int(kg * factor)]) }
        return entry("\(date)\(hh)\(exercise)", [
            "date": .string(date), "createdAt": .string("\(date)T\(hh):00:00Z"), "fields": .array(fields),
        ])
    }
    static func lifts(by factor: Int) -> [EntryRef] {
        [("2026-10-05", "18", "Squat", 3, 5, 95), ("2026-10-12", "18", "Squat", 3, 5, 100),
         ("2026-10-12", "19", "Bench", 3, 5, 60), ("2026-10-15", "18", "Squat", 3, 5, 105),
         ("2026-10-15", "19", "Pull-up", 3, 8, nil as Int?)].map { lift($0.0, $0.1, $0.2, $0.3, $0.4, $0.5, by: factor) }
    }
    static let gymRows = lifts(by: 10_000)
    static let gymKgRows = lifts(by: 10)

    static let distance: JSONObject = ["key": "distance", "label": "Distance", "type": "number", "dimension": "distance",
                                       "unit": "m", "scale": 3]
    static func ride(_ time: JSONObject = [:], name: String = "Ride", more: [JSONValue] = []) -> TrackerRef {
        let base: JSONObject = ["key": "time", "label": "Moving time", "type": "duration", "unit": "min", "scale": 0]
        return tracker("dataset", "3kride", [
            "name": .string(name), "inputMethod": "form",
            "fields": .array([.object(distance), .object(base.merging(time) { $1 }),
                              ["key": "hr", "label": "Heart rate", "type": "number", "unit": "bpm", "scale": 0]] + more),
        ])
    }
    static func trip(_ date: String, _ km: Int?, _ min: Int?, _ more: [JSONValue] = []) -> EntryRef {
        var fields: [JSONValue] = []
        if let km { fields.append(["key": "distance", "value": .int(km * 1_000_000)]) }
        if let min { fields.append(["key": "time", "value": .int(min)]) }
        return entry("\(date)\(km ?? 0)", [
            "date": .string(date), "createdAt": .string("\(date)T08:00:00Z"), "fields": .array(fields + more),
        ])
    }
    static let trips = [trip("2026-10-12", 30, 70), trip("2026-10-14", 20, 50), trip("2026-10-15", 10, nil),
                        trip("2026-10-16", nil, 30)]
    static let pace = m(["key": "pace", "basis": "ratio", "field": "time", "over": "distance", "period": "all"])
    static let speed = m(["key": "speed", "basis": "ratio", "field": "distance", "over": "time", "period": "all"])

    static func workout(_ sport: String?, _ name: String = "Training") -> TrackerRef {
        var value: JSONObject = [
            "name": .string(name), "inputMethod": "form", "entryMode": "workout",
            "fields": [
                .object(distance), ["key": "moving", "label": "Moving time", "type": "duration", "unit": "s", "scale": 0],
                ["key": "hr", "label": "Average heart rate", "type": "number", "unit": "bpm", "scale": 0],
            ],
        ]
        value["sport"] = sport.map(JSONValue.string)
        return tracker("dataset", "3k\(sport ?? "x")", value)
    }
    static let swim = workout("swim", "Pool swims"), erg = workout("row", "Erg"), running = workout("run", "Running")
    static func lap(_ date: String, _ m: Int, _ s: Int) -> EntryRef {
        entry("\(date)\(m)", [
            "date": .string(date), "createdAt": .string("\(date)T08:00:00Z"),
            "fields": [["key": "distance", "value": .int(m * 1000)], ["key": "moving", "value": .int(s)]],
        ])
    }
    static let wpace = m(["key": "pace", "basis": "ratio", "field": "moving", "over": "distance"])

    static let overnight = tracker("number", "3ktemp", [
        "name": "Overnight", "inputMethod": "value", "dimension": "temperature", "unit": "°C", "scale": 2,
    ])
    static let nights = [day("2026-10-12", 200), day("2026-10-13", -150), day("2026-10-18", 580)]

    static let metric = UnitsViewer(system: .metric, did: nil)
    static let imperial = UnitsViewer(system: .imperial, did: nil)
}

@Suite struct TrackerMetricsTests {
    typealias F = MetricFixtures
    typealias T = TrackerMetrics
    private let metric = MetricFixtures.metric
    private let imperial = MetricFixtures.imperial

    private func m(_ over: JSONObject = [:]) -> MetricDef { F.m(over) }
    private func field(_ key: String, _ over: JSONObject = [:]) -> MetricDef {
        m(["basis": "field", "field": .string(key)].merging(over) { $1 })
    }
    private func ratio(_ a: String, _ b: String, _ over: JSONObject = [:]) -> MetricDef {
        m(["basis": "ratio", "field": .string(a), "over": .string(b), "period": "all"].merging(over) { $1 })
    }
    private let volume = MetricFixtures.m(["basis": "rollup", "field": "volume"])
    private func goal(_ target: JSONValue, _ direction: String? = "increase") -> JSONValue {
        var g: JSONObject = ["type": "reach", "targetValue": target]
        if let direction { g["direction"] = .string(direction) }
        return .object(g)
    }
    private func derive(_ t: TrackerRef, _ entries: [EntryRef]?, _ metric: MetricDef?, now: Date = MetricFixtures.now,
                        live: LiveSession? = nil, _ system: UnitSystem = .metric, owner: Bool? = nil) -> DerivedMetric {
        F.tm.deriveMetric(t, entries, metric, now: now, live: live, FigureOpts(system: system, owner: owner),
                          viewer: self.metric)
    }

    // MARK: 5.5.1 The vocabulary, offers, windows, problems, kinds

    @Test func vocabulary() {
        #expect(T.maxMetrics == 8 && T.ratioScale == 6)
        #expect(T.bases.map(\.rawValue) == ["value", "field", "rollup", "count", "ratio"])
        #expect(T.aggregations.map(\.rawValue) == ["sum", "mean", "max", "min", "latest", "count"])
        #expect(T.periods.map(\.rawValue) == ["day", "week", "month", "year", "all"])
        #expect(T.substrates == [.number, .time, .dataset])
        #expect(T.basesFor == [.number: [.value, .count], .time: [.value, .count],
                               .dataset: [.field, .rollup, .count, .ratio]])
        #expect(T.periods.map { T.periodWords[$0] } == ["today", "this week", "this month", "this year", "all time"])
        #expect(T.periodOptions.map { "\($0.id.rawValue) \($0.label)" }
            == ["day Today", "week This week", "month This month", "year This year", "all All time"])
        #expect(T.aggregationOptions.map { "\($0.id.rawValue) \($0.label)" }
            == ["sum Total", "mean Average", "max Most", "min Least", "latest Latest"])
        #expect(T.impliedAggregation == [.count: .count, .ratio: .sum])
        #expect(T.seriesLength == [.day: 7, .week: 8, .month: 6, .year: 5, .all: 12])
    }

    @Test(.enabled(if: LexiconSet.insideRepo())) func lexiconVocabulary() throws {
        let lexicons = try #require(try LexiconSet.load())
        let copies = ["number", "time", "dataset"].map { dig(lexicons.doc($0), "defs", "metric") }
        #expect(copies[0] != nil && copies.allSatisfy { $0 == copies[0] })
        func known(_ key: String) -> [String]? {
            dig(copies[0], "properties", key, "knownValues")?.arrayValue?.compactMap(\.stringValue)
        }
        #expect(known("basis") == T.bases.map(\.rawValue))
        #expect(known("aggregation") == T.aggregations.map(\.rawValue))
        #expect(known("period") == T.periods.map(\.rawValue))
        for short in ["number", "time", "dataset"] {
            #expect(dig(lexicons.doc(short), "defs", "main", "record", "properties", "metrics", "maxLength") == 8)
        }
    }

    @Test func offers() {
        #expect(["value", "counter", "timer", nil].allSatisfy { T.metricsOfferedFor(.number, inputMethod: $0) })
        #expect(!T.metricsOfferedFor(.number, inputMethod: "toggle") && !T.metricsOfferedFor(.number, inputMethod: "rating"))
        #expect(T.metricsOfferedFor(.time, inputMethod: "clock") && T.metricsOfferedFor(.dataset, inputMethod: nil))
        for s in [Substrate.list, .game, .project, nil] { #expect(!T.metricsOfferedFor(s, inputMethod: "value")) }
        #expect(!T.offersMetrics(nil) && T.offersMetrics(F.tracker("number", "c", ["inputMethod": "counter"])))
    }

    @Test func metricsOf() {
        func read(_ list: JSONValue, _ input: String = "value") -> [String] {
            T.metricsOf(F.tracker("number", "x", ["inputMethod": .string(input), "metrics": list])).map { $0.key ?? "?" }
        }
        #expect(read(.array((0 ..< 10).map { ["key": .string("k\($0)")] })) == (0 ..< 8).map { "k\($0)" })
        #expect(read([1, .null, ["key": "a"], "x", ["key": "b"]]) == ["a", "b"])
        #expect(read("nope") == [] && read([["key": "a"]], "toggle") == [])
    }

    @Test func windows() {
        func w(_ period: String?, _ now: Date) -> String {
            F.tm.metricWindow(period, now: now).map { "\($0.from) \($0.to)" } ?? "nil"
        }
        #expect(["day", "week", "month", "year"].map { w($0, F.now) } == [
            "2026-10-18 2026-10-18", "2026-10-12 2026-10-18", "2026-10-01 2026-10-31", "2026-01-01 2026-12-31",
        ])
        #expect(["day", "week", "month", "year"].map { w($0, F.later) } == [
            "2026-10-20 2026-10-20", "2026-10-19 2026-10-25", "2026-10-01 2026-10-31", "2026-01-01 2026-12-31",
        ])
        #expect(w("week", F.at("2026-10-11T23:30:00Z")) == "2026-10-12 2026-10-18")
        #expect(w("week", F.at("2026-10-25T23:30:00Z")) == "2026-10-19 2026-10-25")
        #expect(w("month", F.at("2028-02-10T12:00:00Z")) == "2028-02-01 2028-02-29")
        #expect(w("all", F.now) == "nil" && w("bogus", F.now) == "nil" && w(nil, F.now) == "nil")
    }

    @Test func problems() {
        func p(_ t: TrackerRef, _ metric: MetricDef?) -> String {
            T.metricProblem(t, metric).map { "\($0.code.rawValue) \($0.name)" } ?? "nil"
        }
        let run = F.freeRun()
        #expect(p(run, m()) == "nil" && p(run, MetricDef(json: "x")) == "basis " && p(run, nil) == "basis ")
        #expect(p(F.tracker("number", "t", ["inputMethod": "toggle"]), m()) == "input toggle")
        #expect(p(F.tracker("list", "l", ["inputMethod": "note"]), m()) == "input note")
        #expect(p(run, m(["basis": "field"])) == "basis field")
        #expect(p(run, m(["period": "fortnight"])) == "period fortnight")
        #expect(p(run, m(["aggregation": "median"])) == "aggregation median")
        #expect(p(run, m(["basis": "count", "aggregation": "median"])) == "nil" && p(run, m(["aggregation": "count"])) == "nil")
        #expect(p(run, m(["choice": "x"])) == "choice x" && p(run, m(["choice": ""])) == "nil")
        #expect(p(F.focus, m(["choice": "Admin"])) == "nil" && p(F.focus, m(["choice": "Email"])) == "choice Email")
        #expect(p(F.ride(), field("cadence")) == "field cadence" && p(F.gym, field("exercise")) == "field exercise")
        #expect(p(F.ride(), field("time")) == "nil" && p(F.gym, volume) == "nil")
        #expect(p(F.gym, m(["basis": "rollup", "field": "nope"])) == "rollup nope")
        #expect(p(F.ride(), ratio("nope", "distance")) == "field nope" && p(F.ride(), ratio("time", "nope")) == "over nope")
        #expect(p(F.ride(), MetricDef(raw: F.pace.raw.merging(["aggregation": "median"]) { $1 })) == "nil")
        #expect(p(F.overnight, m()) == "aggregation sum")
        #expect(p(F.overnight, m(["aggregation": "mean"])) == "nil" && p(F.overnight, m(["basis": "count"])) == "nil")
        #expect(p(F.tracker("number", "c", ["inputMethod": "value", "unit": "C", "scale": 1]), m()) == "nil")
        #expect(T.isBrokenMetric(run, nil) && !T.isBrokenMetric(run, m()))
    }

    @Test func kindsAndScales() {
        func k(_ t: TrackerRef, _ metric: MetricDef) -> String {
            "\(T.metricKind(t, metric)?.rawValue ?? "nil") \(T.metricTargetScale(t, metric))"
        }
        let run = F.freeRun(), ride = F.ride()
        #expect(k(run, m()) == "number 1" && k(F.metreRun(), m()) == "measure 3")
        #expect(k(run, m(["basis": "count"])) == "count 0" && k(run, m(["aggregation": "count"])) == "count 0")
        #expect(k(F.focus, m()) == "duration 0" && k(ride, field("time")) == "duration 0")
        #expect(k(F.ride(["unit": "hours"]), field("time")) == "duration 0")
        #expect(k(F.ride(["unit": "laps"]), field("time")) == "number 0")
        #expect(k(ride, field("distance")) == "measure 3" && k(ride, field("hr")) == "number 0")
        #expect(k(F.gym, volume) == "measure 0" && k(F.gymKg, volume) == "number 0" && k(F.gym, field("weight")) == "measure 1")
        #expect(k(ride, F.pace) == "pace 6" && k(ride, F.speed) == "speed 6" && k(ride, ratio("hr", "time")) == "ratio 6")
        #expect(k(F.ride(["unit": "laps"]), F.pace) == "ratio 6")
        #expect(k(run, m(["basis": "zzz"])) == "nil 1")
        #expect(k(F.tracker("number", "n", ["inputMethod": "value"]), m()) == "number 0")
    }

    @Test func durationColumns() {
        func each(_ units: [String?], _ seconds: Double?) {
            for u in units { #expect(T.durationUnitSeconds(u) == seconds, "\(u ?? "nil")") }
        }
        each(["s", "sec", "secs", "second", "seconds"], 1)
        each(["min", "mins", "min.", "minute", "minutes", "m", " Min "], 60)
        each(["h", "hr", "hrs", "hour", "hours", "H"], 3600)
        each(["laps", "", nil], nil)
        func c(_ t: TrackerRef, _ f: JSONObject) -> Double? { T.columnSeconds(FieldDef(raw: f), tracker: t) }
        #expect(c(F.ride(), ["key": "x", "type": "number", "unit": "min"]) == nil)
        #expect(c(F.running, ["key": "moving", "type": "duration", "unit": "s"]) == 1)
        #expect(c(F.running, ["key": "moving", "type": "duration"]) == 1)
        #expect(c(F.running, ["key": "moving", "type": "duration", "unit": "min"]) == 60)
        #expect(c(F.ride(), ["key": "moving", "type": "duration"]) == nil)
    }

    // MARK: 5.5.2 Deriving

    private func row(_ d: DerivedMetric, _ text: String, _ value: Double?, _ count: Int, figure: String? = nil,
                     unit: String? = nil, status: String? = nil, _ at: SourceLocation = #_sourceLocation) {
        #expect(d.text == text, sourceLocation: at)
        #expect(d.value == value, sourceLocation: at)
        #expect(d.count == count, sourceLocation: at)
        if let figure { #expect(d.figure == figure, sourceLocation: at) }
        if let unit { #expect(d.unit == unit && d.unitText == unit, sourceLocation: at) }
        if let status { #expect(d.status.unit == status, sourceLocation: at) }
        #expect(!d.broken && d.problem == nil, sourceLocation: at)
    }

    @Test func derivedAmounts() {
        let run = F.freeRun(), runs = F.freeRuns
        row(derive(run, runs, m()), "16.7 km", 16.7, 3, figure: "16.7", unit: "km", status: "km")
        row(derive(run, runs, m(["aggregation": "mean"])), "5.6 km", 5.566666666666666, 3, figure: "5.6", unit: "km")
        row(derive(run, runs, m(["aggregation": "max", "period": "all"])), "21.1 km", 21.1, 7)
        row(derive(run, runs, m(["aggregation": "min", "period": "month"])), "4.5 km", 4.5, 5)
        row(derive(run, runs, m(["aggregation": "latest", "period": "year"])), "7.2 km", 7.2, 6)
        row(derive(run, runs, m(["aggregation": "mean", "period": "all"])), "8.8 km", 8.82857142857143, 7)
        row(derive(run, runs, m(["basis": "count"])), "3", 3, 3, figure: "3", unit: "", status: "")
        row(derive(run, runs, m(["period": "day"])), "7.2 km", 7.2, 1)
        let metres = F.metreRuns
        row(derive(F.metreRun(), metres, m()), "16.70 km", 16700, 3, figure: "16.70", unit: "km", status: "m")
        row(derive(F.metreRun(), metres, m(), .imperial), "10.38 mi", 16700, 3, figure: "10.38", unit: "mi", status: "m")
        row(derive(F.metreRun(), metres, m(["aggregation": "mean"])), "5.57 km", 5566.666666666667, 3, figure: "5.57")
        let pinned = F.metreRun(["unitOverride": "mi"])
        row(derive(pinned, metres, m(), owner: true), "10.38 mi", 16700, 3, unit: "mi")
        row(derive(pinned, metres, m()), "16.70 km", 16700, 3, unit: "km")
    }

    @Test func derivedTimes() {
        let live = LiveSession(seconds: 1200.7, category: "Deep work")
        row(derive(F.focus, F.sessions, m()), "3h 45m", 13500, 4, figure: "3h 45m", unit: "", status: "s")
        row(derive(F.focus, F.sessions, m(["choice": "Admin"])), "30m", 1800, 1)
        row(derive(F.focus, F.sessions, m(["aggregation": "mean"])), "56m", 3375, 4)
        row(derive(F.focus, F.sessions, m(["basis": "count"])), "4", 4, 4, status: "")
        let running = derive(F.focus, F.sessions, m(), live: live)
        row(running, "4h 05m", 14700, 4)
        #expect(running.series.last == MetricBar(key: "2026-10-12", label: "Oct 12", long: "Week of Oct 12", value: 14700,
                                                 text: "4h 05m", empty: false))
        #expect(derive(F.focus, F.sessions, m(["choice": "Admin"]), live: live).value == 1800)
        #expect(derive(F.focus, F.sessions, m(["aggregation": "mean"]), live: live).value == 3375)
        #expect(derive(F.focus, F.sessions, m(), live: LiveSession(seconds: -5, category: nil)).value == 13500)
        #expect(derive(F.focus, F.sessions, m(), live: LiveSession(seconds: .nan, category: nil)).value == 13500)
        #expect(derive(F.focus, F.sessions, m(["basis": "count", "period": "all"])).count == 5)
    }

    @Test func derivedForms() {
        row(derive(F.gym, F.gymRows, volume), "3,975.0 kg", 3_975_000, 3, figure: "3,975.0", unit: "kg", status: "g")
        row(derive(F.gym, F.gymRows, volume, .imperial), "8,763.4 lb", 3_975_000, 3, figure: "8,763.4", unit: "lb",
            status: "g")
        row(derive(F.gym, F.gymRows, field("weight", ["aggregation": "max", "period": "all"])), "105.0 kg", 105_000, 4,
            status: "g")
        row(derive(F.gymKg, F.gymKgRows, volume), "3,975 kg", 3975, 3, figure: "3,975", unit: "kg", status: "kg")
        row(derive(F.gym, F.gymRows, field("reps")), "23", 23, 4, unit: "", status: "")
        row(derive(F.gym, F.gymRows, field("reps", ["aggregation": "mean"])), "5.75", 5.75, 4)
        row(derive(F.gym, F.gymRows, m(["basis": "count"])), "4", 4, 4)
        row(derive(F.ride(), F.trips, field("time")), "2h 30m", 9000, 3, unit: "", status: "s")
        let beats = [F.trip("2026-10-12", nil, 70, [["key": "hr", "value": 140]])]
        row(derive(F.ride(), beats, ratio("hr", "time")), "0.033", 0.03333333333333333, 1, unit: "", status: "")
        let tiny = [F.trip("2026-10-12", 30, nil, [["key": "hr", "value": 1]])]
        row(derive(F.ride(), tiny, ratio("hr", "distance")), "0", 0.000033333333333333335, 1)
        let pages = [F.day("2026-10-12", 3), F.day("2026-10-13", 4)]
        row(derive(F.freeRun(["scale": 0, "unit": "pages"]), pages, m(["aggregation": "mean"])), "3.5 pages", 3.5, 2,
            figure: "3.5", unit: "pages")
        row(derive(F.freeRun(["scale": 0, "unit": "page"]), [F.day("2026-10-12", 1)], m()), "1 page", 1, 1, unit: "page")
    }

    @Test func rowsThatDoNotCount() {
        let run = F.freeRun()
        let two = [F.day("2026-10-12", 50, at: "20:00"), F.day("2026-10-12", 30, at: "07:00")]
        #expect(derive(run, two, m(["aggregation": "latest"])).text == "5.0 km")
        let odd = [F.entry("a", ["value": 5]), F.entry("b", ["date": "", "value": 5]), F.day("2026-10-12", "x")]
        #expect(derive(run, odd, m(["period": "all"])).count == 0)
        let twice = [F.trip("2026-10-12", nil, nil, [["key": "hr", "value": "x"], ["key": "hr", "value": 140]])]
        #expect(derive(F.ride(), twice, field("hr", ["period": "all"])).count == 0)
        let text = [F.trip("2026-10-12", nil, nil, [["key": "hr", "value": "140"]])]
        #expect(derive(F.ride(), text, field("hr", ["period": "all"])).value == 140)

        let quiet = derive(run, F.freeRuns, m(), now: F.later)
        row(quiet, "", nil, 0)
        #expect(quiet.status == GoalStatus(unit: "km"))
        let unread = derive(run, nil, m())
        row(unread, "", nil, 0)
        #expect(unread.status == GoalStatus(unit: "", indeterminate: true) && unread.series.isEmpty)
    }

    @Test func derivedGoals() {
        let up = derive(F.freeRun(), F.freeRuns, m(["goal": goal(250)]))
        #expect(up.target == 25 && up.targetText == "25 km")
        #expect(up.status == GoalStatus(type: "reach", met: false, progress: 0.6679999999999999, current: 16.7, target: 25,
                                        unit: "km", direction: "increase", label: "16.7 / 25 km"))
        let down = derive(F.freeRun(), F.freeRuns, m(["goal": goal(100, "decrease")]))
        #expect(down.target == 10 && down.targetText == "10 km")
        #expect(down.status.met == false && down.status.progress == 1 && down.status.label == "16.7 / 10 km")
        let t = F.metreRun(["metrics": [.object(m(["key": "a"]).raw), .object(m(["key": "b", "basis": "count"]).raw)]])
        let all = F.tm.deriveMetrics(t, F.metreRuns, now: F.now, viewer: metric)
        #expect(all.map { [$0.key, $0.text] } == [["a", "16.70 km"], ["b", "3"]])
        #expect(F.tm.deriveMetrics(F.freeRun(), F.freeRuns, now: F.now, viewer: metric).isEmpty)
        // The viewer's own system is the fallback.
        #expect(F.tm.deriveMetrics(t, F.metreRuns, now: F.now, viewer: imperial).first?.text == "10.38 mi")
        // Without the bars, the rest is the same.
        #expect(all.contains { !$0.series.isEmpty })
        #expect(F.tm.deriveMetrics(t, F.metreRuns, now: F.now, viewer: metric, bars: false) == all.map { d in
            var d = d
            d.series = []
            return d
        })
    }

    @Test func plainRatios() {
        let form = F.tracker("dataset", "3kab", [
            "name": "Mix", "inputMethod": "form",
            "fields": [["key": "a", "label": "A", "type": "number", "scale": 6], ["key": "b", "label": "B", "type": "number", "scale": 0]],
        ])
        let metric = ratio("a", "b")
        func d(_ a: Double, _ b: Int) -> DerivedMetric {
            derive(form, [F.entry("r", [
                "date": "2026-10-12", "createdAt": "2026-10-12T08:00:00Z",
                "fields": [["key": "a", "value": .int(Int(jsRound(a * 1_000_000)))], ["key": "b", "value": .int(b)]],
            ])], metric)
        }
        let rows: [(Double, Int, Double, String)] = [
            (0.4996, 1000, 0.0004996, "0.001"), (0.03125, 1, 0.03125, "0.031"), (-0.03125, 1, -0.03125, "-0.031"),
            (0.001234, 1, 0.001234, "0.001"), (0.12345, 1, 0.12345, "0.123"), (0.5, 1, 0.5, "0.5"), (-0.5, 1, -0.5, "-0.5"),
            (1.005, 1, 1.005, "1"), (2.345, 1, 2.345, "2.35"), (1234.5678, 1, 1234.5678, "1,234.57"),
            (123456.789, 1, 123456.789, "123,456.79"), (0, 1, 0, "0"),
        ]
        for (a, b, value, text) in rows {
            #expect(d(a, b).value == value && d(a, b).text == text, "\(a) / \(b)")
        }
        #expect(d(1, 0).value == nil && d(1, 0).text == "")
        #expect(T.suggestedLabel(form, metric) == "A per B")
        #expect(T.metricTargetSpec(form, metric, viewer: self.metric)
            == MetricTargetSpec(kind: .ratio, unit: "", step: 0.01, decimals: 3, scale: 6, direction: .increase))
        #expect(F.tm.metricTargetText(form, metric, 33000, viewer: self.metric) == "0.033")
        #expect(T.metricTargetInputText(form, metric, 33000, viewer: self.metric) == "0.033")
    }

    // MARK: 5.5.3 Series

    private func bars(_ d: DerivedMetric) -> [String] {
        d.series.map { b in
            [b.key, b.label, b.long, b.value.map(jsNumberString) ?? "nil", b.text].joined(separator: " | ") + (b.empty ? " | E" : "")
        }
    }

    @Test func weekAndDaySeries() {
        let run = F.freeRun(), runs = F.freeRuns
        let quiet = [("2026-08-24", "Aug 24"), ("2026-08-31", "Aug 31"), ("2026-09-07", "Sep 7"), ("2026-09-14", "Sep 14"),
                     ("2026-09-21", "Sep 21")]
        #expect(bars(derive(run, runs, m())) == quiet.map { "\($0.0) | \($0.1) | Week of \($0.1) | 0 | 0.0 km | E" } + [
            "2026-09-28 | Sep 28 | Week of Sep 28 | 8 | 8.0 km", "2026-10-05 | Oct 5 | Week of Oct 5 | 16 | 16.0 km",
            "2026-10-12 | Oct 12 | Week of Oct 12 | 16.7 | 16.7 km",
        ])
        #expect(bars(derive(run, runs, m(["aggregation": "mean"])))
            == quiet.map { "\($0.0) | \($0.1) | Week of \($0.1) | nil |  | E" } + [
                "2026-09-28 | Sep 28 | Week of Sep 28 | 8 | 8 km", "2026-10-05 | Oct 5 | Week of Oct 5 | 8 | 8 km",
                "2026-10-12 | Oct 12 | Week of Oct 12 | 5.566666666666666 | 5.6 km",
            ])
        #expect(bars(derive(run, runs, m(["period": "day"]))) == [
            "2026-10-12 | Oct 12 | Monday, Oct 12 | 5 | 5.0 km", "2026-10-13 | Oct 13 | Tuesday, Oct 13 | 0 | 0.0 km | E",
            "2026-10-14 | Oct 14 | Wednesday, Oct 14 | 4.5 | 4.5 km", "2026-10-15 | Oct 15 | Thursday, Oct 15 | 0 | 0.0 km | E",
            "2026-10-16 | Oct 16 | Friday, Oct 16 | 0 | 0.0 km | E", "2026-10-17 | Oct 17 | Saturday, Oct 17 | 0 | 0.0 km | E",
            "2026-10-18 | Oct 18 | Sunday, Oct 18 | 7.2 | 7.2 km",
        ])
        #expect(derive(run, runs, m(["aggregation": "max"])).series.suffix(3).map { "\($0.value!) \($0.text) \($0.empty)" }
            == ["8.0 8.0 km false", "10.0 10.0 km false", "7.2 7.2 km false"])
    }

    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    private static let monthNames = ["January", "February", "March", "April", "May", "June", "July", "August", "September",
                                     "October", "November", "December"]
    /// A month's bar with nothing in it: `rest` is its value and text.
    private func emptyMonth(_ year: Int, _ month: Int, _ rest: String) -> String {
        "\(year)-\(month < 10 ? "0" : "")\(month)-01 | \(Self.months[month - 1]) \(year % 100) | \(Self.monthNames[month - 1]) \(year) | \(rest) | E"
    }

    @Test func monthAndYearSeries() {
        #expect(bars(derive(F.freeRun(), F.freeRuns, m(["aggregation": "max", "period": "all"])))
            == [emptyMonth(2025, 11, "nil | "), "2025-12-01 | Dec 25 | December 2025 | 21.1 | 21.1 km"]
            + (1 ... 8).map { emptyMonth(2026, $0, "nil | ") }
            + ["2026-09-01 | Sep 26 | September 2026 | 8 | 8.0 km", "2026-10-01 | Oct 26 | October 2026 | 10 | 10.0 km"])
        #expect(bars(derive(F.metreRun(), F.metreRuns, m(["period": "month"])))
            == (5 ... 8).map { emptyMonth(2026, $0, "0 | 0.00 km") }
            + ["2026-09-01 | Sep 26 | September 2026 | 8000 | 8.00 km", "2026-10-01 | Oct 26 | October 2026 | 32700 | 32.70 km"])
        #expect(bars(derive(F.metreRun(), F.metreRuns, m(["period": "year"])))
            == [2022, 2023, 2024].map { "\($0)-01-01 | \($0) | \($0) | 0 | 0.00 km | E" }
            + ["2025-01-01 | 2025 | 2025 | 21100 | 21.10 km", "2026-01-01 | 2026 | 2026 | 40700 | 40.70 km"])
        #expect(bars(derive(F.metreRun(), F.metreRuns, m(["period": "all"])))
            == [emptyMonth(2025, 11, "0 | 0.00 km"), "2025-12-01 | Dec 25 | December 2025 | 21100 | 21.10 km"]
            + (1 ... 8).map { emptyMonth(2026, $0, "0 | 0.00 km") }
            + ["2026-09-01 | Sep 26 | September 2026 | 8000 | 8.00 km", "2026-10-01 | Oct 26 | October 2026 | 32700 | 32.70 km"])
    }

    @Test func timeAndPaceSeries() {
        let live = LiveSession(seconds: 1200.7, category: "Deep work")
        let weeks = derive(F.focus, F.sessions, m(), live: live).series
        #expect(weeks.map { "\($0.key) \(jsNumberString($0.value ?? -1)) \($0.text)\($0.empty ? " E" : "")" } == [
            "2026-08-24 0 0m E", "2026-08-31 0 0m E", "2026-09-07 0 0m E", "2026-09-14 0 0m E", "2026-09-21 0 0m E",
            "2026-09-28 0 0m E", "2026-10-05 7200 2h", "2026-10-12 14700 4h 05m",
        ])
        #expect(derive(F.focus, F.sessions, m(["period": "day"])).series.map(\.text)
            == ["1h 30m", "0m", "1h 30m", "0m", "0m", "0m", "45m"])
        let trips = [F.trip("2026-10-12", 30, 70), F.trip("2026-10-06", 20, 50)]
        #expect(bars(derive(F.ride(), trips, ratio("time", "distance", ["period": "week"]))).suffix(3) == [
            "2026-09-28 | Sep 28 | Week of Sep 28 | nil |  | E", "2026-10-05 | Oct 5 | Week of Oct 5 | 0.15 | 2:30 /km",
            "2026-10-12 | Oct 12 | Week of Oct 12 | 0.14 | 2:20 /km",
        ])
    }

    // MARK: 5.5.4 Pace, speed, workouts and targets on the figure

    @Test func paceAndSpeed() {
        let ride = F.ride()
        row(derive(ride, F.trips, F.pace), "2:24 /km", 0.144, 2, figure: "2:24", unit: "/km", status: "s/m")
        row(derive(ride, F.trips, F.pace, .imperial), "3:52 /mi", 0.144, 2, figure: "3:52", unit: "/mi")
        row(derive(ride, F.trips, F.speed), "25.0 km/h", 6.944444444444445, 2, figure: "25.0", unit: "km/h", status: "m/s")
        row(derive(ride, F.trips, F.speed, .imperial), "15.5 mph", 6.944444444444445, 2, figure: "15.5", unit: "mph")
        let laps = [F.lap("2026-10-12", 1500, 1680), F.lap("2026-10-14", 2000, 2400), F.lap("2026-10-18", 1000, 1150)]
        row(derive(F.swim, laps, F.wpace), "1:56 /100 m", 1.1622222222222223, 3, figure: "1:56", unit: "/100 m", status: "s/m")
        row(derive(F.swim, laps, F.wpace, .imperial), "1:46 /100 yd", 1.1622222222222223, 3, unit: "/100 yd")
        row(derive(F.swim, laps, field("distance")), "4,500 m", 4500, 3, figure: "4,500", unit: "m", status: "m")
        row(derive(F.swim, laps, field("distance"), .imperial), "4,921 yd", 4500, 3, unit: "yd")
        row(derive(F.erg, [F.lap("2026-10-14", 2000, 500)], F.wpace), "2:05 /500 m", 0.25, 1, unit: "/500 m")
        let one = [F.lap("2026-10-14", 10200, 3130)]
        row(derive(F.running, one, F.wpace), "5:07 /km", 0.30686274509803924, 1, unit: "/km")
        row(derive(F.running, one, field("distance")), "10.2 km", 10200, 1, unit: "km")

        let under = derive(ride, F.trips, MetricDef(raw: F.pace.raw.merging(["goal": goal(150_000, "decrease")]) { $1 }))
        #expect(under.target == 0.15 && under.targetText == "2:30 /km")
        #expect(under.status == GoalStatus(type: "reach", met: true, progress: 0.96, current: 0.144, target: 0.15, unit: "s/m",
                                           direction: "decrease", label: "2:24 / 2:30 /km"))
        let gone = derive(ride, F.trips, field("cadence"))
        #expect(gone.kind == nil && gone.broken && gone.problem == MetricProblem(code: .field, name: "cadence"))
        #expect([gone.text, gone.figure, gone.unit, gone.targetText, gone.targetWords] == ["", "", "", "", ""])
        #expect(gone.status.indeterminate && gone.series.isEmpty)
    }

    @Test func edges() {
        func read(_ d: DerivedMetric) -> [String] {
            let s = d.status
            return [d.text, d.value.map(jsNumberString) ?? "nil", d.targetText, d.targetWords, s.type,
                    s.met.map { "\($0)" } ?? "nil", s.progress.map(jsNumberString) ?? "nil", s.label ?? "nil"]
        }
        let mean = m(["aggregation": "mean"]), low = m(["aggregation": "min", "goal": goal(-500)])
        #expect(read(derive(F.overnight, F.nights, mean)) == ["2.1 °C", "2.1", "", "", "none", "nil", "nil", "nil"])
        #expect(read(derive(F.overnight, F.nights, mean, .imperial)) == ["35.8 °F", "2.1", "", "", "none", "nil", "nil", "nil"])
        #expect(read(derive(F.overnight, F.nights, low))
            == ["-1.5 °C", "-1.5", "-5 °C", "at least -5 °C", "reach", "true", "1", "-1.5 / -5 °C"])
        #expect(read(derive(F.overnight, F.nights, low, .imperial))
            == ["29.3 °F", "-1.5", "23 °F", "at least 23 °F", "reach", "true", "1", "29.3 / 23 °F"])
        func quiet(_ over: JSONObject) -> [String] { read(derive(F.freeRun(), F.freeRuns, m(over), now: F.later)) }
        #expect(quiet(["goal": goal(100)]) == ["", "nil", "10 km", "at least 10 km", "reach", "false", "0", "0.0 / 10 km"])
        #expect(quiet(["aggregation": "max", "goal": goal(100)])
            == ["", "nil", "10 km", "at least 10 km", "reach", "nil", "0", "nil"])
        #expect(quiet(["goal": goal(100, "decrease")])
            == ["", "nil", "10 km", "at most 10 km", "reach", "true", "0", "0.0 / 10 km"])
        #expect(read(derive(F.freeRun(), F.freeRuns, m(["goal": goal(0)])))
            == ["16.7 km", "16.7", "0 km", "at least 0 km", "reach", "true", "1", "16.7 / 0 km"])

        let trips = Array(F.trips.prefix(2))
        let pace = ratio("time", "distance", ["period": "week", "goal": goal(330_000, "decrease")])
        let slow = derive(F.ride(), trips, pace, now: F.later)
        #expect(read(slow) == ["", "nil", "5:30 /km", "at most 5:30 /km", "reach", "true", "0", " / 5:30 /km"])
        #expect(slow.status.current == 0)
        #expect(read(derive(F.ride(), trips, ratio("distance", "time", ["period": "week", "goal": goal(6_944_444)]), now: F.later))
            == ["", "nil", "25 km/h", "at least 25 km/h", "reach", "false", "0", "0.0 / 25 km/h"])
        let bare = derive(F.ride(), trips, F.without(pace, "aggregation"), now: F.later)
        #expect(!bare.broken && bare.status.type == "reach" && bare.status.met == nil && bare.status.progress == 0)
        #expect(bare.status.current == nil && bare.status.label == nil)
    }

    @Test func unreadAndBroken() {
        let unread = derive(F.freeRun(), nil, m(["goal": goal(250, nil)]))
        #expect(unread.target == 25 && unread.targetText == "25 km" && unread.targetWords == "at least 25 km")
        #expect(unread.status == GoalStatus(type: "reach", unit: "", direction: "increase", indeterminate: true))
        #expect(unread.series.isEmpty)
        let odd = derive(F.freeRun(), F.freeRuns, m(["period": "decade", "goal": goal(250, nil)]))
        #expect(odd.kind == nil && odd.target == nil && odd.targetText == "" && odd.targetWords == "" && odd.periodWords == "")
        #expect(odd.status.type == "reach" && odd.status.indeterminate)
        #expect(derive(F.freeRun(), [], m(["label": "  Mine  "])).label == "Mine")
        #expect(derive(F.freeRun(), [], m(["label": "  "])).label == "This week’s total")
        let none = derive(F.freeRun(), [], MetricDef(json: "x"))
        #expect(none.key == "" && none.label == "Total" && none.basis == nil && none.broken && none.periodWords == "")
        #expect(none.problem == MetricProblem(code: .basis, name: ""))
        let whole = derive(F.freeRun(), F.freeRuns, m(["key": "k"]))
        #expect([whole.key, whole.basis, whole.aggregation, whole.period, whole.periodWords]
            == ["k", "value", "sum", "week", "this week"])
        #expect(whole.direction == nil && derive(F.freeRun(), [], m(["goal": goal(1)])).direction == .increase)
    }

    // MARK: 5.5.5 Targets

    @Test func targetSpecs() {
        func spec(_ t: TrackerRef, _ metric: MetricDef, _ v: UnitsViewer? = nil) -> MetricTargetSpec? {
            T.metricTargetSpec(t, metric, viewer: v ?? self.metric)
        }
        func measure(_ unit: String, _ decimals: Int, _ scale: Int, _ d: MeasureDimension, signed: Bool = false) -> MetricTargetSpec {
            MetricTargetSpec(kind: .measure, unit: unit, step: 0.1, decimals: decimals, scale: scale, direction: .increase,
                             dimension: d, signed: signed)
        }
        func plain(_ kind: MetricKind, _ unit: String, _ step: Double, _ decimals: Int, _ scale: Int) -> MetricTargetSpec {
            MetricTargetSpec(kind: kind, unit: unit, step: step, decimals: decimals, scale: scale, direction: .increase)
        }
        func pace(_ unit: String, _ per: MeasureUnit, _ count: Int? = nil) -> MetricTargetSpec {
            MetricTargetSpec(kind: .pace, unit: unit, per: per, count: count, step: 5, decimals: 0, scale: 6, direction: .decrease)
        }
        let ride = F.ride()
        #expect(spec(F.freeRun(), m()) == plain(.number, "km", 0.1, 1, 1))
        #expect(spec(F.metreRun(), m()) == measure("km", 2, 3, .distance))
        #expect(spec(F.metreRun(), m(), imperial) == measure("mi", 2, 3, .distance))
        #expect(spec(F.freeRun(), m(["basis": "count"])) == plain(.count, "", 1, 0, 0))
        #expect(spec(F.focus, m()) == plain(.duration, "", 60, 0, 0))
        #expect(spec(ride, F.pace) == pace("/km", .km) && spec(ride, F.pace, imperial) == pace("/mi", .mi))
        #expect(spec(ride, F.speed) == plain(.speed, "km/h", 0.1, 1, 6))
        #expect(spec(ride, F.speed, imperial) == plain(.speed, "mph", 0.1, 1, 6))
        #expect(spec(ride, ratio("hr", "time")) == plain(.ratio, "", 0.01, 3, 6))
        #expect(spec(ride, field("hr")) == plain(.number, "bpm", 1, 0, 0))
        #expect(spec(F.gym, volume) == measure("kg", 1, 0, .mass) && spec(F.gymKg, volume) == plain(.number, "kg", 1, 0, 0))
        #expect(spec(F.overnight, m(["aggregation": "mean"])) == measure("°C", 1, 2, .temperature, signed: true))
        #expect(spec(F.swim, F.wpace) == pace("/100 m", .m, 100))
        #expect(spec(F.swim, F.wpace, imperial) == pace("/100 yd", .yd, 100))
        #expect(spec(F.erg, F.wpace) == pace("/500 m", .m, 500))
        #expect(spec(ride, m(["basis": "zzz"])) == nil)
    }

    @Test func targetRoundTrips() {
        func trip(_ t: TrackerRef, _ metric: MetricDef, _ display: JSONValue?, _ stored: Int?, _ shown: Double?, _ input: String,
                  _ text: String, _ v: UnitsViewer? = nil, _ at: SourceLocation = #_sourceLocation) {
            let viewer = v ?? self.metric
            let made = T.metricTargetToStored(t, metric, display, viewer: viewer)
            #expect(made == stored, sourceLocation: at)
            let kept = made.map(JSONValue.int)
            #expect(T.metricTargetToDisplay(t, metric, kept, viewer: viewer) == shown, sourceLocation: at)
            #expect(T.metricTargetInputText(t, metric, kept, viewer: viewer) == input, sourceLocation: at)
            #expect(F.tm.metricTargetText(t, metric, kept, viewer: viewer) == text, sourceLocation: at)
        }
        let metres = F.metreRun(), run = F.freeRun(), ride = F.ride(), count = m(["basis": "count"])
        let mean = m(["aggregation": "mean"])
        trip(metres, m(), 10, 10_000_000, 10, "10", "10 km")
        trip(metres, m(), 6.21, 9_994_026, 6.209999850870914, "6.21", "6.21 mi", imperial)
        trip(run, m(), 25, 250, 25, "25", "25 km")
        trip(run, m(), 2.55, 26, 2.6, "2.6", "2.6 km")
        trip(run, count, 12.4, 12, 12, "12", "12")
        trip(F.focus, m(), 3600, 3600, 3600, "3600", "1h")
        trip(ride, F.pace, 330, 330_000, 330, "5:30", "5:30 /km")
        trip(ride, F.pace, "5:30", 330_000, 330, "5:30", "5:30 /km")
        trip(ride, F.pace, "8:51 /mi", 329_948, 530.999834112, "8:51", "8:51 /mi", imperial)
        trip(ride, F.pace, 0, nil, nil, "", "")
        trip(ride, F.pace, "0:00", nil, nil, "", "")
        trip(ride, F.speed, 25, 6_944_444, 24.9999984, "25", "25 km/h")
        trip(ride, F.speed, 15.5, 6_929_120, 15.5, "15.5", "15.5 mph", imperial)
        trip(ride, ratio("hr", "time"), 0.033, 33000, 0.033, "0.033", "0.033")
        trip(F.gym, volume, 4000, 4_000_000, 4000, "4000", "4,000 kg")
        trip(F.gym, volume, 8800, 3_991_613, 8800.000317465658, "8800", "8,800 lb", imperial)
        trip(F.overnight, mean, -5, -500, -5, "-5", "-5 °C")
        trip(F.overnight, mean, 23, -500, 23, "23", "23 °F", imperial)
        trip(F.swim, F.wpace, "1:56", 1_160_000, 115.99999999999999, "1:56", "1:56 /100 m")
        trip(F.swim, F.wpace, "1:46 /100 yd", 1_159_230, 105.99999119999998, "1:46", "1:46 /100 yd", imperial)
        trip(F.erg, F.wpace, "2:05", 250_000, 125, "2:05", "2:05 /500 m")
        for blank in ["" as JSONValue, nil, "abc"] { trip(metres, m(), blank, nil, nil, "", "") }
    }

    @Test func targetSeedsAndText() {
        func stored(_ display: JSONValue, _ seeds: [JSONValue?]) -> Int? {
            T.metricTargetToStored(F.metreRun(), m(), display, seeds: seeds, viewer: imperial)
        }
        #expect(stored(6.21, [10_000_000]) == 10_000_000 && stored(6.2, [10_000_000]) == 9_977_933)
        #expect(stored("6.21", ["x", 10_000_000]) == 10_000_000)
        let ride = F.ride()
        #expect(T.metricTargetInputText(F.metreRun(), m(), 10_000_000, viewer: imperial) == "6.21")
        #expect(T.metricTargetInputText(ride, F.pace, 330_000, viewer: metric) == "5:30")
        #expect(T.metricTargetInputText(ride, F.pace, 205_052, viewer: imperial) == "5:30")
        #expect(F.tm.metricTargetText(ride, F.pace, 150_000, viewer: metric) == "2:30 /km")
        #expect(F.tm.metricTargetText(ride, F.speed, 6_944_444, viewer: imperial) == "15.5 mph")
        #expect(F.tm.metricTargetText(F.focus, m(), 18000, viewer: metric) == "5h")
        #expect(F.tm.metricTargetText(F.freeRun(), m(["basis": "count"]), 12, viewer: metric) == "12")
        #expect(F.tm.metricTargetText(F.freeRun(), m(), nil, viewer: metric) == "")
        #expect(T.metricTargetToDisplay(F.freeRun(), m(["basis": "zzz"]), 10, viewer: metric) == nil)
    }

    @Test func paceTexts() {
        let read: [(Int?, [String?])] = [
            (330, ["5:30", "5:30 /km", "5:30/km", "5:30 per km", "5:30 min/km", " 5:30 /KM. ", "5:30 /kilometres", "5.5",
                   "5:30 /mile", "5:30/100yd", "5:30 per 100 yards"]),
            (3930, ["1:05:30"]), (483, ["8:03 /mi", "8:03 per mile"]), (112, ["1:52 /100 m", "1:52 /100m"]),
            (125, ["2:05 per 500 m"]), (106, ["1:46 /100 yd"]), (300, ["5"]), (245, ["4:05 /kms"]), (305, ["5:5"]),
            (30, ["0:30"]), (3600, ["1:00:00"]), (307, ["5.123"]), (0, ["0.001"]),
            (nil, ["5:30 km", "5:60", "0", "", nil, "fast", "-5:00"]),
        ]
        for (seconds, texts) in read { for t in texts { #expect(T.parsePace(t) == seconds, "\(t ?? "nil")") } }
        let printed: [(Double?, String)] = [
            (330, "5:30"), (3930, "1:05:30"), (3600, "1:00:00"), (59.6, "1:00"), (59.4, "0:59"), (483.4, "8:03"), (0, ""),
            (-1, ""), (nil, ""), (.nan, ""),
        ]
        for (seconds, text) in printed { #expect(T.paceText(seconds) == text) }
    }

    @Test func metricGoals() {
        func g(_ goal: JSONValue?) -> MetricGoal? {
            var raw = m().raw
            raw["goal"] = goal
            return T.metricGoalOf(MetricDef(raw: raw))
        }
        #expect(T.metricGoalOf(nil) == nil && g(nil) == nil)
        #expect(g(goal(10, nil)) == MetricGoal(targetValue: 10, direction: .increase))
        #expect(g(goal(10, "decrease")) == MetricGoal(targetValue: 10, direction: .decrease))
        #expect(g(goal(10, "sideways")) == MetricGoal(targetValue: 10, direction: .increase))
        for none: JSONValue in [["type": "streak", "targetValue": 10], ["type": "reach"], goal("x", nil), goal(.null, nil),
                                ["targetValue": 5]] {
            #expect(g(none) == nil)
        }
        #expect(g(goal("12", nil)) == MetricGoal(targetValue: 12, direction: .increase))
        #expect(g(goal("", nil)) == MetricGoal(targetValue: 0, direction: .increase))
        #expect(g(goal(true, nil)) == MetricGoal(targetValue: 1, direction: .increase))
    }

    // MARK: 5.5.6 What it counts, names, keys, a fresh metric

    private func options(_ t: TrackerRef) -> [String] {
        T.metricOptions(t).map { "\($0.id) \($0.label) \($0.kind?.rawValue ?? "nil")" }
    }
    private func option(_ t: TrackerRef, _ id: String) throws -> MetricBasisOption {
        try #require(T.metricOptions(t).first { $0.id == id })
    }

    @Test func optionRows() throws {
        let five: [MetricAggregation] = [.sum, .mean, .max, .min, .latest]
        #expect(T.metricOptions(F.freeRun()) == [
            MetricBasisOption(id: "value", label: "The amount", basis: .value, kind: .number, aggregations: five),
            MetricBasisOption(id: "count", label: "Days logged", basis: .count, aggregation: .count, kind: .count, aggregations: []),
        ])
        #expect(try option(F.metreRun(), "value").kind == .measure)
        #expect(try option(F.overnight, "value").aggregations == [.mean, .max, .min, .latest])
        #expect(T.metricOptions(F.focus) == [
            MetricBasisOption(id: "value", label: "Time", basis: .value, kind: .duration, aggregations: five, categories: true),
            MetricBasisOption(id: "count", label: "Sessions", basis: .count, aggregation: .count, kind: .count, aggregations: [],
                              categories: true),
        ])
        #expect(options(F.gym) == ["field:sets Sets number", "field:reps Reps number", "field:weight Weight measure",
                                   "rollup:volume Volume measure", "count Rows count"])
        #expect(options(F.ride()) == ["field:distance Distance measure", "field:time Moving time duration",
                                      "field:hr Heart rate number", "count Rows count", "ratio:time/distance Pace pace",
                                      "ratio:distance/time Speed speed"])
        #expect(try option(F.ride(), "ratio:time/distance").aggregation == .sum)
        #expect(options(F.ride(["unit": "laps"])) == ["field:distance Distance measure", "field:time Moving time number",
                                                      "field:hr Heart rate number", "count Rows count"])
        let climb = F.ride(more: [["key": "climb", "label": "Climb time", "type": "duration", "unit": "s"]])
        #expect(options(climb).suffix(4) == [
            "ratio:time/distance Pace (Moving time, Distance) pace", "ratio:distance/time Speed (Moving time, Distance) speed",
            "ratio:climb/distance Pace (Climb time, Distance) pace", "ratio:distance/climb Speed (Climb time, Distance) speed",
        ])
        let run = options(F.running)
        #expect(run.contains("field:moving Moving time duration") && run.contains("field:hr Average heart rate number"))
        #expect(run.contains("ratio:moving/distance Pace pace"))
        #expect(T.metricOptions(F.tracker("number", "t", ["inputMethod": "toggle"])).isEmpty)
    }

    @Test func optionIds() {
        let ids: [(JSONObject, String)] = [
            (["basis": "value"], "value"), (["basis": "count"], "count"), (["basis": "field", "field": "distance"], "field:distance"),
            (["basis": "rollup", "field": "volume"], "rollup:volume"),
            (["basis": "ratio", "field": "time", "over": "distance"], "ratio:time/distance"), (["basis": "field"], "field:"),
            (["basis": "ratio"], "ratio:/"), (["basis": "zzz"], "zzz"), ([:], ""),
        ]
        for (raw, id) in ids { #expect(T.metricOptionId(MetricDef(raw: raw)) == id) }
        #expect(T.metricOptionId(nil) == "")
        #expect(T.metricCategories(F.focus) == ["Deep work", "Admin"] && T.metricCategories(F.freeRun()) == [])
        #expect(T.metricCategories(F.tracker("time", "t", ["categories": ["A", "", "  ", "B", 3]])) == ["A", "B"])
    }

    @Test func picking() throws {
        func pick(_ raw: JSONObject, _ t: TrackerRef, _ id: String) throws -> JSONObject {
            T.withMetricOption(MetricDef(raw: raw), try option(t, id)).raw
        }
        #expect(try pick(["period": "week"], F.ride(), "field:distance")
            == ["basis": "field", "field": "distance", "aggregation": "sum", "period": "week"])
        let whole: JSONObject = ["key": "k", "label": "L", "basis": "field", "field": "distance", "aggregation": "max",
                                 "period": "month", "goal": goal(5)]
        #expect(try pick(whole, F.ride(), "ratio:time/distance")
            == ["key": "k", "label": "L", "basis": "ratio", "field": "time", "over": "distance", "aggregation": "sum",
                "period": "month"])
        #expect(try pick(whole, F.ride(), "field:distance") == whole)
        #expect(try pick(["key": "k", "basis": "count", "aggregation": "count", "period": "week"], F.ride(), "field:distance")
            == ["key": "k", "basis": "field", "field": "distance", "aggregation": "sum", "period": "week"])
        #expect(try pick(["basis": "count", "aggregation": "sum", "period": "week"], F.overnight, "value")
            == ["basis": "value", "aggregation": "mean", "period": "week"])
        let admin: JSONObject = ["basis": "value", "choice": "Admin", "aggregation": "sum", "period": "week"]
        #expect(try pick(admin, F.focus, "value") == admin)
        #expect(try pick(admin, F.freeRun(), "value") == ["basis": "value", "aggregation": "sum", "period": "week"])
        #expect(try pick(["zed": 1, "period": "week", "aggregation": "max"], F.freeRun(), "value")
            == ["basis": "value", "aggregation": "max", "period": "week", "zed": 1])
    }

    @Test func labels() {
        func l(_ t: TrackerRef, _ aggregation: String, _ period: String, _ over: JSONObject = [:]) -> String {
            T.suggestedLabel(t, m(["aggregation": .string(aggregation), "period": .string(period)].merging(over) { $1 }))
        }
        func f(_ key: String) -> JSONObject { ["basis": "field", "field": .string(key)] }
        let count: JSONObject = ["basis": "count"], admin: JSONObject = ["choice": "Admin"], deep: JSONObject = ["choice": "Deep work"]
        let run = F.freeRun(), ride = F.ride(), night = F.overnight
        #expect([l(run, "sum", "week"), l(run, "sum", "all"), l(run, "mean", "week"), l(run, "max", "all"), l(run, "min", "month"),
                 l(run, "latest", "all"), l(run, "sum", "month", count), l(run, "count", "year")]
            == ["This week’s total", "Total", "Daily average this week", "Best day", "Lowest day this month", "Latest",
                "Days logged this month", "Days logged this year"])
        #expect([l(F.metreRun(), "sum", "week"), l(F.metreRun(), "max", "all"), l(F.metreRun(), "min", "day")]
            == ["This week’s distance", "Longest day", "Shortest day today"])
        #expect([l(night, "mean", "week"), l(night, "max", "all"), l(night, "min", "all")]
            == ["Daily average this week", "Highest", "Lowest"])
        #expect([l(F.focus, "sum", "week"), l(F.focus, "sum", "month", admin), l(F.focus, "mean", "all"), l(F.focus, "mean", "all", deep),
                 l(F.focus, "max", "all"), l(F.focus, "max", "all", deep), l(F.focus, "latest", "all"),
                 l(F.focus, "sum", "week", count), l(F.focus, "sum", "week", count.merging(admin) { $1 }), l(F.focus, "mean", "week", deep)]
            == ["This week’s time", "This month’s admin", "Average session", "Average deep work session", "Longest session",
                "Longest deep work session", "Latest session", "Sessions this week", "Admin sessions this week",
                "Average deep work session this week"])
        #expect([l(F.gym, "max", "all", f("weight")), T.suggestedLabel(F.gym, volume), l(F.gym, "max", "week", f("reps")),
                 l(F.gym, "min", "all", f("reps")), l(F.gym, "sum", "week", count), l(F.gym, "count", "all", f("reps")),
                 l(F.gym, "mean", "month", f("reps")), l(F.gym, "latest", "all", f("reps"))]
            == ["Heaviest", "This week’s volume", "Most reps this week", "Least reps", "Rows this week", "Rows with reps",
                "Average reps this month", "Latest reps"])
        #expect([l(ride, "max", "all", f("distance")), l(ride, "max", "all", f("time")), l(ride, "max", "all", f("hr")),
                 T.suggestedLabel(ride, F.pace), T.suggestedLabel(ride, ratio("time", "distance", ["period": "week"])),
                 T.suggestedLabel(ride, ratio("distance", "time", ["period": "month"])), T.suggestedLabel(ride, ratio("hr", "time")),
                 T.suggestedLabel(ride, ratio("hr", "nope"))]
            == ["Longest ride", "Longest ride", "Most heart rate", "Pace", "Pace this week", "Speed this month",
                "Heart rate per moving time", "Heart rate per nope"])
        for name in ["Bike ride", "Abcdefghijklmnopq"] {
            #expect(l(F.ride(name: name), "max", "all", f("distance")) == "Longest distance")
        }
        let hr = F.tracker("dataset", "h", ["name": "Ride", "fields": [["key": "hr", "label": "HR", "type": "number"]]])
        #expect(l(hr, "mean", "week", f("hr")) == "Average HR this week")
        #expect([l(F.running, "max", "all", f("distance")), l(F.running, "min", "month", f("distance")),
                 l(F.running, "max", "all", f("moving")), l(F.running, "mean", "week", f("hr")), l(F.running, "max", "all", f("hr")),
                 l(F.running, "sum", "week", count), l(F.running, "count", "week", f("hr"))]
            == ["Longest run", "Shortest run this month", "Longest moving time", "Average heart rate this week",
                "Highest average heart rate", "Runs this week", "Runs with average heart rate this week"])
        #expect(l(F.workout("ride"), "sum", "all", count) == "Rides")
        #expect(l(F.workout("kayak"), "sum", "week", count) == "Workouts this week")
        #expect(l(F.workout(nil), "max", "all", f("distance")) == "Longest workout")
        #expect(T.suggestedLabel(run, MetricDef(json: "x")) == "Total" && l(run, "sum", "fortnight") == "Total")
        #expect(l(run, "median", "week") == "This week’s total" && T.suggestedLabel(F.focus, nil) == "Total time")
        // A basis this app doesn't know: the web prints "Undefined session".
        #expect(T.suggestedLabel(F.focus, MetricDef(json: ["basis": "nope", "aggregation": "min", "period": "day"])) == "Session today")
    }

    @Test func keys() {
        let a = { (n: Int) in String(repeating: "a", count: n) }
        let made: [(String?, String)] = [
            ("This week’s distance", "this-weeks-distance"), ("Today's time", "todays-time"), ("Café au lait", "cafe-au-lait"),
            ("  --Pace!!  ", "pace"), ("", ""), (nil, ""), ("ÆØÅ", "a"), (a(70), a(64)), (a(63) + " b", a(63)), ("日本語", ""),
            ("Ｆｕｌｌ ｗｉｄｔｈ", "full-width"), ("ﬁve", "five"),
        ]
        for (label, key) in made { #expect(T.metricKeyFrom(label) == key, "\(label ?? "nil")") }
        #expect(T.newMetricKey("Pace", existing: ["pace", "pace-2"]) == "pace-3" && T.newMetricKey("", existing: []) == "metric")
        #expect(T.newMetricKey(a(70), existing: [a(64)]) == a(62) + "-2")
    }

    @Test func freshAggregations() throws {
        func fresh(_ t: TrackerRef) -> [String] {
            T.metricOptions(t).map { "\($0.id) \(T.freshAggregation(t, $0).rawValue)" }
        }
        #expect(fresh(F.freeRun()) == ["value sum", "count count"] && fresh(F.overnight).first == "value mean")
        #expect(fresh(F.focus) == ["value sum", "count count"])
        #expect(fresh(F.gym) == ["field:sets sum", "field:reps sum", "field:weight mean", "rollup:volume mean", "count count"])
        #expect(fresh(F.gymKg) == ["field:sets sum", "field:reps sum", "field:weight sum", "rollup:volume sum", "count count"])
        #expect(fresh(F.ride()) == ["field:distance sum", "field:time sum", "field:hr sum", "count count",
                                    "ratio:time/distance sum", "ratio:distance/time sum"])
        func weighIn(_ extra: JSONObject = [:]) -> TrackerRef {
            F.tracker("number", "w", ["inputMethod": "value", "dimension": "mass", "unit": "g", "scale": 1], extra)
        }
        #expect(fresh(weighIn()).first == "value mean")
        #expect(fresh(weighIn(["goal": ["type": "reach", "aggregation": "sum", "targetValue": 1]])).first == "value sum")
        let fast = F.tracker("dataset", "s", [
            "fields": [["key": "v", "label": "Top", "type": "number", "dimension": "speed", "unit": "m/s", "scale": 3]],
        ])
        #expect(fresh(fast).first == "field:v mean")
    }

    @Test func newMetrics() {
        func fresh(_ t: TrackerRef, _ existing: [MetricDef] = []) -> JSONObject? { T.newMetric(t, existing: existing)?.raw }
        func made(_ key: String, _ label: String, _ aggregation: String = "sum", field: String? = nil) -> JSONObject {
            var o: JSONObject = ["key": .string(key), "label": .string(label), "basis": "value",
                                 "aggregation": .string(aggregation), "period": "week"]
            if let field {
                o["basis"] = "field"
                o["field"] = .string(field)
            }
            return o
        }
        #expect(fresh(F.freeRun()) == made("this-weeks-total", "This week’s total"))
        #expect(fresh(F.metreRun()) == made("this-weeks-distance", "This week’s distance"))
        #expect(fresh(F.overnight) == made("daily-average-this-week", "Daily average this week", "mean"))
        #expect(fresh(F.focus) == made("this-weeks-time", "This week’s time"))
        for t in [F.gym, F.gymKg] { #expect(fresh(t) == made("this-weeks-sets", "This week’s sets", field: "sets")) }
        for t in [F.ride(), F.running] {
            #expect(fresh(t) == made("this-weeks-distance", "This week’s distance", field: "distance"))
        }
        #expect(fresh(F.tracker("number", "t", ["inputMethod": "toggle"])) == nil)
        #expect(fresh(F.freeRun(), [m(["key": "this-weeks-total"])])?["key"] == "this-weeks-total-2")
    }

    // MARK: 5.5.7 cleanMetrics

    private func clean(_ list: [JSONValue]?, keepUnknown: Bool = false) -> [JSONObject] {
        T.cleanMetrics(list, keepUnknown: keepUnknown).map(\.raw)
    }

    @Test func cleaning() {
        #expect(clean([
            ["key": " a ", "label": "  Two   spaces  ", "basis": " value ", "aggregation": " max ", "period": " week ",
             "field": "x", "over": "y", "choice": "  Admin  ", "goal": goal(12.6, "decrease"), "extra": 1],
            ["label": "Pace", "basis": "ratio", "field": " time ", "over": " distance "], ["label": "Pace", "basis": "count"],
            ["key": "a", "label": "", "basis": "field", "field": "w", "goal": ["targetValue": "7"]],
            ["key": "", "label": "", "basis": "rollup"], ["basis": "zzz", "field": "q", "over": "r", "label": "Other"],
            ["basis": ""], "x", .null, [1],
        ]) == [
            ["key": "a", "label": "Two spaces", "basis": "value", "choice": "Admin", "aggregation": "max", "period": "week",
             "goal": goal(13, "decrease")],
            ["key": "pace", "label": "Pace", "basis": "ratio", "field": "time", "over": "distance", "aggregation": "sum",
             "period": "all"],
            ["key": "pace-2", "label": "Pace", "basis": "count", "aggregation": "count", "period": "all"],
            ["key": "a-2", "label": "", "basis": "field", "field": "w", "aggregation": "sum", "period": "all", "goal": goal(7)],
            ["key": "metric", "label": "", "basis": "rollup", "aggregation": "sum", "period": "all"],
        ])
        #expect(clean([["basis": "zzz", "field": " q ", "over": "r", "label": "Other", "aggregation": "weird", "period": "decade"],
                       ], keepUnknown: true)
            == [["key": "other", "label": "Other", "basis": "zzz", "field": "q", "over": "r", "aggregation": "weird",
                 "period": "decade"]])
        #expect(clean([["basis": "zzz", "field": " f ", "over": " o ", "choice": " c "]], keepUnknown: true)
            == [["key": "metric", "label": "", "basis": "zzz", "field": "f", "over": "o", "choice": "c", "aggregation": "sum",
                 "period": "all"]])
        #expect(clean(nil) == [])
        #expect(clean([["basis": "value", "field": "x"]])
            == [["key": "metric", "label": "", "basis": "value", "aggregation": "sum", "period": "all"]])
        #expect(clean([["basis": "count", "field": "x", "over": "y"]])
            == [["key": "metric", "label": "", "basis": "count", "aggregation": "count", "period": "all"]])
        #expect(clean([["basis": "count", "label": 42]])
            == [["key": "42", "label": "42", "basis": "count", "aggregation": "count", "period": "all"]])
        let two = clean([["basis": "ratio", "field": "t", "over": "d"], ["basis": "count"]])
        #expect(two.map { $0["key"] } == ["metric", "metric-2"] && two.map { $0["aggregation"] } == ["sum", "count"])
    }

    @Test func cleanGoals() {
        func g(_ goal: JSONValue) -> JSONValue? { clean([["basis": "value", "goal": goal]]).first?["goal"] }
        for none: JSONValue in [["type": "streak", "targetValue": 3], ["targetValue": ""], "x", goal("", nil)] { #expect(g(none) == nil) }
        #expect(g(["type": .null, "targetValue": 4.5]) == goal(5))
        #expect(g(goal(-2.5, nil)) == goal(-2) && g(["targetValue": 5]) == goal(5))
    }

    @Test func cleanKeysAndLabels() {
        let rows = clean(Array(repeating: ["basis": "count", "label": "Rows"], count: 10))
        #expect(rows.map { $0["key"]?.stringValue } == ["rows"] + (2 ... 8).map { "rows-\($0)" })
        #expect(clean(["a", "a", "a"].map { ["basis": "value", "key": .string($0)] } + [["basis": "value", "label": "A"]])
            .map { $0["key"] } == ["a", "a-2", "a-3", "a-4"])
        let k = clean([70, 64].map { ["basis": "value", "key": .string(String(repeating: "k", count: $0))] })
            .compactMap { $0["key"]?.stringValue }
        #expect(k.map(\.count) == [64, 64] && k[1].hasSuffix("kk-2"))
        let spaced = clean([["basis": " value ", "key": " k ", "label": " a\n\tb  c "]])
        #expect(spaced.first?["key"] == "k" && spaced.first?["label"] == "a b c")
        let smile = { (n: Int) in String(repeating: "😀", count: n) }
        #expect(clean(Array(repeating: ["basis": "value", "key": .string(smile(40))], count: 2)).map { $0["key"]?.stringValue }
            == [smile(32), smile(31) + "-2"])
        func label(_ s: String) -> String { clean([["basis": "value", "label": .string(s)]]).first?["label"]?.stringValue ?? "?" }
        let family = label(String(repeating: "👨‍👩‍👧", count: 40))
        #expect(family.count == 35 && family.utf8.count == 630 && family.utf16.count == 280)
        #expect(label(String(repeating: "x", count: 70)).count == 64)
        let kanji = label(String(repeating: "語", count: 300))
        #expect(kanji.count == 64 && kanji.utf8.count == 192)
        func choice(_ s: String) -> Int? {
            clean([["basis": "value", "choice": .string(s)]]).first?["choice"]?.stringValue?.count
        }
        #expect(choice(String(repeating: "x", count: 50)) == 40 && choice(String(repeating: "語", count: 30)) == 26)
    }

    // MARK: 09 §5.5.8, with 07

    private typealias W = WorkoutFixtures

    private func defaults(_ sport: String) -> [MetricDef] {
        Workout.defaultMetrics(Workout.sportEntry(sport)).map { MetricDef(raw: $0) }
    }

    @Test func aSportsDefaults() {
        #expect(defaults("run").map(\.raw) == [
            ["key": "this-weeks-distance", "label": "This week’s distance", "basis": "field", "field": "distance",
             "aggregation": "sum", "period": "week"],
            ["key": "pace-this-month", "label": "Pace this month", "basis": "ratio", "field": "moving", "over": "distance",
             "aggregation": "sum", "period": "month"],
            ["key": "longest-run", "label": "Longest run", "basis": "field", "field": "distance", "aggregation": "max",
             "period": "all"],
            ["key": "runs-this-week", "label": "Runs this week", "basis": "count", "aggregation": "count", "period": "week"],
        ])
        #expect(defaults("ride").map(\.key) == ["this-weeks-distance", "speed-this-month", "longest-ride", "rides-this-week"])
        #expect(Workout.sports.count == 6)
        for sport in Workout.sports {
            let id = sport.id?.rawValue ?? "", t = W.workout(id), made = defaults(id)
            #expect(T.cleanMetrics(made.map { .object($0.raw) }) == made, "\(id)")
            for metric in made {
                #expect(T.metricProblem(t, metric) == nil && T.metricProblem(F.workout(id), metric) == nil, "\(id)")
                #expect(metric.label == T.suggestedLabel(t, metric), "\(id)")
                #expect(metric.key == T.metricKeyFrom(metric.label), "\(id)")
            }
            #expect(T.metricKind(t, made[1])?.rawValue == sport.figure.rawValue, "\(id)")
        }
    }

    @Test func aSportsDefaultsDerived() {
        func texts(_ sport: String, _ rows: [EntryRef], _ viewer: UnitsViewer) -> [String] {
            defaults(sport).map { F.tm.deriveMetric(W.workout(sport), rows, $0, now: F.now, viewer: viewer).text }
        }
        let m = UnitsViewer(system: .metric, did: W.them), i = UnitsViewer(system: .imperial, did: W.them)
        #expect(texts("run", W.runs, m) == ["27.5 km", "5:17 /km", "21.1 km", "4"])
        #expect(texts("run", W.runs, i) == ["17.09 mi", "8:30 /mi", "13.11 mi", "4"])
        let values = defaults("run").map { F.tm.deriveMetric(W.workout("run"), W.runs, $0, now: F.now, viewer: m).value }
        #expect(values[0] == 27500 && values[2] == 21100 && values[3] == 4)
        let swims = [W.row("2026-10-12", 1500, 1680), W.row("2026-10-15", 2000, 2400), W.row("2026-10-03", 2500, 2900)]
        #expect(texts("swim", swims, m) == ["3,500 m", "1:56 /100 m", "2,500 m", "2"])
        #expect(texts("swim", swims, i) == ["3,828 yd", "1:46 /100 yd", "2,734 yd", "2"])
        #expect(texts("ride", [W.row("2026-10-13", 24300, 3600)], m)[1] == "24.3 km/h")
    }

    @Test func aSportsWeeklyGoal() {
        let engine = GoalEngine(cal: F.london, viewer: UnitsViewer(system: .metric, did: W.them))
        func met(_ sport: String) -> Bool? {
            var t = W.workout("run")
            t.value["goal"] = .object(Workout.weeklyDistanceGoal(Workout.sportEntry(sport), system: .metric))
            return engine.deriveGoalStatus(t, entries: W.runs, now: F.now).met
        }
        #expect(met("run") == true && met("ride") == false)
    }
}
