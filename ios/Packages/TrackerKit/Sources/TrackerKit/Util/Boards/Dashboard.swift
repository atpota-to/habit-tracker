import Foundation

// utils/dashboard.js (05 §2.15): the custom boards on Trackers (D-4). The
// Board Select's choices and a board's name, a board's charts in their
// order and Arrange's moves, which trackers a chart can draw and on which
// board, the chart sheet's draft and the record it writes, how often a goal
// was met, and one chart as a board tile. The numbers come from
// `ChartModels` (charts.js), `Analytics`, `Metrics` and `GoalEngine`; this
// picks the words and the drawing.
//
// A board is a `dashboard` record (a title, an ordered `widgets` list of
// URIs); each chart a `dashboard.widget` record (`dashboard`, `tracker`,
// `type`, `title?`, `config`). Both live in the public repo, so a chart of a
// tracker in a space would publish it (the sameRepo rule): refused, with the
// reason.
//
// `Dashboard` is a namespace (00 §5): every function that reads a day or the
// clock takes `now` and `cal`, and every one that writes a figure `locale`
// (00 C-31). `draftFields` takes them too: the JS asks `hasGoalLine` with the
// real clock there.
//
// Where this reads a stored record more narrowly than the JS, as
// `ChartModels` does: a chart's `type`, `period`, `aggregation` or `stat`
// this app does not know reads as none (05 §3.4), so the draft takes the
// default (the JS keeps the unknown string and writes it back); `rangeDays`
// is a whole JSON number, else all time; a `date` that is no `YYYY-MM-DD`
// day key leaves its entry out of `goalRate`.

/// A choice of the Board Select, or of a dataset chart's source: `{ value,
/// label }`. The default board's value is `""`.
public struct BoardOption: Sendable, Hashable, Identifiable {
    public var value: String
    public var label: String

    public var id: String { value }

    public init(value: String, label: String) {
        self.value = value
        self.label = label
    }
}

/// What the delete sheet asks with: "Delete Garden?" and what goes with it.
public struct DeleteBoardWords: Sendable, Hashable {
    public var title: String
    public var text: String

    public init(title: String, text: String) {
        self.title = title
        self.text = text
    }
}

/// The chart sheet's draft (`defaultDraft`, `draftFromWidget`): what the
/// sheet edits before it is written as a widget's fields (`draftFields`).
/// `rangeDays` 0 is all time; `source` is a dataset chart's `count`,
/// `field:<key>` or `rollup:<key>`.
public struct ChartDraft: Sendable, Hashable {
    public var trackerUri: String
    public var type: ChartType
    public var title: String
    public var rangeDays: Int
    public var period: ChartPeriod
    public var aggregation: ChartAggregation
    public var stat: ChartStat
    public var showGoal: Bool
    public var source: String

    public init(trackerUri: String, type: ChartType, title: String = "", rangeDays: Int = 90, period: ChartPeriod = .week,
                aggregation: ChartAggregation = .sum, stat: ChartStat = .total, showGoal: Bool = false, source: String = "count") {
        self.trackerUri = trackerUri
        self.type = type
        self.title = title
        self.rangeDays = rangeDays
        self.period = period
        self.aggregation = aggregation
        self.stat = stat
        self.showGoal = showGoal
        self.source = source
    }
}

/// How often a goal was met (`goalRate`): `met` of the `of` periods
/// judged, each a `period`.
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

/// One day of a calendar chart (`heatmapColumns`). `step` is 1 to 4, the
/// day's value against the busiest day's, nil for nothing logged and for a
/// day to come.
public struct HeatmapCell: Sendable, Hashable {
    public var key: String
    public var value: Double?
    public var today: Bool
    public var future: Bool
    public var step: Int?

    public init(key: String, value: Double?, today: Bool, future: Bool, step: Int?) {
        self.key = key
        self.value = value
        self.today = today
        self.future = future
        self.step = step
    }
}

/// A calendar's cells as week columns, Monday first, and the busiest past
/// day's value (`top`).
public struct HeatmapColumns: Sendable, Hashable {
    public var cols: [[HeatmapCell]]
    public var top: Double

    public init(cols: [[HeatmapCell]], top: Double) {
        self.cols = cols
        self.top = top
    }
}

/// One part of a split (`HBar`): its label, its figure and the figure in
/// words. A tile of a time tracker draws one too (boardTiles.js).
public struct SplitSegment: Sendable, Hashable {
    public var label: String
    public var value: Double
    public var display: String

    public init(label: String, value: Double, display: String) {
        self.label = label
        self.value = value
        self.display = display
    }
}

/// What a chart tile draws. `goalTop` is where the goal line sits, as a
/// top offset in percent (`lineGoalTop`, `barGoalTop`).
public enum WidgetTileChart: Sendable, Hashable {
    /// A TrendLine of each day, gaps where nothing is drawn.
    case line(values: [Double?], min: Double, max: Double, goalTop: Double?)
    /// MiniBars of the last periods (at most 12), nil for an empty one.
    case bars(values: [Double?], max: Double, goalTop: Double?, labels: [String])
    /// A calendar of `weeks` week columns.
    case heatmap(cols: [[HeatmapCell]], weeks: Int)
    /// An HBar of the first three parts.
    case split(segments: [SplitSegment])

    /// The JS's `kind`: `line bars heatmap split`.
    public var kind: String {
        switch self {
        case .line: "line"
        case .bars: "bars"
        case .heatmap: "heatmap"
        case .split: "split"
        }
    }
}

