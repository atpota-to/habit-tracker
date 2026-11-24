import Foundation

// utils/charts.js (05 §2.14): a board chart's models. Which series a chart
// reads, its headline figure and its words, the `config` a widget record
// stores, and one model per widget for the view to draw. Every number comes
// from `Analytics`, `Metrics` and `GoalEngine`; the tile a board draws from
// this is `Dashboard.widgetTile` (05 §2.15).
//
// The namespace is `ChartModels`, not the JS's `charts`: `Charts` is Apple's
// framework (00 §5). The chart kinds, periods, reductions and figures are
// 01's lens enums (`WidgetType`, `WidgetPeriod`, `WidgetAggregation`,
// `WidgetStat`), named here as 05 §3.4 names them.
//
// A stored `config` is read as the JS reads it. A `type` or a `stat` this
// app does not know reads as none (05 §3.4), so the chart takes the JS's
// default branch: a day series, a total. The rest keep the JS's own
// fallbacks: a `period` this app does not know is "Weekly bars" bucketed by
// the day, an `aggregation` sums with no empty value, a `basis` counts rows
// without counting empty days as zero. `rangeDays` is a whole number of
// days; one that is no JSON number, or not whole, reads as all time.
//
// `fmt` and a split's `format` are JS functions; here they are
// `ChartFormat`, so the model stays `Sendable` and `Hashable`.

/// 05 §3.4's name for a widget's `type`.
public typealias ChartType = WidgetType
/// 05 §3.4's name for a bar chart's `period`.
public typealias ChartPeriod = WidgetPeriod
/// 05 §3.4's name for a bar chart's `aggregation`.
public typealias ChartAggregation = WidgetAggregation
/// 05 §3.4's name for a figure's `stat`.
public typealias ChartStat = WidgetStat

/// CELL_ROLES: the label role a calendar cell takes, strongest first
/// (`--l-solid`, `--l-mark`, `--l-mid`, `--l-soft`).
public enum CellRole: String, Sendable, CaseIterable {
    case solid, mark, mid, soft
}

public extension WidgetType {
    /// TYPE_WORD: what the chart draws, as a word.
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
    /// PERIOD_WORD: a bar chart's bucket as a word.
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
    /// STAT_WORD: a figure's stat in words.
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

/// How a chart writes a figure: the JS's format functions as values.
///
/// `number` is `formatNum`; `secondsAsDuration` is `formatDurationPadded`
/// (`1h 06m`); `minutesAsDuration` reads minutes (a tile's axis: `m =>
/// formatDurationPadded(m * 60)`); `plain` and `unit` are `fmtReal(x,
/// scale)` (as many decimals as the scale, at most three) without and with
/// a unit after it.
public enum ChartFormat: Sendable, Hashable {
    case number
    case secondsAsDuration
    case minutesAsDuration
    case plain(scale: Int)
    case unit(String, scale: Int)

    public func text(_ x: Double, locale: Locale) -> String {
        switch self {
        case .number: JSFormat.formatNum(x, locale: locale)
        case .secondsAsDuration: DurationText.formatDurationPadded(x)
        case .minutesAsDuration: DurationText.formatDurationPadded(x * 60)
        case .plain(let scale): ChartModels.fmtReal(x, scale: scale, locale: locale)
        case .unit(let unit, let scale):
            ChartModels.fmtReal(x, scale: scale, locale: locale) + (unit.isEmpty ? "" : " \(unit)")
        }
    }
}

/// An option of a chart editor's picker, `{ id, label }`.
public struct ChartChoice<ID: Hashable & Sendable>: Sendable, Hashable, Identifiable {
    public let id: ID
    public let label: String

