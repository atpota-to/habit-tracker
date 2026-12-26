// Board widgets (docs/ios/port/05-utils-trackers.md §2.14; `src/utils/charts.js`;
// vectors §5.10): which series a chart reads, its headline figure, its words,
// the config a widget record stores, and one model per widget for a renderer
// to draw. Named `ChartModels` since `Charts` is Apple's module (00 §5).
//
// A widget draws a calendar, days, periods, a figure or a split. Its numbers
// come from `Analytics`, `Metrics` and `GoalEngine`. A line is a day series
// for every substrate, so `line` and `area` both read "Days".
//
// Units (D-24): a measured amount, column or total keeps its series in record
// numbers, so the drawing never changes with the reader; only the words
// convert, through `ChartFormat.measured`.
//
// A stored name this version doesn't know (a `type`, `period`, `aggregation`
// or `stat` a newer client wrote) reads as nil and takes the JS's default
// branch: a line, days, a total.

import Foundation

public typealias ChartType = WidgetType
public typealias ChartPeriod = WidgetPeriod
public typealias ChartAggregation = WidgetAggregation
public typealias ChartStat = WidgetStat

public extension WidgetType {
    /// `TYPE_WORD`: what a widget draws, as a word.
    var word: String {
        switch self {
        case .heatmap: "Calendar"
        case .line, .area: "Days"
        case .bar: "Periods"
        case .stat: "Figure"
        case .distribution: "Split"
        }
    }
}

public extension WidgetPeriod {
    /// `PERIOD_WORD`: a bar's period as a word.
    var word: String {
        switch self {
        case .day: "Daily"
        case .week: "Weekly"
        case .month: "Monthly"
        case .year: "Yearly"
        }
    }
}

public extension WidgetStat {
    /// `STAT_WORD`: a figure widget's stat as words.
    var word: String {
        switch self {
        case .total: "Total"
        case .average: "Average"
        case .current: "Current"
        case .streak: "Streak"
        case .best: "Best day"
        case .days: "Days logged"
        case .rate: "Success rate"
        }
    }
}

/// The label role a calendar cell takes (`--l-<role>`), strongest first
/// (`CELL_ROLES`).
public enum CellRole: String, Sendable, CaseIterable { case solid, mark, mid, soft }

/// How a chart, a tile or a goal's bars print a number: the JS's closures as a
/// value (C-148). Every value is a record number; only the words convert.
public enum ChartFormat: Sendable, Hashable {
    /// `fmtReal(n, scale)`: at 0, as logged ("1,250", at most three decimals);
    /// at a scale, that many decimals up to three, ungrouped ("14.0").
    case plain(scale: Int)
    /// `fmtReal(n, scale)` with its unit after it ("14.1 km"; "" adds none).
    case unit(String, scale: Int)
    /// `formatNum(Math.round(n * 10^places) / 10^places)`: an average's one
    /// decimal, a goal's two.
    case rounded(places: Int)
    /// `formatStored(Math.round(n * 10^s), s)`: every decimal of the tracker's
    /// scale, ungrouped ("2000", "71.50").
    case stored(scale: Int)
    /// Minutes as a duration ("1h 06m").
    case minutesAsDuration
    /// Seconds as a duration.
    case secondsAsDuration
    /// Units of `perSecond` seconds each as a duration, rounded to the second:
    /// a workout's moving time (1), or another client's minutes (60).
    case durationSeconds(perSecond: Double)
    /// A measured figure in its reader's unit (`figures.measuredFigure`), the
    /// unit after it unless `bare`.
    case measured(Measure, FigureOpts)

    /// The format of a measured tracker's, column's or total's figures, or nil
    /// for a free-text one. `bare` leaves the unit off.
    static func measured(_ tracker: TrackerRef?, _ opts: FigureOpts?, bare: Bool) -> ChartFormat? {
        guard let tracker, let opts, let m = Figures.measureFor(FigureHolder(tracker), opts) else { return nil }
        return .measured(m, bare ? opts.merged(with: FigureOpts(bare: true)) : opts)
    }

