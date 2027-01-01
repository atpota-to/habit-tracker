// The board's tiles (docs/ios/port/05-utils-trackers.md §2.13;
// `src/utils/boardTiles.js`; vectors §5.9): what each tracker's tile draws,
// with its words and its chart's numbers. A tile is drawn to fit what it
// tracks: bars for a weekly amount, a ring for a daily count, day boxes for a
// yes/no streak, a line for a rating, the last session for a workout, the
// last note for a list, a trend for a measurement, steps for a project, the
// week's time for a clock. The line under a tracker's name in the list, and
// its metrics, are in `BoardTiles+Rows.swift`.
//
// The figure is the goal engine's for the goal's own period, so a tile, its
// row and its page never disagree. A measured amount's chart keeps record
// numbers; only its words are in the reader's units (D-24).

import Foundation

public enum TileKind: String, Sendable, Hashable, CaseIterable {
    /// No chart.
    case text
    case bars, ring, boxes, line, session, quote
    /// Only with two or more readings this month; else `text`.
    case trend
    case split
    /// A project's steps.
    case steps
}

/// A week of bars, one a day.
public struct TileBars: Sendable, Hashable {
    /// Record numbers, minutes for a clock; nil for a day with nothing, or
    /// still to come.
    public var values: [Double?]
    /// "M", "T", "W" …
    public var labels: [String]
    /// "Monday" …, for the chart's words.
    public var longLabels: [String]
    /// nil for a week without today.
    public var todayIndex: Int?
    /// What is left of a goal, drawn dashed while today is empty.
    public var pending: MiniBarsGeometry.Pending
    /// How a value is said; nil prints the number as it is.
    public var format: ChartFormat?
    public var label: String

    public init(values: [Double?], labels: [String], longLabels: [String], todayIndex: Int?,
                pending: MiniBarsGeometry.Pending = .none, format: ChartFormat? = nil, label: String) {
        self.values = values
        self.labels = labels
        self.longLabels = longLabels
        self.todayIndex = todayIndex
        self.pending = pending
        self.format = format
        self.label = label
    }
}

/// A week of ratings as a line.
public struct TileLine: Sendable, Hashable {
    public var values: [Double?]
    public var labels: [String]
    public var longLabels: [String]
    public var todayIndex: Int?
    public var min: Double
    public var max: Double
    /// Today isn't rated yet.
    public var pending: Bool
    /// The week's average.
    public var baseline: Double?
    public var label: String

    public init(values: [Double?], labels: [String], longLabels: [String], todayIndex: Int?, min: Double, max: Double,
                pending: Bool, baseline: Double?, label: String) {
        self.values = values
        self.labels = labels
        self.longLabels = longLabels
        self.todayIndex = todayIndex
        self.min = min
        self.max = max
        self.pending = pending
        self.baseline = baseline
        self.label = label
    }
}

/// What a tile's chart draws: numbers and words, never a colour.
public enum TileChart: Sendable, Hashable {
    case bars(TileBars)
    case ring(value: Double, max: Double, label: String)
    /// A yes/no's week.
    case boxes([DayBoxState])
    /// A project's first twelve steps, `columns` to a line.
    case steps([DayBoxState], columns: Int)
    case line(TileLine)
    /// This month's readings, in the order they were logged.
    case trend(values: [Double], format: ChartFormat, label: String)
    case split([HBarSegment], label: String)
    /// The last day's rows. `route` is the newest row's, drawn in their
    /// place: the board is its owner's, so one from the private part is drawn
    /// as any other and its `isPrivate` is never set.
    case session(when: String, rows: [String], route: RouteDrawing? = nil)
    case quote(text: String, when: String)
}

public enum TileActionKind: String, Sendable, Hashable { case step }

/// A counter's plus.
public struct TileActionModel: Sendable, Hashable {
    public var kind: TileActionKind
    /// A real amount, not the stored one.
    public var step: Double
    /// "Add 1 to Water".
    public var label: String

    public init(kind: TileActionKind = .step, step: Double, label: String) {
        self.kind = kind
        self.step = step
        self.label = label
    }
}

