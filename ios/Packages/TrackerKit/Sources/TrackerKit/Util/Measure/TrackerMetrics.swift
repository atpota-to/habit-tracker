// Metrics on a tracker (docs/ios/port/07-utils-units-metrics.md §1.5, §2.5,
// §3.6, vectors §5.5; `src/utils/trackerMetrics.js`; D-26, P8.2): the
// figures a tracker works out from its own entries over a period, "This
// week’s distance", "Longest run", "Pace", each optionally with a target of
// its own. A metric lives in the tracker record (`value.metrics[]`) and is
// derived, never stored. The tracker's own `goal` stays its main goal.
//
// NUMBERS. Three kinds, never mixed: STORED (an integer in a record), RECORD
// (stored / 10^scale: the base unit of a measured tracker or column, seconds
// for a time tracker and for a duration column with a time unit, else the
// record's free-text unit: what every metric computes on) and DISPLAY (what
// a person reads or types).
//
// WINDOWS are local day keys around an explicit `now` (C-31): today, the
// Monday-start week, the calendar month or year, or every entry. A window
// with no entries has no value.
//
// TARGETS are stored at the metric's own scale (`metricTargetScale`), and
// typed and printed in the viewer's units. A pace target is seconds per
// metre × 10^6, a speed's metres per second × 10^6.
//
// RAW READS. A metric is a lens over its raw object: a basis, a period, a
// column key compare as JS `===` strings, `Number(x)` and `String(x)` are
// `jsNumber` and `jsString`, and a record another client wrote may hold
// anything.
//
// The units viewer is passed per call and never defaulted (C-138, C-163);
// `opts` carries only `system` and `owner` (JS `viewerOpts`).

import Foundation

/// How a metric's figure reads and is typed.
public enum MetricKind: String, Sendable, Hashable, CaseIterable {
    case count, duration, pace, speed, ratio, measure, number
}

/// `metricProblem`'s codes, in the order 2.5.3 checks them.
public enum MetricProblemCode: String, Sendable, Hashable, CaseIterable {
    case input, basis, period, aggregation, choice, field, over, rollup
}

/// Why a metric computes nothing on its tracker.
public struct MetricProblem: Sendable, Hashable {
    public var code: MetricProblemCode
    /// The word the metric names; `""` when none.
    public var name: String

    public init(code: MetricProblemCode, name: String) {
        self.code = code
        self.name = name
    }
}

/// A period's inclusive local day keys.
public struct MetricWindow: Sendable, Hashable {
    public var from: String
    public var to: String

    public init(from: String, to: String) {
        self.from = from
        self.to = to
    }
}

/// A clock running on a time tracker, counted toward its summed time.
public struct LiveSession: Sendable, Hashable {
    /// Floored and held at 0 or more where it is read.
    public var seconds: Double
    public var category: String?

    public init(seconds: Double, category: String?) {
        self.seconds = seconds
        self.category = category
    }
}

/// One bar of a metric's small chart, oldest first.
public struct MetricBar: Sendable, Hashable {
    public var key: String
    public var label: String
    public var long: String
    public var value: Double?
    public var text: String
    public var empty: Bool

    public init(key: String, label: String, long: String, value: Double?, text: String, empty: Bool) {
        self.key = key
        self.label = label
        self.long = long
        self.value = value
        self.text = text
        self.empty = empty
    }
}

/// One metric worked out for a viewer. Field names are the JS keys.
public struct DerivedMetric: Sendable, Hashable {
    public var key: String
    public var label: String
    /// The raw string; nil when absent or not a string.
    public var basis: String?
    public var aggregation: String?
    public var period: String?
    /// "today" … "all time"; `""` for an unknown period.
    public var periodWords: String
    public var direction: GoalDirection?
    public var kind: MetricKind?
    public var broken: Bool
    public var problem: MetricProblem?
    /// A record number; nil for an empty window, or entries not loaded.
    public var value: Double?
    /// How many entries the window holds.
    public var count: Int
    /// "12.10 km"; `figure` and `unit` are the same split for a tile.
    public var text: String
    public var figure: String
    public var unit: String
    public var unitText: String { unit }
    /// A record number.
    public var target: Double?
    /// "10 km", "5:30 /km", in the viewer's units.
    public var targetText: String
    /// "at least 10 km", "at most 5:30 /km".
    public var targetWords: String
    public var status: GoalStatus
    public var series: [MetricBar]

    public init(key: String, label: String, basis: String?, aggregation: String?, period: String?,
                periodWords: String, direction: GoalDirection?, kind: MetricKind?, broken: Bool,
                problem: MetricProblem?, value: Double?, count: Int, text: String, figure: String, unit: String,
                target: Double?, targetText: String, targetWords: String, status: GoalStatus, series: [MetricBar]) {
        self.key = key
        self.label = label
        self.basis = basis
        self.aggregation = aggregation
        self.period = period
        self.periodWords = periodWords
        self.direction = direction
        self.kind = kind
        self.broken = broken
        self.problem = problem
        self.value = value
        self.count = count
        self.text = text
        self.figure = figure
        self.unit = unit
        self.target = target
        self.targetText = targetText
        self.targetWords = targetWords
        self.status = status
        self.series = series
    }
}

/// What a metric can count on a tracker (`metricOptions`' element).
public struct MetricBasisOption: Sendable, Hashable, Identifiable {
    /// "value", "count", "field:distance", "rollup:volume", "ratio:time/distance".
    public var id: String
    public var label: String
    public var basis: MetricBasis
    public var field: String?
    public var over: String?
    /// The implied one: count, ratio's sum.
    public var aggregation: MetricAggregation?
    public var kind: MetricKind?
    /// How's choices; `[]` where the basis implies one.
    public var aggregations: [MetricAggregation]
    /// A time category may narrow it.
    public var categories: Bool

    public init(id: String, label: String, basis: MetricBasis, field: String? = nil, over: String? = nil,
                aggregation: MetricAggregation? = nil, kind: MetricKind? = nil,
                aggregations: [MetricAggregation] = [], categories: Bool = false) {
        self.id = id
        self.label = label
        self.basis = basis
        self.field = field
        self.over = over
        self.aggregation = aggregation
        self.kind = kind
        self.aggregations = aggregations
        self.categories = categories
    }
}

/// How a metric's target is typed.
public struct MetricTargetSpec: Sendable, Hashable {
    public var kind: MetricKind
    /// "km", "/km", "/100 m", "km/h"; `""` for a count or a duration.
    public var unit: String
    /// A pace's.
    public var per: MeasureUnit?
    /// A pace's, only when not 1 (100, 500).
    public var count: Int?
    public var step: Double
    public var decimals: Int
    /// `metricTargetScale`.
    public var scale: Int
    /// `.decrease` (At most) for a pace.
    public var direction: GoalDirection
    /// A measured figure's.
    public var dimension: MeasureDimension?
    /// A measured figure's: it can be below zero (a temperature, an elevation).
    public var signed: Bool?

    public init(kind: MetricKind, unit: String, per: MeasureUnit? = nil, count: Int? = nil, step: Double,
                decimals: Int, scale: Int, direction: GoalDirection, dimension: MeasureDimension? = nil,
                signed: Bool? = nil) {
        self.kind = kind
        self.unit = unit
        self.per = per
        self.count = count
        self.step = step
        self.decimals = decimals
        self.scale = scale
        self.direction = direction
        self.dimension = dimension
        self.signed = signed
    }
}

/// A metric's goal when it has a usable one.
public struct MetricGoal: Sendable, Hashable {
    public var targetValue: Double
    public var direction: GoalDirection

    public init(targetValue: Double, direction: GoalDirection) {
        self.targetValue = targetValue
        self.direction = direction
    }
}

/// One Over or How choice.
public struct MetricChoice<ID: Hashable & Sendable>: Sendable, Hashable, Identifiable {
    public var id: ID
    public var label: String

    public init(id: ID, label: String) {
        self.id = id
        self.label = label
    }
}

public struct TrackerMetrics: Sendable {
    public let cal: JSCalendar
    /// Counts, plain ratios, free-text figures, durations and chart labels.
    /// Measured figures print en-US (C-159).
    public let locale: Locale
    public let words: DateWords

    public init(cal: JSCalendar, locale: Locale, words: DateWords) {
        self.cal = cal
        self.locale = locale
        self.words = words
    }

    // MARK: The vocabulary (1.5)

