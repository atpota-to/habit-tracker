// Custom boards on Trackers (docs/ios/port/05-utils-trackers.md §2.15;
// `src/utils/dashboard.js`; vectors §5.10): the models behind the Board
// picker, a board's chart tiles, the chart sheet and Arrange. The numbers come
// from `ChartModels`, `Analytics`, `Metrics` and `GoalEngine`; this file picks
// the words and the drawing for each tile.
//
// A board is a `to.atpota.tracker.dashboard` record (`title`, an ordered
// `widgets` list of at-uris); each chart is a `…dashboard.widget` record. Both
// live in the public repo, so a chart naming a tracker in a private space
// would publish it: refused, with the reason.
//
// A measured amount, column or total prints its figures in its reader's units;
// a chart's values, its bounds and its goal stay record numbers, so only the
// words change with the Units setting. A workout's moving time prints as a
// duration, never as seconds.
//
// A stored name this version doesn't know (a `type`, `period`, `aggregation`
// or `stat` a newer client wrote) takes the branch it is drawn with (a line,
// a week, a total), and a draft of it saves as that.

import Foundation

/// One board in the Board picker; `id` is its uri, "" for the default board.
public typealias BoardOption = ChartOption<String>

/// What a delete asks with.
public struct DeleteBoardWords: Sendable, Hashable {
    public var title: String
    public var text: String

    public init(title: String, text: String) {
        self.title = title
        self.text = text
    }
}

/// The chart sheet's choices.
public struct ChartDraft: Sendable, Hashable {
    /// "" with no tracker picked.
    public var trackerUri: String
    /// The chart's own title, "" for its tracker's name.
    public var title: String
    public var type: ChartType
    /// 0 for all time.
    public var rangeDays: Int
    public var period: ChartPeriod
    public var aggregation: ChartAggregation
    public var stat: ChartStat
    public var showGoal: Bool
    /// What a form's chart reads, as `Dashboard.sourceOptions` names it.
    public var source: String

    public init(trackerUri: String = "", title: String = "", type: ChartType, rangeDays: Int = 90,
                period: ChartPeriod = .week, aggregation: ChartAggregation = .sum, stat: ChartStat = .total,
                showGoal: Bool = false, source: String = "count") {
        self.trackerUri = trackerUri
        self.title = title
        self.type = type
        self.rangeDays = rangeDays
        self.period = period
        self.aggregation = aggregation
        self.stat = stat
        self.showGoal = showGoal
        self.source = source
    }
}

/// How often a goal was met: `met` of `of` periods with an entry.
public struct GoalRate: Sendable, Hashable {
    public var met: Int
    public var of: Int
    public var period: ChartPeriod

    public init(met: Int, of: Int, period: ChartPeriod) {
        self.met = met
        self.of = of
        self.period = period
    }
}

/// A day of a calendar chart.
public struct HeatmapCell: Sendable, Hashable, Identifiable {
    public var key: String
    public var value: Double?
    public var today: Bool
    public var future: Bool
    /// 1 to 4 against the busiest day, 4 the busiest; nil for nothing logged.
    public var step: Int?

    public var id: String { key }

    public init(key: String, value: Double?, today: Bool, future: Bool, step: Int?) {
        self.key = key
        self.value = value
        self.today = today
        self.future = future
        self.step = step
    }
}

/// A calendar chart's week columns, Monday at the top.
public struct HeatmapColumns: Sendable, Hashable {
    public var cols: [[HeatmapCell]]
    /// The busiest day's value.
    public var top: Double

    public var weeks: Int { cols.count }

    public init(cols: [[HeatmapCell]], top: Double) {
        self.cols = cols
        self.top = top
    }
}

/// What a chart's tile draws, in record numbers. A `goalTop` is where the
/// goal's line sits, in percent from the top.
public enum WidgetDrawing: Sendable, Hashable {
    case line(values: [Double?], min: Double, max: Double, goalTop: Double?)
    case bars(values: [Double?], max: Double, goalTop: Double?, labels: [String])
    case heatmap(HeatmapColumns)
    case split([HBarSegment])
}

/// One chart as a board tile.
public struct WidgetTile: Sendable, Hashable {
    /// Its tracker was deleted; `note` says so.
    public var missing: Bool
    public var heading: String
    /// What helps read the picture ("Each week"); "" on a calendar or a figure.
    public var meta: String
    /// The chart where there is no picture ("Bars, each week").
    public var kindWord: String
    /// "" with nothing logged, or a rate with no answer.
    public var value: String
    public var unit: String
    public var note: String
    /// nil for a figure, or with nothing logged yet.
    public var chart: WidgetDrawing?
    /// The chart's text alternative; "" where the tile's words are all of it.
    public var alt: String
    /// Takes the phone's whole width.
    public var wide: Bool
    /// Takes two columns on a wide screen (a long calendar).
    public var deskWide: Bool

