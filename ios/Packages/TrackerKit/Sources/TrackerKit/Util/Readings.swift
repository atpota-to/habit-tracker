// Readings (docs/ios/port/04-utils-core.md §1.10, §2.11, §3.6;
// `src/utils/readings.js`): the figure with a unit and a scope every tracker
// prints under its name ("14.2 of 20 km", "3 of 8 today", "4h 10m this
// week"), the running total of a period, a page's head figure, one entry's
// words, and the bounds an amount picker spans.
//
// NUMBERS. Computed on record numbers (stored / 10^scale). A measured amount
// (D-24) prints in the reader's units through 07's figures; free text prints
// as it always has. With a scale above 0 a figure has fixed places and no
// thousands separator ("1234.5"); a whole number groups ("1,250"). The places
// are the raw stored scale's (`scale > 0`, `Math.min(scale, 3)`), while the
// arithmetic holds it to 0…6 (`Scale.clamp`), as the JS does.
//
// RAW READS. An entry's day compares as a JS string and its number is
// `Number(value)`: `null` reads 0, an absent one no number.
//
// THE CLOCK, the calendar and the locale are passed in (C-31).

import Foundation

/// The one-tap input a number tracker takes outside a form.
public enum QuickInput: String, Sendable, Hashable, CaseIterable { case toggle, counter, value, rating }

/// A tracker page's head: "14.1 of 20" over "km this week".
public struct SoloFigure: Sendable, Hashable {
    public var fig: String
    public var sub: String

    public init(fig: String, sub: String) {
        self.fig = fig
        self.sub = sub
    }
}

/// A period's running figure for a day's line; `cadence` is "day", "week",
/// "month" or "year".
public struct RunningTotal: Sendable, Hashable {
    public var text: String
    public var cadence: String

    public init(text: String, cadence: String) {
        self.text = text
        self.cadence = cadence
    }
}

/// A number tracker's week. `kept` and `short` are nil without a goal, `best`
/// and `mean` with nothing logged.
public struct WeekNumberFigures: Sendable, Hashable {
    public var kept: Int?
    public var short: Int?
    /// The window's days up to today.
    public var days: Int
    public var total: String
    public var best: String?
    public var mean: String?
    public var unit: String

    public init(kept: Int?, short: Int?, days: Int, total: String, best: String?, mean: String?, unit: String) {
        self.kept = kept
        self.short = short
        self.days = days
        self.total = total
        self.best = best
        self.mean = mean
        self.unit = unit
    }
}

/// The scaled span an amount picker covers for today.
public struct PickerBounds: Sendable, Hashable {
    public var input: QuickInput
    /// Today's stored value, 0 with none.
    public var value: Double
    public var logged: Bool
    public var min: Double
    public var max: Double
    public var step: Double
    /// The goal's per-day pace, the notch to drag toward.
    public var target: Double?
    public var scale: Int

    public init(input: QuickInput, value: Double, logged: Bool, min: Double, max: Double, step: Double,
                target: Double?, scale: Int) {
        self.input = input
        self.value = value
        self.logged = logged
        self.min = min
        self.max = max
        self.step = step
        self.target = target
        self.scale = scale
    }
}

/// How a picked amount is written for today.
public struct NumberWrite: Sendable, Hashable {
    public var value: Double
    public var op: CounterOp

    public init(value: Double, op: CounterOp) {
        self.value = value
        self.op = op
    }
}

/// A live tracker with nothing logged today.
public struct NotYetToday: Sendable, Hashable {
    public var uri: String
    public var name: String
    /// The tracker's raw colour.
    public var label: String?

    public init(uri: String, name: String, label: String?) {
        self.uri = uri
        self.name = name
        self.label = label
    }
}

/// What a project's linked steps are read from: every tracker, their entries,
/// and what the store knows of the private parts.
public struct ProjectContext: Sendable {
    public var trackers: [TrackerRef]
    public var entriesByTracker: [String: [EntryRef]]
    /// The moment linked goals are judged at, where a reader takes none.
    public var now: Date?
    public var partsState: PartsState

    public init(trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], now: Date? = nil,
                partsState: PartsState = PartsState()) {
        self.trackers = trackers
        self.entriesByTracker = entriesByTracker
        self.now = now
        self.partsState = partsState
    }
}