/// A form's figure where the tile is too small for its rows.
public struct TileCompact: Sendable, Hashable {
    public var value: String
    public var unit: String
    public var caption: String

    public init(value: String, unit: String, caption: String) {
        self.value = value
        self.unit = unit
        self.caption = caption
    }
}

/// One tile of the board.
public struct TileModel: Sendable, Hashable {
    public var kind: TileKind
    /// "14.1"; "" for none.
    public var value: String
    /// "of 20 km".
    public var unit: String
    public var meta: String
    /// The meta where there is less room; "" for the same.
    public var metaShort: String
    public var note: String
    /// The note on a wide screen when it differs; "" drops it, nil is `note`.
    public var deskNote: String?
    public var caption: String
    /// The tile in one sentence.
    public var summary: String
    public var chart: TileChart?
    public var action: TileActionModel?
    public var compact: TileCompact?

    public init(kind: TileKind = .text, value: String = "", unit: String = "", meta: String = "", metaShort: String = "",
                note: String = "", deskNote: String? = nil, caption: String = "", summary: String = "", chart: TileChart? = nil,
                action: TileActionModel? = nil, compact: TileCompact? = nil) {
        self.kind = kind
        self.value = value
        self.unit = unit
        self.meta = meta
        self.metaShort = metaShort
        self.note = note
        self.deskNote = deskNote
        self.caption = caption
        self.summary = summary
        self.chart = chart
        self.action = action
        self.compact = compact
    }
}

public enum BoardTiles {
    /// `boardWeek(now, weekOffset)`: the week a board shows: this one, or
    /// `weekOffset` weeks away (-1 is last week). Its today is `now`'s.
    public static func boardWeek(_ now: Date, weekOffset: Int = 0, cal: JSCalendar) -> WeekWindow {
        // A window's words are English whatever the locale.
        let dates = Dates(cal: cal, words: DateWords(locale: Locale(identifier: "en"), cal: cal))
        return dates.weekWindow(anchor: dates.shiftWeek(now, by: weekOffset), now: now)
    }

    /// `tileModel(tracker, entries, opts)`: the tracker's tile for the week.
    /// A goal with a date or checkpoints says its pace on this week's (D-30):
    /// after what is left where the note says it, as the note where there is
    /// none, else as the caption.
    ///
    /// - Parameters:
    ///   - ctx: a project's linked trackers, and whether the private parts
    ///     are read.
    ///   - liveSeconds: the clock running on it now.
    ///   - device: its entry in this device's Health links; a counter filled
    ///     in from Health has no plus.
    public static func tileModel(_ t: TrackerRef, _ entries: [EntryRef], now: Date, weekOffset: Int = 0, ctx: ProjectContext? = nil,
                                 liveSeconds: Int? = nil, device: HealthDeviceEntry?, viewer: UnitsViewer, cal: JSCalendar,
                                 locale: Locale) -> TileModel {
        let page = PageReader(now: now, cal: cal, locale: locale, viewer: viewer)
        var m = TileReader(t, entries, page, weekOffset, ctx, live: Double(liveSeconds ?? 0), device).model()
        if t.overLimit != nil {
            // Past the free limit (D-43) it says so where its short text goes.
            (m.meta, m.metaShort) = (LimitsWords.readOnlyShort, LimitsWords.readOnlyShort)
            if !m.summary.isEmpty { m.summary += ", read only" }
        }
        guard weekOffset == 0, !jsTruthy(t.value["archivedAt"]) else { return m }
        let pace = TrackerPage.paceClause(t, entries, now: now, cal: cal, locale: locale, partsState: ctx?.partsState, line: m.unit,
                                          viewer: viewer)
        guard !pace.isEmpty else { return m }
        if !m.summary.isEmpty { m.summary += ", \(pace)" }
        let takesNote = [.bars, .boxes, .trend, .text, .ring].contains(m.kind) || t.substrate == .game
        if m.note.hasSuffix(" to go") || m.note.hasSuffix(" to lose") {
            m.note += ", \(pace)"
        } else if m.note.isEmpty, takesNote {
            m.note = GoalPace.cap(pace)
        } else if m.caption.isEmpty {
            m.caption = GoalPace.cap(pace)
        }
        return m
    }
}