    public init(missing: Bool = false, heading: String, meta: String = "", kindWord: String, value: String = "",
                unit: String = "", note: String, chart: WidgetDrawing? = nil, alt: String = "", wide: Bool = false,
                deskWide: Bool = false) {
        self.missing = missing
        self.heading = heading
        self.meta = meta
        self.kindWord = kindWord
        self.value = value
        self.unit = unit
        self.note = note
        self.chart = chart
        self.alt = alt
        self.wide = wide
        self.deskWide = deskWide
    }
}

public enum Dashboard {
    /// The default board: every tracker.
    public static let defaultBoard = ""
    public static let defaultBoardName = "Your trackers"
    /// The lexicon's limits: a board's title, a chart's own title, a board's
    /// charts.
    public static let boardNameMax = 200
    public static let chartTitleMax = 200
    public static let boardMaxCharts = 100

    private static func nameOf(_ t: TrackerRef?) -> String { Analytics.truthyString(t?.value["name"]) ?? "Untitled" }
    private static func created(_ r: RepoRecord) -> String { Analytics.truthyString(r.value["createdAt"]) ?? "" }
    private static func archived(_ r: RepoRecord) -> Bool { jsTruthy(r.value["archivedAt"]) }

    // MARK: Boards (2.15.1)

    /// `liveBoards(dashboards)`: not archived, oldest first.
    public static func liveBoards(_ dashboards: [DashboardRef]?) -> [DashboardRef] {
        (dashboards ?? []).filter { !archived($0) }.stableSorted { a, b in
            let byDate = jsLocaleCompare(created(a), created(b))
            return byDate != 0 ? byDate < 0 : jsLocaleCompare(a.rkey, b.rkey) < 0
        }
    }

    /// `boardName(dashboard)`: never blank.
    public static func boardName(_ dashboard: DashboardRef?) -> String {
        let title = JSText.trim(Analytics.truthyString(dashboard?.value["title"]) ?? "")
        return title.isEmpty ? "Untitled board" : title
    }

    /// `boardOptions(dashboards)`: "Your trackers", then each board.
    public static func boardOptions(_ dashboards: [DashboardRef]?) -> [BoardOption] {
        [BoardOption(id: defaultBoard, label: defaultBoardName)]
            + liveBoards(dashboards).map { BoardOption(id: $0.uri, label: boardName($0)) }
    }

    /// `boardForKey(dashboards, key)`: the board a record key or a uri names,
    /// or nil (the default board, or one that is archived or gone).
    public static func boardForKey(_ dashboards: [DashboardRef]?, _ key: String?) -> DashboardRef? {
        guard let key, !key.isEmpty else { return nil }
        return liveBoards(dashboards).first { JSText.utf8Equal($0.rkey, key) || JSText.utf8Equal($0.uri, key) }
    }

    /// `boardNameError(name, dashboards, selfUri)`: what is wrong with a
    /// board's name, or "": blank, too long, or another board's.
    public static func boardNameError(_ name: String?, dashboards: [DashboardRef]? = nil, selfUri: String? = nil) -> String {
        let n = JSText.trim(name ?? "")
        if n.isEmpty { return "Give the board a name." }
        if n.unicodeScalars.count > boardNameMax { return "Keep it to \(boardNameMax) characters." }
        let lower = GoalText.jsLowerCase(n)
        if JSText.utf8Equal(lower, GoalText.jsLowerCase(defaultBoardName)) {
            return "“\(defaultBoardName)” is the board every tracker is on. Pick another name."
        }
        let taken = liveBoards(dashboards).contains {
            $0.uri != selfUri && JSText.utf8Equal(GoalText.jsLowerCase(boardName($0)), lower)
        }
        return taken ? "You have a board called “\(n)” already." : ""
    }

    /// `boardCharts(dashboard, widgets)`: the charts a board lists, in its
    /// order, then any that name it but are missing from the list (another
    /// device's, mid-sync), oldest first. A listed one that is gone is left out.
    public static func boardCharts(_ dashboard: DashboardRef?, widgets: [WidgetRef]?) -> [WidgetRef] {
        guard let dashboard else { return [] }
        let order = (dashboard.value["widgets"]?.arrayValue ?? []).compactMap(\.stringValue)
        let named = Set(order)
        let mine = (widgets ?? []).filter { $0.value["dashboard"]?.stringValue == dashboard.uri || named.contains($0.uri) }
        let byUri = Dictionary(mine.map { ($0.uri, $0) }, uniquingKeysWith: { _, last in last })
        let listed = order.compactMap { byUri[$0] }
        let seen = Set(listed.map(\.uri))
        return listed + mine.filter { !seen.contains($0.uri) }.stableSorted { jsLocaleCompare(created($0), created($1)) < 0 }
    }

    /// `deleteBoardWords(dashboard, count)`: "Its 5 charts go with it."
    public static func deleteBoardWords(_ dashboard: DashboardRef?, count: Int) -> DeleteBoardWords {
        let charts = count == 0 ? "It has no charts." : count == 1 ? "Its chart goes with it." : "Its \(count) charts go with it."
        return DeleteBoardWords(title: "Delete \(boardName(dashboard))?",
                                text: "\(charts) Your trackers and everything you have logged stay as they are.")
    }