    /// The number in words. `viewer` reads a measured one, `locale` groups a
    /// plain one.
    public func text(_ v: Double, viewer: UnitsViewer, locale: Locale) -> String {
        switch self {
        case .plain(let scale):
            return Self.real(v, scale, locale)
        case .unit(let unit, let scale):
            let number = Self.real(v, scale, locale)
            return unit.isEmpty ? number : "\(number) \(unit)"
        case .rounded(let places):
            let p = Scale.pow10[Scale.clamp(places)]
            return JSFormat.formatNum(jsRound(v * p) / p, locale: locale)
        case .stored(let scale):
            return formatStored(jsRound(v * Scale.pow10[Scale.clamp(scale)]), scale: scale)
        case .minutesAsDuration:
            return DurationText.formatDurationPadded(v * 60)
        case .secondsAsDuration:
            return DurationText.formatDurationPadded(v)
        case .durationSeconds(let perSecond):
            return DurationText.formatDurationPadded(jsRound(v * perSecond))
        case .measured(let measure, let opts):
            return Units.formatMeasure(v, measure, opts, viewer: viewer)
        }
    }

    /// `readings.fmtReal(n, scale)`: "" for what isn't finite.
    private static func real(_ n: Double, _ scale: Int, _ locale: Locale) -> String {
        guard n.isFinite else { return "" }
        return scale > 0 ? jsToFixed(n, Swift.min(scale, 3)) : JSFormat.formatNum(n, locale: locale)
    }
}

/// One choice an editor offers.
public struct ChartOption<ID: Sendable & Hashable>: Sendable, Hashable, Identifiable {
    public var id: ID
    public var label: String

    public init(id: ID, label: String) {
        self.id = id
        self.label = label
    }
}

/// A tracker's entries as the one series a chart reads.
public struct ProjectedSeries: Sendable, Hashable {
    public var entries: [DayValue]
    /// The scale the entries' values are stored at.
    public var scale: Int
    /// The reader's unit for a measured series ("km", "mi"), else the record's.
    public var unit: String
    /// What a measured series prints with (`{}` for an amount, `{ field }` for
    /// a column or a total); nil for free text and counts.
    public var measure: FigureOpts?

    public init(entries: [DayValue], scale: Int = 0, unit: String = "", measure: FigureOpts? = nil) {
        self.entries = entries
        self.scale = scale
        self.unit = unit
        self.measure = measure
    }
}

/// A figure widget's headline.
public struct StatFigure: Sendable, Hashable {
    public var value: String
    public var unit: String
    public var sublabel: String

    public init(value: String, unit: String, sublabel: String) {
        self.value = value
        self.unit = unit
        self.sublabel = sublabel
    }
}

/// A headline as a post says it.
public struct WidgetShareText: Sendable, Hashable {
    public var valueText: String
    public var sublabel: String

    public init(valueText: String, sublabel: String) {
        self.valueText = valueText
        self.sublabel = sublabel
    }
}

/// Which number of a split's row is its size (`valueKey`).
public enum ChartValueKey: String, Sendable { case seconds, count }

/// One choice or category of a split: `label` is nil for time logged with no
/// category, `value` its count or its seconds, `pct` its share, 0…1.
public struct ChartSplitRow: Sendable, Hashable {
    public var label: String?
    public var value: Double
    public var count: Int
    public var pct: Double

    public init(label: String?, value: Double, count: Int, pct: Double) {
        self.label = label
        self.value = value
        self.count = count
        self.pct = pct
    }
}

/// What a widget draws under its headline.
public enum WidgetBody: Sendable, Hashable {
    case distribution(rows: [ChartSplitRow], valueKey: ChartValueKey, format: ChartFormat)
    case heatmap(cells: [CalendarCell], weeks: Int)
    /// `period` is nil for a stored name this version doesn't know, drawn a day
    /// a bar.
    case bars([Bucket], period: ChartPeriod?, goal: Double?)
    case days([SeriesPoint], area: Bool, goal: Double?)
    /// Nothing logged yet, in words.
    case empty(text: String)
    /// The tracker is gone, in words.
    case missing(text: String)
}

