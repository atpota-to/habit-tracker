// A tracker's metrics on its page (docs/ios/port/05-utils-trackers.md §2.5.11,
// §2.5.13; `src/utils/trackerPage.js#metricTiles` and around it): the tiles
// under the head and beside the board, what the page's own parts leave out
// because a tile prints it, and a form's and a workout's Best less the lines
// a tile already is. One fact, one place: `figureSpec` says the figure a head
// or a list row prints as a metric would, and `repeatsFigure` finds the
// metric that would say it twice.

import Foundation

/// How a figure adds its window up.
public enum FigureAggregation: Sendable, Hashable {
    /// One value a day, which every aggregation reads alike (the JS's "*").
    case perDay
    case metric(MetricAggregation)
}

/// The period a figure reads.
public enum FigurePeriod: Sendable, Hashable {
    case metric(MetricPeriod)
    /// A goal's own days, from its start: no metric's period is that.
    case since
}

/// A figure a head or a list row prints, as a metric would describe it.
public struct FigureSpec: Sendable, Hashable {
    public var basis: MetricBasis
    /// The column or the total it reads, for those bases.
    public var field: String?
    public var aggregation: FigureAggregation
    public var period: FigurePeriod

    public init(basis: MetricBasis, field: String? = nil, aggregation: FigureAggregation, period: FigurePeriod) {
        self.basis = basis
        self.field = field
        self.aggregation = aggregation
        self.period = period
    }

    static func value(_ aggregation: FigureAggregation, _ period: MetricPeriod) -> FigureSpec {
        FigureSpec(basis: .value, aggregation: aggregation, period: .metric(period))
    }

    /// The week's distance and its rows, which a workout's head prints.
    static let workoutDistance = FigureSpec(basis: .field, field: "distance", aggregation: .metric(.sum),
                                            period: .metric(.week))
    static let workoutCount = FigureSpec(basis: .count, aggregation: .metric(.count), period: .metric(.week))
}

/// Which figure: the page's head, or the tracker's row in Trackers.
public enum FigureWhere: String, Sendable, Hashable, CaseIterable { case head, row }

/// How large a tile sets its figure.
public enum ValueSize: String, Sendable, Hashable, CaseIterable { case sm, md }

/// A metric as a tile.
public struct MetricTile: Sendable, Hashable, Identifiable {
    /// The metric's key, else its place in the list.
    public var key: String
    public var label: String
    public var metric: MetricDef
    public var derived: DerivedMetric
    /// "12.1" and "km"; "" with nothing in the window.
    public var figure: String
    public var unit: String
    /// "12.1 km".
    public var text: String
    /// `sm` for a long figure.
    public var valueSize: ValueSize
    /// Nothing in its window.
    public var empty: Bool
    /// Its entries, or the private values it reads, aren't loaded yet.
    public var pending: Bool
    /// The line under the figure: "All time · at least 10 km", "Nothing this
    /// week".
    public var note: String
    /// The figure in words for a compact row, "" while pending.
    public var reading: String
    /// `note` without the nothing words, for a row that prints `reading`.
    public var subNote: String
    /// Toward an at-least target, of 1; nil for at most (a full bar would
    /// read as met) and without a target.
    public var bar: HeroProgress?
    /// The private values it reads can't be read on this device: no figure,
    /// and the lock's words as its note.
    public var unavailable: Bool

    public var id: String { key }

    public init(key: String, label: String, metric: MetricDef, derived: DerivedMetric, figure: String, unit: String,
                text: String, valueSize: ValueSize, empty: Bool, pending: Bool, note: String, reading: String,
                subNote: String, bar: HeroProgress?, unavailable: Bool = false) {
        self.key = key
        self.label = label
        self.metric = metric
        self.derived = derived
        self.figure = figure
        self.unit = unit
        self.text = text
        self.valueSize = valueSize
        self.empty = empty
        self.pending = pending
        self.note = note
        self.reading = reading
        self.subNote = subNote
        self.bar = bar
        self.unavailable = unavailable
    }
}

/// A row of `TrackerPage.weekStats`, by its label.
public enum WeekRowLabel: String, Sendable, Hashable, CaseIterable {
    case total = "Total", bestDay = "Best day", average = "Average", daysLogged = "Days logged"
}

/// What a page leaves out because a tile shown prints it.
public struct MetricYields: Sendable, Hashable {
    /// The month heading's total (`monthModel`'s `withoutTotal`).
    public var monthTotal: Bool
    /// The week's rows.
    public var weekRows: [WeekRowLabel]