    /// `moveChart(order, uri, dir)`: the order with `uri` one step up (`dir`
    /// under 0) or down; the same order at an end.
    public static func moveChart(_ order: [String], _ uri: String, by dir: Int) -> [String] {
        guard let i = order.firstIndex(of: uri) else { return order }
        let j = i + (dir < 0 ? -1 : 1)
        guard order.indices.contains(j) else { return order }
        var list = order
        list.swapAt(i, j)
        return list
    }

    /// `phoneSpans(wides)`: a phone's widths for a board's charts, 1 or 2: a
    /// wide chart takes the row, figures pair up, and the last of an odd run
    /// of figures takes the row rather than half of it beside a gap.
    public static func phoneSpans(_ wides: [Bool]) -> [Int] {
        var out = wides.map { $0 ? 2 : 1 }
        var run = 0
        for i in 0 ... wides.count {
            if i < wides.count, !wides[i] { run += 1; continue }
            if run % 2 == 1 { out[i - 1] = 2 }
            run = 0
        }
        return out
    }

    /// `placeChart(order, uri, index)`: the chart put back at `index` (Undo
    /// after a remove re-creates it at the end).
    public static func placeChart(_ order: [String], _ uri: String, at index: Int) -> [String] {
        var list = order.filter { $0 != uri }
        list.insert(uri, at: max(0, min(list.count, index)))
        return list
    }

    // MARK: Which trackers can be charted (2.15.2)

    private static func isChartable(_ t: TrackerRef) -> Bool { t.substrate.map(ChartModels.chartable.contains) ?? false }

    /// `chartPickList(trackers)`: the live ones a chart can read, by name. One
    /// in a space is listed, so the sheet can say why it can't go on a board.
    public static func chartPickList(_ trackers: [TrackerRef]?) -> [TrackerRef] {
        (trackers ?? []).filter { !archived($0) && isChartable($0) }
            .stableSorted { jsLocaleCompare(nameOf($0), nameOf($1)) < 0 }
    }

    /// `archivedChartable(trackers)`: how many could be charted once unarchived.
    public static func archivedChartable(_ trackers: [TrackerRef]?) -> Int {
        (trackers ?? []).count { archived($0) && isChartable($0) }
    }

    /// `chartRefusal(tracker, dashboard)`: why a tracker can't be charted on a
    /// board, or "" when it can.
    public static func chartRefusal(_ tracker: TrackerRef?, dashboard: DashboardRef?) -> String {
        guard let tracker else { return "Pick a tracker to chart." }
        let name = nameOf(tracker)
        if archived(tracker) { return "\(name) is archived. Unarchive it to chart it." }
        if tracker.substrate == .project { return "\(name) is a project. Its steps show on its page, not in a chart." }
        if !isChartable(tracker) { return "\(name) can't be charted yet." }
        if !SpaceURI.sameRepo(dashboard?.space, tracker.space) {
            return "\(name) is in a private space. Charts of private trackers can’t go on a board yet."
        }
        return ""
    }

    // MARK: The chart sheet's choices (2.15.3)

    /// `chartKinds(current)`: what a chart draws. An area is offered only to a
    /// chart that already is one.
    public static func chartKinds(_ current: ChartType? = nil) -> [ChartOption<ChartType>] {
        [.init(id: .line, label: "Line")] + (current == .area ? [.init(id: .area, label: "Area")] : []) + [
            .init(id: .bar, label: "Bars"), .init(id: .heatmap, label: "Calendar"), .init(id: .stat, label: "Figure"),
        ]
    }

    public static let ranges: [ChartOption<Int>] = [
        .init(id: 30, label: "30 days"), .init(id: 90, label: "90 days"), .init(id: 180, label: "6 months"),
        .init(id: 365, label: "1 year"), .init(id: 0, label: "All time"),
    ]

    public static let periods: [ChartOption<ChartPeriod>] = [
        .init(id: .day, label: "Day"), .init(id: .week, label: "Week"), .init(id: .month, label: "Month"),
        .init(id: .year, label: "Year"),
    ]

    public static let aggregations: [ChartOption<ChartAggregation>] = [
        .init(id: .sum, label: "Total"), .init(id: .mean, label: "Average"), .init(id: .max, label: "Highest"),
        .init(id: .min, label: "Lowest"), .init(id: .last, label: "Latest"), .init(id: .count, label: "Days logged"),
    ]

    public static let stats: [ChartOption<ChartStat>] = [
        .init(id: .total, label: "Total"), .init(id: .average, label: "Average"), .init(id: .current, label: "Latest"),
        .init(id: .streak, label: "Streak"), .init(id: .best, label: "Best day"), .init(id: .days, label: "Days logged"),
        .init(id: .rate, label: "Days the goal was met"),
    ]

    // MARK: How often the goal was met (2.15.4)

    private static func plural(_ period: ChartPeriod) -> String {
        switch period {
        case .day: "days"
        case .week: "weeks"
        case .month: "months"
        case .year: "years"
        }
    }

    /// `PERIOD_FREQ`: a period as a cadence names it.
    private static func frequency(_ period: ChartPeriod) -> String {
        switch period {
        case .day: "daily"
        case .week: "weekly"
        case .month: "monthly"
        case .year: "yearly"
        }
    }