/// Everything a renderer needs to draw one widget.
public struct WidgetModel: Sendable, Hashable {
    /// The tracker is gone; `body` says so.
    public var missing: Bool
    public var heading: String
    public var kindWord: String
    /// The range in words; nil for a figure, a split or all time.
    public var scope: String?
    public var isTime: Bool
    public var fmt: ChartFormat
    public var headline: StatFigure?
    public var share: WidgetShareText?
    /// nil for a figure widget: the headline is all of it.
    public var body: WidgetBody?

    public init(missing: Bool, heading: String, kindWord: String, scope: String?, isTime: Bool, fmt: ChartFormat,
                headline: StatFigure?, share: WidgetShareText?, body: WidgetBody?) {
        self.missing = missing
        self.heading = heading
        self.kindWord = kindWord
        self.scope = scope
        self.isTime = isTime
        self.fmt = fmt
        self.headline = headline
        self.share = share
        self.body = body
    }
}

public enum ChartModels {
    // MARK: Words and choices

    /// `CHARTABLE`: the substrates a chart can read (a project has steps, not
    /// figures; a game has none yet).
    public static let chartable: [Substrate] = [.number, .time, .list, .dataset]

    /// `splitWord(substrate)`: what a split is of.
    public static func splitWord(_ substrate: Substrate?) -> String {
        substrate == .time ? "Categories" : "Choices"
    }

    /// `TYPE_WORDS(substrate, current)`: the chart kinds a tracker can take.
    /// `area` is offered only to a widget that already has it, a split only to
    /// a list or a time tracker.
    public static func typeWords(_ substrate: Substrate?, current: ChartType?) -> [ChartOption<ChartType>] {
        var base: [ChartOption<ChartType>] = [
            .init(id: .heatmap, label: "Calendar"),
            .init(id: .line, label: "Days"),
            .init(id: .bar, label: "Periods"),
            .init(id: .stat, label: "Figure"),
        ]
        if current == .area { base.append(.init(id: .area, label: "Days (area)")) }
        if substrate == .list || substrate == .time {
            base.append(.init(id: .distribution, label: splitWord(substrate)))
        }
        return base
    }

    /// `WIDGET_OPTIONS`: the ranges (in days, 0 for all time), periods,
    /// reductions and figures a widget editor offers.
    public enum WidgetOptions {
        public static let range: [ChartOption<Int>] = [
            .init(id: 0, label: "All time"),
            .init(id: 30, label: "30 days"),
            .init(id: 90, label: "90 days"),
            .init(id: 180, label: "6 months"),
            .init(id: 365, label: "1 year"),
        ]
        public static let period: [ChartOption<ChartPeriod>] = [
            .init(id: .day, label: "Day"),
            .init(id: .week, label: "Week"),
            .init(id: .month, label: "Month"),
            .init(id: .year, label: "Year"),
        ]
        public static let aggregation: [ChartOption<ChartAggregation>] = [
            .init(id: .sum, label: "Sum"),
            .init(id: .mean, label: "Mean"),
            .init(id: .max, label: "Max"),
            .init(id: .min, label: "Min"),
            .init(id: .last, label: "Last"),
            .init(id: .count, label: "Count"),
        ]
        public static let stat: [ChartOption<ChartStat>] =
            [ChartStat.total, .average, .current, .streak, .best, .days, .rate].map { .init(id: $0, label: $0.word) }
    }

    /// `datasetSources(tracker)`: what a form's chart can read, as one id each:
    /// "count" (Rows), "field:<key>" for a column with a figure, and
    /// "rollup:<key>".
    public static func datasetSources(_ t: TrackerRef?) -> [ChartOption<String>] {
        let bindable = ["number", "rating", "duration", "toggle"]
        var out = [ChartOption(id: "count", label: "Rows")]
        func named(_ item: JSONValue, _ prefix: String) -> ChartOption<String> {
            let o = item.objectValue ?? [:]
            let key = o["key"]
            return ChartOption(id: "\(prefix):\(jsString(key))", label: jsString(jsTruthy(o["label"]) ? o["label"] : key))
        }
        for f in t?.value["fields"]?.arrayValue ?? [] {
            if let type = f.objectValue?["type"]?.stringValue, bindable.contains(type) { out.append(named(f, "field")) }
        }
        for r in t?.value["rollups"]?.arrayValue ?? [] { out.append(named(r, "rollup")) }
        return out
    }