    public init(monthTotal: Bool = false, weekRows: [WeekRowLabel] = []) {
        self.monthTotal = monthTotal
        self.weekRows = weekRows
    }
}

public enum WorkoutBestKey: String, Sendable, Hashable, CaseIterable { case longest, fastest }

/// A line of a workout's Best: "Longest", "21.1 km", "Oct 5".
public struct WorkoutBestRow: Sendable, Hashable, Identifiable {
    public var key: WorkoutBestKey
    public var label: String
    public var value: String
    public var date: String?
    /// Its day in words; "" without one.
    public var meta: String

    public var id: WorkoutBestKey { key }

    public init(key: WorkoutBestKey, label: String, value: String, date: String?, meta: String) {
        self.key = key
        self.label = label
        self.value = value
        self.date = date
        self.meta = meta
    }
}

// MARK: - The figure a head or a row prints

extension TrackerPage {
    /// `figureSpec(tracker, entries, opts)`: the figure the page's head or the
    /// tracker's row in Trackers prints, as a metric would describe it; nil
    /// when it prints none a metric could (a streak, a yes/no, a rating,
    /// steps, a form's sessions, its own clock running). A workout's head
    /// prints two, its week's distance and count; everything else is one.
    /// `context` says whether a workout's private distance is held.
    public static func figureSpec(_ t: TrackerRef, _ entries: [EntryRef]?, now: Date, cal: JSCalendar, locale: Locale,
                                  where place: FigureWhere, running: RunningClock? = nil, context: ProjectContext? = nil,
                                  viewer: UnitsViewer) -> [FigureSpec]? {
        if let week = workoutWeek(t, entries ?? [], now: now, cal: cal, locale: locale, context: context, viewer: viewer) {
            return workoutSpecs(week, place)
        }
        switch t.substrate {
        case .time?:
            guard place == .row else { return [.value(.metric(.sum), .week)] }
            // Its row: the clock while it runs, else today's time, else the week's.
            if let running, JSText.utf8Equal(running.trackerUri, t.uri) { return nil }
            let today = cal.dayKey(now)
            let secs = (entries ?? []).reduce(0.0) { Units.isString($1.value["date"], today) ? $0 + $1.pageNumber : $0 }
            return [.value(.metric(.sum), secs != 0 ? .day : .week)]
        case .number?: return numberSpec(t, place).map { [$0] }
        default: return nil
        }
    }

    private static func workoutSpecs(_ w: WorkoutWeek, _ place: FigureWhere) -> [FigureSpec] {
        if place == .row { return [w.streak == nil && w.hasDistance ? .workoutDistance : .workoutCount] }
        if w.streak != nil || w.held { return [.workoutCount] }
        if w.goal != nil { return [.workoutDistance] }
        return w.hasDistance ? [.workoutDistance, .workoutCount] : [.workoutCount]
    }

    private static func numberSpec(_ t: TrackerRef, _ place: FigureWhere) -> FigureSpec? {
        let input = t.inputWord()
        if input == "toggle" || input == "rating" { return nil }
        let g = t.goal
        let reaches = t.hasTarget("reach")
        let type = g?.raw["type"]
        if place == .row, input == "counter" { return .value(.perDay, .day) }
        if reaches { return reachSpec(g) }
        if place == .head {
            if Units.isString(type, "streak") { return nil }
            if t.hasTarget("limit") {
                // A limit of 0 reads "Clean for 12 days", not an amount.
                if Analytics.numberOr0(g?.raw["targetValue"]) == 0 { return nil }
                let period: MetricPeriod = switch frequency(g) {
                case .day: .day
                case .week: .week
                case .month: .month
                case .year: .year
                }
                return .value(.metric(.sum), period)
            }
            if Units.isString(type, "range") { return .value(.metric(.latest), .all) }
            if input == "counter" { return .value(.perDay, .day) }
        }
        return Connections.countsRecords(t) ? .value(.perDay, .day) : .value(.metric(.latest), .all)
    }

    /// A reach goal's figure: a per-day benchmark reads today, any other
    /// latest target the last reading, a sum or an average its goal's period.
    /// nil for an aggregation this build doesn't know, which no metric is.
    private static func reachSpec(_ g: Goal?) -> FigureSpec? {
        let raw = g?.raw["aggregation"]
        if !jsTruthy(raw) || Units.isString(raw, "latest") {
            return latestPerDay(g) ? .value(.perDay, .day) : .value(.metric(.latest), .all)
        }
        guard case .string(let word)? = raw, let aggregation = figureAggregation(word) else { return nil }
        let period: MetricPeriod = switch goalScopeOf(g) {
        case .day?: .day
        case .week?: .week
        case .month?: .month
        default: .all
        }
        return .value(aggregation, period)
    }