    /// `ratePeriod(tracker)`: the period a tracker's goal is met in, or nil
    /// when "how often was it met" has no answer: a streak or a limit by its
    /// cadence, a reach narrowed to a period by that period, a latest reading
    /// or a range by the day. A running total or an all-time average is met
    /// once, and no goal has nothing to meet.
    public static func ratePeriod(_ tracker: TrackerRef?) -> ChartPeriod? {
        guard let tracker, let g = tracker.goal?.raw else { return nil }
        switch g["type"]?.stringValue {
        case "streak", "limit":
            switch g["cadence"]?.objectValue?["frequency"]?.stringValue {
            case "weekly": return .week
            case "monthly": return .month
            case "yearly": return .year
            default: return .day
            }
        case "range":
            return .day
        case "reach":
            if Units.isString(g["scope"], "current"), let period = g["period"]?.stringValue.flatMap(ChartPeriod.init(rawValue:)),
               period != .year { return period }
            // A list, a game and a form's rows add up, whatever the goal stores.
            let counts = tracker.substrate == .list || tracker.substrate == .game
                || (tracker.substrate == .dataset && (!jsTruthy(g["basis"]) || Units.isString(g["basis"], "count")))
            let latest = !jsTruthy(g["aggregation"]) || Units.isString(g["aggregation"], "latest")
            return !counts && latest ? .day : nil
        default:
            return nil
        }
    }

    /// `statOptions(tracker)`: the figures a chart offers; how often the goal
    /// was met only with one met per period, named for it.
    public static func statOptions(_ tracker: TrackerRef?) -> [ChartOption<ChartStat>] {
        let period = ratePeriod(tracker)
        return stats.compactMap { option in
            guard option.id == .rate else { return option }
            return period.map { ChartOption(id: .rate, label: "\(plural($0).prefix(1).uppercased())\(plural($0).dropFirst()) the goal was met") }
        }
    }

    /// `periodSpan(date, period)`: the first and last day, as keys, of the
    /// period a day is in. A date that isn't a day is a span of its own.
    private static func periodSpan(_ date: String, _ period: ChartPeriod, _ cal: JSCalendar) -> (start: String, end: String) {
        guard period != .day, let day = cal.parseLocal(day: date) else { return (date, date) }
        let p = cal.parts(of: day)
        switch period {
        case .day:
            return (date, date)
        case .week:
            let start = p.day - (p.weekday0 + 6) % 7
            return (cal.dayKey(cal.make(p.year, p.month0, start)), cal.dayKey(cal.make(p.year, p.month0, start + 6)))
        case .month:
            return (cal.dayKey(cal.make(p.year, p.month0, 1)), cal.dayKey(cal.make(p.year, p.month0 + 1, 0)))
        case .year:
            return (cal.dayKey(cal.make(p.year, 0, 1)), cal.dayKey(cal.make(p.year, 11, 31)))
        }
    }

    /// `goalRate(tracker, entries, now)`: how often the goal was met, over the
    /// periods with an entry; nil when `ratePeriod` is. The period still under
    /// way counts only once it is met. A streak is judged by its count per
    /// period, any other goal by the goal engine at the end of each period,
    /// given the entries up to then.
    ///
    /// The engine reads a period's own entries, or the latest reading before
    /// its end, so it is given only those: judging every day of a long log
    /// never reads the whole of it again.
    public static func goalRate(_ tracker: TrackerRef?, entries: [EntryRef], viewer: UnitsViewer, now: Date,
                                cal: JSCalendar) -> GoalRate? {
        guard let tracker, let period = ratePeriod(tracker), let g = tracker.goal?.raw else { return nil }
        let list = entries.compactMap { e in
            e.value["date"]?.stringValue.flatMap { $0.isEmpty ? nil : (date: $0, entry: e) }
        }.stableSorted { jsLocaleCompare($0.date, $1.date) < 0 }
        let today = cal.dayKey(now)

        if Units.isString(g["type"], "streak") {
            let metrics = Metrics(cal: cal), freq = frequency(period)
            let stored = jsNumber(g["cadence"]?.objectValue?["timesPerPeriod"]).rounded(.down)
            let times = stored >= 0x1p63 ? Int.max : stored >= 1 ? Int(stored) : 1
            // A number tracker counts what it logged, any other its entries a day.
            let days = list.map(\.entry)
            let series = tracker.substrate == .number ? days.map(\.dayValue) : Analytics.dailyItemCounts(days)
            let current = periodSpan(today, period, cal)
            let past = series.filter { Analytics.precedes($0.date ?? "", current.start) }
            let running = series.filter {
                !Analytics.precedes($0.date ?? "", current.start) && !Analytics.precedes(current.end, $0.date ?? "")
            }
            let nowMet = !running.isEmpty && metrics.successCount(running, period: freq, target: times) > 0 ? 1 : 0
            return GoalRate(met: metrics.successCount(past, period: freq, target: times) + nowMet,
                            of: metrics.loggedPeriodCount(past, period: freq) + nowMet, period: period)
        }

        // The days the goal's own series has a reading on: a form's column can
        // be blank on some. nil for every day (a missing amount reads as 0).
        var readable: Set<String>?
        if tracker.substrate == .dataset {
            let source = WidgetConfig(raw: ["basis": g["basis"] ?? .null, "fieldKey": g["key"] ?? .null])
            readable = Set(ChartModels.projectSeries(.dataset, list.map(\.entry), tracker: tracker, config: source,
                                                     viewer: viewer).entries.compactMap(\.date))
        }
        let engine = GoalEngine(cal: cal, viewer: viewer)
        var rate = GoalRate(met: 0, of: 0, period: period)
        var seen: Set<String> = []
        // `upto`: past the last entry of the span. `latest`: the first entry of
        // the latest day with a reading.
        var upto = 0, latest = 0
        for (i, item) in list.enumerated() {
            if i > 0, list[i - 1].date == item.date { continue }
            let span = periodSpan(item.date, period, cal)
            guard seen.insert(span.start).inserted else { continue }
            while upto < list.count, !Analytics.precedes(span.end, list[upto].date) {
                let day = list[upto].date
                if upto == 0 || list[upto - 1].date != day, readable?.contains(day) ?? true { latest = upto }
                upto += 1
            }
            let running = !Analytics.precedes(span.end, today)
            var at = now
            if !running, let end = cal.parseLocal(day: span.end, hour: 12) { at = end }
            // A period to come is judged as of now, over all there is.
            let from = running ? 0 : min(i, latest)
            let ok = engine.deriveGoalStatus(tracker, entries: list[from ..< max(from, upto)].map(\.entry), now: at).met == true
            if running, !ok { continue }
            rate.of += 1
            if ok { rate.met += 1 }
        }
        return rate
    }

