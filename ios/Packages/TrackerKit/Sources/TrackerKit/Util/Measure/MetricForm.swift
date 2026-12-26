// The Metrics editor (docs/ios/port/07-utils-units-metrics.md §2.6, §3.7;
// vectors §5.6; `src/utils/metricForm.js`, D-26, P8.2): what a tracker's
// settings do to its metrics before the page's one Save, over
// `TrackerMetrics`.
//
// `spec` is the tracker as Save would leave it
// (`TrackerForm.previewTracker`), so What it counts follows columns, totals
// and categories edited but not saved yet. Every figure is the owner's: a
// draft has no other reader, so targets are read and typed in their pin, else
// their `system`. A metric's key is made once, when it is added; a rename
// never changes it.
//
// Where the JS hands back the same metric or list, these return an equal one.

import Foundation

/// A target on its row: none, At least, At most.
public enum MetricTargetDirection: String, Sendable, Hashable { case none, increase, decrease }

/// A metric's target as its row edits it.
public struct MetricTargetRow: Sendable, Hashable {
    public var direction: MetricTargetDirection
    /// The number typed, as `spec` describes it; nil without a target.
    public var display: Double?
    /// What its input holds ("6.21", "5:30"); "" without a target.
    public var text: String
    public var spec: MetricTargetSpec?

    public init(direction: MetricTargetDirection, display: Double?, text: String, spec: MetricTargetSpec?) {
        self.direction = direction
        self.display = display
        self.text = text
        self.spec = spec
    }
}

public struct AddedMetric: Sendable, Hashable {
    public var metrics: [MetricDef]
    public var added: MetricDef

    public init(metrics: [MetricDef], added: MetricDef) {
        self.metrics = metrics
        self.added = added
    }
}

/// What Undo needs to put a metric back.
public struct RemovedMetric: Sendable, Hashable {
    public var metric: MetricDef
    public var index: Int

    public init(metric: MetricDef, index: Int) {
        self.metric = metric
        self.index = index
    }
}

public struct MetricRemoval: Sendable, Hashable {
    public var metrics: [MetricDef]
    /// nil when there was none at that place.
    public var removed: RemovedMetric?

    public init(metrics: [MetricDef], removed: RemovedMetric?) {
        self.metrics = metrics
        self.removed = removed
    }
}

/// One change to one metric.
public enum MetricChange: Sendable, Hashable {
    /// The name as typed.
    case label(String)
    /// What it counts, an id from `TrackerMetrics.metricOptions`.
    case option(String)
    /// A time category; nil or "" is every session.
    case choice(String?)
    /// How; ignored where the basis implies it.
    case aggregation(String)
    /// Over.
    case period(String)
}

public struct MetricForm: Sendable {
    public let core: TrackerMetrics

    public init(core: TrackerMetrics) { self.core = core }

    /// `METRIC_LABEL_MAX`: a name's graphemes, and its bytes.
    public static let labelMax = 64
    static let labelBytes = 640
    /// `METRIC_PRIVATE_NOTE`: said after a private metric's reading.
    public static let privateNote = "Its name and target stay in the public record."
    /// The periods Add a metric tries, in order, before the next option.
    static let addPeriods: [MetricPeriod] = [.week, .month, .year, .all, .day]
    /// A first target by kind, as typed; 1 for the rest.
    static let defaultDisplay: [MetricKind: Double] = [.count: 1, .duration: 3600, .pace: 300, .speed: 20]

    /// `viewer(system)`: the owner's own reading, as a field is filled.
    private static func owner(_ system: UnitSystem) -> (opts: FigureOpts, viewer: UnitsViewer) {
        (FigureOpts(system: system, owner: true), UnitsViewer(system: system, did: nil))
    }

    // MARK: - The section and the list (2.6.1)

    /// `metricsSectionOffered(spec, metrics)`: for the trackers that take
    /// metrics, and any other that holds some, so they can be removed.
    public static func metricsSectionOffered(_ spec: TrackerRef?, metrics: [MetricDef]) -> Bool {
        TrackerMetrics.offersMetrics(spec) || !metrics.isEmpty
    }