    private static func figureAggregation(_ word: String) -> FigureAggregation? {
        word == "*" ? .perDay : MetricAggregation(rawValue: word).map(FigureAggregation.metric)
    }

    /// `planFigureSpec(tracker)`: the goal's figure where Pace or Checkpoints
    /// prints it (a journal's, a form's, a game's or a clock's goal with a
    /// plan: "15 of 24 books"); nil where the head prints it, or there is no
    /// plan. A goal counting from its start reads its own days, which no
    /// metric's period is.
    public static func planFigureSpec(_ t: TrackerRef, cal: JSCalendar) -> FigureSpec? {
        guard !headCarriesGoal(t), let g = t.goal, GoalPace.hasPlan(t, cal: cal) else { return nil }
        let agg = GoalPace.reachAggOf(t)
        // A day, never a figure, so nobody's units come into it.
        let engine = GoalEngine(cal: cal, viewer: UnitsViewer(system: .metric, did: nil))
        let from = engine.countFromDay(g, agg: agg, tracker: t)
        let period: FigurePeriod = from.isEmpty ? .metric(.all) : .since
        if Units.isString(g.raw["basis"], "count") || t.substrate == .list || t.substrate == .game {
            return FigureSpec(basis: .count, aggregation: .metric(.count), period: period)
        }
        guard let aggregation = figureAggregation(agg) else { return nil }
        guard t.substrate == .dataset else { return FigureSpec(basis: .value, aggregation: aggregation, period: period) }
        return FigureSpec(basis: Units.isString(g.raw["basis"], "rollup") ? .rollup : .field,
                          field: g.raw["key"]?.stringValue, aggregation: aggregation, period: period)
    }

    /// `repeatsFigure(spec, metric)`: does the metric print a figure `specs`
    /// describe? Only a plain reading of the same basis (the same column, for
    /// a column's) over the same period with the same aggregation, or any for
    /// a one-a-day figure: a count of entries is another figure. A metric of
    /// one category never does.
    public static func repeatsFigure(_ specs: [FigureSpec]?, _ metric: MetricDef) -> Bool {
        guard let specs, !hasChoice(metric) else { return false }
        return specs.contains { repeats($0, metric) }
    }

    private static func repeats(_ spec: FigureSpec, _ metric: MetricDef) -> Bool {
        guard case .metric(let period) = spec.period, metric.basis == spec.basis, metric.period == period else { return false }
        if spec.basis == .field || spec.basis == .rollup {
            guard spec.field.map({ Units.isString(metric.raw["field"], $0) }) ?? (metric.raw["field"] == nil) else {
                return false
            }
        }
        if spec.basis == .count { return true }
        return switch spec.aggregation {
        case .perDay: metric.aggregation != .count
        case .metric(let aggregation): metric.aggregation == aggregation
        }
    }

    /// Does a metric read one category's entries alone?
    static func hasChoice(_ metric: MetricDef) -> Bool {
        let choice = metric.raw["choice"]
        return !Units.isNullish(choice) && !JSText.trim(jsString(choice)).isEmpty
    }
}

// MARK: - The tiles

extension TrackerPage {
    /// `metricNothingWords(label, period)`: what a metric with nothing in its
    /// window says: "Nothing this week", "Nothing today"; "Nothing yet" for
    /// all time, and when its name already says the period.
    public static func metricNothingWords(_ label: String, _ period: MetricPeriod) -> String {
        guard period != .all, let words = TrackerMetrics.periodWords[period],
              !JSText.includes(GoalText.jsLowerCase(label), words) else { return "Nothing yet" }
        return "Nothing \(words)"
    }

    /// `noWorkoutsYet(tracker, entries)`: a workout with nothing logged: its
    /// head and its row already say "No runs yet", so its metrics show no tile
    /// and no line. Entries not loaded (nil) are not none.
    public static func noWorkoutsYet(_ t: TrackerRef, _ entries: [EntryRef]?) -> Bool {
        entries?.isEmpty == true && Workout.isWorkout(t)
    }