    /// `rateFigure(tracker, entries, now)`: the rate as a tile's figure; `value`
    /// is "" with nothing to judge, and `sublabel` says why.
    public static func rateFigure(_ tracker: TrackerRef?, entries: [EntryRef], viewer: UnitsViewer, now: Date,
                                  cal: JSCalendar) -> StatFigure {
        guard let r = goalRate(tracker, entries: entries, viewer: viewer, now: now, cal: cal) else {
            let why = jsTruthy(tracker?.goal?.raw["type"])
                ? "\(nameOf(tracker))’s goal is met once, not each day or week." : "\(nameOf(tracker)) has no goal."
            return StatFigure(value: "", unit: "", sublabel: "\(why) Edit the chart to pick another figure.")
        }
        if r.of == 0 { return StatFigure(value: "", unit: "", sublabel: ChartModels.emptyText) }
        let word = r.of == 1 ? r.period.rawValue : plural(r.period)
        return StatFigure(value: jsNumberString(jsRound(100 * Double(r.met) / Double(r.of))), unit: "%",
                          sublabel: "\(r.met) of \(r.of) \(word) met")
    }

    /// `hasGoalLine(tracker, entries, now)`: does it have a target a chart can
    /// draw as a line?
    public static func hasGoalLine(_ tracker: TrackerRef?, entries: [EntryRef] = [], viewer: UnitsViewer, now: Date,
                                   cal: JSCalendar) -> Bool {
        let type = tracker?.goal?.raw["type"]
        guard Units.isString(type, "reach") || Units.isString(type, "limit") else { return false }
        let status = GoalEngine(cal: cal, viewer: viewer).deriveGoalStatus(tracker, entries: entries, now: now)
        return status.type != "none" && status.target != nil
    }

    // MARK: Drafts (2.15.5)

    /// `goal.type === 'reach' && goal.aggregation === 'sum'`.
    private static func addsUp(_ t: TrackerRef?) -> Bool {
        let g = t?.goal?.raw
        return Units.isString(g?["type"], "reach") && Units.isString(g?["aggregation"], "sum")
    }

    /// `defaultDraft(tracker)`: what fits a tracker best when a chart is first
    /// made for it.
    public static func defaultDraft(_ tracker: TrackerRef?) -> ChartDraft {
        var draft = ChartDraft(trackerUri: tracker?.uri ?? "", type: .bar)
        switch tracker?.substrate {
        case .number?:
            let input = tracker?.value["inputMethod"]
            if Units.isString(input, "rating") {
                (draft.type, draft.rangeDays) = (.line, 30)
            } else if Units.isString(input, "toggle") || Units.isString(input, "counter") {
                draft.type = .heatmap
            } else if addsUp(tracker) {
                draft.showGoal = true
            } else {
                (draft.type, draft.rangeDays, draft.aggregation) = (.line, 30, .mean)
            }
        case .list?:
            draft.type = .heatmap
        case .dataset?:
            if let total = tracker?.value["rollups"]?.arrayValue?.first?.objectValue { draft.source = "rollup:\(jsString(total["key"]))" }
        default:
            break
        }
        return draft
    }