    /// `chartableTrackers(trackers)`: the live ones a chart can read, none in a
    /// space (a widget is a public record naming its tracker).
    public static func chartableTrackers(_ trackers: [TrackerRef]?) -> [TrackerRef] {
        (trackers ?? []).filter { t in
            !jsTruthy(t.value["archivedAt"]) && (t.space ?? "").isEmpty && t.substrate.map(chartable.contains) == true
        }
    }

    // MARK: The config

    /// `widgetConfig(choices)`: a widget record's `config`, only the keys its
    /// type reads. A default (all time, no goal) has no key, where the JS
    /// leaves one holding `undefined` for `draftFields` to drop.
    public static func widgetConfig(type: ChartType, rangeDays: Int = 0, period: ChartPeriod = .week,
                                    aggregation: ChartAggregation = .sum, stat: ChartStat = .total,
                                    showGoal: Bool = false, isDataset: Bool = false,
                                    source: String = "count") -> JSONObject {
        var c: JSONObject = [:]
        if type != .stat, type != .distribution, rangeDays != 0 { c["rangeDays"] = .int(rangeDays) }
        if type == .bar {
            c["period"] = .string(period.rawValue)
            c["aggregation"] = .string(aggregation.rawValue)
        }
        if type == .line || type == .area || type == .bar, showGoal { c["showGoal"] = true }
        if type == .stat { c["stat"] = .string(stat.rawValue) }
        if isDataset, type != .distribution {
            let parts = (source.isEmpty ? "count" : source).components(separatedBy: ":")
            c["basis"] = .string(parts[0])
            if parts.count > 1, !parts[1].isEmpty { c["fieldKey"] = .string(parts[1]) }
        }
        return c
    }

    /// `sourceOf(config)`: a stored config's source as `datasetSources` names
    /// it.
    public static func sourceOf(_ config: WidgetConfig?) -> String {
        guard let c = config, let basis = c.basis, basis != .count else { return "count" }
        return "\(basis.rawValue):\(Analytics.truthyString(c.raw["fieldKey"]) ?? "")"
    }

    /// `rangeWord(rangeDays)`: "30 days", "6 months", "all time".
    public static func rangeWord(_ rangeDays: Int?) -> String {
        switch rangeDays ?? 0 {
        case 0: "all time"
        case 365: "1 year"
        case 180: "6 months"
        case let n: "\(n) days"
        }
    }

    // MARK: The series

    /// `emptyDayValue(tracker)`: a day with nothing logged, for a number
    /// tracker: 0 where not logging means none, else a gap.
    public static func emptyDayValue(_ t: TrackerRef?) -> Double? {
        let input = t?.value["inputMethod"]
        return Units.isString(input, "counter") || Units.isString(input, "toggle") ? 0 : nil
    }

    /// `hasReading(points)`: is there any reading in a filled series?
    public static func hasReading(_ points: [SeriesPoint]) -> Bool { points.contains { !$0.empty } }
    public static func hasReading(_ bars: [Bucket]) -> Bool { bars.contains { !$0.empty } }