    /// `readsAs(m)`: what a metric reads, for telling two apart.
    private static func readsAs(_ m: MetricDef) -> [CodeUnits] {
        func word(_ key: String) -> String { Units.isNullish(m.raw[key]) ? "" : jsString(m.raw[key]) }
        let choice = JSText.trim(m.raw["choice"]?.stringValue ?? "").isEmpty ? "" : word("choice")
        return [TrackerMetrics.metricOptionId(m), choice, word("aggregation"), word("period")].map(CodeUnits.init)
    }

    /// `addMetric(spec, metrics, { entries, now })`: the tracker's first
    /// option, a total this week, with a name and a key of its own. One fact,
    /// one place: when the page's head, the tracker's row or another metric
    /// says that already, the next period, then the next option, so the first
    /// metric an owner adds shows on the page. nil at eight, or when the
    /// tracker takes none.
    public func addMetric(_ spec: TrackerRef, _ metrics: [MetricDef], entries: [EntryRef]?, now: Date,
                          viewer: UnitsViewer) -> AddedMetric? {
        guard metrics.count < TrackerMetrics.maxMetrics,
              let fallback = TrackerMetrics.newMetric(spec, existing: metrics) else { return nil }
        let shown = [FigureWhere.head, .row].map {
            TrackerPage.figureSpec(spec, entries, now: now, cal: core.cal, locale: core.locale, where: $0, viewer: viewer)
        }
        let taken = Set(metrics.map(Self.readsAs))
        func isFree(_ m: MetricDef) -> Bool {
            !shown.contains { TrackerPage.repeatsFigure($0, m) } && !taken.contains(Self.readsAs(m))
        }
        func firstFree() -> MetricDef? {
            for option in TrackerMetrics.metricOptions(spec) {
                let aggregation = TrackerMetrics.freshAggregation(spec, option).rawValue
                for period in Self.addPeriods {
                    let seed = MetricDef(raw: ["period": .string(period.rawValue), "aggregation": .string(aggregation)])
                    var draft = TrackerMetrics.withMetricOption(seed, option)
                    guard isFree(draft) else { continue }
                    let label = TrackerMetrics.suggestedLabel(spec, draft)
                    let keys = metrics.compactMap { $0.raw["key"]?.stringValue }
                    draft.raw["key"] = .string(TrackerMetrics.newMetricKey(label, existing: keys))
                    draft.raw["label"] = .string(label)
                    return draft
                }
            }
            return nil
        }
        let added = isFree(fallback) ? fallback : firstFree() ?? fallback
        return AddedMetric(metrics: metrics + [added], added: added)
    }

    /// `moveMetric(metrics, index, delta)`: Move up (-1) or down (+1).
    public static func moveMetric(_ metrics: [MetricDef], index: Int, delta: Int) -> [MetricDef] {
        let to = index.addingReportingOverflow(delta)
        guard !to.overflow, metrics.indices.contains(index), metrics.indices.contains(to.partialValue) else { return metrics }
        var out = metrics
        out.swapAt(index, to.partialValue)
        return out
    }

    /// `removeMetric(metrics, index)`.
    public static func removeMetric(_ metrics: [MetricDef], index: Int) -> MetricRemoval {
        guard metrics.indices.contains(index) else { return MetricRemoval(metrics: metrics, removed: nil) }
        var out = metrics
        let metric = out.remove(at: index)
        return MetricRemoval(metrics: out, removed: RemovedMetric(metric: metric, index: index))
    }

    /// `restoreMetric(metrics, removed)`: Undo: back at its place, unless its
    /// key has been taken again or the list is full.
    public static func restoreMetric(_ metrics: [MetricDef], _ removed: RemovedMetric?) -> [MetricDef] {
        guard let removed, metrics.count < TrackerMetrics.maxMetrics else { return metrics }
        let key = removed.metric.raw["key"]
        if !Units.isNullish(key), metrics.contains(where: { Units.jsSame($0.raw["key"], key) }) { return metrics }
        var out = metrics
        out.insert(removed.metric, at: max(0, min(out.count, removed.index)))
        return out
    }