public struct Readings: Sendable {
    public let cal: JSCalendar
    public let locale: Locale
    public let words: DateWords
    /// A measured tracker's figures read in this viewer's units.
    public let viewer: UnitsViewer
    /// Hears of a project read without its trackers (`missingLinkCtx`).
    public let log: LogSink

    public init(cal: JSCalendar, locale: Locale, words: DateWords, viewer: UnitsViewer, log: LogSink = .silent) {
        self.cal = cal
        self.locale = locale
        self.words = words
        self.viewer = viewer
        self.log = log
    }

    // MARK: The number voices (2.11.1)

    /// `fmtReal(n, scale)`: a real number in the tracker's own voice ("14.2",
    /// "1,250"); `""` for nil or one that isn't finite.
    public func fmtReal(_ n: Double?, scale: Int = 0) -> String {
        Self.fmtReal(n, scale: Double(scale), locale: locale)
    }

    /// `fmtShort(n, scale)`: a target as short as it is true, "20", not
    /// "20.0".
    public func fmtShort(_ n: Double?, scale: Int = 0) -> String {
        Self.fmtShort(n, scale: Double(scale), locale: locale)
    }

    /// `fmtReal` on the raw stored scale as a JS number.
    static func fmtReal(_ n: Double?, scale: Double, locale: Locale) -> String {
        guard let n, n.isFinite else { return "" }
        return scale > 0 ? jsToFixed(n, Int(min(scale, 3).rounded(.towardZero))) : JSFormat.formatNum(n, locale: locale)
    }

    /// `fmtShort` on the raw stored scale: `/\.?0+$/` dropped from a text with
    /// a `.` in it. Only `toFixed`'s text has a decimal `.` to drop from: the
    /// web strips a locale's grouping too ("1.000" to "1" in German), which
    /// I-28 has fixed here.
    static func fmtShort(_ n: Double?, scale: Double, locale: Locale) -> String {
        let text = fmtReal(n, scale: scale, locale: locale)
        guard scale > 0, text.utf8.contains(UInt8(ascii: ".")) else { return text }
        var kept = Substring(text).unicodeScalars
        guard kept.last == "0" else { return text }
        while kept.last == "0" { kept.removeLast() }
        if kept.last == "." { kept.removeLast() }
        return String(Substring(kept))
    }

    private static func withUnit(_ s: String, _ unit: String) -> String { unit.isEmpty ? s : "\(s) \(unit)" }

    // MARK: Helpers (2.11.2)

    /// A stored scale: as printed (raw) and as computed with (held to 0…6).
    struct Places {
        /// `value.scale || 0` as a JS number.
        let raw: Double
        let stored: Int

        init(_ scale: JSONValue?) {
            raw = jsTruthy(scale) ? jsNumber(scale) : 0
            stored = Scale.clamp(scale)
        }

        init(_ scale: Int) {
            raw = Double(scale)
            stored = Scale.clamp(scale)
        }

        /// `fromStored(Number(x) || 0, scale)`.
        func real(_ v: JSONValue?) -> Double { fromStored(Analytics.numberOr0(v), scale: stored) }
        func real(_ v: Double?) -> Double { fromStored(Analytics.numberOr0(v), scale: stored) }
    }

    private func real(_ n: Double?, _ p: Places) -> String { Self.fmtReal(n, scale: p.raw, locale: locale) }
    private func short(_ n: Double?, _ p: Places) -> String { Self.fmtShort(n, scale: p.raw, locale: locale) }

    /// `realOf(entry, scale)`: nil for one that isn't a finite number.
    private static func realOf(_ e: EntryRef, _ p: Places) -> Double? {
        let v = jsNumber(e.value["value"])
        return v.isFinite ? fromStored(v, scale: p.stored) : nil
    }

    private static func unit(_ t: TrackerRef) -> String { Connections.text(t.value["unit"]) }

    /// `between(entries, from, to)`: dated entries, by code unit.
    private static func between(_ entries: [EntryRef], _ span: DaySpan?) -> [EntryRef] {
        guard let span else { return [] }
        return entries.filter {
            guard case .string(let d)? = $0.value["date"] else { return false }
            return !Analytics.precedes(d, span.from) && !Analytics.precedes(span.to, d)
        }
    }

    private static func on(_ day: String, _ entries: [EntryRef]) -> [EntryRef] {
        entries.filter { Units.isString($0.value["date"], day) }
    }