    /// `metricTiles(tracker, entries, opts)`: a tracker's metrics as tiles, in
    /// the record's order, less a broken one and one saying what `skip` says
    /// (`figureSpec` for the head or the row, with `planFigureSpec` on the
    /// page). `entries` nil: not loaded, every tile pending. `live` is the
    /// tracker's running clock. `hide` leaves a tile out (someone else's view
    /// of a private column); `wait` makes one pending as if its entries
    /// weren't loaded (the owner's private values not read yet); `unavailable`
    /// is one those values can't be read for on this device: no figure, and
    /// the lock's words.
    public static func metricTiles(_ t: TrackerRef, _ entries: [EntryRef]?, now: Date, cal: JSCalendar, locale: Locale,
                                   live: LiveSession? = nil, skip: [FigureSpec]? = nil, hide: ((MetricDef) -> Bool)? = nil,
                                   wait: ((MetricDef) -> Bool)? = nil, unavailable: ((MetricDef) -> Bool)? = nil,
                                   viewer: UnitsViewer) -> [MetricTile] {
        let list = TrackerMetrics.metricsOf(t)
        if list.isEmpty || noWorkoutsYet(t, entries) { return [] }
        let metrics = PageReader(now: now, cal: cal, locale: locale, viewer: viewer).metrics
        let loading = entries == nil
        var seen: Set<String> = []
        var out: [MetricTile] = []
        for (i, metric) in list.enumerated() {
            if TrackerMetrics.isBrokenMetric(t, metric) || repeatsFigure(skip, metric) || hide?(metric) == true { continue }
            // A tile that waits reads exactly as one whose entries aren't loaded.
            let held = !loading && wait?(metric) == true
            let off = !loading && !held && unavailable?(metric) == true
            let d = metrics.deriveMetric(t, held || off ? nil : entries, metric, now: now, live: live, viewer: viewer)
            let key = !d.key.isEmpty && !seen.contains(d.key) ? d.key : "\(d.key.isEmpty ? "metric" : d.key)-\(i)"
            seen.insert(key)
            out.append(tile(key, metric, d, pending: loading || held, off: off))
        }
        return out
    }

    private static func tile(_ key: String, _ metric: MetricDef, _ d: DerivedMetric, pending: Bool, off: Bool) -> MetricTile {
        let period = d.periodWords
        let named = period.isEmpty || JSText.includes(GoalText.jsLowerCase(d.label), period)
        let over = named ? "" : GoalPace.cap(period)
        let nothing = metricNothingWords(d.label, d.period.flatMap(MetricPeriod.init(rawValue:)) ?? .all)
        let empty = d.value == nil
        let join = { (lead: String) in
            GoalPace.cap([lead, d.targetWords].filter { !$0.isEmpty }.joined(separator: " · "))
        }
        let lock = FieldPrivacy.lockWords[.unavailable] ?? ""
        return MetricTile(
            key: key, label: d.label, metric: metric, derived: d, figure: off ? "" : d.figure, unit: off ? "" : d.unit,
            text: off ? "" : d.text, valueSize: JSText.utf16Count(d.figure) > 6 ? .sm : .md, empty: empty, pending: pending,
            note: off ? lock : join(empty && !pending ? nothing : over),
            reading: pending || off ? "" : empty ? nothing : d.text,
            subNote: off ? lock : join(empty ? "" : over),
            bar: d.direction == .increase && !pending && !off ? HeroProgress(value: d.status.progress ?? 0, max: 1) : nil,
            unavailable: off)
    }
}

// MARK: - What the page leaves to a tile

extension TrackerPage {
    /// `addsUp(tracker, { limit })`: whether a number amount's figure adds up:
    /// a count, one that counts another app's records, a summing goal (the
    /// month's total, the week's Total and Best day). `limit`: a limit adds up
    /// too (the week's, not the month's).
    static func addsUp(_ t: TrackerRef, limit: Bool = false) -> Bool {
        let g = t.goal?.raw
        return t.inputWord() == "counter" || Connections.countsRecords(t)
            || (Units.isString(g?["type"], "reach") && Units.isString(g?["aggregation"], "sum"))
            || (limit && Units.isString(g?["type"], "limit"))
    }