// MARK: - Reading one tile

/// One tracker's tile being worked out: its week, and what every branch says
/// about it.
private struct TileReader {
    let t: TrackerRef
    let entries: [EntryRef]
    let page: PageReader
    let weekOffset: Int
    let ctx: ProjectContext?
    let live: Double
    let device: HealthDeviceEntry?
    let name: String
    let cols: [WeekColumn]
    /// The shown week's entries.
    let week: [EntryRef]
    let thisWeek: Bool
    /// "this week", or "last week" for any other.
    let scope: String

    init(_ t: TrackerRef, _ entries: [EntryRef], _ page: PageReader, _ weekOffset: Int, _ ctx: ProjectContext?, live: Double,
         _ device: HealthDeviceEntry?) {
        self.t = t
        self.entries = entries
        self.page = page
        self.weekOffset = weekOffset
        self.ctx = ctx
        self.device = device
        name = t.nameWord(or: "Untitled")
        cols = BoardTiles.boardWeek(page.now, weekOffset: weekOffset, cal: page.cal).cols
        week = page.weeksAway(weekOffset).inWeek(entries)
        thisWeek = weekOffset == 0
        self.live = thisWeek ? max(0, live) : 0
        scope = thisWeek ? "this week" : "last week"
    }

    func model() -> TileModel {
        switch t.substrate {
        case .project?: steps()
        case .time?: clock()
        case .list?: list()
        case .dataset?: Workout.isWorkout(t) ? workout() : form()
        case .game?: matches()
        case .number?, nil: number()
        }
    }

    // MARK: The week's columns

    var labels: [String] { cols.map { String($0.short.prefix(1)) } }
    var longLabels: [String] { cols.map(Self.long) }
    var todayIndex: Int? { cols.firstIndex(where: \.today) }

    static func long(_ col: WeekColumn) -> String { Dates.dayShort.firstIndex(of: col.short).map { Dates.dayLong[$0] } ?? col.short }

    func bars(_ values: [Double?], pending: MiniBarsGeometry.Pending = .none, format: ChartFormat? = nil, label: String) -> TileChart {
        .bars(TileBars(values: values, labels: labels, longLabels: longLabels, todayIndex: todayIndex, pending: pending, format: format,
                       label: label))
    }

    // MARK: A project's steps

    func steps() -> TileModel {
        let rows = TrackerPage.steps(t, page, ctx)
        guard !rows.isEmpty else { return TileModel(note: "No steps yet", summary: "\(name), no steps yet") }
        let done = rows.count(where: \.done)
        let next = rows.first { !$0.done }.map { Analytics.truthyString($0.milestone.raw["title"]) ?? "a step" }
        let shown = rows.prefix(12)
        return TileModel(
            kind: .steps, value: "\(done) of \(rows.count)",
            caption: next.map { "Next: \($0)" } ?? "Every step is done",
            summary: "\(name), \(done) of \(rows.count) steps done\(next.map { ", next \($0)" } ?? "")",
            chart: .steps(shown.map { $0.done ? .done : .todo }, columns: min(shown.count, 10)))
    }

    // MARK: A clock