    /// `MAX_METRICS`: the most metrics a tracker carries.
    public static let maxMetrics = 8
    public static let bases: [MetricBasis] = [.value, .field, .rollup, .count, .ratio]
    public static let aggregations: [MetricAggregation] = [.sum, .mean, .max, .min, .latest, .count]
    public static let periods: [MetricPeriod] = [.day, .week, .month, .year, .all]
    /// The substrates whose records carry metrics.
    public static let substrates: [Substrate] = [.number, .time, .dataset]
    public static let basesFor: [Substrate: [MetricBasis]] = [
        .number: [.value, .count], .time: [.value, .count], .dataset: [.field, .rollup, .count, .ratio],
    ]
    /// A window in words, after a figure ("12.1 km this week").
    public static let periodWords: [MetricPeriod: String] = [
        .day: "today", .week: "this week", .month: "this month", .year: "this year", .all: "all time",
    ]
    /// The Over choices, in order.
    public static let periodOptions: [MetricChoice<MetricPeriod>] = [
        MetricChoice(id: .day, label: "Today"), MetricChoice(id: .week, label: "This week"),
        MetricChoice(id: .month, label: "This month"), MetricChoice(id: .year, label: "This year"),
        MetricChoice(id: .all, label: "All time"),
    ]
    /// The How choices, in order (`count` is read but not offered).
    public static let aggregationOptions: [MetricChoice<MetricAggregation>] = [
        MetricChoice(id: .sum, label: "Total"), MetricChoice(id: .mean, label: "Average"),
        MetricChoice(id: .max, label: "Most"), MetricChoice(id: .min, label: "Least"),
        MetricChoice(id: .latest, label: "Latest"),
    ]
    /// The aggregation a writer puts on a basis that ignores it.
    public static let impliedAggregation: [MetricBasis: MetricAggregation] = [.count: .count, .ratio: .sum]
    /// How many periods a metric's small chart draws (`all` charts by month).
    public static let seriesLength: [MetricPeriod: Int] = [.day: 7, .week: 8, .month: 6, .year: 5, .all: 12]
    /// The scale a ratio's target is stored at.
    public static let ratioScale = 6

    private static let how: [MetricAggregation] = aggregationOptions.map(\.id)
    private static let periodDays: [MetricPeriod: Int] = [.day: 1, .week: 7, .month: 31, .year: 366]
    private static let possessive: [MetricPeriod: String] = [
        .day: "Today\u{2019}s", .week: "This week\u{2019}s", .month: "This month\u{2019}s", .year: "This year\u{2019}s",
    ]

    // MARK: Which trackers carry metrics (2.5.2)

    /// `metricsOfferedFor(substrate, inputMethod)`: number amounts and
    /// counters (connected ones too), time and dataset trackers. A number
    /// tracker without an input method, or the retired `timer`, reads as an
    /// amount.
    public static func metricsOfferedFor(_ substrate: Substrate?, inputMethod: String?) -> Bool {
        offered(substrate, inputMethod.map(JSONValue.string))
    }

    private static func offered(_ substrate: Substrate?, _ inputMethod: JSONValue?) -> Bool {
        if substrate == .time || substrate == .dataset { return true }
        guard substrate == .number else { return false }
        guard jsTruthy(inputMethod) else { return true }
        return ["value", "counter", "timer"].contains { Units.isString(inputMethod, $0) }
    }

    /// `offersMetrics(tracker)`.
    public static func offersMetrics(_ t: TrackerRef?) -> Bool {
        offered(t?.substrate, t?.value["inputMethod"])
    }

    /// `metricsOf(tracker)`: a tracker's metrics as its record holds them, in
    /// order: none when it doesn't take them, objects only, at most 8.
    public static func metricsOf(_ t: TrackerRef?) -> [MetricDef] {
        guard offersMetrics(t) else { return [] }
        return Array((t?.value["metrics"]?.arrayValue ?? []).lazy.compactMap(MetricDef.init(json:)).prefix(maxMetrics))
    }

    // MARK: Columns (2.5.3, 2.5.4)

    private static func hasText(_ v: JSONValue?) -> Bool {
        if case .string(let s)? = v { return !JSText.trim(s).isEmpty }
        return false
    }

    /// `columnOf(tracker, key)`: the first column with that key.
    private static func column(_ t: TrackerRef?, _ key: JSONValue?) -> FieldDef? {
        guard hasText(key), case .string(let k)? = key else { return nil }
        return Units.findByKey(t?.value["fields"], k).map(FieldDef.init(raw:))
    }

    private static func rollup(_ t: TrackerRef?, _ key: JSONValue?) -> RollupDef? {
        guard hasText(key), case .string(let k)? = key else { return nil }
        return Units.findByKey(t?.value["rollups"], k).map(RollupDef.init(raw:))
    }

    private static func columns(_ t: TrackerRef?) -> [FieldDef] {
        (t?.value["fields"]?.arrayValue ?? []).compactMap(FieldDef.init(json:))
    }

    /// `(f.type || 'number') === type`.
    private static func hasType(_ f: FieldDef, _ type: String) -> Bool {
        let own = f.raw["type"]
        return jsTruthy(own) ? Units.isString(own, type) : type == "number"
    }

    private static func isNumeric(_ f: FieldDef?) -> Bool {
        guard let f else { return false }
        return DatasetSchema.numericFieldTypes.contains { hasType(f, $0) }
    }

    private static func isDistance(_ f: FieldDef?) -> Bool {
        guard let f else { return false }
        return hasType(f, "number") && Units.isString(f.raw["dimension"], MeasureDimension.distance.rawValue)
    }

    /// `durationUnitSeconds(unit)`: seconds in one unit of a duration
    /// column's unit word ("min" → 60); nil when it isn't a time unit, or is
    /// blank (which is not read as seconds).
    public static func durationUnitSeconds(_ unit: String?) -> Double? {
        Workout.timeUnitSeconds(unit).map(Double.init)
    }

    /// `columnSeconds(field, tracker)`: seconds per record unit of a duration
    /// column with a time unit, else nil. A workout's moving column always
    /// reads as a time: whole seconds unless its unit word says otherwise.
    public static func columnSeconds(_ field: FieldDef?, tracker: TrackerRef?) -> Double? {
        guard let field, hasType(field, "duration") else { return nil }
        if Workout.isMovingField(tracker, field.raw) { return Double(Workout.movingUnitSeconds(field.raw)) }
        let unit = field.raw["unit"]
        return Units.isNullish(unit) ? nil : durationUnitSeconds(jsString(unit))
    }

    /// `rollupAst(tracker, key)`: a total parsed; nil when it doesn't parse.
    static func ast(of rollup: RollupDef?, fields: [FieldDef]) -> RollupAST? {
        guard let rollup else { return nil }
        // `Object.keys(fieldScalesOf(fields))`, which holds no `__proto__`.
        let keys = fields.map { jsString($0.raw["key"]) }.filter { $0 != "__proto__" }
        return DatasetSchema.rollupAsts([rollup], fieldKeys: keys).first?.ast
    }

    private static func rollupAst(_ t: TrackerRef?, _ key: JSONValue?) -> RollupAST? {
        ast(of: rollup(t, key), fields: columns(t))
    }

    /// `readsTemperature(tracker, metric)`: an affine scale, so a Total of
    /// its readings means nothing and computes nothing.
    private static func readsTemperature(_ t: TrackerRef?, _ metric: MetricDef) -> Bool {
        switch basis(metric) {
        case .value?, .field?, .rollup?:
            return Figures.measureFor(t.map(FigureHolder.init), metricFigureOpts(metric))?.dimension == .temperature
        default:
            return false
        }
    }

    // MARK: Known words, as `===` reads them

    private static func known<E: LexEnum>(_ v: JSONValue?, _ type: E.Type) -> E? {
        guard case .string(let s)? = v, let e = E(rawValue: s), JSText.utf8Equal(e.rawValue, s) else { return nil }
        return e
    }

    private static func basis(_ m: MetricDef) -> MetricBasis? { known(m.raw["basis"], MetricBasis.self) }
    private static func aggregation(_ m: MetricDef) -> MetricAggregation? {
        known(m.raw["aggregation"], MetricAggregation.self)
    }

    private static func period(_ m: MetricDef) -> MetricPeriod? { known(m.raw["period"], MetricPeriod.self) }

    /// `String(x ?? '')`.
    private static func word(_ v: JSONValue?) -> String { Units.isNullish(v) ? "" : jsString(v) }

    // MARK: What a metric is (2.5.3, 2.5.4)