    /// `draftFromWidget(widget, tracker)`: a stored chart back as a draft. A
    /// rate whose tracker no longer has a goal met per period is offered as the
    /// total.
    public static func draftFromWidget(_ widget: WidgetRef?, tracker: TrackerRef?) -> ChartDraft {
        let v = widget?.value ?? [:]
        let c = WidgetConfig(raw: v["config"]?.objectValue ?? [:])
        var draft = defaultDraft(tracker)
        if let uri = Analytics.truthyString(v["tracker"]) { draft.trackerUri = uri }
        if jsTruthy(v["type"]) { draft.type = storedType(v) ?? .line }
        draft.title = Analytics.truthyString(v["title"]) ?? ""
        draft.rangeDays = ChartModels.rangeDays(c)
        if let period = c.period { draft.period = period }
        if let aggregation = c.aggregation { draft.aggregation = aggregation }
        if let stat = c.stat { draft.stat = stat == .rate && ratePeriod(tracker) == nil ? .total : stat }
        draft.showGoal = jsTruthy(c.raw["showGoal"])
        draft.source = ChartModels.sourceOf(c)
        return draft
    }

    /// `draftFields(draft, tracker)`: the draft as a widget record's fields.
    /// `values` is what a new chart is made with; on an edit a blank title is
    /// removed. A goal line is kept only where there is a target.
    public static func draftFields(_ draft: ChartDraft, tracker: TrackerRef?, viewer: UnitsViewer, now: Date,
                                   cal: JSCalendar) -> RecordPatch {
        let config = ChartModels.widgetConfig(
            type: draft.type, rangeDays: draft.rangeDays, period: draft.period, aggregation: draft.aggregation,
            stat: draft.stat, showGoal: draft.showGoal && hasGoalLine(tracker, viewer: viewer, now: now, cal: cal),
            isDataset: tracker?.substrate == .dataset, source: draft.source)
        let title = JSText.trim(draft.title)
        let uri = tracker.flatMap { $0.uri.isEmpty ? nil : $0.uri } ?? draft.trackerUri
        return ["tracker": .set(.string(uri)), "type": .set(.string(draft.type.rawValue)),
                "title": title.isEmpty ? .remove : .set(.string(title)), "config": .set(.object(config))]
    }

    /// `sourceOptions(tracker)`: what a form's chart can read: "Rows", a
    /// column, a total.
    public static func sourceOptions(_ tracker: TrackerRef?) -> [ChartOption<String>] { ChartModels.datasetSources(tracker) }

    // MARK: A chart as a tile (2.15.6)

    /// `widget.value.type || 'line'`; nil for a type this version doesn't know.
    private static func storedType(_ v: JSONObject) -> ChartType? {
        jsTruthy(v["type"]) ? v["type"]?.stringValue.flatMap(ChartType.init(rawValue:)) : .line
    }

    /// `RANGE_WORD(n)`.
    private static func rangeWord(_ days: Int) -> String {
        switch days {
        case 0: "all time"
        case 365: "the last year"
        case 180: "the last 6 months"
        default: "the last \(days) days"
        }
    }

    /// `EACH[period]`.
    private static func each(_ period: ChartPeriod) -> String {
        switch period {
        case .day: "Each day"
        case .week: "Each week"
        case .month: "Each month"
        case .year: "Each year"
        }
    }

    /// `KIND_WORD[type]`.
    private static func kindWord(_ type: ChartType) -> String {
        switch type {
        case .line, .area: "Line, each day"
        case .heatmap: "Calendar"
        case .stat: "Figure"
        case .distribution: "Split"
        case .bar: "Bars"
        }
    }

    /// `widgetReadsPrivate(widget, tracker)`: does a chart's figure read a
    /// value a row keeps in its private part? Its source is a private column or
    /// a total over one, or it leads with how often a goal that reads one was
    /// met. A count of rows, and the goal's line, read none.
    public static func widgetReadsPrivate(_ widget: WidgetRef?, tracker: TrackerRef?) -> Bool {
        guard let widget, let tracker else { return false }
        let cfg = WidgetConfig(raw: widget.value["config"]?.objectValue ?? [:])
        if let key = cfg.raw["fieldKey"]?.stringValue, !key.isEmpty {
            if cfg.basis == .field, FieldPrivacy.fieldVisibility(tracker, .key(key)) == .private { return true }
            if cfg.basis == .rollup, FieldPrivacy.rollupVisibility(tracker, .key(key)).visibility == .private { return true }
        }
        return leadStat(tracker, type: storedType(widget.value), config: cfg) == .rate && FieldPrivacy.goalReadsPrivate(tracker)
    }

    /// `leadStat(tracker, type, cfg)`: the figure a chart leads with: its own
    /// for a figure, a streak for a streak goal, an average for a rating, the
    /// latest for a measure, else the total (a form's column or total always).
    public static func leadStat(_ tracker: TrackerRef?, type: ChartType?, config: WidgetConfig? = nil) -> ChartStat {
        if type == .stat { return config?.stat ?? .total }
        let substrate = tracker?.substrate
        let basis = config?.raw["basis"]
        if substrate == .dataset, jsTruthy(basis), !Units.isString(basis, "count") { return .total }
        if Units.isString(tracker?.goal?.raw["type"], "streak") { return .streak }
        let input = tracker?.value["inputMethod"]
        if substrate == .number, Units.isString(input, "rating") { return .average }
        if substrate == .number, Units.isString(input, "value") { return addsUp(tracker) ? .total : .current }
        return .total
    }