    /// `valuesByDate(entries)[day]`: the day's last entry's raw value, nil for
    /// none, an absent value or a null one.
    private static func value(on day: String, _ entries: [EntryRef]) -> JSONValue? {
        let v = entries.last { Units.isString($0.value["date"], day) }?.value["value"]
        return Units.isNullish(v) ? nil : v
    }

    private static func seconds(_ entries: [EntryRef]) -> Double {
        entries.reduce(0) { $0 + Analytics.numberOr0($1.value["value"]) }
    }

    /// Inclusive day keys.
    private struct DaySpan {
        var from: String
        var to: String
    }

    private var dates: Dates { Dates(cal: cal, words: words) }

    private func week(_ now: Date) -> DaySpan { bounds("weekly", now, now) }

    /// `periodBounds(period, date, now)`: the period (a goal's cadence) a day
    /// falls in.
    private func bounds(_ period: String, _ day: Date, _ now: Date) -> DaySpan {
        let p = cal.parts(of: day)
        switch period {
        case "weekly":
            let w = dates.weekWindow(anchor: day, now: now)
            return DaySpan(from: w.cols[0].key, to: w.cols[6].key)
        case "monthly":
            return DaySpan(from: cal.dayKey(cal.make(p.year, p.month0, 1)),
                           to: cal.dayKey(cal.make(p.year, p.month0 + 1, 0)))
        case "yearly":
            return DaySpan(from: "\(p.year)-01-01", to: "\(p.year)-12-31")
        default:
            let key = cal.dayKey(day)
            return DaySpan(from: key, to: key)
        }
    }

    /// `ratingWord(tracker, value)`.
    private static func ratingWord(_ t: TrackerRef, _ value: Double) -> String {
        let r = t.value["rating"]?.objectValue
        let own = jsNumber(r?["min"])
        let i = jsRound(value) - (own.isFinite ? own : 1)
        guard let labels = r?["labels"]?.arrayValue, let at = Int(exactly: i), labels.indices.contains(at) else { return "" }
        return Connections.text(labels[at])
    }

    /// `firstWords(text, max)`.
    private static func firstWords(_ text: String, _ max: Int) -> String {
        let s = JSText.trim(JSText.collapseWS(text))
        return JSText.utf16Count(s) > max ? "\(JSText.utf16Prefix(s, max - 1))…" : s
    }

    /// The first with something in it, else `last` (JS `a || b || …`).
    private static func first(_ texts: String..., else last: String) -> String {
        texts.first { !$0.isEmpty } ?? last
    }

    private static func plural(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n == 1 ? one : many)" }

    private func steps(_ t: TrackerRef, _ ctx: ProjectContext?, _ caller: String, _ now: Date) -> (done: Int, total: Int) {
        ProjectModel(engine: GoalEngine(cal: cal, viewer: viewer), log: log)
            .projectSteps(t, ctx: ctx, where: caller, now: now)
    }

    /// `goal.type === type`.
    private static func goal(_ t: TrackerRef, _ type: String) -> JSONObject? {
        guard let g = t.goal?.raw, Units.isString(g["type"], type) else { return nil }
        return g
    }

    /// A reach's target, a real number; nil for another goal or no target.
    private static func reachTarget(_ t: TrackerRef, _ p: Places) -> Double? {
        guard let g = goal(t, "reach"), !Units.isNullish(g["targetValue"]) else { return nil }
        return p.real(g["targetValue"])
    }

    // MARK: A tracker's reading (2.11.3)