    /// `metricProblem(tracker, metric)`: what is wrong with a metric on this
    /// tracker, the first that applies; nil when it computes.
    public static func metricProblem(_ t: TrackerRef?, _ metric: MetricDef?) -> MetricProblem? {
        guard let metric else { return MetricProblem(code: .basis, name: "") }
        let m = metric.raw
        let v = t?.value ?? [:]
        let substrate = t?.substrate
        guard offersMetrics(t), let substrate, let offered = basesFor[substrate] else {
            let input = v["inputMethod"]
            return MetricProblem(code: .input, name: jsTruthy(input) ? jsString(input) : substrate?.rawValue ?? "")
        }
        guard let basis = basis(metric), offered.contains(basis) else {
            return MetricProblem(code: .basis, name: word(m["basis"]))
        }
        guard period(metric) != nil else { return MetricProblem(code: .period, name: word(m["period"])) }
        if impliedAggregation[basis] == nil, aggregation(metric) == nil {
            return MetricProblem(code: .aggregation, name: word(m["aggregation"]))
        }
        if let choice = named(m["choice"]) {
            let categories = substrate == .time ? v["categories"]?.arrayValue ?? [] : []
            if !categories.contains(where: { Units.jsSame($0, choice) }) {
                return MetricProblem(code: .choice, name: jsString(choice))
            }
        }
        switch basis {
        case .field where !isNumeric(column(t, m["field"])):
            return MetricProblem(code: .field, name: word(m["field"]))
        case .rollup where rollupAst(t, m["field"]) == nil:
            return MetricProblem(code: .rollup, name: word(m["field"]))
        case .ratio where !isNumeric(column(t, m["field"])):
            return MetricProblem(code: .field, name: word(m["field"]))
        case .ratio where !isNumeric(column(t, m["over"])):
            return MetricProblem(code: .over, name: word(m["over"]))
        default:
            break
        }
        if aggregation(metric) == .sum, readsTemperature(t, metric) {
            return MetricProblem(code: .aggregation, name: MetricAggregation.sum.rawValue)
        }
        return nil
    }

    /// A metric's choice when it names one: neither null nor `""`.
    private static func named(_ choice: JSONValue?) -> JSONValue? {
        Units.isNullish(choice) || Units.isString(choice, "") ? nil : choice
    }

    /// `isBrokenMetric(tracker, metric)`.
    public static func isBrokenMetric(_ t: TrackerRef?, _ metric: MetricDef?) -> Bool {
        metricProblem(t, metric) != nil
    }

    /// `ratioKind(tracker, metric)`: `.pace` (time over a distance), `.speed`
    /// (a distance over time) or `.ratio`.
    public static func ratioKind(_ t: TrackerRef?, _ metric: MetricDef?) -> MetricKind {
        let a = column(t, metric?.raw["field"])
        let b = column(t, metric?.raw["over"])
        if columnSeconds(a, tracker: t) != nil, isDistance(b) { return .pace }
        if isDistance(a), columnSeconds(b, tracker: t) != nil { return .speed }
        return .ratio
    }

    /// `metricKind(tracker, metric)`: how its figure reads; nil when its
    /// basis is unknown. It doesn't ask `metricProblem`, so a broken metric
    /// still has a target spec.
    public static func metricKind(_ t: TrackerRef?, _ metric: MetricDef?) -> MetricKind? {
        guard let metric, let basis = basis(metric) else { return nil }
        if basis == .count { return .count }
        if basis == .ratio { return ratioKind(t, metric) }
        if aggregation(metric) == .count { return .count }
        if basis == .value, t?.substrate == .time { return .duration }
        if basis == .field, columnSeconds(column(t, metric.raw["field"]), tracker: t) != nil { return .duration }
        return Figures.isMeasured(t.map(FigureHolder.init), metricFigureOpts(metric)) ? .measure : .number
    }

    /// `metricFigureOpts(metric)`: the opts that print its figure.
    public static func metricFigureOpts(_ metric: MetricDef?) -> FigureOpts {
        guard let metric else { return FigureOpts() }
        let key = metric.raw["field"]?.stringValue
        switch basis(metric) {
        case .field?: return FigureOpts(field: key.map(FieldRef.column))
        case .rollup?: return FigureOpts(field: .rollup(key ?? ""))
        default: return FigureOpts()
        }
    }

    /// The same with the caller's system and owner (`viewerOpts`).
    private static func figureOpts(_ metric: MetricDef, _ opts: FigureOpts) -> FigureOpts {
        FigureOpts(field: metricFigureOpts(metric).field, system: opts.system, owner: opts.owner)
    }

    /// `metricTargetScale(tracker, metric)`: the scale its target is stored
    /// at: the tracker's for a value, the column's for a field, 0 for a
    /// count, a total and anything in seconds, 6 for a ratio.
    public static func metricTargetScale(_ t: TrackerRef?, _ metric: MetricDef?) -> Int {
        switch metricKind(t, metric) {
        case .count?, .duration?: return 0
        case .pace?, .speed?, .ratio?: return ratioScale
        default: break
        }
        let basis = metric.flatMap(basis)
        if basis == .rollup { return 0 }
        return Figures.recordScale(t.map(FigureHolder.init), basis == .field ? metricFigureOpts(metric) : FigureOpts())
    }

    // MARK: Windows (2.5.5)

    /// `metricWindow(period, now)`: a period's window as local day keys; nil
    /// for `all` or an unknown one (every entry).
    public func metricWindow(_ period: String?, now: Date) -> MetricWindow? {
        window(Self.known(period.map(JSONValue.string), MetricPeriod.self), now: now)
    }

    private func window(_ period: MetricPeriod?, now: Date) -> MetricWindow? {
        switch period {
        case .day?:
            let key = cal.dayKey(now)
            return MetricWindow(from: key, to: key)
        case .week?:
            let week = Dates(cal: cal, words: words).weekWindow(anchor: now, now: now)
            return MetricWindow(from: week.cols[0].key, to: week.cols[6].key)
        case .month?:
            let p = cal.parts(of: now)
            return MetricWindow(from: cal.dayKey(cal.make(p.year, p.month0, 1)),
                                to: cal.dayKey(cal.make(p.year, p.month0 + 1, 0)))
        case .year?:
            let year = cal.parts(of: now).year
            return MetricWindow(from: "\(year)-01-01", to: "\(year)-12-31")
        case .all?, nil:
            return nil
        }
    }

    // MARK: Reading entries (2.5.6, 2.5.7)

    /// One entry's reading: a record number, a ratio's denominator, and when
    /// within its day it was made (`latest`'s tiebreak).
    private struct Point {
        var date: String
        var value: Double
        var over: Double?
        var at: String
    }

    /// `x == null || !Number.isFinite(Number(x)) ? null : Number(x)`.
    private static func finite(_ v: JSONValue?) -> Double? {
        guard !Units.isNullish(v) else { return nil }
        let n = jsNumber(v)
        return n.isFinite ? n : nil
    }

    /// A column as a row's value is read from it.
    private struct ColumnReader {
        let key: String
        let scale: Int
        let seconds: Double?

        init?(_ t: TrackerRef?, _ key: JSONValue?) {
            guard let field = TrackerMetrics.column(t, key), case .string(let k)? = key else { return nil }
            self.key = k
            self.scale = Figures.recordScale(t.map(FigureHolder.init), FigureOpts(field: .column(k)))
            self.seconds = TrackerMetrics.columnSeconds(field, tracker: t)
        }

        func read(_ e: EntryRef) -> Double? {
            guard let n = TrackerMetrics.finite(Units.findByKey(e.value["fields"], key)?["value"]) else { return nil }
            let real = fromStored(n, scale: scale)
            return seconds.map { real * $0 } ?? real
        }
    }

    /// `pointsOf(tracker, entries, metric)`: one point per entry the metric
    /// reads, oldest first.
    private static func points(_ t: TrackerRef?, _ entries: [EntryRef], _ metric: MetricDef) -> [Point] {
        let m = metric.raw
        let timed = t?.substrate == .time
        let read: (EntryRef) -> (value: Double, over: Double?)?
        switch basis(metric) {
        case .count?:
            // A time entry without a value is no session.
            read = timed ? { finite($0.value["value"]).map { _ in (1, nil) } } : { _ in (1, nil) }
        case .value?:
            let scale = timed ? 0 : Figures.recordScale(t.map(FigureHolder.init))
            read = { e in finite(e.value["value"]).map { (timed ? $0 : fromStored($0, scale: scale), nil) } }
        case .field?:
            let a = ColumnReader(t, m["field"])
            read = { e in a?.read(e).map { ($0, nil) } }
        case .ratio?:
            let a = ColumnReader(t, m["field"])
            let b = ColumnReader(t, m["over"])
            read = { e in
                guard let top = a?.read(e), let bottom = b?.read(e) else { return nil }
                return (top, bottom)
            }
        case .rollup?:
            let fields = columns(t)
            let ast = ast(of: rollup(t, m["field"]), fields: fields)
            let scales = DatasetSchema.fieldScales(fields)
            read = { e in DatasetSchema.rowRollup(e, ast: ast, fieldScales: scales).map { ($0, nil) } }
        case nil:
            return []
        }
        let choice = named(m["choice"])
        var out: [Point] = []
        for e in entries {
            guard case .string(let date)? = e.value["date"], !date.isEmpty else { continue }
            if let choice, !Units.jsSame(e.value["choice"], choice) { continue }
            guard let r = read(e), r.over != nil || r.value.isFinite else { continue }
            let at = Analytics.truthyString(e.value["startedAt"]) ?? Analytics.truthyString(e.value["createdAt"]) ?? ""
            out.append(Point(date: date, value: r.value, over: r.over, at: at))
        }
        return out.stableSorted { a, b in
            let d = Analytics.keyOrder(a.date, b.date)
            return d != 0 ? d < 0 : jsLocaleCompare(a.at, b.at) < 0
        }
    }