    // MARK: - Editing one (2.6.2)

    /// `labelFollows(spec, metric)`: does its name still follow its choices?
    /// While it is blank or the one they offer, changing them renames it.
    public static func labelFollows(_ spec: TrackerRef?, _ metric: MetricDef) -> Bool {
        let stored = metric.raw["label"], label = Units.isNullish(stored) ? "" : JSText.trim(jsString(stored))
        return label.isEmpty || JSText.utf8Equal(label, TrackerMetrics.suggestedLabel(spec, metric))
    }

    /// `editMetric(spec, metric, change)`.
    public static func editMetric(_ spec: TrackerRef?, _ metric: MetricDef, _ change: MetricChange) -> MetricDef {
        var after = metric
        switch change {
        case .label(let typed):
            after.raw["label"] = .string(JSText.clampText(typed, graphemes: labelMax, bytes: labelBytes))
            return after
        case .option(let id):
            guard !JSText.utf8Equal(id, TrackerMetrics.metricOptionId(metric)),
                  let option = TrackerMetrics.metricOptions(spec).first(where: { JSText.utf8Equal($0.id, id) })
            else { return metric }
            after = TrackerMetrics.withMetricOption(metric, option)
        case .choice(let choice):
            let next = choice.flatMap { $0.isEmpty ? nil : JSONValue.string($0) }
            if Units.jsSame(metric.raw["choice"], next) { return metric }
            after.raw["choice"] = next
        case .aggregation(let aggregation):
            let implied = Units.isString(metric.raw["basis"], "count") || Units.isString(metric.raw["basis"], "ratio")
            guard !implied, !JSText.trim(aggregation).isEmpty, !Units.isString(metric.raw["aggregation"], aggregation)
            else { return metric }
            after.raw["aggregation"] = .string(aggregation)
            // A target typed for another figure goes: a count's 12 days is no
            // 12 mm under a Total.
            if TrackerMetrics.metricKind(spec, metric) != TrackerMetrics.metricKind(spec, after)
                || TrackerMetrics.metricTargetScale(spec, metric) != TrackerMetrics.metricTargetScale(spec, after) {
                after.raw["goal"] = nil
            }
        case .period(let period):
            guard !JSText.trim(period).isEmpty, !Units.isString(metric.raw["period"], period) else { return metric }
            after.raw["period"] = .string(period)
        }
        if labelFollows(spec, metric) { after.raw["label"] = .string(TrackerMetrics.suggestedLabel(spec, after)) }
        return after
    }

    // MARK: - The target (2.6.3)

    /// `targetOf(spec, metric, { system })`: a metric's target as its row
    /// edits it.
    public static func targetOf(_ spec: TrackerRef?, _ metric: MetricDef, system: UnitSystem) -> MetricTargetRow {
        let (opts, viewer) = owner(system)
        let typed = TrackerMetrics.metricTargetSpec(spec, metric, opts, viewer: viewer)
        guard let goal = TrackerMetrics.metricGoalOf(metric) else {
            return MetricTargetRow(direction: .none, display: nil, text: "", spec: typed)
        }
        let stored = JSONValue.double(goal.targetValue)
        return MetricTargetRow(
            direction: goal.direction == .decrease ? .decrease : .increase,
            display: TrackerMetrics.metricTargetToDisplay(spec, metric, stored, opts, viewer: viewer),
            text: TrackerMetrics.metricTargetInputText(spec, metric, stored, opts, viewer: viewer), spec: typed)
    }

    /// The metric with a target, which is only ever a reach.
    private static func aiming(_ metric: MetricDef, _ direction: GoalDirection, _ target: JSONValue) -> MetricDef {
        var out = metric
        out.raw["goal"] = ["type": "reach", "direction": .string(direction.rawValue), "targetValue": target]
        return out
    }