    /// `trackerReading(tracker, entries, now, ctx)`: the reading under a
    /// tracker's name, a figure with a unit and a scope. `ctx` lets a project
    /// count its linked steps.
    public func trackerReading(_ t: TrackerRef, entries: [EntryRef], now: Date, ctx: ProjectContext? = nil) -> String {
        let substrate = t.substrate
        let auto = substrate == .number && Connections.hasConnection(t) ? " · auto" : ""
        func thisWeek() -> [EntryRef] { Self.between(entries, week(now)) }
        switch substrate {
        case .time?:
            return "\(DurationText.formatDurationPadded(Self.seconds(thisWeek()))) this week"
        case .list?:
            return "\(Self.plural(thisWeek().count, "note", "notes")) this week"
        case .dataset?:
            let days = Set(thisWeek().compactMap { $0.value["date"]?.stringValue.map(CodeUnits.init) }).count
            return "\(Self.plural(days, "session", "sessions")) this week"
        case .game?:
            let played = thisWeek()
            let wins = GameAnalytics.winLossRecord(played).first { $0.label == .win }?.count ?? 0
            return "\(played.count) played · \(wins) won"
        case .project?:
            let (done, total) = steps(t, ctx, "readings.trackerReading", now)
            return "\(done) of \(total) steps"
        case .number?, nil:
            break
        }

        let p = Places(t.value["scale"])
        let holder = FigureHolder(t)
        let today = Self.value(on: cal.dayKey(now), entries).map(p.real)
        switch t.inputMethod {
        case .counter?:
            let figure = real(today ?? 0, p)
            guard let target = Kept.paceFor(t), target != 0, !target.isNaN else { return "\(figure) today\(auto)" }
            return "\(figure) of \(short(target, p)) today\(auto)"
        case .toggle?:
            let period = Metrics.habitPeriod(t)
            let scope = Metrics.periodThis[period] ?? "today"
            let within = Self.between(entries, bounds(period, now, now))
            let kept = within.count { Analytics.numberOr0($0.value["value"]) > 0 }
            // Out of the times a streak asks for, else out of the days
            // answered; with neither, nothing has been answered yet.
            let of = Self.goal(t, "streak") == nil ? within.count : Metrics.habitTarget(t)
            if of == 0 { return "Not done yet \(scope)\(auto)" }
            return kept > of ? "\(kept) done \(scope)\(auto)" : "\(kept) of \(of) done \(scope)\(auto)"
        case .rating?:
            guard let today else { return "Not rated today\(auto)" }
            let word = Self.ratingWord(t, today)
            return "\(word.isEmpty ? "" : "\(word) · ")\(real(today, p))\(auto)"
        default:
            break
        }

        if let target = Self.reachTarget(t, p) {
            let status = GoalEngine(cal: cal, viewer: viewer).deriveGoalStatus(t, entries: entries, now: now)
            let current = status.current ?? 0
            let text = FigureHelpers.measuredOf(holder, current, target, viewer: viewer)
                ?? Self.withUnit("\(real(current, p)) of \(short(target, p))", Connections.unitFor(t, target))
            return "\(text)\(auto)"
        }
        func figure(_ n: Double) -> String {
            Figures.measuredFigure(holder, n, viewer: viewer) ?? Self.withUnit(real(n, p), Connections.unitFor(t, n))
        }
        if let today { return "\(figure(today)) today\(auto)" }
        let sum = thisWeek().reduce(0) { $0 + (Self.realOf($1, p) ?? 0) }
        return "\(figure(sum)) this week\(auto)"
    }

    // MARK: A period's running figure (2.11.4)

    /// `runningTotal(tracker, entries, date, now, ctx)`: the tracker's total
    /// in the period its goal counts by, scoped in words: "8 of 8 today",
    /// "14.2 of 20 that week". `date` is a day key; `""` is today.
    public func runningTotal(_ t: TrackerRef, entries: [EntryRef], date: String, now: Date,
                             ctx: ProjectContext? = nil) -> RunningTotal {
        let period = Metrics.habitPeriod(t)
        let cadence = Metrics.periodLabel[period] ?? "day"
        let span = (date.isEmpty ? now : dates.parseDayKey(date)).map { bounds(period, $0, now) }
        let word = span?.from == bounds(period, now, now).from ? Metrics.periodThis[period] ?? "today" : "that \(cadence)"
        let within = Self.between(entries, span)
        func said(_ text: String) -> RunningTotal { RunningTotal(text: "\(text) \(word)", cadence: cadence) }
        switch t.substrate {
        case .time?: return said(DurationText.formatDurationPadded(Self.seconds(within)))
        case .list?: return said(Self.plural(within.count, "note", "notes"))
        case .dataset?: return said(Self.plural(within.count, "row", "rows"))
        case .game?: return said("\(within.count) played")
        case .project?:
            let (done, total) = steps(t, ctx, "readings.runningTotal", now)
            return RunningTotal(text: "\(done) of \(total) steps", cadence: cadence)
        case .number?, nil:
            break
        }

        if t.inputMethod == .rating { return RunningTotal(text: "", cadence: cadence) }
        let p = Places(t.value["scale"])
        let values = within.compactMap { Self.realOf($0, p) }
        if t.inputMethod == .toggle {
            let done = values.count { $0 > 0 }
            return said("\(done) of \(within.isEmpty ? done : within.count) done")
        }
        let aggregation = t.goal?.raw["aggregation"]
        let sum = values.reduce(0, +)
        let current = Units.isString(aggregation, "latest") ? values.last ?? 0
            : Units.isString(aggregation, "mean") ? (values.isEmpty ? 0 : sum / Double(values.count)) : sum
        // A measured amount reads in the reader's units; a counter never
        // measures, so it keeps its own shape.
        let holder = FigureHolder(t)
        if let target = Self.reachTarget(t, p) {
            let measured = Figures.measuredFigure(holder, current, FigureOpts(bare: true), viewer: viewer)
            guard let measured else { return said("\(real(current, p)) of \(short(target, p))") }
            let of = Figures.measuredFigure(holder, target, FigureOpts(trim: true, bare: true), viewer: viewer) ?? ""
            return said("\(measured) of \(of)")
        }
        return said(Figures.measuredFigure(holder, current, viewer: viewer)
            ?? Self.withUnit(real(current, p), Connections.unitFor(t, current)))
    }