    /// `metricYields(tracker, tiles)`: what a page leaves out because a tile
    /// shown prints it: the month heading's total for a "this month" total of
    /// the amount or the time (a workout's, of its distance), and the week's
    /// rows. Breakdowns stay whole.
    public static func metricYields(_ t: TrackerRef, _ tiles: [MetricTile]) -> MetricYields {
        let shown = tiles.map(\.metric).filter { !hasChoice($0) }
        if shown.isEmpty { return MetricYields() }
        let value = { (aggregation: MetricAggregation, period: MetricPeriod) in
            shown.contains { $0.basis == .value && $0.aggregation == aggregation && $0.period == period }
        }
        let input = t.inputWord()
        let amount = t.substrate == .number && input != "toggle" && input != "rating"
        let monthTotal = if Workout.isWorkout(t) {
            shown.contains {
                $0.basis == .field && Units.isString($0.raw["field"], "distance") && $0.aggregation == .sum && $0.period == .month
            }
        } else {
            (t.substrate == .time || (amount && addsUp(t))) && value(.sum, .month)
        }
        guard amount else { return MetricYields(monthTotal: monthTotal) }
        let sums = addsUp(t, limit: true)
        var rows: [WeekRowLabel] = []
        if sums, value(.sum, .week) { rows.append(.total) }
        if sums, value(.max, .week) { rows.append(.bestDay) }
        if !sums, value(.mean, .week) { rows.append(.average) }
        if value(.count, .week) || shown.contains(where: { $0.basis == .count && $0.period == .week }) { rows.append(.daysLogged) }
        return MetricYields(monthTotal: monthTotal, weekRows: rows)
    }

    /// `formBests(tracker, entries, tiles)`: a form's Best as lines: the best
    /// each named row has reached ("Squat 85 kg (Aug 28)"), else the best each
    /// column has held ("Distance 44.30 km") less a column's line a tile
    /// prints ("Longest ride 44.30 km"). [] for a workout, whose Best is
    /// `workoutBestRows`.
    public static func formBests(_ t: TrackerRef, _ entries: [EntryRef], _ tiles: [MetricTile] = [], cal: JSCalendar,
                                 locale: Locale, viewer: UnitsViewer) -> [String] {
        if Workout.isWorkout(t) { return [] }
        let schema = DatasetSchema(cal: cal, locale: locale, words: DateWords(locale: locale, cal: cal), viewer: viewer)
        let fields = t.tracker.fields ?? []
        let named = schema.bestByName(fields, entries, tracker: t)
        if !named.isEmpty { return named }
        let all = schema.bestPerField(fields, entries, tracker: t)
        let shown = tiles.map(\.metric).filter {
            $0.basis == .field && $0.aggregation == .max && $0.period == .all && !hasChoice($0)
        }
        if shown.isEmpty || all.isEmpty { return all }
        // The line each such column prints alone (a pool of one column is that
        // column), so the same words drop out.
        let gone = fields.filter { f in shown.contains { Units.jsSame($0.raw["field"], f.raw["key"]) } }
            .flatMap { schema.bestPerField([$0], entries, tracker: t) }
        return all.filter { line in !gone.contains { JSText.utf8Equal($0, line) } }
    }

    /// `workoutBestRows(tracker, entries, { tiles, ctx })`: a workout's Best:
    /// Longest and Fastest, each with its day. Longest goes when a tile is the
    /// distance at its most over all time, Fastest when a tile of a pace or a
    /// speed prints the same figure. One over a private column whose values
    /// aren't read isn't worked out: an old row's public value would read as
    /// the best. [] for a tracker that isn't a workout.
    public static func workoutBestRows(_ t: TrackerRef, _ entries: [EntryRef], tiles: [MetricTile] = [],
                                       context: ProjectContext? = nil, cal: JSCalendar, locale: Locale,
                                       viewer: UnitsViewer) -> [WorkoutBestRow] {
        guard let best = Workout.workoutBests(t, entries, viewer: viewer),
              !heldColumn(t, entries, "distance", context) else { return [] }
        let shown = tiles.filter { !hasChoice($0.metric) }
        let dates = Dates(cal: cal, words: DateWords(locale: locale, cal: cal))
        let row = { (key: WorkoutBestKey, label: String, value: String, date: String?) in
            WorkoutBestRow(key: key, label: label, value: value, date: date, meta: date.map(dates.shortDate) ?? "")
        }
        var out: [WorkoutBestRow] = []
        let longestShown = shown.contains {
            $0.metric.basis == .field && Units.isString($0.metric.raw["field"], "distance") && $0.metric.aggregation == .max
                && $0.metric.period == .all
        }
        if let longest = best.longest, !longestShown {
            out.append(row(.longest, "Longest", longest.text, longest.date))
        }
        if let fastest = best.fastest, !heldColumn(t, entries, "moving", context),
           !shown.contains(where: { $0.metric.basis == .ratio && !$0.text.isEmpty && JSText.utf8Equal($0.text, fastest.text) }) {
            out.append(row(.fastest, "Fastest", fastest.text, fastest.date))
        }
        return out
    }
}