/// One chart as a board tile (`widgetTile`).
///
/// `missing`: its tracker was deleted (the note says so). `meta` helps read
/// the picture ("Each week"; none on a calendar, whose note says how long);
/// `kindWord` names the chart where there is no picture (Arrange: "Bars,
/// each week", "Calendar", "Figure"). `value` and `unit` are the lead
/// figure, empty when nothing is logged in its range; `note` what the
/// figure is ("total, the last 90 days", "latest", a streak's or a rate's
/// line). `chart` is nil for a figure and for nothing logged. `alt` is the
/// picture's text. `wide` takes a phone's whole width, `deskWide` two
/// desktop columns (a calendar of more than 14 weeks).
public struct WidgetTile: Sendable, Hashable {
    public var missing: Bool
    public var heading: String
    public var meta: String
    public var kindWord: String
    public var value: String
    public var unit: String
    public var note: String
    public var chart: WidgetTileChart?
    public var alt: String
    public var wide: Bool
    public var deskWide: Bool

    public init(missing: Bool, heading: String, meta: String, kindWord: String, value: String, unit: String, note: String,
                chart: WidgetTileChart?, alt: String, wide: Bool, deskWide: Bool) {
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
    // MARK: Constants

    /// DEFAULT_BOARD: the Board Select's value for every tracker, as built.
    public static let defaultBoard = ""
    /// DEFAULT_BOARD_NAME.
    public static let defaultBoardName = "Your trackers"
    /// BOARD_NAME_MAX: the lexicon's limit for a board's title.
    public static let boardNameMax = 200
    /// CHART_TITLE_MAX: the lexicon's limit for a chart's own title.
    public static let chartTitleMax = 200
    /// BOARD_MAX_CHARTS: a board's `widgets` hold at most 100.
    public static let boardMaxCharts = 100

    /// RANGES: the chart sheet's ranges, in days (0 is all time).
    public static let ranges: [ChartChoice<Int>] = [
        ChartChoice(id: 30, label: "30 days"), ChartChoice(id: 90, label: "90 days"), ChartChoice(id: 180, label: "6 months"),
        ChartChoice(id: 365, label: "1 year"), ChartChoice(id: 0, label: "All time"),
    ]
    /// PERIODS.
    public static let periods: [ChartChoice<ChartPeriod>] = [
        ChartChoice(id: .day, label: "Day"), ChartChoice(id: .week, label: "Week"),
        ChartChoice(id: .month, label: "Month"), ChartChoice(id: .year, label: "Year"),
    ]
    /// AGGREGATIONS: how a bar reduces its period.
    public static let aggregations: [ChartChoice<ChartAggregation>] = [
        ChartChoice(id: .sum, label: "Total"), ChartChoice(id: .mean, label: "Average"), ChartChoice(id: .max, label: "Highest"),
        ChartChoice(id: .min, label: "Lowest"), ChartChoice(id: .last, label: "Latest"), ChartChoice(id: .count, label: "Days logged"),
    ]
    /// STATS: the figures a figure chart can show.
    public static let stats: [ChartChoice<ChartStat>] = [
        ChartChoice(id: .total, label: "Total"), ChartChoice(id: .average, label: "Average"), ChartChoice(id: .current, label: "Latest"),
        ChartChoice(id: .streak, label: "Streak"), ChartChoice(id: .best, label: "Best day"), ChartChoice(id: .days, label: "Days logged"),
        ChartChoice(id: .rate, label: "Days the goal was met"),
    ]

    static let deletedNote = "Its tracker was deleted. Edit the chart to pick another, or remove it."
    static let nothingLogged = "Nothing logged yet."

    // MARK: Boards

    /// liveBoards: the boards to offer: not archived, oldest first (the order
    /// they were made), then by record key.
    public static func liveBoards(_ dashboards: [DashboardRef]?) -> [DashboardRef] {
        (dashboards ?? []).filter { !jsTruthy($0.value["archivedAt"]) }.stableSorted { a, b in
            let byCreated = jsLocaleCompare(created(a), created(b))
            return byCreated != 0 ? byCreated < 0 : jsLocaleCompare(a.rkey, b.rkey) < 0
        }
    }

    /// boardName: a board's name, never blank ("Untitled board").
    public static func boardName(_ dashboard: DashboardRef?) -> String {
        let title = JSText.trim(jsTruthyText(dashboard?.value["title"]) ?? "")
        return title.isEmpty ? "Untitled board" : title
    }

    /// boardOptions: the Board Select's choices: "Your trackers" (`""`), then
    /// each live board by its URI.
    public static func boardOptions(_ dashboards: [DashboardRef]?) -> [BoardOption] {
        [BoardOption(value: defaultBoard, label: defaultBoardName)]
            + liveBoards(dashboards).map { BoardOption(value: $0.uri, label: boardName($0)) }
    }

    /// boardForKey: the live board a `?board=` names, by record key or URI;
    /// nil for none (the default board), an archived board or one that is
    /// gone.
    public static func boardForKey(_ dashboards: [DashboardRef]?, _ key: String?) -> DashboardRef? {
        guard let key, !key.isEmpty else { return nil }
        return liveBoards(dashboards).first { JSText.utf8Equal($0.rkey, key) || JSText.utf8Equal($0.uri, key) }
    }

    /// boardNameError: what is wrong with a board's name, or `""`: blank,
    /// over 200 characters (code points), the default board's name, or the
    /// name of another live board in any case (two boards of one name could
    /// not be told apart in the Select). `selfUri` is the board being
    /// renamed.
    public static func boardNameError(_ name: String?, _ dashboards: [DashboardRef]?, selfUri: String? = nil) -> String {
        let n = JSText.trim(name ?? "")
        if n.isEmpty { return "Give the board a name." }
        if n.unicodeScalars.count > boardNameMax { return "Keep it to \(boardNameMax) characters." }
        let lowered = JSText.lowercased(n)
        if JSText.utf8Equal(lowered, JSText.lowercased(defaultBoardName)) {
            return "\u{201C}\(defaultBoardName)\u{201D} is the board every tracker is on. Pick another name."
        }
        let taken = liveBoards(dashboards).contains { board in
            !(selfUri.map { JSText.utf8Equal(board.uri, $0) } ?? false) && JSText.utf8Equal(JSText.lowercased(boardName(board)), lowered)
        }
        return taken ? "You have a board called \u{201C}\(n)\u{201D} already." : ""
    }

    /// boardCharts: a board's charts in its order: those its `widgets` list
    /// names, then any that names the board but is missing from the list
    /// (written by another device mid-sync), oldest first. A chart the list
    /// names that no longer exists is dropped; one listed twice is drawn
    /// twice, as in the JS.
    public static func boardCharts(_ dashboard: DashboardRef?, _ widgets: [WidgetRef]?) -> [WidgetRef] {
        guard let dashboard else { return [] }
        let listedUris = (dashboard.value["widgets"]?.arrayValue ?? []).compactMap(\.stringValue)
        let listedSet = Set(listedUris.map(OrderedJSON.ExactKey.init))
        let mine = (widgets ?? []).filter { w in
            (w.value["dashboard"]?.stringValue.map { JSText.utf8Equal($0, dashboard.uri) } ?? false)
                || listedSet.contains(OrderedJSON.ExactKey(w.uri))
        }
        var byUri = JSStringMap<WidgetRef>()
        for w in mine { byUri.set(w.uri, w) }
        let listed = listedUris.compactMap { byUri[$0] }
        let seen = Set(listed.map { OrderedJSON.ExactKey($0.uri) })
        let rest = mine.filter { !seen.contains(OrderedJSON.ExactKey($0.uri)) }.stableSorted { jsLocaleCompare(created($0), created($1)) < 0 }
        return listed + rest
    }

    /// deleteBoardWords: what the delete sheet asks: "Delete Garden?", and
    /// that its charts go with it while the trackers stay.
    public static func deleteBoardWords(_ dashboard: DashboardRef?, count: Int) -> DeleteBoardWords {
        let charts = count == 0 ? "It has no charts." : count == 1 ? "Its chart goes with it." : "Its \(count) charts go with it."
        return DeleteBoardWords(title: "Delete \(boardName(dashboard))?",
                                text: "\(charts) Your trackers and everything you have logged stay as they are.")
    }

    /// moveChart: the order with `uri` moved one step (`dir` below 0 up, else
    /// down). At an end, or for a chart not in it, the same order.
    public static func moveChart(_ order: [String], uri: String, dir: Int) -> [String] {
        var list = order
        guard let i = list.firstIndex(where: { JSText.utf8Equal($0, uri) }) else { return list }
        let j = i + (dir < 0 ? -1 : 1)
        guard j >= 0, j < list.count else { return list }
        list.swapAt(i, j)
        return list
    }

    /// phoneSpans: a phone's widths for a board's charts, in order, from
    /// whether each takes the whole width (a line, bars, a calendar): those
    /// span 2. Figures pair up, and one left alone between wide charts (or
    /// at the end) takes the whole row rather than half of it beside a gap.
    public static func phoneSpans(_ wides: [Bool]) -> [Int] {
        var out = wides.map { $0 ? 2 : 1 }
        var run: [Int] = []
        func close() {
            if run.count % 2 == 1, let last = run.last { out[last] = 2 }
            run = []
        }
        for (i, span) in out.enumerated() {
            if span == 1 { run.append(i) } else { close() }
        }
        close()
        return out
    }

    /// placeChart: the order with `uri` put back at `index` (Undo after
    /// Remove re-creates it at the end), `index` held to the list.
    public static func placeChart(_ order: [String], uri: String, index: Int) -> [String] {
        var list = order.filter { !JSText.utf8Equal($0, uri) }
        list.insert(uri, at: max(0, min(list.count, index)))
        return list
    }

    // MARK: Which trackers, on which board

    /// chartPickList: the trackers the chart sheet lists: live ones of a
    /// chartable kind, by name. A tracker in a space is listed, so the
    /// sheet can say why it cannot go on this board.
    public static func chartPickList(_ trackers: [TrackerRef]?) -> [TrackerRef] {
        (trackers ?? []).filter { !$0.tracker.isArchived && chartable($0) }.stableSorted { jsLocaleCompare(nameOf($0), nameOf($1)) < 0 }
    }

    /// archivedChartable: how many archived trackers could be charted once
    /// unarchived (the sheet's words when it can chart none).
    public static func archivedChartable(_ trackers: [TrackerRef]?) -> Int {
        (trackers ?? []).count { $0.tracker.isArchived && chartable($0) }
    }

    /// chartRefusal: why `tracker` cannot be charted on `dashboard`, or `""`
    /// when it can. A chart names its tracker, so a tracker in a space could
    /// only go on a board in that same space, and boards live in the public
    /// repo today; the words say what is true now. Only the records'
    /// `space` is looked at, as in the JS.
    public static func chartRefusal(_ tracker: TrackerRef?, dashboard: DashboardRef?) -> String {
        guard let tracker else { return "Pick a tracker to chart." }
        let name = nameOf(tracker)
        if tracker.tracker.isArchived { return "\(name) is archived. Unarchive it to chart it." }
        if tracker.substrate == .project { return "\(name) is a project. Its steps show on its page, not in a chart." }
        if !chartable(tracker) { return "\(name) can't be charted yet." }
        if !SpaceURI.sameRepo(dashboard?.space, tracker.space) {
            return "\(name) is in a private space. Charts of private trackers can\u{2019}t go on a board yet."
        }
        return ""
    }

    // MARK: The chart sheet's choices

    /// chartKinds: what a chart draws, in plain words. Area is offered only
    /// to a chart that already is one.
    public static func chartKinds(_ current: ChartType? = nil) -> [ChartChoice<ChartType>] {
        var out = [
            ChartChoice(id: ChartType.line, label: "Line"), ChartChoice(id: .bar, label: "Bars"),
            ChartChoice(id: .heatmap, label: "Calendar"), ChartChoice(id: .stat, label: "Figure"),
        ]
        if current == .area { out.insert(ChartChoice(id: .area, label: "Area"), at: 1) }
        return out
    }

    /// sourceOptions: a dataset's chart sources ("Rows", a field, a
    /// rollup) as choices.
    public static func sourceOptions(_ tracker: TrackerRef?) -> [BoardOption] {
        ChartModels.datasetSources(tracker).map { BoardOption(value: $0.id, label: $0.label) }
    }

    // MARK: How often the goal was met

    /// ratePeriod: the period a tracker's goal is met in, or nil when "how
    /// often was it met" has no answer. A streak or a limit by its cadence;
    /// a reach narrowed to a period ("20 km a week") by that period; a
    /// latest reading ("8 glasses") or a range by the day. A running total
    /// or an all-time average is met once, not every period, and a tracker
    /// with no goal has nothing to meet.
    ///
    /// The goal is read as the record holds it. A cadence `frequency` this
    /// app does not know is the day (the JS's own fallback; one that names
    /// a member of `Object.prototype` is the day here too).
    public static func ratePeriod(_ tracker: TrackerRef?) -> ChartPeriod? {
        guard let tracker, let g = goalOf(tracker), let type = g["type"], !type.isNull else { return nil }
        if type == .string("streak") || type == .string("limit") {
            let frequency = jsTruthyText(g["cadence"]?.objectValue?["frequency"]) ?? "daily"
            return freqPeriod(frequency) ?? .day
        }
        if type == .string("range") { return .day }
        if type == .string("reach") {
            if g["scope"] == .string("current"), let period = g["period"]?.stringValue, ["day", "week", "month"].contains(period) {
                return ChartPeriod(rawValue: period)
            }
            // A count (a list, a game, a dataset's rows) always adds up, whatever the goal stores.
            let substrate = tracker.substrate
            let counts = substrate == .list || substrate == .game
                || (substrate == .dataset && JSText.utf8Equal(jsTruthyText(g["basis"]) ?? "count", "count"))
            let latest = counts ? false : (jsTruthy(g["aggregation"]) ? g["aggregation"] == .string("latest") : true)
            return latest ? .day : nil
        }
        return nil
    }

    /// statOptions: the figures a chart of `tracker` offers. "Days the goal
    /// was met" only with a goal met per period, named for that period
    /// ("Weeks the goal was met").
    public static func statOptions(_ tracker: TrackerRef?) -> [ChartChoice<ChartStat>] {
        let period = ratePeriod(tracker)
        return stats.compactMap { option in
            guard option.id == .rate else { return option }
            guard let period else { return nil }
            return ChartChoice(id: .rate, label: "\(capitalized(periodPlural(period))) the goal was met")
        }
    }

    /// goalRate: how often the goal was met, over the periods with an
    /// entry; nil when `ratePeriod` is. The period still under way counts
    /// only once it is met (it cannot be missed yet). A streak is judged by
    /// its per-period count (`Metrics.successCount`, over what a number
    /// tracker logged or any other's entries a day); every other goal by
    /// `GoalEngine.deriveGoalStatus` at the end of each period (local noon
    /// of its last day, or `now` for the one under way), given only the
    /// entries up to then.
    public static func goalRate(_ tracker: TrackerRef?, _ entries: [EntryRef]?, now: Date, cal: JSCalendar) -> GoalRate? {
        guard let tracker, let period = ratePeriod(tracker), let g = goalOf(tracker) else { return nil }
        let list = (entries ?? []).filter { e in
            e.value["date"]?.stringValue.map { cal.parseLocal(day: $0) != nil } ?? false
        }.stableSorted { jsLocaleCompare(date(of: $0), date(of: $1)) < 0 }
        let today = cal.dayKey(now)

        if g["type"] == .string("streak") {
            let frequency = periodFreq(period)
            let times = Metrics.habitTarget(tracker)
            let series = tracker.substrate == .number ? list.map(\.dayValue) : Analytics.dailyItemCounts(list)
            guard let current = periodSpan(today, period, cal: cal) else { return nil }
            let past = series.filter { ($0.date ?? "").utf16.lexicographicallyPrecedes(current.start.utf16) }
            let running = series.filter { jsTextAtLeast($0.date ?? "", current.start) && !jsTextAfter($0.date ?? "", current.end) }
            let metrics = Metrics(cal: cal)
            let nowMet = !running.isEmpty && metrics.successCount(running, period: frequency, target: times) > 0
            return GoalRate(met: metrics.successCount(past, period: frequency, target: times) + (nowMet ? 1 : 0),
                            of: metrics.loggedPeriodCount(past, period: frequency) + (nowMet ? 1 : 0), period: period)
        }

        // Every period with an entry, judged with the entries up to its end.
        var spans: [(start: String, end: String)] = []
        var seen = Set<OrderedJSON.ExactKey>()
        for e in list {
            guard let span = periodSpan(date(of: e), period, cal: cal) else { continue }
            if seen.insert(OrderedJSON.ExactKey(span.start)).inserted { spans.append(span) }
        }
        let engine = GoalEngine(cal: cal)
        var met = 0
        var of = 0
        var upto = 0
        for span in spans {
            while upto < list.count, !jsTextAfter(date(of: list[upto]), span.end) { upto += 1 }
            let running = jsTextAtLeast(span.end, today)
            let at = running ? now : localNoon(span.end, cal: cal)
            guard let at else { continue }
            let ok = engine.deriveGoalStatus(tracker, entries: Array(list[0..<upto]), now: at).met == true
            if running, !ok { continue }
            of += 1
            if ok { met += 1 }
        }
        return GoalRate(met: met, of: of, period: period)
    }

    /// rateFigure: the rate as a tile's figure: "50" "%" "2 of 4 days met".
    /// With no rate, no value and a line that says why; with nothing judged
    /// yet, "Nothing logged yet."
    public static func rateFigure(_ tracker: TrackerRef?, _ entries: [EntryRef]?, now: Date, cal: JSCalendar) -> StatFigure {
        guard let r = goalRate(tracker, entries, now: now, cal: cal) else {
            let name = nameOf(tracker)
            let why = jsTruthy(tracker.flatMap(goalOf)?["type"])
                ? "\(name)\u{2019}s goal is met once, not each day or week." : "\(name) has no goal."
            return StatFigure(value: "", unit: "", sublabel: "\(why) Edit the chart to pick another figure.")
        }
        if r.of == 0 { return StatFigure(value: "", unit: "", sublabel: nothingLogged) }
        let word = r.of == 1 ? r.period.rawValue : periodPlural(r.period)
        return StatFigure(value: jsNumberString(jsRound(100 * Double(r.met) / Double(r.of))), unit: "%",
                          sublabel: "\(r.met) of \(r.of) \(word) met")
    }

    /// hasGoalLine: does the tracker have a goal a chart can draw as a line,
    /// a target to reach or keep under?
    public static func hasGoalLine(_ tracker: TrackerRef?, _ entries: [EntryRef]? = [], now: Date, cal: JSCalendar) -> Bool {
        guard let tracker, let g = goalOf(tracker), g["type"] == .string("reach") || g["type"] == .string("limit") else { return false }
        let status = GoalEngine(cal: cal).deriveGoalStatus(tracker, entries: entries ?? [], now: now)
        return status.type != "none" && status.target != nil
    }

    // MARK: Drafts

    /// defaultDraft: what fits a tracker best when a chart is first made for
    /// it. A rating: a line of 30 days; a yes or a count: a calendar; a sum
    /// toward a target: bars with the goal; another number: a line of 30
    /// days' averages; time: bars; a list: a calendar; a dataset: bars of
    /// its first rollup, else of its rows. No tracker: bars.
    public static func defaultDraft(_ tracker: TrackerRef?) -> ChartDraft {
        let base = ChartDraft(trackerUri: tracker?.uri ?? "", type: .bar)
        guard let tracker else { return base }
        var draft = base
        switch tracker.substrate {
        case .number?:
            let input = tracker.value["inputMethod"]
            let g = goalOf(tracker)
            if input == .string("rating") {
                draft.type = .line
                draft.rangeDays = 30
            } else if input == .string("toggle") || input == .string("counter") {
                draft.type = .heatmap
            } else if g?["type"] == .string("reach") && g?["aggregation"] == .string("sum") {
                draft.type = .bar
                draft.showGoal = true
            } else {
                draft.type = .line
                draft.rangeDays = 30
                draft.aggregation = .mean
            }
        case .list?:
            draft.type = .heatmap
        case .dataset?:
            // `(rollups || [])[0]`: the first, when it is anything at all (a
            // `rollups` that is no list has none here).
            let first = tracker.value["rollups"]?.arrayValue?.first
            draft.source = jsTruthy(first) ? "rollup:\(jsString(first?.objectValue?["key"]))" : "count"
        default:
            break
        }
        return draft
    }

    /// draftFromWidget: a stored chart back as the sheet's draft. A rate
    /// whose tracker no longer has a goal met per period is offered as the
    /// total.
    public static func draftFromWidget(_ widget: WidgetRef?, tracker: TrackerRef?) -> ChartDraft {
        let v = widget?.value ?? [:]
        let c = v["config"]?.objectValue ?? [:]
        let config = WidgetConfig(raw: c)
        let d = defaultDraft(tracker)
        let stat = config.stat
        return ChartDraft(
            trackerUri: jsTruthyText(v["tracker"]) ?? d.trackerUri,
            type: DashboardWidgetValue(raw: v).type ?? d.type,
            title: jsTruthyText(v["title"]) ?? "",
            rangeDays: ChartModels.wholeDays(c["rangeDays"]),
            period: config.period ?? d.period,
            aggregation: config.aggregation ?? d.aggregation,
            stat: stat == .rate && ratePeriod(tracker) == nil ? .total : stat ?? d.stat,
            showGoal: jsTruthy(c["showGoal"]),
            source: ChartModels.sourceOf(config))
    }

    /// draftFields: the draft as a widget record's fields, for
    /// `createWidget(dashboardUri:fields:)` and `updateWidget`: `tracker`,
    /// `type`, `title` (left out when blank) and `config` (only the keys the
    /// type reads, `widgetConfig`). The goal line is kept only for a tracker
    /// with a target (`hasGoalLine`, asked at `now` with no entries).
    public static func draftFields(_ draft: ChartDraft, tracker: TrackerRef?, now: Date, cal: JSCalendar) -> JSONObject {
        let config = ChartModels.widgetConfig(
            type: draft.type, rangeDays: draft.rangeDays, period: draft.period, aggregation: draft.aggregation, stat: draft.stat,
            showGoal: draft.showGoal && hasGoalLine(tracker, [], now: now, cal: cal),
            isDataset: tracker?.substrate == .dataset, source: draft.source)
        var fields: JSONObject = [
            "tracker": .string(tracker.flatMap { $0.uri.isEmpty ? nil : $0.uri } ?? draft.trackerUri),
            "type": .string(draft.type.rawValue),
            "config": .object(config.raw),
        ]
        let title = JSText.trim(draft.title)
        if !title.isEmpty { fields["title"] = .string(title) }
        return fields
    }

    // MARK: A chart as a tile

    /// leadStat: the figure a chart leads with. A figure chart its own stat
    /// (a total when it has none); a dataset chart of a field or a rollup
    /// its total, whatever the goal counts; a streak goal its streak; a
    /// rating its average; a measure its latest, or its total for a sum
    /// toward a target; anything else its total. A stored stat this app
    /// does not know is a total, which is what the JS's figure and note make
    /// of it.
    public static func leadStat(_ tracker: TrackerRef?, type: ChartType?, config: WidgetConfig?) -> ChartStat {
        if type == .stat { return config?.stat ?? .total }
        let substrate = tracker?.substrate
        let input = tracker?.value["inputMethod"]
        if substrate == .dataset, !JSText.utf8Equal(jsTruthyText(config?.raw["basis"]) ?? "count", "count") { return .total }
        let g = tracker.flatMap(goalOf)
        if g?["type"] == .string("streak") { return .streak }
        if substrate == .number, input == .string("rating") { return .average }
        if substrate == .number, input == .string("value") {
            return g?["type"] == .string("reach") && g?["aggregation"] == .string("sum") ? .total : .current
        }
        return .total
    }

    /// lineGoalTop: where a goal sits on a TrendLine drawn from `lo` to
    /// `hi`, as a top offset in percent. TrendLine draws its points 10% in
    /// from the top and the bottom; a flat line puts it in the middle.
    public static func lineGoalTop(_ goal: Double?, lo: Double, hi: Double) -> Double? {
        guard let goal, goal.isFinite else { return nil }
        if hi == lo { return 50 }
        return 10 + (1 - clamp01((goal - lo) / (hi - lo))) * 80
    }

    /// barGoalTop: where a goal sits on MiniBars topped at `top`, as a top
    /// offset in percent. nil with no goal, or with no bars to measure
    /// against.
    public static func barGoalTop(_ goal: Double?, top: Double) -> Double? {
        guard let goal, top > 0 else { return nil }
        return (1 - clamp01(goal / top)) * 100
    }

    /// heatmapColumns: calendar cells into week columns (a column starts at
    /// each Monday), each cell with its step: the quarter of the busiest
    /// past day's value it reaches (`ChartModels.cellTint`), 4 the busiest,
    /// nil for nothing logged and for a day to come.
    public static func heatmapColumns(_ cells: [CalendarCell]) -> HeatmapColumns {
        let top = Analytics.maxValue(cells.filter { !$0.future }.map(\.value))
        var cols: [[HeatmapCell]] = []
        for cell in cells {
            if cols.isEmpty || cell.weekday == 0 { cols.append([]) }
            let role = cell.future ? nil : ChartModels.cellTint(cell.value, top: top)
            cols[cols.count - 1].append(HeatmapCell(key: cell.key, value: cell.value, today: cell.today, future: cell.future,
                                                    step: role.map(heatStep)))
        }
        return HeatmapColumns(cols: cols, top: top)
    }

    /// widgetTile: one chart as a board tile, over its tracker's raw
    /// entries, as of `now`. A nil `tracker` is one that is gone.
    ///
    /// The lead figure (`leadStat`) is over the chart's own range; a figure
    /// chart reads all time. An average reads to one decimal ("3.3"), a
    /// time tracker's figures as durations with no unit, a rate as a
    /// percentage on any tracker.
    public static func widgetTile(_ widget: WidgetRef?, tracker: TrackerRef?, entries: [EntryRef] = [], now: Date, cal: JSCalendar,
                                  locale: Locale) -> WidgetTile {
        let m = ChartModels.widgetModel(widget, tracker: tracker, entries: entries, now: now, cal: cal, locale: locale)
        // `widget.value.type || 'line'`: a type this app does not know is none of these.
        let type = ChartType(rawValue: jsTruthyText(widget?.value["type"]) ?? "line")
        let cfg = widget?.value["config"]?.objectValue ?? [:]
        let config = WidgetConfig(raw: cfg)
        guard let tracker, !m.missing else {
            return WidgetTile(missing: true, heading: m.heading, meta: "", kindWord: type.map(kindWord) ?? "", value: "", unit: "",
                              note: deletedNote, chart: nil, alt: "", wide: false, deskWide: false)
        }
        let analytics = Analytics(cal: cal, locale: locale)
        let substrate = tracker.substrate
        let isTime = substrate == .time
        let fmt: (Double) -> String = isTime ? { DurationText.formatDurationPadded($0) } : { JSFormat.formatNum($0, locale: locale) }
        func unitOf(_ unit: String) -> String { isTime ? "" : unit }

        let projected = ChartModels.projectSeries(substrate, entries, tracker: tracker, config: config)
        let range = type == .stat || type == .distribution ? 0 : ChartModels.wholeDays(cfg["rangeDays"])
        let pts = analytics.withinRange(projected.entries, rangeDays: range, now: now)
        let streakEntries = isTime ? Analytics.dailyItemCounts(entries) : projected.entries
        let stat = leadStat(tracker, type: type, config: config)
        let statFmt: (Double) -> String = stat == .average && !isTime ? { JSFormat.formatNum(jsRound($0 * 10) / 10, locale: locale) } : fmt
        let head = stat == .rate
            ? rateFigure(tracker, entries, now: now, cal: cal)
            : ChartModels.computeStat(stat, pts, scale: projected.scale, unit: unitOf(projected.unit), tracker: tracker,
                                      fmt: statFmt, streakEntries: streakEntries, now: now, cal: cal, locale: locale)
        let scope = rangeWord(range)
        var note: String = switch stat {
        case .streak, .rate: head.sublabel
        case .current: "latest"
        default: "\(statNote(stat)), \(scope)"
        }

        // A rate is a percentage on any tracker, a time one too.
        let unit = stat == .rate ? head.unit : unitOf(head.unit)
        func withUnit(_ v: Double) -> String { fmt(v) + (unit.isEmpty ? "" : " \(unit)") }
        var chart: WidgetTileChart?
        var alt = ""
        var meta = ""
        var wide = false
        var deskWide = false
        if type == .stat {
            meta = ""
        } else {
            switch m.body {
            case .days(let points, _, let goal)?:
                let values = points.map(\.value)
                let real = values.compactMap { $0 }
                var lo = real.isEmpty ? 0 : jsMin(real)
                var hi = real.isEmpty ? 1 : jsMax(real)
                if substrate == .number, tracker.value["inputMethod"] == .string("rating") {
                    let rating = tracker.value["rating"]?.objectValue
                    let min = jsNumber(rating?["min"])
                    let max = jsNumber(rating?["max"])
                    lo = min.isFinite ? min : 1
                    hi = max.isFinite ? max : 5
                } else if stat == .total {
                    lo = jsMin([0, lo])
                }
                if let goal {
                    lo = jsMin([lo, goal])
                    hi = jsMax([hi, goal])
                }
                chart = .line(values: values, min: lo, max: hi, goalTop: goal.flatMap { lineGoalTop($0, lo: lo, hi: hi) })
                if let first = real.first, let last = real.last {
                    alt = "Line of each day over \(scope): from \(withUnit(first)) to \(withUnit(last))"
                        + (goal.map { ", goal \(withUnit($0))" } ?? "")
                } else {
                    alt = "Nothing logged yet"
                }
                meta = "Each day"
                wide = true
            case .bars(let bars, let period, let goal)?:
                let rows = ChartModels.capBars(bars, cap: 12).rows
                let values: [Double?] = rows.map { row in
                    guard !row.empty, let value = row.value, value > 0 else { return nil }
                    return value
                }
                let top = jsMax([goal.map { jsOr0($0) } ?? 0] + values.map { $0 ?? 0 } + [1e-9])
                chart = .bars(values: values, max: top, goalTop: goal.flatMap { barGoalTop($0, top: top) }, labels: rows.map(\.label))
                let each = period.map(eachWord) ?? "Each week"
                // `AGGREGATIONS.find(...)?.label.toLowerCase() || 'total'`: one this app does not know reads "total".
                let reduced = ChartAggregation(rawValue: jsTruthyText(cfg["aggregation"]) ?? "sum")
                    .flatMap { aggregation in aggregations.first { $0.id == aggregation } }?.label.lowercased() ?? "total"
                alt = "\(each), \(reduced): "
                    + zip(rows, values).map { row, value in "\(row.label) \(value.map(withUnit) ?? "nothing")" }.joined(separator: ", ")
                    + (goal.map { ". Goal \(withUnit($0))" } ?? "")
                meta = each
                wide = true
            case .heatmap(let cells, _)?:
                let columns = heatmapColumns(cells)
                chart = .heatmap(cols: columns.cols, weeks: columns.cols.count)
                let past = cells.filter { !$0.future }
                let logged = past.count { ($0.value ?? 0) > 0 }
                // Not "the most 1 entries in a day": one a day at most says nothing "days logged" doesn't.
                alt = "Calendar of \(columns.cols.count) weeks: \(logged) of \(past.count) days logged"
                    + (logged != 0 && columns.top != 1 ? ", the most \(withUnit(columns.top)) in a day" : "")
                meta = ""
                wide = true
                deskWide = columns.cols.count > 14
            case .distribution(let split)?:
                chart = .split(segments: segments(split, locale: locale))
                alt = ""
                meta = isTime ? "Categories" : "Choices"
            case .empty?:
                note = nothingLogged
                // `EACH[cfg.period || 'week']`: a period this app does not know has no words (the JS's are undefined).
                meta = type == .bar ? (ChartPeriod(rawValue: jsTruthyText(cfg["period"]) ?? "week").map(eachWord) ?? "")
                    : type == .heatmap ? "" : "Each day"
            case .missing?, nil:
                break
            }
        }
        let empty = pts.isEmpty && type != .stat
        let kind = type == .bar
            ? "Bars, \((ChartPeriod(rawValue: jsTruthyText(cfg["period"]) ?? "week").map(eachWord) ?? "Each week").lowercased())"
            : type.map(kindWord) ?? "Line, each day"
        return WidgetTile(missing: false, heading: m.heading, meta: meta, kindWord: kind, value: empty ? "" : head.value,
                          unit: empty ? "" : unit, note: note, chart: chart, alt: alt, wide: wide, deskWide: deskWide)
    }

    // MARK: Private

    /// `nameOf`: a tracker's name, else "Untitled".
    static func nameOf(_ tracker: TrackerRef?) -> String {
        jsTruthyText(tracker?.value["name"]) ?? "Untitled"
    }

    /// `String(r?.value?.createdAt || '')`.
    private static func created(_ record: RepoRecord) -> String {
        jsTruthyText(record.value["createdAt"]) ?? ""
    }

    /// An entry's `date`, as `goalRate` has already checked it is one.
    private static func date(of entry: EntryRef) -> String {
        entry.value["date"]?.stringValue ?? ""
    }

    /// kinds.js#goalOf, as an object: a goal that is none reads as none.
    private static func goalOf(_ tracker: TrackerRef) -> JSONObject? {
        tracker.value["goal"]?.objectValue
    }

    /// CHARTABLE.includes(substrateOf(t)).
    private static func chartable(_ tracker: TrackerRef) -> Bool {
        tracker.substrate.map(ChartModels.chartable.contains) ?? false
    }

    /// FREQ_PERIOD.
    private static func freqPeriod(_ frequency: String) -> ChartPeriod? {
        switch frequency {
        case "daily": .day
        case "weekly": .week
        case "monthly": .month
        case "yearly": .year
        default: nil
        }
    }

    /// PERIOD_FREQ.
    private static func periodFreq(_ period: ChartPeriod) -> String {
        switch period {
        case .day: "daily"
        case .week: "weekly"
        case .month: "monthly"
        case .year: "yearly"
        }
    }

    /// PERIOD_PLURAL.
    private static func periodPlural(_ period: ChartPeriod) -> String {
        period.rawValue + "s"
    }

    /// `cap`: the first UTF-16 unit upper-cased.
    private static func capitalized(_ word: String) -> String {
        guard let first = word.first else { return word }
        return first.uppercased() + word.dropFirst()
    }

    /// periodSpan: the first and the last day of the period a day key is in,
    /// as day keys: its week (Monday first), its month or its year, built
    /// from the key's own numbers as the JS's `new Date(y, m - 1, d)` builds
    /// them (so a day its month lacks rolls on in a week, and keeps its
    /// month in a month). A day is its own span, the key as written.
    private static func periodSpan(_ key: String, _ period: ChartPeriod, cal: JSCalendar) -> (start: String, end: String)? {
        guard let (y, m, d) = ymd(key) else { return nil }
        switch period {
        case .week:
            let weekday = cal.parts(of: cal.make(y, m - 1, d)).weekday0
            let start = cal.make(y, m - 1, d - (weekday + 6) % 7)
            let p = cal.parts(of: start)
            return (cal.dayKey(start), cal.dayKey(cal.make(p.year, p.month0, p.day + 6)))
        case .month:
            return (cal.dayKey(cal.make(y, m - 1, 1)), cal.dayKey(cal.make(y, m, 0)))
        case .year:
            return (cal.dayKey(cal.make(y, 0, 1)), cal.dayKey(cal.make(y, 11, 31)))
        case .day:
            return (key, key)
        }
    }

    /// `new Date(y, m - 1, d, 12)` of a day key's numbers.
    private static func localNoon(_ key: String, cal: JSCalendar) -> Date? {
        guard let (y, m, d) = ymd(key) else { return nil }
        return cal.make(y, m - 1, d, 12)
    }

    /// `key.split('-').map(Number)` for a key of three runs of ASCII digits.
    private static func ymd(_ key: String) -> (Int, Int, Int)? {
        let parts = key.utf8.split(separator: UInt8(ascii: "-"), omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.count <= 9, part.allSatisfy({ (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) }) else { return nil }
            numbers.append(part.reduce(0) { $0 * 10 + Int($1 - UInt8(ascii: "0")) })
        }
        return (numbers[0], numbers[1], numbers[2])
    }

    /// RANGE_WORD: a tile's scope.
    private static func rangeWord(_ days: Int) -> String {
        switch days {
        case 0: "all time"
        case 365: "the last year"
        case 180: "the last 6 months"
        default: "the last \(days) days"
        }
    }

    /// EACH.
    private static func eachWord(_ period: ChartPeriod) -> String {
        switch period {
        case .day: "Each day"
        case .week: "Each week"
        case .month: "Each month"
        case .year: "Each year"
        }
    }

    /// KIND_WORD.
    private static func kindWord(_ type: ChartType) -> String {
        switch type {
        case .line, .area: "Line, each day"
        case .heatmap: "Calendar"
        case .stat: "Figure"
        case .distribution: "Split"
        case .bar: "Bars"
        }
    }

    /// NOTE: what a lead figure is, before its scope.
    private static func statNote(_ stat: ChartStat) -> String {
        switch stat {
        case .total: "total"
        case .average: "average"
        case .current: "latest"
        case .best: "best day"
        case .days: "days logged"
        case .streak, .rate: "total"
        }
    }

    /// HEAT_STEP: `cellTint`'s quarters as the calendar's steps.
    private static func heatStep(_ role: CellRole) -> Int {
        switch role {
        case .solid: 4
        case .mark: 3
        case .mid: 2
        case .soft: 1
        }
    }

    /// A split's first three parts: `label || 'Other'`, the figure (`|| 0`)
    /// and the figure in words.
    private static func segments(_ split: WidgetSplit, locale: Locale) -> [SplitSegment] {
        switch split {
        case .categories(let rows):
            rows.prefix(3).map { row in
                let value = jsOr0(row.seconds)
                return SplitSegment(label: row.label.flatMap { $0.isEmpty ? nil : $0 } ?? "Other", value: value,
                                    display: split.format.text(value, locale: locale))
            }
        case .choices(let rows):
            rows.prefix(3).map { row in
                let value = Double(row.count)
                return SplitSegment(label: row.label.isEmpty ? "Other" : row.label, value: value,
                                    display: split.format.text(value, locale: locale))
            }
        }
    }

    /// `Math.max(0, Math.min(1, f))`, NaN kept.
    private static func clamp01(_ f: Double) -> Double {
        f.isNaN ? f : Swift.max(0, Swift.min(1, f))
    }

    /// `x || 0` for a number: NaN and -0 are 0.
    private static func jsOr0(_ x: Double) -> Double {
        x.isNaN || x == 0 ? 0 : x
    }

    /// `Math.min(...values)` of a list that is not empty: NaN when any is
    /// NaN, and -0 below +0.
    private static func jsMin(_ values: [Double]) -> Double {
        values.dropFirst().reduce(values[0]) { low, value in
            low.isNaN || value.isNaN ? .nan : value < low || (value == low && value.sign == .minus) ? value : low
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
