// One metric's settings, as its open row draws them
// (docs/ios/port/12-screens-trackers.md §10.6.1;
// `src/screens/tracker/settings/MetricsEditor.jsx`): the selects with a value
// that isn't offered listed first and named by what is wrong, so choosing any
// other repairs it, and the target's steppers. The edits themselves are
// `MetricForm`'s.

import Foundation

public struct MetricRow: Sendable {
    public let spec: TrackerRef
    public let metric: MetricDef
    public let system: UnitSystem

    public init(_ metric: MetricDef, spec: TrackerRef, system: UnitSystem) {
        self.metric = metric
        self.spec = spec
        self.system = system
    }

    /// Its name, else the one its choices suggest.
    public var name: String {
        let label = JSText.trim(Analytics.truthyString(metric.raw["label"]) ?? "")
        return label.isEmpty ? TrackerMetrics.suggestedLabel(spec, metric) : label
    }

    /// A key per row, unique: a metric's own, `#{i}` when it has none,
    /// `{key}#{i}` for a repeat (another client's record may hold one).
    public static func ids(_ metrics: [MetricDef]) -> [String] {
        var seen = Set<Data>()
        return metrics.enumerated().map { i, m in
            var key = m.raw["key"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? "#\(i)"
            if seen.contains(Data(key.utf8)) { key += "#\(i)" }
            seen.insert(Data(key.utf8))
            return key
        }
    }

    // MARK: - The selects

    public struct Choice: Sendable, Hashable {
        public var value: String
        public var options: [SelectOption]
    }

    /// What it counts.
    public var counts: Choice {
        let words = MetricForm.metricProblemWords(TrackerMetrics.metricProblem(spec, metric))
        return choice(TrackerMetrics.metricOptionId(metric), options.map { SelectOption($0.id, $0.label) }, missing: words.isEmpty ? "Choose one" : words)
    }

    /// Category; nil where it takes none, or there is none to choose.
    public var category: Choice? {
        let now = metric.raw["choice"]?.stringValue ?? "", all = TrackerMetrics.metricCategories(spec)
        guard option?.categories ?? (spec.substrate == .time), !all.isEmpty || !now.isEmpty else { return nil }
        return choice(now, [SelectOption("", "Any category")] + all.map { SelectOption($0, $0) },
                      missing: MetricForm.metricProblemWords(MetricProblem(code: .choice, name: "")))
    }

    /// How; nil for a count and a ratio, whose How goes without saying.
    public var how: Choice? {
        let implied = ["count", "ratio"].contains(metric.raw["basis"]?.stringValue)
        let offered = option?.aggregations.map(\.rawValue) ?? (implied ? [] : TrackerMetrics.aggregationOptions.map(\.id.rawValue))
        guard !offered.isEmpty else { return nil }
        let now = metric.raw["aggregation"]?.stringValue, all = TrackerMetrics.aggregationOptions.map { SelectOption($0.id.rawValue, $0.label) }
        // One this figure doesn't take (a Total of temperatures) stays named.
        let missing = all.first { $0.value == now }?.label ?? (now == "count" ? "Count" : "Choose one")
        return choice(now ?? "", all.filter { offered.contains($0.value) }, missing: missing)
    }

    /// Over.
    public var over: Choice {
        choice(metric.raw["period"]?.stringValue ?? "", TrackerMetrics.periodOptions.map { SelectOption($0.id.rawValue, $0.label) }, missing: "Choose one")
    }

    /// `withCurrent(options, value, words)`.
    private func choice(_ value: String, _ options: [SelectOption], missing: String) -> Choice {
        let known = options.contains { JSText.utf8Equal($0.value, value) }
        return Choice(value: value, options: known ? options : [SelectOption(value, missing, disabled: true)] + options)
    }

    private var options: [MetricBasisOption] { TrackerMetrics.metricOptions(spec) }

    private var option: MetricBasisOption? {
        let id = TrackerMetrics.metricOptionId(metric)
        return options.first { JSText.utf8Equal($0.id, id) }
    }

    // MARK: - The target

    public static let directions = [SelectOption("none", "No target"), SelectOption("increase", "At least"), SelectOption("decrease", "At most")]

    /// A target's direction and amount; nil while the metric is broken (it
    /// computes nothing) or its figure takes none.
    public struct Target: Sendable, Hashable {
        public var direction: MetricTargetDirection
        /// nil for No target.
        public var amount: Amount?
    }

    public enum Amount: Sendable, Hashable {
        /// Hours and minutes, as seconds; `most` hours a window holds.
        case time(Pair, most: Double)
        /// Minutes and seconds, per "km", "100 m".
        case pace(Pair, per: String)
        /// A figure in its unit; no floor when it can go below zero.
        case figure(Double, GoalStepper, signed: Bool)
    }

    /// Two steppers over one figure. A time or a pace is never nothing ("at
    /// least 0m" is met by no time at all), so each stops at its first step
    /// while the other is at 0.
    public struct Pair: Sendable, Hashable {
        public var large: Double
        public var small: Double
        /// 3,600 or 60: what one of the larger counts for.
        private let per: Double
        /// 60 or 1: what one of the smaller does.
        private let unit: Double

        init(_ total: Double, per: Double, unit: Double) {
            let total = max(0, jsRound(total))
            self.per = per
            self.unit = unit
            large = (total / per).rounded(.down)
            small = (total.truncatingRemainder(dividingBy: per) / unit).rounded(.down)
        }

        public var largeMin: Double { small > 0 ? 0 : 1 }
        public var smallMin: Double { large > 0 ? 0 : 5 }
        public static let smallMax: Double = 55
        public static let smallStep: Double = 5

        /// The display figure with one of the two changed.
        public func with(large v: Double) -> Double { v * per + small * unit }
        public func with(small v: Double) -> Double { large * per + v * unit }
    }

    /// `MAX_HOURS`: the hours a target's window holds; the rest take 9,999.
    private static let mostHours: [String: Double] = ["day": 24, "week": 168]

    public var target: Target? {
        guard TrackerMetrics.metricProblem(spec, metric) == nil else { return nil }
        let row = MetricForm.targetOf(spec, metric, system: system)
        guard let ts = row.spec else { return nil }
        guard row.direction != MetricTargetDirection.none else { return Target(direction: .none, amount: nil) }
        let shown = row.display.map { $0.isNaN ? 0 : $0 } ?? 0
        let amount: Amount
        switch ts.kind {
        case .duration:
            amount = .time(Pair(shown, per: 3600, unit: 60), most: Self.mostHours[metric.raw["period"]?.stringValue ?? ""] ?? 9999)
        case .pace:
            amount = .pace(Pair(shown, per: 60, unit: 1), per: String(ts.unit.drop { $0 == "/" }))
        default:
            let count = ts.kind == .count, step = count ? 1 : ts.step > 0 ? ts.step : 1, places = count ? 0 : ts.decimals
            let measured = ts.kind == .measure || ts.kind == .speed
            // What a source counts goes in one, as in the goal's stepper.
            let one = metric.raw["basis"]?.stringValue == "value" && Connections.hasConnection(spec) ? Connections.unitFor(spec, 1) : nil
            amount = .figure(jsNumber(string: jsToFixed(shown, Scale.clamp(places))),
                             GoalStepper(step: step, decimals: places, min: step, unit: ts.unit, one: one, format: measured ? .measured(unit: ts.unit) : .plain),
                             signed: ts.signed == true)
        }
        return Target(direction: row.direction, amount: amount)
    }

    // MARK: - Words

    /// "Longest ride moved to 2 of 4."
    public func movedWords(to index: Int, of count: Int) -> String { "\(name) moved to \(index + 1) of \(count)." }
    public var removedWords: String { "Removed \(name)" }
    public static let most = "That’s 8, the most a tracker holds."
}