    public init(id: ID, label: String) {
        self.id = id
        self.label = label
    }
}

/// WIDGET_OPTIONS: the ranges (in days, as the JS's string ids: `"0"` is
/// all time), buckets, reductions and figures a chart editor offers.
public struct WidgetOptions: Sendable, Hashable {
    public let range: [ChartChoice<String>]
    public let period: [ChartChoice<ChartPeriod>]
    public let aggregation: [ChartChoice<ChartAggregation>]
    public let stat: [ChartChoice<ChartStat>]
}

/// projectSeries' answer: a tracker's entries as the series a chart reads,
/// with the scale its values are stored at and its unit.
public struct ProjectedSeries: Sendable, Hashable {
    public var entries: [DayValue]
    public var scale: Int
    public var unit: String

    public init(entries: [DayValue], scale: Int, unit: String) {
        self.entries = entries
        self.scale = scale
        self.unit = unit
    }
}

/// A figure's headline (`computeStat`): the value in words, its unit and
/// the line under it. A success rate's value is a whole percentage, written
/// as JS writes the number.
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

/// A widget's headline as a post says it (`share`): "26.8 km".
public struct WidgetShare: Sendable, Hashable {
    public var valueText: String
    public var sublabel: String

    public init(valueText: String, sublabel: String) {
        self.valueText = valueText
        self.sublabel = sublabel
    }
}

/// What a split draws: a time tracker's categories (by seconds) or a list's
/// choices (by count).
public enum WidgetSplit: Sendable, Hashable {
    case categories([CategoryTime])
    case choices([ChoiceShare])

    /// The JS's `valueKey`: which figure of a row the split measures.
    public var valueKey: String {
        switch self {
        case .categories: "seconds"
        case .choices: "count"
        }
    }

    /// The JS's `format`.
    public var format: ChartFormat {
        switch self {
        case .categories: .secondsAsDuration
        case .choices: .number
        }
    }
}

/// What a widget draws (the JS's `body`; nil for a figure, which is its
/// headline only).
public enum WidgetBody: Sendable, Hashable {
    /// A split.
    case distribution(WidgetSplit)
    /// Calendar cells, `weeks` weeks of them.
    case heatmap(cells: [CalendarCell], weeks: Int)
    /// Period buckets. `period` is nil for one this app does not know,
    /// which the JS buckets by the day. `goal` is the goal line, in real
    /// units.
    case bars(bars: [Bucket], period: ChartPeriod?, goal: Double?)
    /// A day series; `area` draws it filled.
    case days(points: [SeriesPoint], area: Bool, goal: Double?)
    /// Nothing logged yet.
    case empty(text: String)
    /// The tracker is gone.
    case missing(text: String)

    /// The JS's `kind`: `distribution heatmap bars days empty missing`.
    public var kind: String {
        switch self {
        case .distribution: "distribution"
        case .heatmap: "heatmap"
        case .bars: "bars"
        case .days: "days"
        case .empty: "empty"
        case .missing: "missing"
        }
    }
}

/// Everything a view needs to draw one widget (`widgetModel`).
///
/// `missing`: the tracker is gone (the body says so, and there is no
/// headline). `heading` is the widget's title, else the tracker's name;
/// `kindWord` names the chart ("Weekly bars", "Total", "Calendar"); `scope`
/// its range ("30 days"), nil for a figure, a split or all time. `fmt`
/// writes the chart's figures.
public struct WidgetModel: Sendable, Hashable {
    public var missing: Bool
    public var heading: String
    public var kindWord: String
    public var scope: String?
    public var isTime: Bool
    public var fmt: ChartFormat
    public var headline: StatFigure?
    public var share: WidgetShare?
    public var body: WidgetBody?