    /// `p.date >= win.from && p.date <= win.to`, by code unit.
    private static func inWindow(_ points: [Point], _ window: MetricWindow?) -> [Point] {
        guard let window else { return points }
        return points.filter { !Analytics.precedes($0.date, window.from) && !Analytics.precedes(window.to, $0.date) }
    }

    /// `fold(points, metric)`: the window's points as one record number, nil
    /// for none. Sums run in the points' order.
    private static func fold(_ points: [Point], _ metric: MetricDef) -> Double? {
        guard let last = points.last else { return nil }
        let basis = basis(metric)
        let aggregation = aggregation(metric)
        if basis == .count || aggregation == .count { return Double(points.count) }
        let sum = points.reduce(0) { $0 + $1.value }
        if basis == .ratio {
            let bottom = points.reduce(0) { $0 + ($1.over ?? 0) }
            return bottom != 0 && (sum / bottom).isFinite ? sum / bottom : nil
        }
        switch aggregation {
        case .mean?: return sum / Double(points.count)
        case .max?: return points.reduce(-.infinity) { WorkoutRoute.jsMax($0, $1.value) }
        case .min?: return points.reduce(.infinity) { WorkoutRoute.jsMin($0, $1.value) }
        case .latest?: return last.value
        default: return sum
        }
    }

    /// `sumsUp(metric)`: a sum or a count reads an empty window as 0 where a
    /// status or a bar needs a number.
    private static func sumsUp(_ metric: MetricDef) -> Bool {
        let aggregation = aggregation(metric)
        return basis(metric) == .count || aggregation == .sum || aggregation == .count
    }

    // MARK: Printing (2.5.8)

    /// A metric's figures in words: `text` with its unit ("12.10 km"),
    /// `bare` without, `trim` a target's ("10 km"), `unit` what a reader sees
    /// beside a figure, `base` the record unit its status carries.
    private struct Printer {
        var text: (Double) -> String
        var bare: (Double) -> String
        var trim: (Double) -> String
        var unit: (Double) -> String
        var base: String

        init(text: @escaping (Double) -> String, bare: @escaping (Double) -> String,
             trim: @escaping (Double) -> String, unit: @escaping (Double) -> String, base: String) {
            self.text = text
            self.bare = bare
            self.trim = trim
            self.unit = unit
            self.base = base
        }

        /// One voice for all three, no unit beside it.
        init(plain f: @escaping (Double) -> String, base: String = "") {
            self.init(text: f, bare: f, trim: f, unit: { _ in "" }, base: base)
        }
    }

    private static func withUnit(_ s: String, _ unit: String) -> String { unit.isEmpty ? s : "\(s) \(unit)" }

    /// `Math.round(n * 100) / 100`.
    private static func round2(_ n: Double) -> Double { jsRound(n * 100) / 100 }

    /// `plainRatio(n)`: three significant digits below 1, else two places.
    private func plainRatio(_ n: Double) -> String {
        guard n.isFinite else { return "" }
        guard n != 0, abs(n) < 1 else { return JSFormat.formatNum(Self.round2(n), locale: locale) }
        // `Number(n.toPrecision(3))`: 10^e is the largest power of ten at or
        // below |n|. Past 100 places it prints as 0 whatever it is.
        let e = JSDecimal.shortest(abs(n)).exponent - 1
        let rounded = 2 - e <= 100 ? jsNumber(string: jsToFixed(n, 2 - e)) : n
        return JSFormat.formatNum(rounded, locale: locale)
    }

    private func printer(_ t: TrackerRef?, _ metric: MetricDef, _ kind: MetricKind, _ opts: FigureOpts,
                         _ viewer: UnitsViewer) -> Printer {
        let system = opts.system ?? viewer.system
        let locale = locale
        switch kind {
        case .count:
            return Printer(plain: { JSFormat.formatNum(jsRound($0), locale: locale) })
        case .duration:
            return Printer(plain: { DurationText.formatDurationPadded(jsRound($0)) }, base: "s")
        case .ratio:
            return Printer(plain: { self.plainRatio($0) })
        case .pace:
            let sport = Workout.sportEntry(of: t)
            let per = Workout.paceDistance(sport, system: system)
            let words = Workout.paceUnitText(sport, system: system)
            func pace(_ n: Double, bare: Bool) -> String {
                Units.formatPace(seconds: n, metres: 1, per: per.unit, count: Double(per.count), bare: bare, system: system,
                                 locale: viewer.locale)
            }
            return Printer(text: { pace($0, bare: false) }, bare: { pace($0, bare: true) },
                           trim: { pace($0, bare: false) }, unit: { _ in words }, base: "s/m")
        case .speed:
            let unit = MeasureDimension.speed.unit(system).rawValue
            return Printer(text: { Units.formatSpeed(seconds: 1, metres: $0, system: system, locale: viewer.locale) },
                           bare: { Units.formatSpeed(seconds: 1, metres: $0, bare: true, system: system, locale: viewer.locale) },
                           trim: { Units.formatSpeed(seconds: 1, metres: $0, trim: true, system: system, locale: viewer.locale) },
                           unit: { _ in unit }, base: "m/s")
        case .measure:
            let holder = t.map(FigureHolder.init)
            let fo = Self.figureOpts(metric, opts)
            func figure(_ n: Double, bare: Bool = false, trim: Bool? = nil) -> String {
                let o = FigureOpts(field: fo.field, system: fo.system, owner: fo.owner, trim: trim, bare: bare)
                return Figures.measuredFigure(holder, n, o, viewer: viewer) ?? ""
            }
            let unit = Figures.figureUnit(holder, fo, viewer: viewer)
            return Printer(text: { figure($0) }, bare: { figure($0, bare: true) }, trim: { figure($0, trim: true) },
                           unit: { _ in unit }, base: Figures.measureFor(holder, fo)?.base ?? "")
        case .number:
            break
        }
        let holder = Self.freeText(t, metric)
        let unit = Connections.text(holder["unit"])
        guard Self.basis(metric) == .value else {
            // A free-text column or total.
            func number(_ n: Double) -> String { JSFormat.formatNum(Self.round2(n), locale: locale) }
            return Printer(text: { Self.withUnit(number($0), unit) }, bare: number,
                           trim: { Self.withUnit(number($0), unit) }, unit: { _ in unit }, base: unit)
        }
        // The tracker's free-text voice.
        let scale = Double(Figures.recordScale(t.map(FigureHolder.init)))
        let mean = Self.aggregation(metric) == .mean
        func number(_ n: Double) -> String {
            mean ? Readings.fmtShort(jsRound(n * 10) / 10, scale: max(scale, 1), locale: locale, viewer: viewer)
                : Readings.fmtReal(n, scale: scale, locale: locale, viewer: viewer)
        }
        return Printer(text: { Self.withUnit(number($0), Connections.unitFor(t, $0)) }, bare: number,
                       trim: { Self.withUnit(Readings.fmtShort($0, scale: scale, locale: locale, viewer: viewer), Connections.unitFor(t, $0)) },
                       unit: { Connections.unitFor(t, $0) }, base: unit)
    }

    /// What holds a free-text figure's unit: the tracker, the total or the
    /// column.
    private static func freeText(_ t: TrackerRef?, _ metric: MetricDef) -> JSONObject {
        switch basis(metric) {
        case .value?: t?.value ?? [:]
        case .rollup?: rollup(t, metric.raw["field"])?.raw ?? [:]
        default: column(t, metric.raw["field"])?.raw ?? [:]
        }
    }

    // MARK: Targets (2.5.9)

    /// `metricTargetSpec(tracker, metric, opts)`: how a metric's target is
    /// typed; nil when its basis is unknown.
    public static func metricTargetSpec(_ t: TrackerRef?, _ metric: MetricDef?, _ opts: FigureOpts = .init(),
                                        viewer: UnitsViewer) -> MetricTargetSpec? {
        guard let metric, let kind = metricKind(t, metric) else { return nil }
        let system = opts.system ?? viewer.system
        let scale = metricTargetScale(t, metric)
        func spec(_ unit: String, step: Double, decimals: Int) -> MetricTargetSpec {
            MetricTargetSpec(kind: kind, unit: unit, step: step, decimals: decimals, scale: scale,
                             direction: kind == .pace ? .decrease : .increase)
        }
        switch kind {
        case .count: return spec("", step: 1, decimals: 0)
        case .duration: return spec("", step: 60, decimals: 0)
        case .ratio: return spec("", step: 0.01, decimals: 3)
        case .pace:
            let sport = Workout.sportEntry(of: t)
            let per = Workout.paceDistance(sport, system: system)
            var out = spec(Workout.paceUnitText(sport, system: system), step: 5, decimals: 0)
            out.per = per.unit
            out.count = per.count != 1 ? per.count : nil
            return out
        case .speed:
            let unit = MeasureDimension.speed.unit(system).rawValue
            return spec(unit, step: Units.stepFor(unit), decimals: Units.decimalsFor(unit))
        case .measure:
            let holder = t.map(FigureHolder.init)
            let fo = figureOpts(metric, opts)
            var out = spec(Figures.figureUnit(holder, fo, viewer: viewer), step: Figures.figureStep(holder, fo, viewer: viewer),
                           decimals: Figures.figureDecimals(holder, fo, viewer: viewer))
            out.dimension = Figures.measureFor(holder, fo)?.dimension
            out.signed = out.dimension == .temperature || out.dimension == .elevation
            return out
        case .number:
            return spec(Connections.text(freeText(t, metric)["unit"]), step: 1 / Scale.pow10[scale], decimals: min(scale, 3))
        }
    }