    // MARK: Entries in words (2.11.5)

    /// `entryText(tracker, item)`: one entry as words, for a day's line:
    /// "5.2 km", "1h 06m", "Done", the first words of a note.
    public func entryText(_ t: TrackerRef, item: FeedItem) -> String {
        if item.type == .milestone { return Self.first(item.title, else: "Step done") }
        let own = item.substrate.flatMap { $0.isEmpty ? nil : $0 }
        switch own.map(Substrate.init(rawValue:)) ?? t.substrate {
        case .time?:
            return DurationText.formatDurationPadded(Analytics.numberOr0(item.value))
        case .list?:
            return Self.firstWords(Self.first(item.title, item.note, item.choice, else: "A note"), 28)
        case .dataset?:
            // A form's entry is one row: name it by its first word-ish field.
            let row = (item.entry?.value["fields"]?.arrayValue ?? []).lazy.compactMap(\.objectValue)
                .first { jsTruthy($0["text"]) || jsTruthy($0["choice"]) }
            return Self.firstWords(Self.first(Connections.text(row?["text"]), Connections.text(row?["choice"]),
                                              else: "A row"), 24)
        case .game?:
            let result = Connections.text(item.entry?.value["result"])
            return result.isEmpty ? "A match" : Self.resultWord[result] ?? result
        default:
            break
        }
        let p = Places(item.scale)
        let n = p.real(item.value)
        switch t.inputMethod {
        case .toggle?: return n > 0 ? "Done" : "Not done"
        case .rating?:
            let word = Self.ratingWord(t, n)
            return "\(word.isEmpty ? "" : "\(word) · ")\(real(n, p))"
        default:
            return Figures.measuredFigureStored(FigureHolder(t), item.value.map(JSONValue.double), viewer: viewer)
                ?? Self.withUnit(real(n, p), item.unit)
        }
    }

    private static let resultWord = ["win": "Won", "loss": "Lost", "draw": "Drew"]

    /// `notYetToday(trackers, entriesByTracker, now)`: the live trackers with
    /// nothing logged today, a project never among them.
    public func notYetToday(_ trackers: [TrackerRef], _ byTracker: [String: [EntryRef]], now: Date) -> [NotYetToday] {
        let today = cal.dayKey(now)
        return trackers.compactMap { t in
            guard !jsTruthy(t.value["archivedAt"]), t.substrate != .project else { return nil }
            let entries = Analytics.codeUnitLookup(byTracker, t.uri) ?? []
            guard !entries.contains(where: { Units.isString($0.value["date"], today) }) else { return nil }
            return NotYetToday(uri: t.uri, name: Self.first(Connections.text(t.value["name"]), else: "Untitled"),
                               label: Analytics.truthyString(t.value["color"]))
        }
    }