    /// `setMetricTarget(spec, metric, { direction, display })`: a target from
    /// its row. `.none` drops it; a direction alone (nil `display`) keeps the
    /// amount, or starts one as `startTarget` does; a `display` is the amount
    /// typed, one typed as it was read keeping the stored integer. Nothing
    /// readable typed keeps the amount too.
    public func setMetricTarget(_ spec: TrackerRef?, _ metric: MetricDef, direction: MetricTargetDirection?,
                                display: JSONValue?, system: UnitSystem) -> MetricDef {
        if direction == MetricTargetDirection.none {
            var out = metric
            out.raw["goal"] = nil
            return out
        }
        let (opts, viewer) = Self.owner(system)
        let goal = TrackerMetrics.metricGoalOf(metric)
        let aim = direction.flatMap { GoalDirection(rawValue: $0.rawValue) } ?? goal?.direction
            ?? TrackerMetrics.metricTargetSpec(spec, metric, opts, viewer: viewer)?.direction ?? .increase
        let kept = goal.map { Drafts.number($0.targetValue) }
        guard let display else {
            // With no entries to read, the default amount: no clock.
            return kept.map { Self.aiming(metric, aim, $0) }
                ?? startTarget(spec, entries: nil, metric, direction: aim, now: .distantPast, system: system)
        }
        let typed = TrackerMetrics.metricTargetToStored(spec, metric, display, seeds: kept.map { [$0] } ?? [], opts, viewer: viewer)
        guard let target = typed.map(JSONValue.int) ?? kept else { return metric }
        return Self.aiming(metric, aim, target)
    }

    /// `stepPlaces(step)`: the decimal places a step carries ("0.05" is 2).
    private static func stepPlaces(_ step: Double) -> Int {
        let text = jsNumberString(step)
        if let e = text.range(of: "e-") { return Int(text[e.upperBound...]) ?? 0 }
        return text.firstIndex(of: ".").map { text.distance(from: $0, to: text.endIndex) - 1 } ?? 0
    }

    /// `startTarget(spec, entries, metric, direction, { now, system })`: a
    /// first target, when its owner first picks At least or At most: from the
    /// figure it shows now, rounded to its step, else a default in their
    /// units. One that has a target keeps its amount. Never from a private
    /// value (D-26): the target is saved in the public record.
    public func startTarget(_ spec: TrackerRef?, entries: [EntryRef]?, _ metric: MetricDef, direction: GoalDirection?,
                            now: Date, system: UnitSystem) -> MetricDef {
        let (opts, viewer) = Self.owner(system)
        guard let typed = TrackerMetrics.metricTargetSpec(spec, metric, opts, viewer: viewer) else { return metric }
        let aim = direction ?? typed.direction
        if let goal = TrackerMetrics.metricGoalOf(metric) { return Self.aiming(metric, aim, Drafts.number(goal.targetValue)) }
        func stored(_ display: Double) -> Int? {
            TrackerMetrics.metricTargetToStored(spec, metric, .double(display), opts, viewer: viewer)
        }

        /// The reading now, rounded to the step, when it is above nothing.
        func reading() -> Int? {
            guard let entries, !Self.readsHeldValue(spec, entries, metric) else { return nil }
            let d = core.deriveMetric(spec, entries, metric, now: now, opts, viewer: viewer)
            guard !d.broken, let value = d.value, value.isFinite,
                  let target = toStored(value, scale: TrackerMetrics.metricTargetScale(spec, metric)),
                  let display = TrackerMetrics.metricTargetToDisplay(spec, metric, .int(target), opts, viewer: viewer)
            else { return nil }
            let step = typed.step > 0 ? typed.step : 1
            let places = max(typed.decimals, Self.stepPlaces(step))
            let rounded = jsNumber(string: jsToFixed(jsRound(display / step) * step, places))
            return rounded.isFinite && rounded > 0 ? stored(rounded) : nil
        }
        guard let target = reading() ?? stored(Self.defaultDisplay[typed.kind] ?? 1) else { return metric }
        return Self.aiming(metric, aim, .int(target))
    }