    func clock() -> TileModel {
        let clock = DurationText.formatDurationPadded
        let secs = week.reduce(0) { $0 + $1.pageNumber } + live
        let value = clock(secs), summary = "\(name), \(value) \(scope)"
        let split = Analytics(cal: page.cal, words: page.dates.words).durationByCategory(week, now: page.now).filter { $0.seconds > 0 }
        func label(_ g: CategoryTime) -> String { g.label.flatMap { $0.isEmpty ? nil : $0 } ?? "Other" }
        if let top = split.first, split.count > 1 || !(top.label ?? "").isEmpty {
            let segments = split.prefix(3).map {
                HBarSegment(title: label($0), value: jsRound($0.seconds / 60), display: clock($0.seconds))
            }
            let words = segments.map { "\($0.title) \($0.display ?? "")" }.joined(separator: ", ")
            return TileModel(kind: .split, value: value,
                             caption: secs == 0 ? "" : "\(label(top)) \(jsNumberString(jsRound(top.pct * 100)))%",
                             summary: summary, chart: .split(segments, label: "\(summary): \(words)"))
        }
        let days = cols.map { col -> Double? in
            guard !col.future else { return nil }
            let s = week.reduce(0) { Units.isString($1.value["date"], col.key) ? $0 + $1.pageNumber : $0 } + (col.today ? live : 0)
            return s == 0 ? nil : jsRound(s / 60)
        }
        return TileModel(kind: .bars, value: value, summary: summary, chart: bars(days, format: .minutesAsDuration, label: summary))
    }

    // MARK: A list

    func list() -> TileModel {
        let words = TrackerPage.listWords(t)
        // The last by when it was written, the later one of a tie.
        var last: (at: String, entry: EntryRef)?
        for e in entries {
            guard let day = Analytics.truthyString(e.value["date"]) else { continue }
            let at = Analytics.truthyString(e.value["createdAt"]) ?? day
            if last.map({ jsLocaleCompare(at, $0.at) >= 0 }) ?? true { last = (at, e) }
        }
        guard let last = last?.entry.value else {
            let none = words.none.hasSuffix(".") ? String(words.none.dropLast()) : words.none
            return TileModel(note: none, summary: "\(name), \(GoalText.jsLowerCase(none))")
        }
        let text = ["title", "note", "choice"].lazy.compactMap { Analytics.truthyString(last[$0]) }.first ?? "A \(words.one)"
        let day = page.lastDayWord(Analytics.truthyString(last["date"]))
        let quote = JSText.utf16Count(text) > 140 ? "\(JSText.utf16Prefix(text, 139))…" : text
        return TileModel(kind: .quote, meta: week.isEmpty ? "" : "\(pageCount(week.count, words.one, words.many)) \(scope)",
                         summary: "\(name), last \(words.one) \(day): \(text)", chart: .quote(text: quote, when: GoalPace.cap(day)))
    }

    // MARK: A form

    func form() -> TileModel {
        let sessions = Set(week.compactMap(\.pageDay)).count
        let g = t.goal
        let times = Units.isString(g?.raw["type"], "streak") && TrackerPage.frequency(g) == .week ? TrackerPage.timesPerPeriod(g) : nil
        let meta = times.map { "\(sessions) of \($0) \(scope)" } ?? "\(pageCount(sessions, "session", "sessions")) \(scope)"
        let last = DatasetSchema.lastSession(entries)
        guard !last.rows.isEmpty else { return TileModel(meta: meta, note: "No sessions yet", summary: "\(name), no sessions yet") }
        let fields = (t.value["fields"]?.arrayValue ?? []).compactMap(FieldDef.init(json:))
        let rows = last.rows.prefix(3).map {
            TrackerPage.rowWords(fields, $0, tracker: t, cal: page.cal, locale: page.locale, viewer: page.viewer)
        }
        let day = page.lastDayWord(last.date)
        return TileModel(
            kind: .session, meta: meta, summary: "\(name), \(meta). Last session \(day): \(rows.joined(separator: ", "))",
            chart: .session(when: GoalPace.cap(day), rows: rows),
            compact: TileCompact(value: "\(sessions)", unit: times.map { "of \($0) \(scope)" } ?? scope, caption: "Last session \(day)"))
    }

    // MARK: A workout