    /// `projectSeries(substrate, entries, tracker, cfg)`: the series a chart
    /// reads: a number tracker's entries at its scale, a time tracker's seconds
    /// a day, a list's entries a day, and for a form its config's source (a
    /// column, a total, or rows a day). `viewer` reads a measured one's unit.
    public static func projectSeries(_ substrate: Substrate?, _ entries: [EntryRef], tracker: TrackerRef?,
                                     config: WidgetConfig? = nil, viewer: UnitsViewer) -> ProjectedSeries {
        let v = tracker?.value ?? [:]
        let holder = tracker.map { FigureHolder($0) }
        // `measure ? figureUnit(tracker, measure) : unit || ''`, with the opts.
        func series(_ e: [DayValue], scale: Int = 0, unit: JSONValue?, _ opts: FigureOpts) -> ProjectedSeries {
            guard Figures.isMeasured(holder, opts) else {
                return ProjectedSeries(entries: e, scale: scale, unit: Analytics.truthyString(unit) ?? "")
            }
            return ProjectedSeries(entries: e, scale: scale, unit: Figures.figureUnit(holder, opts, viewer: viewer),
                                   measure: opts)
        }
        switch substrate {
        case .time?:
            return ProjectedSeries(entries: Analytics.dailyDurationTotals(entries))
        case .list?:
            return ProjectedSeries(entries: Analytics.dailyItemCounts(entries), unit: "entries")
        case .dataset?:
            let basis = config?.raw["basis"]
            if let key = config?.raw["fieldKey"]?.stringValue, !key.isEmpty {
                if Units.isString(basis, "field") {
                    let f = Units.findByKey(v["fields"], key)
                    return series(Analytics.fieldSeries(entries, fieldKey: key, scale: Scale.clamp(f?["scale"])),
                                  unit: f?["unit"], FigureOpts(field: .column(key)))
                }
                if Units.isString(basis, "rollup") {
                    let r = Units.findByKey(v["rollups"], key)
                    let rows = r.map {
                        Analytics.rollupSeries(entries, rollup: RollupDef(raw: $0), fieldScales: fieldScales(v))
                    }
                    return series(rows ?? [], unit: r?["unit"], FigureOpts(field: .rollup(key)))
                }
            }
            return ProjectedSeries(entries: Analytics.dailyItemCounts(entries), unit: "rows")
        case .number?, .game?, .project?, nil:
            return series(entries.map(\.dayValue), scale: Scale.clamp(v["scale"]), unit: v["unit"], FigureOpts())
        }
    }

    /// `{ [f.key]: f.scale || 0 }` over a form's columns.
    static func fieldScales(_ v: JSONObject) -> [String: Int] {
        var out: [String: Int] = [:]
        for f in v["fields"]?.arrayValue ?? [] {
            guard let o = f.objectValue else { continue }
            out[jsString(o["key"])] = Scale.clamp(o["scale"])
        }
        return out
    }

    // MARK: The figure

    /// `computeStat(stat, entries, scale, unit, tracker, fmt, streakEntries, now)`:
    /// one figure over a series. `format` prints a total, an average, the
    /// latest and the best; a streak and a success rate count `streakEntries`
    /// (a time tracker's sessions a day), as of `now`. nil is a total.
    public static func computeStat(_ stat: ChartStat?, _ entries: [DayValue], scale: Int, unit: String,
                                   tracker: TrackerRef, format: ChartFormat = .plain(scale: 0),
                                   streakEntries: [DayValue]? = nil, viewer: UnitsViewer, now: Date,
                                   cal: JSCalendar, locale: Locale) -> StatFigure {
        let analytics = Analytics(cal: cal, words: DateWords(locale: locale, cal: cal))
        let metrics = Metrics(cal: cal)
        let counted = streakEntries ?? entries
        let points = analytics.series(entries, scale: scale, now: now)
        let values = points.map { $0.value ?? 0 }
        func text(_ v: Double) -> String { format.text(v, viewer: viewer, locale: locale) }
        func days() -> Int { Set(points.map(\.key)).count }
        func grouped(_ n: Int) -> String { JSFormat.formatNum(Double(n), locale: locale) }
        switch stat {
        case .average?:
            let mean = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
            return StatFigure(value: text(mean), unit: unit, sublabel: "over \(values.count) days")
        case .current?:
            return StatFigure(value: text(values.last ?? 0), unit: unit, sublabel: points.last?.key ?? "")
        case .best?:
            let best = values.isEmpty ? 0 : values.reduce(-.infinity, WorkoutRoute.jsMax)
            return StatFigure(value: text(best), unit: unit, sublabel: "best single day")
        case .days?:
            return StatFigure(value: grouped(days()), unit: "", sublabel: "days logged")
        case .streak?:
            let period = Metrics.habitPeriod(tracker)
            let streak = metrics.habitStreak(counted, period: period, target: Metrics.habitTarget(tracker), now: now)
            return StatFigure(value: grouped(streak), unit: "", sublabel: "\(period) streak")
        case .rate?:
            let period = Metrics.habitPeriod(tracker)
            let done = metrics.successCount(counted, period: period, target: Metrics.habitTarget(tracker))
            let logged = metrics.loggedPeriodCount(counted, period: period)
            let word = Metrics.periodLabel[period] ?? "day"
            let rate = logged > 0 ? jsRound(100 * Double(done) / Double(logged)) : 0
            return StatFigure(value: jsNumberString(rate), unit: "%",
                              sublabel: "\(done) of \(logged) \(logged == 1 ? word : "\(word)s") met")
        case .total?, nil:
            return StatFigure(value: text(values.reduce(0, +)), unit: unit, sublabel: "over \(days()) days")
        }
    }