    /// `soloFigure(tracker, entries, now, liveSeconds, ctx)`: a tracker page's
    /// head figure, nil when there is nothing to print (never a false 0). A
    /// running clock's `liveSeconds` count toward today.
    public func soloFigure(_ t: TrackerRef, entries: [EntryRef], now: Date, liveSeconds: Double = 0,
                           ctx: ProjectContext? = nil) -> SoloFigure? {
        let today = cal.dayKey(now)
        switch t.substrate {
        case .time?:
            let secs = Self.seconds(Self.on(today, entries)) + max(0, liveSeconds)
            return secs == 0 || secs.isNaN ? nil : SoloFigure(fig: DurationText.formatDurationPadded(secs), sub: "today")
        case .project?:
            guard t.value["milestones"]?.arrayValue?.isEmpty == false else { return nil }
            let (done, total) = steps(t, ctx, "readings.soloFigure", now)
            return SoloFigure(fig: "\(done) of \(total)", sub: "steps")
        case let substrate? where substrate != .number:
            let n = Self.between(entries, DaySpan(from: week(now).from, to: today)).count
            if n == 0 { return nil }
            let word = substrate == .game ? "played"
                : substrate == .list ? (n == 1 ? "note" : "notes") : (n == 1 ? "row" : "rows")
            return SoloFigure(fig: String(n), sub: "\(word) this week")
        default:
            break
        }

        let p = Places(t.value["scale"])
        let unit = Self.unit(t)
        let holder = FigureHolder(t)
        func bare(_ n: Double, trim: Bool? = nil) -> String? {
            Figures.measuredFigure(holder, n, FigureOpts(trim: trim, bare: true), viewer: viewer)
        }
        let status = GoalEngine(cal: cal, viewer: viewer).deriveGoalStatus(t, entries: entries, now: now)
        if JSText.utf8Equal(status.type, "reach"), let target = status.target, target.isFinite, target > 0 {
            let goal = t.goal?.raw
            let frequency = Self.first(Connections.text(goal?["cadence"]?.objectValue?["frequency"]), else: "daily")
            let scope = Units.isString(goal?["aggregation"], "latest") || frequency == "daily"
                ? "today" : "this \(Metrics.periodLabel[frequency] ?? "week")"
            let current = status.current ?? 0
            if let figure = bare(current) {
                return SoloFigure(fig: "\(figure) of \(bare(target, trim: true) ?? "")",
                                  sub: "\(Figures.figureUnit(holder, viewer: viewer)) \(scope)")
            }
            return SoloFigure(fig: "\(real(current, p)) of \(short(target, p))",
                              sub: "\(unit.isEmpty ? "so far" : unit) \(scope)")
        }
        guard let last = Self.on(today, entries).last else { return nil }
        let stored = jsNumber(last.value["value"])
        guard stored.isFinite else { return nil }
        let n = fromStored(stored, scale: p.stored)
        let sub = unit.isEmpty ? "today" : unit
        if t.inputMethod == .counter, let pace = Kept.paceFor(t), pace != 0, !pace.isNaN {
            return SoloFigure(fig: "\(real(n, p)) of \(short(pace, p))", sub: sub)
        }
        if let figure = bare(n) { return SoloFigure(fig: figure, sub: Figures.figureUnit(holder, viewer: viewer)) }
        return SoloFigure(fig: real(n, p), sub: sub)
    }

    /// `figureFor(tracker, entry)`: one number entry's figure: "Done",
    /// "good · 4", "5.2 km".
    public func figureFor(_ t: TrackerRef, entry: EntryRef?) -> String {
        let p = Places(t.value["scale"])
        let stored = entry?.value["value"]
        let n = p.real(stored)
        switch t.inputMethod {
        case .toggle?: return n > 0 ? "Done" : "Not done"
        case .rating?:
            let word = Self.ratingWord(t, n)
            return word.isEmpty ? short(n, p) : "\(word) · \(short(n, p))"
        default:
            let measured = Figures.measuredFigureStored(FigureHolder(t), stored, viewer: viewer) ?? ""
            return measured.isEmpty ? Self.withUnit(real(n, p), Connections.unitFor(t, n)) : measured
        }
    }