    /// The week's figure over the last day's rows up to the week shown: the
    /// distance, against its goal when it has one; none under a streak, which
    /// the meta says, or while a private distance waits.
    func workout() -> TileModel {
        let sport = Workout.sportEntry(of: t)
        guard let w = TrackerPage.workoutWeek(t, entries, now: page.now, cal: page.cal, locale: page.locale, weekOffset: weekOffset,
                                              context: ctx, viewer: page.viewer) else { return TileModel() }
        func times(_ s: WorkoutStreak) -> String { Workout.countWords(Double(s.of), sport, locale: page.locale) }
        let meta = "\(w.streak.map { "\($0.done) of \(times($0))" } ?? w.countText) \(scope)"
        let end = cols[6].key
        let last = DatasetSchema.lastSession(entries.filter { $0.pageDay.map { !Analytics.precedes(end, $0) } ?? false })
        guard let newest = last.rows.last else {
            return TileModel(meta: meta, note: "No \(sport.plural) yet", summary: "\(name), no \(sport.plural) yet")
        }
        let day = page.lastDayWord(last.date), caption = "Last \(sport.noun) \(day)"
        let rows = last.rows.prefix(3).map { row in
            Workout.rowFigure(t, row, locale: page.locale, viewer: page.viewer).flatMap { $0.isEmpty ? nil : $0 } ?? "A \(sport.noun)"
        }
        var out = TileModel(kind: .session, meta: meta)
        var said = meta
        if let s = w.streak {
            out.compact = TileCompact(value: "\(s.done)", unit: "of \(times(s)) \(scope)", caption: caption)
        } else if !w.held, let g = w.goal {
            (out.value, out.unit) = (g.current, "of \(g.target)")
            said = "\(g.current) of \(g.target) \(scope), \(w.countText)"
            out.compact = TileCompact(value: out.value, unit: "\(out.unit) \(scope)", caption: caption)
        } else if !w.held, let d = w.distance {
            (out.value, out.unit) = (d.value, d.unit)
            said = "\(d.text) \(scope), \(w.countText)"
            out.compact = TileCompact(value: out.value, unit: "\(out.unit) \(scope)", caption: caption)
        } else {
            out.compact = TileCompact(value: "\(w.count)", unit: "\(w.count == 1 ? sport.noun : sport.plural) \(scope)", caption: caption)
        }
        out.summary = "\(name), \(said). \(caption): \(rows.joined(separator: ", "))"
        out.chart = .session(when: GoalPace.cap(day), rows: rows, route: route(of: newest, last.date, sport))
        return out
    }

    /// The newest row's route, with routes on. Its name says the day as every
    /// route's does.
    private func route(of row: EntryRef, _ day: String?, _ sport: Workout.Sport) -> RouteDrawing? {
        guard Workout.routesOf(t) != nil, let line = FieldPrivacy.routeOf(row)?.polyline else { return nil }
        let distance = Workout.rowReading(t, row, viewer: page.viewer)?.distanceText
        return RouteDrawing(polyline: line,
                            label: Workout.routeLabel(sport, day: page.dates.routeDayWords(day, now: page.now), distance: distance),
                            isPrivate: false)
    }

    // MARK: A game

    func matches() -> TileModel {
        let r = GameModel(locale: page.locale).matchRecord(t, entries)
        return TileModel(value: "\(week.count)", unit: "played",
                         caption: r.decisive > 0 || r.draws > 0 ? "Record \(GameModel.recordLine(r.wins, r.losses, r.draws))" : "",
                         summary: "\(name), \(week.count) played \(scope)")
    }
}

// MARK: - A number's tile

private extension TileReader {
    func number() -> TileModel {
        let g = t.goal
        // Books and Films with no goal read as their head does: this year's
        // count, whatever week the board shows.
        if g == nil, let tile = Library.libraryTile(t, entries: entries, now: page.now, cal: page.cal) {
            return TileModel(value: tile.value, unit: tile.unit, note: tile.note, summary: tile.summary)
        }
        let amount = PageAmount(t, page)
        let days = cols.map { week.stored(on: $0.key).map { fromStored($0, scale: amount.scale) } }
        let today = thisWeek ? todayIndex.flatMap { days[$0] } : nil
        switch t.inputWord() {
        case "counter": return counter(amount, days, today)
        case "toggle": return toggle(days)
        case "rating": return rating(days, today)
        default: break
        }
        let values = zip(cols, days).map { $0.future ? nil : $1 }
        if t.hasTarget("reach"), Units.isString(g?.raw["aggregation"], "sum") { return total(amount, values, today) }
        let latest = !jsTruthy(g?.raw["aggregation"]) || Units.isString(g?.raw["aggregation"], "latest")
        let isReach = Units.isString(g?.raw["type"], "reach")
        if (isReach && (!latest || TrackerPage.latestPerDay(g))) || Units.isString(g?.raw["type"], "limit") {
            return benchmark(amount, values, today, isReach: isReach)
        }
        if Connections.countsRecords(t) { return records(amount, values, today) }
        return measurement(amount)
    }