    /// `movingSeconds(tracker, cfg)`: seconds per charted unit when a chart
    /// reads a workout's moving time, else nil.
    private static func movingSeconds(_ tracker: TrackerRef, _ cfg: WidgetConfig) -> Double? {
        guard tracker.substrate == .dataset, cfg.basis == .field, let key = cfg.raw["fieldKey"]?.stringValue, !key.isEmpty,
              let field = Units.findByKey(tracker.value["fields"], key), Workout.isMovingField(tracker, field) else { return nil }
        return Double(Workout.movingUnitSeconds(field))
    }

    private static func clamp01(_ n: Double) -> Double { WorkoutRoute.jsMax(0, WorkoutRoute.jsMin(1, n)) }

    /// `lineGoalTop(goal, lo, hi)`: where a goal sits on a line drawn from `lo`
    /// to `hi` with 10% above and below it, in percent from the top.
    public static func lineGoalTop(_ goal: Double?, _ lo: Double, _ hi: Double) -> Double? {
        guard let goal, goal.isFinite else { return nil }
        if hi == lo { return 50 }
        return 10 + (1 - clamp01((goal - lo) / (hi - lo))) * 80
    }

    /// `barGoalTop(goal, top)`: where a goal sits on bars topped at `top`, in
    /// percent from the top.
    public static func barGoalTop(_ goal: Double?, _ top: Double) -> Double? {
        guard let goal, top > 0 else { return nil }
        return (1 - clamp01(goal / top)) * 100
    }

    /// `heatmapColumns(cells)`: calendar cells into week columns, each with its
    /// step against the busiest day.
    public static func heatmapColumns(_ cells: [CalendarCell]) -> HeatmapColumns {
        let top = Analytics.maxValue(cells.filter { !$0.future }.map(\.value))
        var cols: [[HeatmapCell]] = []
        for c in cells {
            if cols.isEmpty || c.weekday == 0 { cols.append([]) }
            let step: Int? = switch c.future ? nil : ChartModels.cellTint(c.value, top: top) {
            case .solid?: 4
            case .mark?: 3
            case .mid?: 2
            case .soft?: 1
            case nil: nil
            }
            cols[cols.count - 1].append(HeatmapCell(key: c.key, value: c.value, today: c.today, future: c.future, step: step))
        }
        return HeatmapColumns(cols: cols, top: top)
    }