    /// `weekNumberFigures(tracker, entries, win, now)`: a number tracker's
    /// figures over a window's days up to today. Ratings don't add up, so
    /// their `mean` is the one to show.
    public func weekNumberFigures(_ t: TrackerRef, entries: [EntryRef], window: WeekWindow, now: Date) -> WeekNumberFigures {
        let p = Places(t.value["scale"])
        let today = cal.dayKey(now)
        let days = window.cols.map(\.key).filter { !Analytics.precedes(today, $0) }
        let values = entries.compactMap { e -> Double? in
            guard case .string(let d)? = e.value["date"], days.contains(where: { JSText.utf8Equal($0, d) }) else { return nil }
            return p.real(e.value["value"])
        }
        let total = values.reduce(0, +)
        let best = values.max()
        let mean = values.isEmpty ? nil : total / Double(values.count)
        let kept = t.hasActiveGoal ? days.count { day in
            Kept.keptOnDate(t, entries: entries, date: day, now: now, cal: cal, viewer: viewer, log: log) == true
        } : nil
        let short = kept.map { max(0, days.count - $0) }
        let holder = FigureHolder(t)
        if Figures.isMeasured(holder) {
            func figure(_ n: Double) -> String { Figures.measuredFigure(holder, n, viewer: viewer) ?? "" }
            return WeekNumberFigures(kept: kept, short: short, days: days.count, total: figure(total),
                                     best: best.map(figure), mean: mean.map(figure),
                                     unit: Figures.figureUnit(holder, viewer: viewer))
        }
        let unit = Self.unit(t)
        let places = WorkoutRoute.jsMax(p.raw, 1)
        return WeekNumberFigures(
            kept: kept, short: short, days: days.count, total: Self.withUnit(real(total, p), Connections.unitFor(t, total)),
            best: best.map { Self.withUnit(real($0, p), Connections.unitFor(t, $0)) },
            mean: mean.map { Self.withUnit(Self.fmtShort(jsRound($0 * 10) / 10, scale: places, locale: locale), unit) },
            unit: unit)
    }

    // MARK: Picking an amount

    /// `quickInputFor(tracker)`: the one-tap input a tracker takes, nil when
    /// it takes none: a connected one logs itself, an archived one refuses,
    /// and only a number tracker has a per-day figure. An input that isn't a
    /// number's (the retired `timer`, an unknown word) reads as an amount,
    /// which is how the JS treats each.
    public static func quickInputFor(_ t: TrackerRef?) -> QuickInput? {
        guard let t, !jsTruthy(t.value["archivedAt"]), t.substrate == .number, !Connections.hasConnection(t) else { return nil }
        return t.inputMethod.flatMap { QuickInput(rawValue: $0.rawValue) } ?? .value
    }

    /// `pickerBounds(tracker, entries, { ceiling, now })`: the scaled span an
    /// amount picker covers for today; nil when the tracker takes no quick
    /// input. The guardrails when set; otherwise 0 up to 1.5 × the largest of
    /// the daily pace, the best day so far, today and ten units, grown to
    /// `ceiling` when a typed figure went past it.
    public func pickerBounds(_ t: TrackerRef, entries: [EntryRef], ceiling: Double = 0, now: Date) -> PickerBounds? {
        guard let input = Self.quickInputFor(t) else { return nil }
        let places = Scale.clamp(t.value["scale"])
        let today = Self.value(on: cal.dayKey(now), entries)
        let value = today.map { jsNumber($0) } ?? 0
        /// `toStored(x, scale)`, a JS number.
        func stored(_ n: Double) -> Double { jsRound(n * Scale.pow10[places]) }
        /// `toStored(x, scale) || 1`.
        func step(_ n: Double) -> Double {
            let s = stored(n)
            return s == 0 || s.isNaN ? 1 : s
        }
        func bounds(_ min: Double, _ max: Double, step: Double, target: Double? = nil) -> PickerBounds {
            PickerBounds(input: input, value: value, logged: today != nil, min: min, max: max, step: step, target: target,
                         scale: places)
        }
        if input == .toggle { return bounds(0, 1, step: 1) }
        if input == .rating {
            let r = t.value["rating"]?.objectValue
            func end(_ raw: JSONValue?, _ missing: Double) -> Double {
                let n = jsNumber(raw)
                return n.isFinite ? n : missing
            }
            let low = end(r?["min"], 1)
            return bounds(stored(low), stored(max(end(r?["max"], 5), low + 1)), step: step(1))
        }
        let guardrails = t.value["entry"]?.objectValue
        /// `Number.isFinite(x)`: a JSON number, never a string of one.
        func number(_ key: String) -> Double? {
            guardrails?[key]?.doubleValue.flatMap { $0.isFinite ? $0 : nil }
        }
        let one = step(1)
        let target = Kept.paceFor(t).map(stored)
        let low = number("min") ?? 0
        var high: Double
        if let own = number("max") {
            high = own
        } else {
            let best = entries.reduce(0) { max($0, Analytics.numberOr0($1.value["value"])) }
            let base = [Analytics.numberOr0(target), best, Analytics.numberOr0(value), one * 10].max() ?? 0
            high = max((base * 1.5).rounded(.up), Analytics.numberOr0(ceiling))
        }
        if high <= low { high = low + one }
        let by: Double
        if input == .counter {
            let own = jsNumber(guardrails?["step"])
            by = step(own > 0 ? own : 1)
        } else if let own = number("step"), own > 0 {
            by = own
        } else {
            by = max(1, jsRound((high - low) / 100))
        }
        return bounds(low, high, step: by, target: target)
    }