    /// `Number(deriveGoalStatus(…)?.current) || 0`.
    var goalCurrent: Double {
        let n = page.goals.deriveGoalStatus(t, entries: entries, now: page.now).current ?? 0
        return n.isNaN ? 0 : n
    }

    func counter(_ amount: PageAmount, _ days: [Double?], _ today: Double?) -> TileModel {
        let typed = jsNumber(t.value["entry"]?.objectValue?["step"])
        let step = typed > 0 ? typed : 1
        // Filled in by another app or by Health, it takes no plus.
        let byHand = TrackerPage.filledBy(t, device: device) == nil && !t.isReadOnly
        let action = thisWeek && byHand
            ? TileActionModel(step: step, label: "Add \(JSFormat.formatNum(step, locale: page.locale)) to \(name)") : nil
        if thisWeek, let target = Kept.paceFor(t), target != 0, !target.isNaN {
            let n = today ?? 0
            let said = "\(amount.full(n)) of \(amount.withUnit(amount.short(target), of: target)) today"
            return TileModel(kind: .ring, summary: "\(name), \(said)", chart: .ring(value: n, max: target, label: said), action: action)
        }
        let values = zip(cols, days).map { $0.future ? nil : $1 }
        let total = values.reduce(0) { $0 + ($1 ?? 0) }
        let said = amount.withUnit(amount.full(total), of: total), summary = "\(name), \(said) \(scope)"
        return TileModel(kind: .bars, value: amount.full(thisWeek ? today ?? 0 : total), unit: amount.unit,
                         note: thisWeek ? "Today. \(said) this week" : "", summary: summary, chart: bars(values, label: summary),
                         action: action)
    }

    func toggle(_ days: [Double?]) -> TileModel {
        let boxes = zip(cols, days).map { col, real -> DayBoxState in
            if col.future { return .future }
            return (real ?? 0) >= 1 ? .done : col.today ? .pending : .missed
        }
        let kept = boxes.count { $0 == .done }
        if Units.isString(t.goal?.raw["type"], "streak") {
            let n = goalCurrent, text = jsNumberString(n), period = TrackerPage.streakPeriod(t.goal)
            return TileModel(kind: .boxes, value: text, unit: "\(period) streak",
                             summary: "\(name), \(text)-\(period) streak, \(kept) days done \(scope)", chart: .boxes(boxes))
        }
        let past = boxes.count { $0 != .future }
        return TileModel(kind: .boxes, value: "\(kept)", unit: "of \(pageCount(past, "day", "days"))",
                         summary: "\(name), \(kept) of \(past) days done \(scope)", chart: .boxes(boxes))
    }

    func rating(_ days: [Double?], _ today: Double?) -> TileModel {
        let range = t.value["rating"]?.objectValue
        func end(_ key: String, _ fallback: Double) -> Double {
            let n = jsNumber(range?[key])
            return n.isFinite ? n : fallback
        }
        let values = zip(cols, days).map { $0.future ? nil : $1 }
        let rated = values.compactMap { $0 }
        let mean = rated.isEmpty ? nil : jsRound(rated.reduce(0, +) / Double(rated.count) * 10) / 10
        let words = { (n: Double) in JSFormat.formatNum(n, locale: page.locale) }
        let pending = thisWeek && today == nil
        let average = mean.map { "Average \(words($0))" } ?? ""
        let nothing = rated.isEmpty ? "nothing rated" : rated.map(words).joined(separator: ", ")
        return TileModel(
            kind: .line,
            meta: GoalPace.cap([average, pending ? "not rated today" : ""].filter { !$0.isEmpty }.joined(separator: " · ")),
            metaShort: average,
            summary: "\(name), \(mean.map { "average \(words($0)) \(scope)" } ?? "nothing rated \(scope)")\(pending ? ", not rated today" : "")",
            chart: .line(TileLine(values: values, labels: labels, longLabels: longLabels, todayIndex: todayIndex, min: end("min", 1),
                                  max: end("max", 5), pending: pending, baseline: mean,
                                  label: "\(name) \(scope): \(nothing).\(pending ? " Not rated today." : "")")))
    }