    /// A pace's metres: seconds per metre × this is what is typed.
    private static func paceMetres(_ spec: MetricTargetSpec) -> Double {
        (spec.per ?? .km).toBase(1) * Double(spec.count ?? 1)
    }

    /// `metricTargetToDisplay(tracker, metric, stored, opts)`: the display
    /// number a stored target is typed as; nil for none.
    public static func metricTargetToDisplay(_ t: TrackerRef?, _ metric: MetricDef?, _ stored: JSONValue?,
                                             _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> Double? {
        guard let n = target(stored), let metric,
              let spec = metricTargetSpec(t, metric, opts, viewer: viewer) else { return nil }
        let record = fromStored(n, scale: spec.scale)
        switch spec.kind {
        case .count, .duration, .ratio, .number: return record
        case .pace: return record * (spec.per ?? .km).toBase(1) * Double(spec.count ?? 1)
        case .speed: return Units.toDisplay(record, spec.unit)
        case .measure:
            return Figures.recordToDisplay(t.map(FigureHolder.init), record, figureOpts(metric, opts), viewer: viewer)
        }
    }

    /// `Number(stored)` of a target that is there: not null, not `""`, finite.
    private static func target(_ stored: JSONValue?) -> Double? {
        Units.isString(stored, "") ? nil : finite(stored)
    }

    /// `typedText(…)`: a display number as the text an input holds, at the
    /// target's places.
    private static func typedText(_ t: TrackerRef?, _ metric: MetricDef, _ spec: MetricTargetSpec, _ display: Double?,
                                  _ opts: FigureOpts, _ viewer: UnitsViewer) -> String {
        guard let n = display, n.isFinite else { return "" }
        switch spec.kind {
        case .pace: return paceText(n)
        case .count, .duration: return jsNumberString(jsRound(n))
        case .measure:
            return FigureHelpers.inputText(t.map(FigureHolder.init), n, figureOpts(metric, opts), viewer: viewer)
        case .speed, .ratio, .number: return jsNumberString(jsNumber(string: jsToFixed(n, spec.decimals)))
        }
    }

    /// `metricTargetInputText(tracker, metric, stored, opts)`: the text a
    /// target's input holds ("10", "5:30", "3600"); ungrouped, so it reads
    /// back. `""` for none.
    public static func metricTargetInputText(_ t: TrackerRef?, _ metric: MetricDef?, _ stored: JSONValue?,
                                             _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> String {
        guard let metric, let spec = metricTargetSpec(t, metric, opts, viewer: viewer) else { return "" }
        let display = metricTargetToDisplay(t, metric, stored, opts, viewer: viewer)
        return typedText(t, metric, spec, display, opts, viewer)
    }

    /// `metricTargetToStored(tracker, metric, display, opts)`: a typed target
    /// as the integer the metric's goal stores; nil when nothing readable is
    /// typed. `display` is the number `metricTargetSpec` describes, or a
    /// pace's typed text. `seeds` (JS `opts.seeds`, then `opts.seed`) keep a
    /// stored target untouched when the typed text is what it printed.
    public static func metricTargetToStored(_ t: TrackerRef?, _ metric: MetricDef?, _ display: JSONValue?,
                                            seeds: [JSONValue?] = [], _ opts: FigureOpts = .init(),
                                            viewer: UnitsViewer) -> Int? {
        guard let metric, let spec = metricTargetSpec(t, metric, opts, viewer: viewer) else { return nil }
        let typed: Double?
        if spec.kind == .pace, case .string(let text)? = display {
            typed = parsePace(text).map(Double.init)
        } else {
            typed = target(display)
        }
        guard let n = typed else { return nil }
        let text = typedText(t, metric, spec, n, opts, viewer)
        for seed in seeds {
            // `Number(s?.stored)`: nil is NaN, null 0.
            guard let stored = Int(exactly: jsNumber(seed)) else { continue }
            let shown = metricTargetToDisplay(t, metric, .int(stored), opts, viewer: viewer)
            if JSText.utf8Equal(typedText(t, metric, spec, shown, opts, viewer), text) { return stored }
        }
        switch spec.kind {
        case .count, .duration: return Int(exactly: jsRound(n))
        case .pace: return n > 0 ? Int(exactly: jsRound(n / paceMetres(spec) * Scale.pow10[ratioScale])) : nil
        case .speed: return Units.toBase(n, spec.unit).flatMap { toStored($0, scale: ratioScale) }
        case .ratio, .number: return toStored(n, scale: spec.scale)
        case .measure:
            return Figures.displayToRecord(t.map(FigureHolder.init), n, figureOpts(metric, opts), viewer: viewer)
                .flatMap { toStored($0, scale: spec.scale) }
        }
    }

    /// `metricTargetText(tracker, metric, stored, opts)`: a stored target as
    /// a reader reads it ("10 km", "5:30 /km", "2h", "12"); `""` for none.
    public func metricTargetText(_ t: TrackerRef?, _ metric: MetricDef?, _ stored: JSONValue?,
                                 _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> String {
        guard let n = Self.target(stored), let metric, let kind = Self.metricKind(t, metric) else { return "" }
        return printer(t, metric, kind, opts, viewer).trim(fromStored(n, scale: Self.metricTargetScale(t, metric)))
    }

    /// `parsePace(text)`: a typed pace as seconds per km or mi (or per a
    /// workout's 100 m, 100 yd or 500 m): "5:30", "1:05:30", "5:30 /km",
    /// "1:52 /100 m", "2:05 per 500 m", or whole or decimal minutes ("5",
    /// "5.5"); nil otherwise.
    public static func parsePace(_ text: String?) -> Int? {
        var s = Array(GoalText.jsLowerCase(JSText.trim(text ?? "")).unicodeScalars)
        stripPer(&s, units: ["km", "mi", "mile", "kilometre", "kilometer"], counted: false)
        stripPer(&s, units: ["m", "metre", "meter", "yd", "yard"], counted: true)
        var out = String.UnicodeScalarView()
        out.append(contentsOf: s)
        return DurationText.parseClock(JSText.trim(String(out)))
    }

    /// Drops one `\s*(?:min\s*)?(?:\/|per)\s*(?:\d+\s*)?(?:unit)s?\.?$`, the
    /// digits required when `counted`. No unit ends in an `s` or a `.` and
    /// the longer ones don't end in a shorter one, so reading it back from
    /// the end takes what the expression matches.
    private static func stripPer(_ s: inout [Unicode.Scalar], units: [String], counted: Bool) {
        var end = s.count
        func skipSpace() { while end > 0, JSText.isWhitespace(s[end - 1]) { end -= 1 } }
        func take(_ word: String) -> Bool {
            let w = Array(word.unicodeScalars)
            guard end >= w.count, s[(end - w.count) ..< end].elementsEqual(w) else { return false }
            end -= w.count
            return true
        }
        _ = take(".")
        _ = take("s")
        guard units.sorted(by: { $0.utf8.count > $1.utf8.count }).contains(where: { take($0) }) else { return }
        skipSpace()
        if counted {
            let from = end
            while end > 0, s[end - 1].value >= 0x30, s[end - 1].value <= 0x39 { end -= 1 }
            guard end < from else { return }
            skipSpace()
        }
        guard take("/") || take("per") else { return }
        skipSpace()
        if take("min") { skipSpace() }
        s.removeSubrange(end...)
    }

    /// `paceText(seconds)`: a pace's clock text ("5:30", "1:02:05").
    public static func paceText(_ seconds: Double?) -> String {
        DurationText.clockText(seconds)
    }

    /// `metricGoalOf(metric)`: its goal when it has a usable one: a reach
    /// with a target that reads as a finite number.
    public static func metricGoalOf(_ metric: MetricDef?) -> MetricGoal? {
        guard case .object(let g)? = metric?.raw["goal"], Units.isString(g["type"], "reach"),
              let target = finite(g["targetValue"]) else { return nil }
        return MetricGoal(targetValue: target, direction: direction(g))
    }

    private static func direction(_ goal: JSONObject) -> GoalDirection {
        Units.isString(goal["direction"], "decrease") ? .decrease : .increase
    }

    // MARK: The status (2.5.10)

    private static func status(_ metric: MetricDef, _ value: Double?, _ target: Double?, _ printer: Printer) -> GoalStatus {
        guard let goal = metricGoalOf(metric), let target else {
            return GoalStatus(type: "none", current: value, unit: printer.base)
        }
        guard let current = value ?? (sumsUp(metric) ? 0 : nil) else {
            // Nothing in the window to be at least or at most anything: open,
            // not failed.
            return GoalStatus(type: "reach", progress: 0, target: target, unit: printer.base,
                              direction: goal.direction.rawValue)
        }
        let met = goal.direction == .increase ? current >= target : current <= target
        // A target at or below zero has no fraction of itself to fill.
        let progress = target > 0 ? current / target : met ? 1 : 0
        return GoalStatus(type: "reach", met: met, progress: progress.isFinite ? max(0, min(1, progress)) : nil,
                          current: current, target: target, unit: printer.base, direction: goal.direction.rawValue,
                          label: "\(printer.bare(current)) / \(printer.trim(target))")
    }

    // MARK: Deriving (2.5.11)

    /// `deriveMetric(tracker, entries, metric, { now, system, owner, live })`:
    /// one metric worked out for a viewer. `entries` are the tracker's own,
    /// unfiltered (backfill included); nil is not loaded yet: no value, an
    /// indeterminate status, and the target's words still read.
    ///
    /// - Parameter bars: false leaves `series` empty, for a caller that only
    ///   reads the figure: over many entries the bars are most of the work.
    public func deriveMetric(_ t: TrackerRef?, _ entries: [EntryRef]?, _ metric: MetricDef?, now: Date,
                             live: LiveSession? = nil, _ opts: FigureOpts = .init(),
                             viewer: UnitsViewer, bars: Bool = true) -> DerivedMetric {
        let m = metric ?? MetricDef(raw: [:])
        let goal = Self.metricGoalOf(m)
        let problem = Self.metricProblem(t, m)
        let label = JSText.trim(Self.word(m.raw["label"]))
        let kind = problem == nil ? Self.metricKind(t, m) : nil
        // The target comes from the record, not the entries, so a metric
        // still loading keeps its target words; a broken one has none.
        let printer = kind.map { self.printer(t, m, $0, opts, viewer) }
        let target = printer == nil ? nil : goal.map { fromStored($0.targetValue, scale: Self.metricTargetScale(t, m)) }
        let targetText = target.flatMap { printer?.trim($0) } ?? ""
        var out = DerivedMetric(
            key: Self.word(m.raw["key"]), label: label.isEmpty ? Self.suggestedLabel(t, m) : label,
            basis: m.raw["basis"]?.stringValue, aggregation: m.raw["aggregation"]?.stringValue,
            period: m.raw["period"]?.stringValue,
            periodWords: Self.period(m).flatMap { Self.periodWords[$0] } ?? "", direction: goal?.direction, kind: kind,
            broken: problem != nil, problem: problem, value: nil, count: 0, text: "", figure: "", unit: "",
            target: target, targetText: targetText,
            targetWords: target == nil ? "" : "\(goal?.direction == .decrease ? "at most" : "at least") \(targetText)",
            status: GoalStatus(type: goal == nil ? "none" : "reach", direction: goal?.direction.rawValue,
                               indeterminate: true),
            series: [])
        guard let printer, let entries else { return out }

        let all = Self.points(t, entries, m)
        let window = Self.inWindow(all, self.window(Self.period(m), now: now))
        var value = Self.fold(window, m)
        // A running clock counts toward a time tracker's summed time: each
        // window holds today.
        let liveSeconds = Self.liveSeconds(t, m, live)
        if liveSeconds > 0 { value = (value ?? 0) + liveSeconds }
        out.value = value
        out.count = window.count
        if let value {
            out.text = printer.text(value)
            out.figure = printer.bare(value)
            out.unit = printer.unit(value)
        }
        out.status = Self.status(m, value, target, printer)
        if bars { out.series = series(all, m, printer, now: now, live: liveSeconds) }
        return out
    }

    private static func liveSeconds(_ t: TrackerRef?, _ m: MetricDef, _ live: LiveSession?) -> Double {
        guard let live, t?.substrate == .time, basis(m) == .value, aggregation(m) == .sum else { return 0 }
        if hasText(m.raw["choice"]), !Units.jsSame(live.category.map(JSONValue.string), m.raw["choice"]) { return 0 }
        return live.seconds.isNaN ? 0 : max(0, live.seconds.rounded(.down))
    }

    /// `deriveMetrics(tracker, entries, opts)`: every metric, in order.
    public func deriveMetrics(_ t: TrackerRef?, _ entries: [EntryRef]?, now: Date, live: LiveSession? = nil,
                              _ opts: FigureOpts = .init(), viewer: UnitsViewer, bars: Bool = true) -> [DerivedMetric] {
        Self.metricsOf(t).map { deriveMetric(t, entries, $0, now: now, live: live, opts, viewer: viewer, bars: bars) }
    }

    // MARK: The series (2.5.12)

    /// `seriesOf(points, metric, printer, now, live)`: the last periods for a
    /// small chart, oldest first.
    private func series(_ points: [Point], _ metric: MetricDef, _ printer: Printer, now: Date,
                        live: Double) -> [MetricBar] {
        guard let own = Self.period(metric), let n = Self.seriesLength[own] else { return [] }
        let period: MetricPeriod = own == .all ? .month : own
        guard let end = window(period, now: now)?.to, let days = Self.periodDays[period],
              let bucket = BucketPeriod(rawValue: period.rawValue) else { return [] }
        let past = points.filter { !Analytics.precedes(end, $0.date) }
        let analytics = Analytics(cal: cal, words: words)
        func buckets(_ aggregation: BucketAggregation, empty: Double?, _ pick: (Point) -> Double?) -> [Bucket] {
            analytics.buckets(past.map { DayValue(date: $0.date, value: pick($0)) }, period: bucket,
                              aggregation: aggregation, rangeDays: days * (n + 1), scale: 0, fill: true, empty: empty,
                              now: now)
        }
        var bars: [Bucket]
        if Self.basis(metric) == .ratio {
            bars = buckets(.sum, empty: nil, \.value).suffix(n)
            var bottom: [String: Double] = [:]
            for b in buckets(.sum, empty: nil, \.over) { bottom[b.key] = b.value }
            for i in bars.indices {
                let d = bottom[bars[i].key] ?? 0
                bars[i].value = d == 0 || d.isNaN ? nil : bars[i].value.map { $0 / d }
            }
        } else {
            let aggregation: BucketAggregation = switch Self.aggregation(metric) {
            case _ where Self.basis(metric) == .count: .sum
            case .mean?: .mean
            case .max?: .max
            case .min?: .min
            case .latest?: .last
            case .count?: .count
            case .sum?, nil: .sum
            }
            bars = buckets(aggregation, empty: Self.sumsUp(metric) ? 0 : nil, \.value).suffix(n)
        }
        if live > 0, let last = bars.indices.last {
            bars[last].value = (bars[last].value ?? 0) + live
            bars[last].empty = false
        }
        return bars.map { b in
            let label = !b.label.isEmpty ? b.label : b.date.map { analytics.bucketLabel($0, bucket) } ?? ""
            return MetricBar(key: b.key, label: label, long: longLabel(b.key, period), value: b.value,
                             text: b.value.map(printer.text) ?? "", empty: b.empty)
        }
    }

    private func longLabel(_ key: String, _ period: MetricPeriod) -> String {
        let dates = Dates(cal: cal, words: words)
        switch period {
        case .day: return "\(dates.weekdayName(key)), \(dates.shortDate(key))"
        case .week: return "Week of \(dates.shortDate(key))"
        case .year: return JSText.utf16Prefix(key, 4)
        case .month, .all:
            guard let day = dates.parseDayKey(key) else { return JSFormat.invalidDate }
            return DateWords(locale: words.locale, cal: cal).string(day, .monthLongYear)
        }
    }

    // MARK: What it counts (2.5.13)

    /// `metricOptions(tracker)`: what a metric can count on this tracker, in
    /// the order the editor offers them.
    public static func metricOptions(_ t: TrackerRef?) -> [MetricBasisOption] {
        guard let t, offersMetrics(t) else { return [] }
        func option(_ id: String, _ label: String, _ basis: MetricBasis, field: String? = nil, over: String? = nil,
                    implied: MetricAggregation? = nil, categories: Bool = false) -> MetricBasisOption {
            var o = MetricBasisOption(id: id, label: label, basis: basis, field: field, over: over,
                                      aggregation: implied, categories: categories)
            let read = asMetric(o)
            o.kind = metricKind(t, read)
            // A temperature's How has no Total.
            o.aggregations = implied != nil ? [] : readsTemperature(t, read) ? how.filter { $0 != .sum } : how
            return o
        }
        switch t.substrate {
        case .number?:
            return [option("value", "The amount", .value), option("count", "Days logged", .count, implied: .count)]
        case .time?:
            return [option("value", "Time", .value, categories: true),
                    option("count", "Sessions", .count, implied: .count, categories: true)]
        default:
            break
        }
        /// `f.label || f.key`.
        func name(_ raw: JSONObject) -> String { jsTruthy(raw["label"]) ? jsString(raw["label"]) : jsString(raw["key"]) }
        let fields = columns(t).filter { hasText($0.raw["key"]) }
        var out: [MetricBasisOption] = []
        for f in fields where isNumeric(f) {
            let key = jsString(f.raw["key"])
            out.append(option("field:\(key)", name(f.raw), .field, field: key))
        }
        for r in (t.value["rollups"]?.arrayValue ?? []).compactMap(RollupDef.init(json:))
        where hasText(r.raw["key"]) && rollupAst(t, r.raw["key"]) != nil {
            let key = jsString(r.raw["key"])
            out.append(option("rollup:\(key)", name(r.raw), .rollup, field: key))
        }
        out.append(option("count", "Rows", .count, implied: .count))
        let times = fields.filter { columnSeconds($0, tracker: t) != nil }
        let distances = fields.filter(isDistance)
        let many = times.count * distances.count > 1
        for time in times {
            for distance in distances {
                let pair = many ? " (\(name(time.raw)), \(name(distance.raw)))" : ""
                let a = jsString(time.raw["key"])
                let b = jsString(distance.raw["key"])
                out.append(option("ratio:\(a)/\(b)", "Pace\(pair)", .ratio, field: a, over: b, implied: .sum))
                out.append(option("ratio:\(b)/\(a)", "Speed\(pair)", .ratio, field: b, over: a, implied: .sum))
            }
        }
        return out
    }

    /// An option read as a metric (what `metricKind` and the rest take).
    private static func asMetric(_ o: MetricBasisOption) -> MetricDef {
        var raw: JSONObject = ["basis": .string(o.basis.rawValue)]
        raw["field"] = o.field.map(JSONValue.string)
        raw["over"] = o.over.map(JSONValue.string)
        raw["aggregation"] = o.aggregation.map { .string($0.rawValue) }
        return MetricDef(raw: raw)
    }

    /// `metricOptionId(metric)`: the option its What it counts reads as.
    public static func metricOptionId(_ metric: MetricDef?) -> String {
        guard let metric else { return "" }
        let m = metric.raw
        switch basis(metric) {
        case .field?, .rollup?: return "\(word(m["basis"])):\(word(m["field"]))"
        case .ratio?: return "ratio:\(word(m["field"]))/\(word(m["over"]))"
        default: return word(m["basis"])
        }
    }

    /// `metricCategories(tracker)`: a time tracker's categories, with text.
    public static func metricCategories(_ t: TrackerRef?) -> [String] {
        guard let t, t.substrate == .time else { return [] }
        return (t.value["categories"]?.arrayValue ?? []).filter(hasText).compactMap(\.stringValue)
    }

    /// `withMetricOption(metric, option)`: a metric with What it counts set.
    /// Its own How stays where the option offers it, a category where the
    /// option takes one, a target only when the option is the one it had.
    /// The key, the label, the period and anything else are kept.
    public static func withMetricOption(_ metric: MetricDef?, _ option: MetricBasisOption) -> MetricDef {
        let m = metric ?? MetricDef(raw: [:])
        var out = m.raw
        out["basis"] = .string(option.basis.rawValue)
        out["field"] = option.field.map(JSONValue.string)
        out["over"] = option.over.map(JSONValue.string)
        let offered = option.aggregations.isEmpty ? how : option.aggregations
        let own = aggregation(m).flatMap { offered.contains($0) ? $0 : nil }
        let folded = option.aggregation ?? own ?? [.sum, .mean].first(where: offered.contains) ?? offered[0]
        out["aggregation"] = .string(folded.rawValue)
        if !(option.categories && hasText(m.raw["choice"])) { out["choice"] = nil }
        if !(jsTruthy(m.raw["goal"]) && JSText.utf8Equal(metricOptionId(m), option.id)) { out["goal"] = nil }
        return MetricDef(raw: out)
    }

    // MARK: Names (2.5.14)

    /// `lowerFirst(s)`: a capitalised word lowered; an acronym stays.
    private static func lowerFirst(_ s: String) -> String {
        let t = JSText.trim(s)
        let head = Array(t.utf8.prefix(2))
        guard head.count == 2, (0x41 ... 0x5A).contains(head[0]), (0x61 ... 0x7A).contains(head[1]) else { return t }
        return String(UnicodeScalar(head[0] + 0x20)) + String(t.unicodeScalars.dropFirst())
    }

    /// The first of two readings with something in it (JS `a || b`).
    private static func either(_ a: String, _ b: String) -> String { a.isEmpty ? b : a }

    /// A measured or timed figure's superlatives, `(most, least)`.
    private static func superlatives(_ dimension: String?) -> (most: String, least: String)? {
        switch dimension {
        case "distance", "length", "duration": ("Longest", "Shortest")
        case "elevation", "temperature": ("Highest", "Lowest")
        case "mass": ("Heaviest", "Lightest")
        case "volume": ("Most", "Least")
        case "speed": ("Fastest", "Slowest")
        default: nil
        }
    }

    /// `dimensionOf(tracker, metric, kind)`: "distance", "mass", "duration"…
    private static func dimension(_ t: TrackerRef?, _ metric: MetricDef, _ kind: MetricKind?) -> String? {
        if kind == .duration { return "duration" }
        guard kind == .measure else { return nil }
        return Figures.measureFor(t.map(FigureHolder.init), metricFigureOpts(metric))?.dimension.rawValue
    }

    /// `suggestedLabel(tracker, metric)`: the name offered until its owner
    /// types one: "This week’s distance", "Longest ride", "Pace", "Heaviest".
    public static func suggestedLabel(_ t: TrackerRef?, _ metric: MetricDef?) -> String {
        let metric = metric ?? MetricDef(raw: [:])
        let m = metric.raw
        let substrate = t?.substrate
        let period = period(metric) ?? .all
        func inPeriod(_ s: String) -> String { period == .all ? s : "\(s) \(periodWords[period] ?? "")" }
        let kind = metricKind(t, metric)
        let basis = basis(metric)
        let choice = hasText(m["choice"]) ? JSText.trim(jsString(m["choice"])) : ""
        /// `String(f?.label || key || '').trim()`.
        func columnLabel(_ key: JSONValue?) -> String {
            JSText.trim(either(Connections.text(column(t, key)?.raw["label"]), Connections.text(key)))
        }
        /// `rollupOf(tracker, field)?.label || field`.
        func totalLabel() -> String {
            either(Connections.text(rollup(t, m["field"])?.raw["label"]), Connections.text(m["field"]))
        }

        if basis == .ratio {
            if kind == .pace { return inPeriod("Pace") }
            if kind == .speed { return inPeriod("Speed") }
            let top = either(columnLabel(m["field"]), "Ratio")
            return GoalPace.cap(inPeriod("\(top) per \(either(lowerFirst(columnLabel(m["over"])), "row"))"))
        }
        // A workout counts its sport's nouns: "Runs this week".
        let sport = Workout.isWorkout(t) ? Workout.sportOf(t) : nil
        let rows = sport.map { GoalPace.cap($0.plural) } ?? "Rows"
        if kind == .count {
            if substrate == .number { return inPeriod("Days logged") }
            if substrate == .time { return inPeriod(choice.isEmpty ? "Sessions" : "\(choice) sessions") }
            if basis == .count { return inPeriod(rows) }
            let what = basis == .rollup ? totalLabel() : columnLabel(m["field"])
            return GoalPace.cap(inPeriod("\(rows) with \(either(lowerFirst(what), "a value"))"))
        }

        let dimension = dimension(t, metric, kind)
        let noun: String
        if substrate == .number {
            noun = MeasureDimension.named(dimension)?.label.lowercased() ?? "total"
        } else if substrate == .time {
            noun = choice.isEmpty ? "time" : lowerFirst(choice)
        } else if basis == .rollup {
            noun = lowerFirst(either(totalLabel(), "total"))
        } else {
            noun = lowerFirst(either(columnLabel(m["field"]), "total"))
        }
        let session = choice.isEmpty ? "session" : "\(noun) session"

        switch aggregation(metric) {
        case .sum?, nil:
            if period == .all { return noun == "total" ? "Total" : "Total \(noun)" }
            return "\(possessive[period] ?? "") \(noun)"
        case .mean?:
            // A workout's "Average heart rate" averaged is still that.
            if sport != nil, Units.hasPrefix(noun, "average ") { return GoalPace.cap(inPeriod(noun)) }
            if substrate == .number { return inPeriod("Daily average") }
            return inPeriod("Average \(substrate == .time ? session : noun)")
        case .latest?:
            if substrate == .number { return inPeriod("Latest") }
            return inPeriod("Latest \(substrate == .time ? session : noun)")
        case .max?, .min?, .count?:
            break
        }
        let most = aggregation(metric) == .max
        if let sport, basis == .field {
            return GoalPace.cap(inPeriod(workoutSuperlative(m["field"], most: most, sport, noun)))
        }
        let sup = superlatives(dimension).map { most ? $0.most : $0.least }
        // Read alone: "Heaviest", not "Heaviest day".
        let alone = dimension == "mass" || dimension == "temperature"
        let words: String
        if substrate == .number {
            words = sup.map { alone ? $0 : "\($0) day" } ?? (most ? "Best day" : "Lowest day")
        } else if substrate == .time {
            // No superlative only when the metric is broken, where the web
            // prints "Undefined session".
            words = sup.map { "\($0) \(session)" } ?? session
        } else if let sup {
            // A form's own name reads best: "Longest ride", else the column's.
            let name = JSText.trim(Connections.text(t?.value["name"]))
            let plain = !name.isEmpty && name.utf8.count <= 16
                && name.utf8.allSatisfy { (0x41 ... 0x5A).contains($0) || (0x61 ... 0x7A).contains($0) }
            words = alone ? sup : "\(sup) \(plain ? name.lowercased() : noun)"
        } else {
            words = "\(most ? "Most" : "Least") \(noun)"
        }
        return GoalPace.cap(inPeriod(words))
    }

    /// `workoutSuperlative(key, most, sport, noun)`: a workout column's own.
    private static func workoutSuperlative(_ key: JSONValue?, most: Bool, _ sport: Workout.Sport, _ noun: String) -> String {
        switch key?.stringValue {
        case "distance": "\(most ? "Longest" : "Shortest") \(sport.noun)"
        case "moving": "\(most ? "Longest" : "Shortest") \(noun)"
        case "hr", "hrMax", "cadence": "\(most ? "Highest" : "Lowest") \(noun)"
        default: "\(most ? "Most" : "Least") \(noun)"
        }
    }

    // MARK: Keys (2.5.15)

    /// `metricKeyFrom(label)`: "This week’s distance" → "this-weeks-distance",
    /// at most 64 characters.
    public static func metricKeyFrom(_ label: String?) -> String {
        var out: [UInt8] = []
        var gap = false
        for u in (label ?? "").decomposedStringWithCompatibilityMapping.unicodeScalars {
            switch u.value {
            case 0x300 ... 0x36F, 0x27, 0x2019:
                continue
            case 0x61 ... 0x7A, 0x30 ... 0x39, 0x41 ... 0x5A:
                if gap, !out.isEmpty { out.append(UInt8(ascii: "-")) }
                gap = false
                out.append(UInt8(u.value) | (u.value >= 0x41 && u.value <= 0x5A ? 0x20 : 0))
            default:
                gap = true
            }
        }
        out = Array(out.prefix(64))
        while out.last == UInt8(ascii: "-") { out.removeLast() }
        return String(decoding: out, as: UTF8.self)
    }

    /// `newMetricKey(label, existing)`: the label's key, then "-2", "-3"…
    /// Made once; a rename never changes it.
    public static func newMetricKey(_ label: String?, existing: [String]) -> String {
        let taken = Set(existing.map(CodeUnits.init))
        let base = either(metricKeyFrom(label), "metric")
        guard taken.contains(CodeUnits(base)) else { return base }
        var n = 2
        while true {
            let suffix = "-\(n)"
            let key = JSText.utf16Prefix(base, 64 - suffix.utf8.count) + suffix
            if !taken.contains(CodeUnits(key)) { return key }
            n += 1
        }
    }

    // MARK: A fresh metric (2.5.16)

    /// `goalTotals(tracker, option)`: does the tracker's own goal total this
    /// option's figure (a reach on its sum)?
    private static func goalTotals(_ t: TrackerRef?, _ option: MetricBasisOption) -> Bool {
        guard case .object(let g)? = t?.value["goal"], Units.isString(g["type"], "reach"),
              Units.isString(g["aggregation"], "sum") else { return false }
        if option.basis == .value { return true }
        return Units.isString(g["basis"], option.basis.rawValue)
            && Units.jsSame(g["key"], option.field.map(JSONValue.string))
    }

    /// `freshAggregation(tracker, option)`: a Total, except for a reading that
    /// doesn't add up, which starts as an Average: a temperature or a speed,
    /// or a weight unless the tracker's own goal totals it.
    public static func freshAggregation(_ t: TrackerRef?, _ option: MetricBasisOption) -> MetricAggregation {
        if let implied = option.aggregation { return implied }
        let average: MetricAggregation = option.aggregations.contains(.mean) ? .mean : .sum
        guard option.aggregations.contains(.sum) else { return average }
        switch dimension(t, asMetric(option), option.kind) {
        case "temperature", "speed": return average
        case "mass": return goalTotals(t, option) ? .sum : average
        default: return .sum
        }
    }

    /// `newMetric(tracker, existing)`: a fresh metric for Add a metric: the
    /// first thing the tracker offers, this week; nil when it takes none.
    public static func newMetric(_ t: TrackerRef?, existing: [MetricDef]) -> MetricDef? {
        guard let first = metricOptions(t).first else { return nil }
        let seed = MetricDef(raw: ["period": .string(MetricPeriod.week.rawValue),
                                   "aggregation": .string(freshAggregation(t, first).rawValue)])
        var out = withMetricOption(seed, first)
        let label = suggestedLabel(t, out)
        out.raw["key"] = .string(newMetricKey(label, existing: existing.compactMap { $0.raw["key"]?.stringValue }))
        out.raw["label"] = .string(label)
        return out
    }

    // MARK: Cleaning for a write (2.5.17)

    private static func cleanGoal(_ goal: JSONValue?) -> JSONObject? {
        guard case .object(let g)? = goal, Units.isNullish(g["type"]) || Units.isString(g["type"], "reach"),
              let n = target(g["targetValue"]) else { return nil }
        let rounded = jsRound(n)
        return ["type": "reach", "targetValue": Int(exactly: rounded).map(JSONValue.int) ?? .double(rounded),
                "direction": .string(direction(g).rawValue)]
    }

    /// `cleanMetrics(list, { keepUnknown })`: metrics as a record takes them:
    /// at most 8, objects only, the label and keys held to the lexicon's
    /// limits, each key unique, the goal reduced to a reach. One naming a
    /// column, total or category that is gone is kept (its row says it is
    /// broken); one with an unknown basis only with `keepUnknown`. `[]` means
    /// write no `metrics` key.
    public static func cleanMetrics(_ list: [JSONValue]?, keepUnknown: Bool = false) -> [MetricDef] {
        var out: [MetricDef] = []
        var seen = Set<CodeUnits>()
        func trimmed(_ v: JSONValue?) -> String? { hasText(v) ? v?.stringValue.map(JSText.trim) : nil }
        for item in list ?? [] {
            if out.count >= maxMetrics { break }
            guard case .object(let m) = item, let stored = trimmed(m["basis"]) else { continue }
            let basis = known(.string(stored), MetricBasis.self)
            guard basis != nil || keepUnknown else { continue }
            let label = JSText.clampText(JSText.trim(JSText.collapseWS(word(m["label"]))), graphemes: 64, bytes: 640)
            let base = either(either(JSText.utf16Prefix(JSText.trim(word(m["key"])), 64), metricKeyFrom(label)), "metric")
            var key = base
            var n = 2
            while !seen.insert(CodeUnits(key)).inserted {
                let suffix = "-\(n)"
                key = JSText.utf16Prefix(base, 64 - suffix.utf8.count) + suffix
                n += 1
            }
            var raw: JSONObject = ["key": .string(key), "label": .string(label), "basis": .string(stored)]
            if basis == nil || basis == .field || basis == .rollup || basis == .ratio, let field = trimmed(m["field"]) {
                raw["field"] = .string(JSText.utf16Prefix(field, 64))
            }
            if basis == nil || basis == .ratio, let over = trimmed(m["over"]) {
                raw["over"] = .string(JSText.utf16Prefix(over, 64))
            }
            if let choice = trimmed(m["choice"]) {
                raw["choice"] = .string(JSText.clampText(choice, graphemes: 40, bytes: 80))
            }
            let implied = basis.flatMap { impliedAggregation[$0] } ?? .sum
            raw["aggregation"] = .string(trimmed(m["aggregation"]) ?? implied.rawValue)
            raw["period"] = .string(trimmed(m["period"]) ?? MetricPeriod.all.rawValue)
            if let goal = cleanGoal(m["goal"]) { raw["goal"] = .object(goal) }
            out.append(MetricDef(raw: raw))
        }
        return out
    }
}