    /// `typedStored(text, scale)`: a typed figure as its exact scaled value,
    /// before any picker snaps or clamps it; nil when it isn't a number.
    public static func typedStored(_ text: String?, scale: Int) -> Int? {
        let kept = (text ?? "").utf8.filter { b in
            (0x30 ... 0x39).contains(b) || [0x2E, 0x65, 0x45, 0x2B, 0x2D].contains(b)
        }
        return parseFloatPrefix(kept).flatMap { toStored($0, scale: scale) }
    }

    /// `parseFloat` over a text of digits, `.`, `e`, `E` and signs: the longest
    /// prefix that is a number ("1.2.3" is 1.2, "12e" is 12); nil for none.
    private static func parseFloatPrefix(_ s: [UInt8]) -> Double? {
        var i = 0
        func digits() -> Int {
            let from = i
            while i < s.count, (0x30 ... 0x39).contains(s[i]) { i += 1 }
            return i - from
        }
        func sign() {
            if i < s.count, s[i] == UInt8(ascii: "+") || s[i] == UInt8(ascii: "-") { i += 1 }
        }
        sign()
        var count = digits()
        if i < s.count, s[i] == UInt8(ascii: ".") {
            i += 1
            count += digits()
        }
        guard count > 0 else { return nil }
        var end = i
        if i < s.count, s[i] | 0x20 == UInt8(ascii: "e") {
            i += 1
            sign()
            if digits() > 0 { end = i }
        }
        let n = jsNumber(string: String(decoding: s[..<end], as: UTF8.self))
        return n.isFinite ? n : nil
    }

    /// `nextCeiling(value, max)`: the picker's ceiling after a write of
    /// `value`: 1.25 × it when it went past `max`, else 0.
    public static func nextCeiling(_ value: Double, max: Double) -> Double {
        value > max ? jsRound(value * 1.25) : 0
    }

    /// `numberWrite(tracker, entries, value, now)`: how a picked amount is
    /// written for today: a summing reach adds the difference to the day's
    /// running total, every other tracker sets the day.
    public func numberWrite(_ t: TrackerRef, entries: [EntryRef], value: Double, now: Date) -> NumberWrite {
        guard let goal = Self.goal(t, "reach"), Units.isString(goal["aggregation"], "sum") else {
            return NumberWrite(value: value, op: .set)
        }
        let today = Self.value(on: cal.dayKey(now), entries)
        return NumberWrite(value: value - (jsTruthy(today) ? jsNumber(today) : 0), op: .add)
    }

    // MARK: Someone else's entry

    /// `itemReading(item)`: a feed item's reading: the words for a note or a
    /// row, a duration with its category, a step's title, "Done", else the
    /// figure with its unit. The owner's own unit reads only for the owner.
    public func itemReading(_ item: FeedItem?) -> String {
        guard let item else { return "" }
        let substrate = item.substrate.flatMap(Substrate.init(rawValue:))
        switch substrate {
        case .list?, .dataset?:
            return Self.first(item.choice, item.title, item.note, else: substrate == .dataset ? "A row" : "A note")
        case .time?:
            let duration = DurationText.formatDurationPadded(Analytics.numberOr0(item.value))
            return item.choice.isEmpty ? duration : "\(duration) · \(item.choice)"
        case .project?:
            return Self.first(item.title, else: "A step")
        default:
            break
        }
        if item.inputMethod.map({ JSText.utf8Equal($0, "toggle") }) == true {
            return Analytics.numberOr0(item.value) >= 1 ? "Done" : "Not done"
        }
        let stored = item.value.map(JSONValue.double)
        return Figures.measuredFigureStored(FigureHelpers.itemTracker(item.figureFields), stored, viewer: viewer)
            ?? JSFormat.formatReading(Places(item.scale).real(item.value), unit: item.unit, dash: "", locale: locale)
    }
}