    // MARK: An amount

    /// How an amount's chart says a value: with its unit, in the reader's.
    private func format(_ amount: PageAmount) -> ChartFormat {
        .measured(t, FigureOpts(), bare: false) ?? .unit(amount.unit, scale: amount.scale)
    }

    /// "14.1 km".
    private func figure(_ amount: PageAmount, _ n: Double) -> String { amount.measured(n) ?? amount.withUnit(amount.full(n), of: n) }

    /// "Monday 8.0 km, Saturday 6.1 km".
    private func dayWords(_ amount: PageAmount, _ values: [Double?]) -> String {
        let said = zip(cols, values).compactMap { col, n in n.map { "\(Self.long(col)) \(figure(amount, $0))" } }
        return said.isEmpty ? "nothing yet" : said.joined(separator: ", ")
    }

    /// A summed goal against its target.
    func total(_ amount: PageAmount, _ values: [Double?], _ today: Double?) -> TileModel {
        let g = t.goal
        let target = amount.real(g?.raw["targetValue"]), period = TrackerPage.goalScopeOf(g)
        let weekTotal = values.reduce(0) { $0 + ($1 ?? 0) }
        // Last week of a goal that isn't weekly: the week's own total, no
        // target.
        if !thisWeek, period != .week {
            return TileModel(kind: .bars, value: amount.bare(weekTotal), unit: amount.readerUnit(weekTotal),
                             summary: "\(name), \(figure(amount, weekTotal)) \(scope)",
                             chart: bars(values, format: format(amount), label: "\(name) \(scope): \(dayWords(amount, values))"))
        }
        let current = period == .week ? weekTotal : goalCurrent
        let left = max(0, jsRound((target - current) * 1000) / 1000)
        let since = period != nil ? "" : GoalPace.dayText(page.goals.countFromDay(g, agg: "sum", tracker: t), now: page.now, cal: page.cal,
                                                          locale: page.locale)
        let when = switch period {
        case .week?: scope
        case let period?: TrackerPage.scopeWords(period)
        case nil: since.isEmpty ? "so far" : "since \(since)"
        }
        let togo = period == nil || period == .week ? "" : " \(TrackerPage.scopeWords(period))"
        // What is left as its reader reads the difference.
        let leftText = amount.change(from: current, to: target)?.text ?? amount.withUnit(amount.full(left), of: left)
        // A dashed bar for it only while the gap fits in a day's.
        let fits = thisWeek && today == nil && left > 0 && (period == .week || period == .day)
        let said = FigureHelpers.measuredOf(amount.holder, current, target, viewer: page.viewer)
            ?? "\(amount.full(current)) of \(amount.withUnit(amount.short(target), of: target))"
        return TileModel(
            kind: .bars, value: amount.bare(current), unit: "of \(amount.target(target))",
            note: left > 0 ? "\(leftText) to go\(togo)" : "Goal reached\(togo)", deskNote: period == .week ? "" : nil,
            summary: "\(name), \(said) \(when)\(left > 0 ? ", \(leftText) to go" : "")",
            chart: bars(values, pending: fits ? .amount(left) : .none, format: format(amount),
                        label: "\(name) \(scope): \(dayWords(amount, values))\(left > 0 ? ". \(leftText) to go\(togo)" : "")"))
    }