    public init(missing: Bool, heading: String, kindWord: String, scope: String?, isTime: Bool, fmt: ChartFormat,
                headline: StatFigure?, share: WidgetShare?, body: WidgetBody?) {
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
    // MARK: Constants

    /// CHARTABLE: the substrates a chart can draw (a project has steps, not
    /// figures; a game has matches).
    public static let chartable: [Substrate] = [.number, .time, .list, .dataset]

    /// CELL_ROLES.
    public static let cellRoles: [CellRole] = CellRole.allCases

    /// WIDGET_OPTIONS.
    public static let widgetOptions = WidgetOptions(
        range: [
            ChartChoice(id: "0", label: "All time"), ChartChoice(id: "30", label: "30 days"),
            ChartChoice(id: "90", label: "90 days"), ChartChoice(id: "180", label: "6 months"),
            ChartChoice(id: "365", label: "1 year"),
        ],
        period: [
            ChartChoice(id: .day, label: "Day"), ChartChoice(id: .week, label: "Week"),
            ChartChoice(id: .month, label: "Month"), ChartChoice(id: .year, label: "Year"),
        ],
        // ['sum', 'mean', 'max', 'min', 'last', 'count'], each capitalized.
        aggregation: [ChartAggregation.sum, .mean, .max, .min, .last, .count].map { a in
            ChartChoice(id: a, label: a.rawValue.prefix(1).uppercased() + a.rawValue.dropFirst())
        },
        stat: ChartStat.allCases.map { ChartChoice(id: $0, label: $0.word) })

    /// The field types a dataset chart can draw.
    static let bindable = ["number", "rating", "duration", "toggle"]

    /// The text of a figure widget's body when there is no tracker.
    static let missingText = "This tracker was deleted. Edit this chart or remove it from the board."
    static let emptyText = "Nothing logged yet."

    // MARK: Words

    /// splitWord: what a split draws: "Categories" for a time tracker,
    /// "Choices" for anything else.
    public static func splitWord(_ substrate: Substrate?) -> String {
        substrate == .time ? "Categories" : "Choices"
    }

    /// TYPE_WORDS: the chart kinds a tracker can take. `area` only for a
    /// chart that already has it; a split only for a list or a time tracker.
    public static func typeWords(_ substrate: Substrate?, current: ChartType? = nil) -> [ChartChoice<ChartType>] {
        var base = [
            ChartChoice(id: ChartType.heatmap, label: "Calendar"), ChartChoice(id: .line, label: "Days"),
            ChartChoice(id: .bar, label: "Periods"), ChartChoice(id: .stat, label: "Figure"),
        ]
        if current == .area { base.append(ChartChoice(id: .area, label: "Days (area)")) }
        if substrate == .list { base.append(ChartChoice(id: .distribution, label: "Choices")) }
        if substrate == .time { base.append(ChartChoice(id: .distribution, label: "Categories")) }
        return base
    }

    /// rangeWord: the scope after a chart's kind: "all time" for 0 or none,
    /// "1 year", "6 months", else "<n> days".
    public static func rangeWord(_ rangeDays: Int?) -> String {
        let n = rangeDays ?? 0
        if n == 0 { return "all time" }
        if n == 365 { return "1 year" }
        if n == 180 { return "6 months" }
        return "\(n) days"
    }

    // MARK: Which trackers, which series

    /// datasetSources: a dataset's chart sources, one id each: `count`
    /// (rows), `field:<key>` for each field a chart can draw, and
    /// `rollup:<key>` for each total.
    public static func datasetSources(_ tracker: TrackerRef?) -> [ChartChoice<String>] {
        let v = tracker?.value ?? [:]
        var options = [ChartChoice(id: "count", label: "Rows")]
        for f in v["fields"]?.arrayValue ?? [] {
            guard let f = f.objectValue, let type = f["type"]?.stringValue, bindable.contains(where: { JSText.utf8Equal($0, type) })
            else { continue }
            options.append(ChartChoice(id: "field:\(jsString(f["key"]))", label: jsTruthyText(f["label"]) ?? jsString(f["key"])))
        }
        for r in v["rollups"]?.arrayValue ?? [] {
            guard let r = r.objectValue else { continue }
            options.append(ChartChoice(id: "rollup:\(jsString(r["key"]))", label: jsTruthyText(r["label"]) ?? jsString(r["key"])))
        }
        return options
    }

    /// chartableTrackers: the trackers a chart can be made for: live,
    /// chartable, and not in a space (a widget is a public record naming
    /// its tracker). Only the record's `space` is looked at, as in the JS.
    public static func chartableTrackers(_ trackers: [TrackerRef]?) -> [TrackerRef] {
        (trackers ?? []).filter { t in
            !jsTruthy(t.value["archivedAt"]) && (t.space ?? "").isEmpty && t.substrate.map(chartable.contains) == true
        }
    }

    /// emptyDayValue: what a number tracker's unlogged day is worth on a
    /// chart: 0 for a count or a yes, nil (a gap) for a measure, so one
    /// missed day cannot pull the line down.
    public static func emptyDayValue(_ tracker: TrackerRef?) -> Double? {
        guard let input = tracker?.value["inputMethod"]?.stringValue else { return nil }
        return JSText.utf8Equal(input, "counter") || JSText.utf8Equal(input, "toggle") ? 0 : nil
    }

    /// hasReading: does a filled series carry any reading, or is it all gap?
    public static func hasReading(_ points: [SeriesPoint]) -> Bool {
        points.contains { !$0.empty }
    }

    /// hasReading over bars.
    public static func hasReading(_ bars: [Bucket]) -> Bool {
        bars.contains { !$0.empty }
    }

    /// projectSeries: a tracker's entries as the numeric series a chart
    /// reads: a number tracker's own entries at its scale, a time tracker's
    /// seconds per day, a list's entries per day, and for a dataset what
    /// `config.basis` names (its rows per day, a field, or a total).
    public static func projectSeries(_ substrate: Substrate?, _ rawEntries: [EntryRef], tracker: TrackerRef?,
                                     config: WidgetConfig? = nil) -> ProjectedSeries {
        let v = tracker?.value ?? [:]
        let cfg = config?.raw ?? [:]
        switch substrate {
        case .time?:
            return ProjectedSeries(entries: Analytics.dailyDurationTotals(rawEntries), scale: 0, unit: "")
        case .list?:
            return ProjectedSeries(entries: Analytics.dailyItemCounts(rawEntries), scale: 0, unit: "entries")
        case .dataset?:
            let basis = jsTruthyText(cfg["basis"]) ?? "count"
            let key = cfg["fieldKey"]
            let fields = (v["fields"]?.arrayValue ?? []).compactMap(\.objectValue)
            if JSText.utf8Equal(basis, "field"), jsTruthy(key) {
                let f = fields.first { jsStrictEquals($0["key"], key) }
                // A row's cell is found by its key as text; a key that is no
                // string names none.
                let entries = key?.stringValue.map { Analytics.fieldSeries(rawEntries, fieldKey: $0, scale: Scale.clamp(f?["scale"])) } ?? []
                return ProjectedSeries(entries: entries, scale: 0, unit: jsTruthyText(f?["unit"]) ?? "")
            }
            if JSText.utf8Equal(basis, "rollup"), jsTruthy(key) {
                let r = (v["rollups"]?.arrayValue ?? []).compactMap(\.objectValue).first { jsStrictEquals($0["key"], key) }
                var fieldScales: [String: Int] = [:]
                for f in fields { fieldScales[jsString(f["key"])] = Scale.clamp(f["scale"]) }
                let entries = r.map { Analytics.rollupSeries(rawEntries, rollup: RollupDef(raw: $0), fieldScales: fieldScales) } ?? []
                return ProjectedSeries(entries: entries, scale: 0, unit: jsTruthyText(r?["unit"]) ?? "")
            }
            return ProjectedSeries(entries: Analytics.dailyItemCounts(rawEntries), scale: 0, unit: "rows")
        default:
            return ProjectedSeries(entries: rawEntries.map(\.dayValue), scale: Scale.clamp(v["scale"]), unit: jsTruthyText(v["unit"]) ?? "")
        }
    }

    // MARK: Figures

    /// computeStat: a figure's headline over `entries` (already projected).
    /// `fmt` writes the figures that carry the series' values (a duration
    /// for a time tracker; `formatNum` when nil). `streakEntries` is the
    /// series a streak and a success rate count over (a time tracker's
    /// sessions per day), `entries` when nil. A stat of nil is a total. A
    /// streak is as of `now`.
    public static func computeStat(_ stat: ChartStat?, _ entries: [DayValue], scale: Int, unit: String, tracker: TrackerRef?,
                                   fmt: ((Double) -> String)? = nil, streakEntries: [DayValue]? = nil, now: Date,
                                   cal: JSCalendar, locale: Locale) -> StatFigure {
        let write = fmt ?? { JSFormat.formatNum($0, locale: locale) }
        let pts = Analytics(cal: cal, locale: locale).series(entries, scale: scale, now: now)
        let vals = pts.map { $0.value ?? 0 }
        let sum = vals.reduce(0, +)
        var keys = JSStringMap<Bool>()
        for p in pts { keys.set(p.key, true) }
        let metrics = Metrics(cal: cal)
        let period = tracker.map(Metrics.habitPeriod) ?? "daily"
        let target = tracker.map(Metrics.habitTarget) ?? 1
        let streakSeries = streakEntries ?? entries
        switch stat {
        case .average?:
            return StatFigure(value: write(vals.isEmpty ? 0 : sum / Double(vals.count)), unit: unit, sublabel: "over \(vals.count) days")
        case .current?:
            return StatFigure(value: write(vals.last ?? 0), unit: unit, sublabel: pts.last?.key ?? "")
        case .best?:
            return StatFigure(value: write(vals.isEmpty ? 0 : jsMax(vals)), unit: unit, sublabel: "best single day")
        case .days?:
            return StatFigure(value: JSFormat.formatNum(Double(keys.count), locale: locale), unit: "", sublabel: "days logged")
        case .streak?:
            let s = metrics.habitStreak(streakSeries, period: period, target: target, now: now)
            return StatFigure(value: JSFormat.formatNum(Double(s), locale: locale), unit: "", sublabel: "\(period) streak")
        case .rate?:
            let done = metrics.successCount(streakSeries, period: period, target: target)
            let logged = metrics.loggedPeriodCount(streakSeries, period: period)
            let word = Metrics.periodLabel[period] ?? "day"
            let pct = logged == 0 ? 0 : jsRound(100 * Double(done) / Double(logged))
            return StatFigure(value: jsNumberString(pct), unit: "%", sublabel: "\(done) of \(logged) \(logged == 1 ? word : "\(word)s") met")
        case .total?, nil:
            return StatFigure(value: write(sum), unit: unit, sublabel: "over \(keys.count) days")
        }
    }

    /// capBars: the bars a bar list draws, newest last, at most `cap`;
    /// `of` is how many there were.
    public static func capBars<T>(_ bars: [T]?, cap: Int = 12) -> (rows: [T], of: Int) {
        let list = bars ?? []
        if list.count <= cap { return (list, list.count) }
        return (Array(list.suffix(max(0, cap))), list.count)
    }

    /// cellTint: the role a calendar cell takes against the window's top
    /// value: `solid` over three quarters, then `mark`, `mid` and `soft`.
    /// nil for zero or nothing (an empty cell); `solid` when there is no
    /// top to measure against.
    public static func cellTint(_ value: Double?, top: Double?) -> CellRole? {
        let v = value ?? 0
        guard v > 0 else { return nil }
        guard let top, top > 0 else { return .solid }
        let r = v / top
        if r > 0.75 { return .solid }
        if r > 0.5 { return .mark }
        if r > 0.25 { return .mid }
        return .soft
    }

    /// goalLineOf: a chart's goal line in real units, from the goal's
    /// status: nil with no goal, an open one, or one that cannot be worked
    /// out.
    public static func goalLineOf(_ status: GoalStatus?) -> Double? {
        guard let status, status.type != "none", !status.indeterminate else { return nil }
        return status.target
    }

    // MARK: The config a widget stores

    /// widgetConfig: the editor's choices as the widget record's `config`:
    /// only the keys the chosen type reads, and none for a default left as
    /// it is (no `rangeDays` for all time, no `showGoal` when off). For a
    /// dataset, `source` (`count`, `field:<key>`, `rollup:<key>`) becomes
    /// `basis` and `fieldKey`. 01's `WidgetConfig` lens over exactly those
    /// keys (00 C-7), so `sourceOf` reads it back as it is.
    public static func widgetConfig(type: ChartType?, rangeDays: Int = 0, period: ChartPeriod = .week,
                                    aggregation: ChartAggregation = .sum, stat: ChartStat = .total, showGoal: Bool = false,
                                    isDataset: Bool = false, source: String = "count") -> WidgetConfig {
        var c: JSONObject = [:]
        if type != .stat, type != .distribution, rangeDays != 0 { c["rangeDays"] = .int(rangeDays) }
        if type == .bar {
            c["period"] = .string(period.rawValue)
            c["aggregation"] = .string(aggregation.rawValue)
        }
        if type == .line || type == .area || type == .bar, showGoal { c["showGoal"] = .bool(true) }
        if type == .stat { c["stat"] = .string(stat.rawValue) }
        if isDataset, type != .distribution {
            // String(source || 'count').split(':'): the first two parts.
            let parts = (source.isEmpty ? "count" : source).unicodeScalars
                .split(separator: ":", omittingEmptySubsequences: false).map { String(String.UnicodeScalarView($0)) }
            c["basis"] = .string(parts.first ?? "")
            if parts.count > 1, !parts[1].isEmpty { c["fieldKey"] = .string(parts[1]) }
        }
        return WidgetConfig(raw: c)
    }

    /// sourceOf: a stored config's dataset source back as the editor's one
    /// id: `field:<key>`, `rollup:<key>`, else `count`.
    public static func sourceOf(_ config: WidgetConfig?) -> String {
        let c = config?.raw ?? [:]
        guard let basis = c["basis"]?.stringValue, JSText.utf8Equal(basis, "field") || JSText.utf8Equal(basis, "rollup") else {
            return "count"
        }
        return "\(basis):\(jsTruthyText(c["fieldKey"]) ?? "")"
    }

    // MARK: One widget

    /// widgetModel: everything a view needs to draw one widget over its
    /// tracker's raw entries, as of `now`. A nil `tracker` is one that is
    /// gone.
    public static func widgetModel(_ widget: WidgetRef?, tracker: TrackerRef?, entries: [EntryRef] = [], now: Date,
                                   cal: JSCalendar, locale: Locale) -> WidgetModel {
        let w = widget?.widget
        let cfg = w?.raw["config"]?.objectValue ?? [:]
        let config = WidgetConfig(raw: cfg)
        let type = w?.type ?? .line
        let substrate = tracker?.substrate
        let name = jsTruthyText(tracker?.value["name"]) ?? "Untitled"
        let heading = jsTruthyText(w?.raw["title"]) ?? name
        let isTime = substrate == .time
        let fmt: ChartFormat = isTime ? .secondsAsDuration : .number

        let periodName = jsTruthyText(cfg["period"]) ?? "week"
        let period = ChartPeriod(rawValue: periodName)
        let stat = config.stat
        let rangeDays = wholeDays(cfg["rangeDays"])
        let kindWord: String = switch type {
        case .bar: "\(period?.word ?? "Weekly") bars"
        case .stat: (stat ?? .total).word
        case .distribution: splitWord(substrate)
        default: type.word
        }
        let scope = type == .stat || type == .distribution || rangeDays == 0 ? nil : rangeWord(rangeDays)

        guard let tracker else {
            return WidgetModel(missing: true, heading: heading, kindWord: kindWord, scope: scope, isTime: isTime, fmt: fmt,
                               headline: nil, share: nil, body: .missing(text: missingText))
        }

        let analytics = Analytics(cal: cal, locale: locale)
        let projected = projectSeries(substrate, entries, tracker: tracker, config: config)
        let points = projected.entries
        let scale = projected.scale
        let streakEntries = isTime ? Analytics.dailyItemCounts(entries) : points
        let basis = jsTruthyText(cfg["basis"]) ?? "count"
        let isCount = substrate == .list || (substrate == .dataset && JSText.utf8Equal(basis, "count"))
        let emptyDay = isCount || isTime ? 0 : emptyDayValue(tracker)
        let status = GoalEngine(cal: cal).deriveGoalStatus(tracker, entries: entries, now: now)
        let goalLine = goalLineOf(status)
        let showGoal = jsTruthy(cfg["showGoal"])

        let statKind: ChartStat? = type == .stat
            ? stat
            : tracker.value["goal"]?.objectValue?["type"] == .string("streak") ? .streak : .total
        let headline = computeStat(statKind, points, scale: scale, unit: projected.unit, tracker: tracker,
                                   fmt: { fmt.text($0, locale: locale) }, streakEntries: streakEntries, now: now, cal: cal, locale: locale)
        let share = WidgetShare(valueText: JSText.trim(headline.value + (headline.unit.isEmpty ? "" : " \(headline.unit)")),
                                sublabel: headline.sublabel)

        let body: WidgetBody?
        switch type {
        case .distribution:
            body = .distribution(isTime ? .categories(analytics.durationByCategory(entries, now: now))
                : .choices(Analytics.distributionByChoice(entries)))
        case .heatmap:
            let weeks = rangeDays != 0 ? max(4, Int((Double(rangeDays) / 7).rounded(.up))) : 26
            body = .heatmap(cells: analytics.calendarCells(points, weeks: weeks, scale: scale, now: now), weeks: weeks)
        case .bar:
            let aggregationName = jsTruthyText(cfg["aggregation"]) ?? "sum"
            let empty: Double? = JSText.utf8Equal(aggregationName, "count") ? 0
                : JSText.utf8Equal(aggregationName, "sum") ? emptyDay : nil
            let bars = analytics.buckets(points, period: BucketPeriod(rawValue: periodName) ?? .day,
                                         aggregation: BucketAggregation(rawValue: aggregationName) ?? .sum,
                                         rangeDays: rangeDays, scale: scale, fill: true, empty: empty, now: now)
            body = hasReading(bars) ? .bars(bars: bars, period: period, goal: showGoal ? goalLine : nil) : .empty(text: emptyText)
        case .stat:
            body = nil
        case .line, .area:
            let pts = analytics.series(points, rangeDays: rangeDays, scale: scale, fill: true, empty: emptyDay, now: now)
            body = hasReading(pts) ? .days(points: pts, area: type == .area, goal: showGoal ? goalLine : nil) : .empty(text: emptyText)
        }

        return WidgetModel(missing: false, heading: heading, kindWord: kindWord, scope: scope, isTime: isTime, fmt: fmt,
                           headline: headline, share: share, body: body)
    }

    // MARK: Private

    // MOVE(2g): belongs in Util/Readings.swift as Readings.fmtReal.
    /// readings.js#fmtReal: a real number as a reading, `""` when it is not
    /// finite; with a scale, that many decimals (at most three, `toFixed`),
    /// else `formatNum`.
    static func fmtReal(_ n: Double, scale: Int, locale: Locale) -> String {
        guard n.isFinite else { return "" }
        return scale > 0 ? jsToFixed(n, min(scale, 3)) : JSFormat.formatNum(n, locale: locale)
    }

    /// A stored `rangeDays` as whole days: a JSON number that is whole, else
    /// 0 (all time).
    static func wholeDays(_ value: JSONValue?) -> Int {
        switch value {
        case .int(let n)?: return n
        case .double(let x)? where x.isFinite && x == x.rounded() && abs(x) < 1e15: return Int(x)
        default: return 0
        }
    }

    /// `Math.max(...values)` of a list that is not empty: NaN when any is
    /// NaN, and +0 above -0.
    private static func jsMax(_ values: [Double]) -> Double {
        values.dropFirst().reduce(values[0]) { top, value in
            top.isNaN || value.isNaN ? .nan : value > top || (value == top && top.sign == .minus) ? value : top
        }
    }
}