    /// `widgetTile(widget, tracker, entries, now)`: one chart as a board tile.
    /// The words are in `viewer`'s units; the drawing's numbers are the record's.
    public static func widgetTile(_ widget: WidgetRef?, tracker: TrackerRef?, entries: [EntryRef] = [],
                                  viewer: UnitsViewer, now: Date, cal: JSCalendar, locale: Locale) -> WidgetTile {
        let v = widget?.value ?? [:]
        let type = storedType(v)
        let cfg = WidgetConfig(raw: v["config"]?.objectValue ?? [:])
        let m = ChartModels.widgetModel(widget, tracker: tracker, entries: entries, viewer: viewer, now: now, cal: cal,
                                        locale: locale)
        guard let tracker else {
            return WidgetTile(missing: true, heading: m.heading, kindWord: type.map(kindWord) ?? "",
                              note: "Its tracker was deleted. Edit the chart to pick another, or remove it.")
        }
        let isTime = tracker.substrate == .time
        let perSecond = movingSeconds(tracker, cfg)
        func unitOf(_ u: String) -> String { isTime || perSecond != nil ? "" : u }

        // The lead figure, over the chart's own range (a figure reads all time).
        let projected = ChartModels.projectSeries(tracker.substrate, entries, tracker: tracker, config: cfg, viewer: viewer)
        let fmt: ChartFormat = ChartFormat.measured(tracker, projected.measure, bare: true)
            ?? (isTime ? .secondsAsDuration : perSecond.map { .durationSeconds(perSecond: $0) } ?? .plain(scale: 0))
        let range = type == .stat || type == .distribution ? 0 : ChartModels.rangeDays(cfg)
        let points = Analytics(cal: cal, words: DateWords(locale: locale, cal: cal))
            .withinRange(projected.entries, rangeDays: range, now: now)
        let stat = leadStat(tracker, type: type, config: cfg)
        // How often the goal was met is the goal engine's, never a count of days.
        let head = stat == .rate
            ? rateFigure(tracker, entries: entries, viewer: viewer, now: now, cal: cal)
            : ChartModels.computeStat(stat, points, scale: projected.scale, unit: unitOf(projected.unit), tracker: tracker,
                                      format: stat == .average && fmt == .plain(scale: 0) ? .rounded(places: 1) : fmt,
                                      streakEntries: isTime ? Analytics.dailyItemCounts(entries) : projected.entries,
                                      viewer: viewer, now: now, cal: cal, locale: locale)
        let scope = rangeWord(range)
        var note = switch stat {
        case .streak, .rate: head.sublabel
        case .current: "latest"
        case .total: "total, \(scope)"
        case .average: "average, \(scope)"
        case .best: "best day, \(scope)"
        case .days: "days logged, \(scope)"
        }

        // A rate is a percentage on any tracker, a time one too.
        let unit = stat == .rate ? head.unit : unitOf(head.unit)
        // A figure in words; a measured one always with its reader's unit.
        let long = ChartFormat.measured(tracker, projected.measure, bare: false)
        func plain(_ n: Double) -> String { ChartFormat.plain(scale: 0).text(n, viewer: viewer, locale: locale) }
        func withUnit(_ n: Double) -> String {
            if let long { return long.text(n, viewer: viewer, locale: locale) }
            let text = fmt.text(n, viewer: viewer, locale: locale)
            return unit.isEmpty ? text : "\(text) \(unit)"
        }

        var chart: WidgetDrawing?, alt = "", meta = "", wide = false, deskWide = false
        switch m.body {
        case .days(let days, _, let goal)?:
            let values = days.map(\.value)
            let real = values.compactMap(\.self)
            var lo = real.isEmpty ? 0 : real.reduce(.infinity, WorkoutRoute.jsMin)
            var hi = real.isEmpty ? 1 : real.reduce(-.infinity, WorkoutRoute.jsMax)
            if tracker.substrate == .number, Units.isString(tracker.value["inputMethod"], "rating") {
                let rating = tracker.value["rating"]?.objectValue
                let least = jsNumber(rating?["min"]), most = jsNumber(rating?["max"])
                lo = least.isFinite ? least : 1
                hi = most.isFinite ? most : 5
            } else if stat == .total {
                lo = WorkoutRoute.jsMin(0, lo)
            }
            if let goal {
                lo = WorkoutRoute.jsMin(lo, goal)
                hi = WorkoutRoute.jsMax(hi, goal)
            }
            chart = .line(values: values, min: lo, max: hi, goalTop: lineGoalTop(goal, lo, hi))
            if let first = real.first, let last = real.last {
                alt = "Line of each day over \(scope): from \(withUnit(first)) to \(withUnit(last))"
                if let goal { alt += ", goal \(withUnit(goal))" }
            } else {
                alt = "Nothing logged yet"
            }
            meta = each(.day)
            wide = true
        case .bars(let bars, let period, let goal)?:
            let rows = ChartModels.capBars(bars, cap: 12).rows
            let values = rows.map { row in row.empty ? nil : row.value.flatMap { $0 > 0 ? $0 : nil } }
            let top = values.reduce(WorkoutRoute.jsMax(Analytics.numberOr0(goal), 1e-9)) { max($0, $1 ?? 0) }
            chart = .bars(values: values, max: top, goalTop: barGoalTop(goal, top), labels: rows.map(\.label))
            // A count of entries is a count, never a measured figure or a time.
            let counts = (long != nil || perSecond != nil) && cfg.aggregation == .count
            let reduced = aggregations.first { $0.id == (cfg.aggregation ?? .sum) }?.label.lowercased() ?? "total"
            let words = zip(rows, values).map { row, value in
                "\(row.label) \(value.map { counts ? plain($0) : withUnit($0) } ?? "nothing")"
            }
            meta = each(period ?? .week)
            alt = "\(meta), \(reduced): \(words.joined(separator: ", "))"
            if let goal { alt += ". Goal \(withUnit(goal))" }
            wide = true
        case .heatmap(let cells, _)?:
            let columns = heatmapColumns(cells)
            chart = .heatmap(columns)
            let past = cells.filter { !$0.future }
            let logged = past.count { ($0.value ?? 0) > 0 }
            alt = "Calendar of \(columns.weeks) weeks: \(logged) of \(past.count) days logged"
            // One a day at most says nothing "days logged" doesn't.
            if logged > 0, columns.top != 1 { alt += ", the most \(withUnit(columns.top)) in a day" }
            wide = true
            deskWide = columns.weeks > 14
        case .distribution(let rows, _, let format)?:
            chart = .split(rows.prefix(3).map { row in
                let size = Analytics.numberOr0(row.value)
                return HBarSegment(title: row.label.flatMap { $0.isEmpty ? nil : $0 } ?? "Other", value: size,
                                   display: format.text(size, viewer: viewer, locale: locale))
            })
            meta = isTime ? "Categories" : "Choices"
        case .empty?:
            note = ChartModels.emptyText
            meta = type == .bar ? each(cfg.period ?? .week) : type == .heatmap ? "" : each(.day)
        case .missing?, nil:
            break
        }
        let empty = points.isEmpty && type != .stat
        return WidgetTile(heading: m.heading, meta: meta,
                          kindWord: type == .bar ? "Bars, \(each(cfg.period ?? .week).lowercased())" : kindWord(type ?? .line),
                          value: empty ? "" : head.value, unit: empty ? "" : unit, note: note, chart: chart, alt: alt,
                          wide: wide, deskWide: deskWide)
    }
}