    /// A target for a day, an average, or a limit.
    func benchmark(_ amount: PageAmount, _ values: [Double?], _ today: Double?, isReach: Bool) -> TileModel {
        let g = t.goal
        let target = Units.isNullish(g?.raw["targetValue"]) ? nil : amount.real(g?.raw["targetValue"])
        let period = isReach ? TrackerPage.goalScopeOf(g) : limitPeriod(g)
        let perDay = period == .day
        let mean = isReach && Units.isString(g?.raw["aggregation"], "mean")
        // Today's figure for a day's goal; else the engine's (an average, a
        // weekly limit).
        let current = !thisWeek ? values.reduce(0) { $0 + ($1 ?? 0) } : perDay && !mean ? today ?? 0 : goalCurrent
        let against = thisWeek ? target : nil
        let words = TrackerPage.scopeWords(period)
        let note = !thisWeek ? "" : mean ? (words.isEmpty ? "average" : "average \(words)") : words
        let said = against.map { target in
            FigureHelpers.measuredOf(amount.holder, current, target, viewer: page.viewer)
                ?? amount.withUnit("\(amount.full(current)) of \(amount.short(target))", of: target)
        } ?? figure(amount, current)
        return TileModel(kind: .bars, value: amount.bare(current), unit: against.map { "of \(amount.target($0))" } ?? amount.readerUnit(current),
                         note: note, summary: "\(name), \(said) \(note.isEmpty ? scope : note)",
                         chart: bars(values, format: format(amount), label: "\(name) \(scope): \(dayWords(amount, values))"))
    }

    /// A limit's day, week or month; nil for a cadence the tile has no words
    /// for.
    private func limitPeriod(_ g: Goal?) -> PageGoalScope? {
        switch Analytics.truthyString(g?.raw["cadence"]?.objectValue?["frequency"]) ?? "daily" {
        case "daily": .day
        case "weekly": .week
        case "monthly": .month
        default: nil
        }
    }

    /// Another app's records, counted: the week's bars and today's figure, as
    /// a counter draws them.
    func records(_ amount: PageAmount, _ values: [Double?], _ today: Double?) -> TileModel {
        let total = values.reduce(0) { $0 + ($1 ?? 0) }, shown = thisWeek ? today ?? 0 : total
        let said = amount.withUnit(amount.full(total), of: total), summary = "\(name), \(said) \(scope)"
        return TileModel(kind: .bars, value: amount.full(shown), unit: Connections.unitFor(t, shown),
                         note: thisWeek ? "Today. \(said) this week" : "", summary: summary, chart: bars(values, label: summary))
    }

    /// A measurement: the last reading, and this month's as a trend.
    func measurement(_ amount: PageAmount) -> TileModel {
        let end = cols[6].key, from = "\(end.prefix(7))-01"
        var month: [Double] = [], latest: Double?
        for e in entries {
            guard let day = e.pageDay, !Analytics.precedes(end, day), let real = amount.real(of: e) else { continue }
            latest = real
            if !Analytics.precedes(day, from) { month.append(real) }
        }
        guard let latest else { return TileModel(note: "Nothing logged yet", summary: "\(name), nothing logged yet") }
        var out = TileModel(value: amount.bare(latest), unit: amount.readerUnit(latest))
        if month.count >= 2, let first = month.first, let last = month.last {
            out.kind = .trend
            out.meta = changeWords(amount, first, last)
            out.chart = .trend(values: month, format: format(amount),
                               label: "\(name) this month, from \(figure(amount, first)) to \(figure(amount, last))")
        }
        out.summary = "\(name), \(figure(amount, latest))\(out.meta.isEmpty ? "" : ", \(out.meta)")"
        return out
    }

    /// "−0.4 kg this month": the change as its reader reads it, none when it
    /// prints as nothing.
    private func changeWords(_ amount: PageAmount, _ from: Double, _ to: Double) -> String {
        if let ch = amount.change(from: from, to: to) { return ch.zero ? "No change this month" : "\(ch.sign)\(ch.text) this month" }
        let d = jsRound((to - from) * 1000) / 1000
        return d == 0 ? "No change this month" : "\(d > 0 ? "+" : "−")\(amount.withUnit(amount.full(abs(d)), of: abs(d))) this month"
    }
}