    /// `capBars(bars, cap)`: the newest `cap` bars, and how many there were.
    public static func capBars<Bar>(_ bars: [Bar], cap: Int = 12) -> (rows: [Bar], of: Int) {
        (bars.count <= cap ? bars : Array(bars.suffix(cap)), bars.count)
    }

    /// `cellTint(value, top)`: the role a calendar cell takes against the
    /// window's top value, a quarter each. nil for zero or nothing.
    public static func cellTint(_ value: Double?, top: Double?) -> CellRole? {
        guard let value, value > 0 else { return nil }
        guard let top, top > 0 else { return .solid }
        let r = value / top
        if r > 0.75 { return .solid }
        if r > 0.5 { return .mark }
        return r > 0.25 ? .mid : .soft
    }

    /// `goalLineOf(status)`: where a goal's line sits, in real units, or nil.
    public static func goalLineOf(_ status: GoalStatus?) -> Double? {
        guard let status, status.type != "none", !status.indeterminate else { return nil }
        return status.target
    }

    // MARK: One widget

    /// `widgetModel(widget, tracker, entries, now)`: a widget's words, its
    /// headline, and what it draws. The words convert to `viewer`'s units; the
    /// drawing's numbers are record numbers.
    public static func widgetModel(_ widget: WidgetRef?, tracker: TrackerRef?, entries: [EntryRef] = [],
                                   viewer: UnitsViewer, now: Date, cal: JSCalendar, locale: Locale) -> WidgetModel {
        let v = widget?.value ?? [:]
        let cfg = WidgetConfig(raw: v["config"]?.objectValue ?? [:])
        let type: ChartType? = jsTruthy(v["type"]) ? v["type"]?.stringValue.flatMap(ChartType.init(rawValue:)) : .line
        let period: ChartPeriod? = jsTruthy(cfg.raw["period"]) ? cfg.period : .week
        let stat: ChartStat? = jsTruthy(cfg.raw["stat"]) ? cfg.stat : .total
        let range = rangeDays(cfg)
        let substrate = tracker?.substrate
        let isTime = substrate == .time
        let heading = Analytics.truthyString(v["title"]) ?? tracker.flatMap { Analytics.truthyString($0.value["name"]) }
            ?? "Untitled"
        let fmt: ChartFormat = isTime ? .secondsAsDuration : .plain(scale: 0)
        let kindWord: String = switch type {
        case .bar?: "\(period?.word ?? "Weekly") bars"
        case .stat?: stat?.word ?? ""
        case .distribution?: splitWord(substrate)
        default: type?.word ?? "Days"
        }
        let scope = type == .stat || type == .distribution || range == 0 ? nil : rangeWord(range)

        guard let tracker else {
            return WidgetModel(missing: true, heading: heading, kindWord: kindWord, scope: scope, isTime: isTime, fmt: fmt,
                               headline: nil, share: nil, body: .missing(text: Self.missingText))
        }

        let analytics = Analytics(cal: cal, words: DateWords(locale: locale, cal: cal))
        let projected = projectSeries(substrate, entries, tracker: tracker, config: cfg, viewer: viewer)
        let basis = cfg.raw["basis"]
        let isCount = substrate == .list
            || (substrate == .dataset && (!jsTruthy(basis) || Units.isString(basis, "count")))
        let emptyDay: Double? = isCount || isTime ? 0 : emptyDayValue(tracker)
        let status = GoalEngine(cal: cal, viewer: viewer).deriveGoalStatus(tracker, entries: entries, now: now)
        let goal = jsTruthy(cfg.raw["showGoal"]) ? goalLineOf(status) : nil

        let statKind = type == .stat ? stat : tracker.goal?.type == .streak ? .streak : .total
        let statFormat = ChartFormat.measured(tracker, projected.measure, bare: true) ?? fmt
        let headline = computeStat(statKind, projected.entries, scale: projected.scale, unit: projected.unit,
                                   tracker: tracker, format: statFormat,
                                   streakEntries: isTime ? Analytics.dailyItemCounts(entries) : projected.entries,
                                   viewer: viewer, now: now, cal: cal, locale: locale)
        let share = WidgetShareText(
            valueText: JSText.trim(headline.unit.isEmpty ? headline.value : "\(headline.value) \(headline.unit)"),
            sublabel: headline.sublabel)

        let body: WidgetBody?
        switch type {
        case .stat?:
            body = nil
        case .distribution?:
            body = isTime
                ? .distribution(rows: analytics.durationByCategory(entries, now: now).map {
                    ChartSplitRow(label: $0.label, value: $0.seconds, count: $0.count, pct: $0.pct)
                }, valueKey: .seconds, format: .secondsAsDuration)
                : .distribution(rows: Analytics.distributionByChoice(entries).map {
                    ChartSplitRow(label: $0.label, value: Double($0.count), count: $0.count, pct: $0.pct)
                }, valueKey: .count, format: .plain(scale: 0))
        case .heatmap?:
            let weeks = range == 0 ? 26 : max(4, Int((Double(range) / 7).rounded(.up)))
            body = .heatmap(cells: analytics.calendarCells(projected.entries, weeks: weeks, scale: projected.scale, now: now),
                            weeks: weeks)
        case .bar?:
            // An unknown reduction adds up, and leaves its gaps.
            let reduction: ChartAggregation? = jsTruthy(cfg.raw["aggregation"]) ? cfg.aggregation : .sum
            let bars = analytics.buckets(
                projected.entries, period: BucketPeriod(rawValue: period?.rawValue ?? "day") ?? .day,
                aggregation: BucketAggregation(rawValue: reduction?.rawValue ?? "sum") ?? .sum, rangeDays: range,
                scale: projected.scale, fill: true,
                empty: reduction == .count ? 0 : reduction == .sum ? emptyDay : nil, now: now)
            body = hasReading(bars) ? .bars(bars, period: period, goal: goal) : .empty(text: Self.emptyText)
        case .line?, .area?, nil:
            let points = analytics.series(projected.entries, rangeDays: range, scale: projected.scale, fill: true,
                                          empty: emptyDay, now: now)
            body = hasReading(points) ? .days(points, area: type == .area, goal: goal) : .empty(text: Self.emptyText)
        }
        return WidgetModel(missing: false, heading: heading, kindWord: kindWord, scope: scope, isTime: isTime,
                           fmt: statFormat, headline: headline, share: share, body: body)
    }

    static let missingText = "This tracker was deleted. Edit this chart or remove it from the board."
    static let emptyText = "Nothing logged yet."

    /// `Number(cfg.rangeDays) || 0`, whole and inside a century of days.
    static func rangeDays(_ cfg: WidgetConfig) -> Int {
        let n = jsNumber(cfg.raw["rangeDays"])
        return n.isNaN ? 0 : Int(max(-36_525, min(36_525, n)))
    }
}