    /// `readsHeldValue(spec, entries, metric)`: would its reading print a
    /// private value: a private column's, or one some row keeps in its private
    /// part (a column made public since)?
    private static func readsHeldValue(_ spec: TrackerRef?, _ entries: [EntryRef], _ metric: MetricDef) -> Bool {
        if FieldPrivacy.metricReadsPrivate(spec, metric) { return true }
        let keys = Set(FieldPrivacy.metricInputs(spec, metric).compactMap(\.key).map(CodeUnits.init))
        return !keys.isEmpty && entries.contains { row in FieldPrivacy.partKeys(of: row).contains { keys.contains(CodeUnits($0)) } }
    }

    // MARK: - What its row says (2.6.4, 2.6.5)

    /// `metricProblemWords(problem)`: what is wrong with it; "" for nothing.
    public static func metricProblemWords(_ problem: MetricProblem?) -> String {
        switch problem?.code {
        case nil: ""
        case .field?: "Its column is gone"
        case .over?: "A column it reads is gone"
        case .rollup?: "Its total is gone"
        case .choice?: "Its category is gone"
        case .basis?: "It counts something this tracker doesn’t have"
        case .input?: "This tracker doesn’t take metrics"
        case .period?: "This app can’t read it"
        // A total of temperatures: readings don't add.
        case .aggregation?: problem?.name == "sum" ? "A temperature doesn’t add up" : "This app can’t read it"
        }
    }

    /// `metricRowMeta(spec, entries, metric, { now, system })`: the line under
    /// its row: what is wrong with it, else its figure now ("47.6 km this
    /// month"), or "Nothing this week"; "" while the entries load. The period
    /// is left out where its name says it already.
    public func metricRowMeta(_ spec: TrackerRef?, entries: [EntryRef]?, _ metric: MetricDef, now: Date,
                              system: UnitSystem) -> String {
        if let problem = TrackerMetrics.metricProblem(spec, metric) { return Self.metricProblemWords(problem) }
        guard let entries else { return "" }
        let viewer = UnitsViewer(system: system, did: nil, locale: core.locale)
        let d = core.deriveMetric(spec, entries, metric, now: now, Self.owner(system).opts, viewer: viewer)
        let words = JSText.includes(d.label.lowercased(), d.periodWords) ? "" : d.periodWords
        if d.value == nil || d.text.isEmpty {
            return words.isEmpty || metric.period == .all ? "Nothing yet" : "Nothing \(words)"
        }
        return words.isEmpty ? d.text : "\(d.text) \(words)"
    }

    /// `metricPrivacyLine(spec, metric, name)`: what makes an open metric
    /// public or private, as a sentence; "" unless one of the form's columns
    /// has a visibility of its own, in a space, and for a broken one.
    public static func metricPrivacyLine(_ spec: TrackerRef?, _ metric: MetricDef, name: String?) -> String {
        guard FieldPrivacy.hasFieldVisibility(spec) else { return "" }
        let words = FieldPrivacy.metricVisibilityWords(spec, metric, name: name)
        if words.isEmpty { return "" }
        return FieldPrivacy.metricReadsPrivate(spec, metric) ? "\(words). \(privateNote)" : "\(words)."
    }

    // MARK: - When Logged as changes (2.6.6)

    /// `metricsOnInputSwitch(metrics, from, to)`: a yes or no and a rating
    /// take none; between an amount and a count each metric on the amount
    /// loses its target, typed at the old precision. No input method, or the
    /// retired `timer`, reads as an amount.
    public static func metricsOnInputSwitch(_ metrics: [MetricDef], from: String?, to: String?) -> [MetricDef] {
        func method(_ m: String?) -> String { m == nil || m == "" || m == "timer" ? "value" : m ?? "value" }
        let a = method(from), b = method(to), amounts = ["value", "counter"]
        if a == b { return metrics }
        if b == "toggle" || b == "rating" { return [] }
        guard amounts.contains(a), amounts.contains(b) else { return metrics }
        return metrics.map { m in
            guard Units.isString(m.raw["basis"], "value"), !Units.isString(m.raw["aggregation"], "count") else { return m }
            var out = m
            out.raw["goal"] = nil
            return out
        }
    }
}
