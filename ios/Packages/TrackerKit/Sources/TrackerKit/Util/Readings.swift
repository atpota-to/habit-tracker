import Foundation

// utils/readings.js (04 §1.11, §2.11, §3.6): the figure every tracker prints
// under its name, in the tracker's own voice: the reading under a name, the
// running total of a period, a tracker page's head figure, one entry's
// words, the week's figures of a number tracker, and the span an amount
// picker covers.
//
// Unit 2g wrote the head of this file, which the knot of 04, 05 and 06
// needed first: `ProjectContext` (project.js and kept.js take it) and the
// two number voices `fmtReal` and `fmtShort` (04 §2.11.1). Unit 2g2 added
// the readers.
//
// A record is read from its raw value, as the JS reads it: a word by the
// string it is (`input === 'counter'`, so an `inputMethod` that is truthy
// and no string equals no word), a figure as `Number(x) || 0` where the JS
// writes that, a rating's label by its truthiness (`labels[i] || ''`, so a
// label of `[]` is there and spells nothing). Where this is narrower than
// the JS, on purpose (none is met in a record this app writes):
// - a `scale` that is not a whole number from 0 to 6 (text such as `"2"`, a
//   boolean, a fraction, or one out of range) is read as
//   `TrackerValue.effectiveScale` (00 C-52), where the JS hands `scale || 0`
//   on as it is (`toFixed(0.5)`, `scale: true` printing `8.0`);
// - a tracker's `unit` is read as its text, as `TrackerPage.unitOf`,
//   `Connections.unitFor` and `FeedItem` read it, so a unit that is truthy
//   and spells nothing (`[]`, `[null]`, `[""]`) is none, where the JS writes
//   a space for it (`5.2  today`) and hands it on as a head's `sub`;
// - a number entry's `value` that is no number (text, a boolean, a list, an
//   object) reads as no value where the JS reads the day's value through
//   `valuesByDate` (today's figure, a picker's span, `numberWrite`), as
//   everywhere in the metric pipeline (`EntryRef.dayValue`, 04 §6 question
//   6); the sums that read `Number(x)` read it as the JS does;
// - an entry's `date` that is not a string is on no day (the JS compares a
//   number or a boolean with a day key as numbers, which never holds);
// - a word looked up in a table that names a member of `Object.prototype`
//   (a frequency of `constructor`, a result of `toString`) is in none of
//   them, where the JS finds that member;
// - a quick input that is none of the four (a number tracker whose
//   `inputMethod` is `clock`, a word this app does not know, or a value
//   that is no string) is `.value`, as `pickerBounds` already spans it; the
//   JS hands the value on.
// And where the JS throws (a dataset row's `fields` that is truthy and no
// list, a `null` among them, a project's `milestones` that is a non-empty
// string), the reading is the one for nothing there.

/// What a reader of a project needs to resolve its linked steps: the
/// trackers they may point at and those trackers' entries (05's
/// `TrackerContext`, 00 §5). JS `{ trackers, entriesByTracker, now }`.
///
/// A reader handed no context (`nil`) reads a linked step as not done and
/// warns once (`ProjectModel.missingLinkCtx`). An entry list missing from
/// `entriesByTracker` is "not loaded": a goal-carrying tracker's step then
/// reads as indeterminate, never as done.
public struct ProjectContext: Sendable, Hashable {
    public var trackers: [TrackerRef]
    public var entriesByTracker: [String: [EntryRef]]
    /// The moment a linked goal is judged at, where the reader takes it
    /// from the context (projectSteps.js#stepsModel, exportData.js). The
    /// JS reads its own clock when this is absent.
    public var now: Date?

    public init(trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:], now: Date? = nil) {
        self.trackers = trackers
        self.entriesByTracker = entriesByTracker
        self.now = now
    }
}

/// The one-tap input a number tracker takes outside a form
/// (readings.js#quickInputFor). The retired `timer` reads as `value`.
public enum QuickInput: String, Sendable, CaseIterable {
    case toggle, counter, value, rating
}

/// A tracker page's head figure (readings.js#soloFigure: `{ fig, sub }`):
/// `fig` is the figure (`1h 31m`, `14.1 of 20`), `sub` the words under it
/// (`today`, `km this week`, `steps`).
public struct SoloFigure: Sendable, Hashable {
    public var fig: String
    public var sub: String

    public init(fig: String, sub: String) {
        self.fig = fig
        self.sub = sub
    }
}

/// One period's running figure for a day's line
/// (readings.js#runningTotal: `{ text, cadence }`).
public struct RunningTotal: Sendable, Hashable {
    /// `8 of 8 today`, `14.2 of 20 that week`, `3 rows this month`; `""`
    /// for a rating.
    public var text: String
    /// The period the goal counts by: `day`, `week`, `month` or `year`.
    public var cadence: String

    public init(text: String, cadence: String) {
        self.text = text
        self.cadence = cadence
    }
}

/// A number tracker's week figures over a window's days up to today
/// (readings.js#weekNumberFigures).
public struct WeekNumberFigures: Sendable, Hashable {
    /// The days kept, and the days short of the goal; nil without a goal
    /// (an open tracker is never short of anything).
    public var kept: Int?
    public var short: Int?
    /// The window's days up to today.
    public var days: Int
    /// The figures added up, with the unit (`21.2 km`).
    public var total: String
    /// The largest figure, with the unit; nil with nothing logged.
    public var best: String?
    /// The mean to one place, with the unit: the figure a rating shows,
    /// since ratings do not add up. nil with nothing logged.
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

/// The scaled-integer span an amount picker covers for today
/// (readings.js#pickerBounds). Every figure is stored (scaled), as the
/// record holds it, and is the JS's double: for a record holding a figure
/// past what an `Int` holds (a PDS does not check this app's lexicon) the
/// span is too (`max` 1.5e308), so a picker that steps an integer converts
/// with `Int(exactly:)` and offers nothing when that is nil.
public struct PickerBounds: Sendable, Hashable {
    public var input: QuickInput
    /// Today's stored value, 0 when nothing is logged.
    public var value: Double
    /// Whether today has an entry with a value.
    public var logged: Bool
    public var min: Double
    public var max: Double
    public var step: Double
    /// The goal's per-day pace, stored: the notch to drag toward. nil for
    /// a toggle, a rating, and a tracker with no pace.
    public var target: Double?
    public var scale: Int

    public init(input: QuickInput, value: Double, logged: Bool, min: Double, max: Double, step: Double, target: Double?, scale: Int) {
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

/// How a picked amount is written for today (readings.js#numberWrite):
/// `value` is stored (scaled), `op` is what `TrackerStore.logNumber` does
/// with it.
public struct NumberWrite: Sendable, Hashable {
    /// The JS's double: the picked figure, less today's for an `.add`. For
    /// a day holding a figure past what an `Int64` holds it is too
    /// (`5 - 1e308`), and so is a fraction; hand `storedValue` on.
    public var value: Double
    public var op: CounterOp

    public init(value: Double, op: CounterOp) {
        self.value = value
        self.op = op
    }

    /// `value` as `TrackerStore.logNumber` takes it (`Int64`), nil when it
    /// is no whole number an `Int64` holds: the write is then refused, where
    /// the JS sends the double and the PDS refuses it. Never a trap.
    public var storedValue: Int64? {
        Int64(exactly: value)
    }
}

/// One live tracker with nothing logged today (readings.js#notYetToday:
/// `{ uri, name, label }`).
public struct NotYetTodayRow: Sendable, Hashable, Identifiable {
    public var uri: String
    /// Its name, or `Untitled`.
    public var name: String
    /// Its `color` as stored, nil for none.
    public var label: String?

    public var id: String { uri }

    public init(uri: String, name: String, label: String?) {
        self.uri = uri
        self.name = name
        self.label = label
    }
}

/// readings.js in one time zone and locale.
///
/// A project's linked steps are counted by `project`, whose missing-context
/// warning is written once for each caller's name (`readings.trackerReading`,
/// `readings.runningTotal`, `readings.soloFigure`, `kept.keptOnDate`): hand in
/// the app's one `ProjectModel`, so this reader shares it.
public struct Readings: Sendable {
    public let cal: JSCalendar
    public let locale: Locale
    /// Date words in `cal`'s zone and `locale`.
    public let words: DateWords
    /// Counts a project's steps, and judges a goal (`project.engine`).
    public let project: ProjectModel
    /// kept.js: whether a day was kept (`paceFor` is static).
    public let kept: Kept
    /// Day keys and weeks in `cal`'s zone.
    public let dates: Dates
    public let metrics: Metrics

    /// `words` defaults to `DateWords(locale:cal:)`; pass one only to share
    /// it, and make it with the same locale and calendar. `log` is where a
    /// project read without its context warns.
    public init(cal: JSCalendar, locale: Locale, words: DateWords? = nil, log: LogSink = .silent) {
        self.init(project: ProjectModel(cal: cal, log: log), locale: locale, words: words)
    }

    /// The same around the app's one `ProjectModel`.
    public init(project: ProjectModel, locale: Locale, words: DateWords? = nil) {
        self.cal = project.cal
        self.locale = locale
        self.words = words ?? DateWords(locale: locale, cal: project.cal)
        self.project = project
        let kept = Kept(project: project, locale: locale)
        self.kept = kept
        self.dates = kept.dates
        self.metrics = Metrics(cal: project.cal)
    }

    // MARK: - The number voices (04 §2.11.1)

    /// readings.js#fmtReal: a real number in the tracker's own voice
    /// (`14.2`, `1,250`). With `scale` above 0 it is `toFixed(min(scale, 3))`,
    /// which rounds the exact binary value and groups nothing (`1234.5` at
    /// scale 1 is `1234.5`; `1.005` at 2 is `1.00`); at scale 0 it is
    /// `formatNum`, which groups (`1,250`). `""` for nil and for what is not
    /// finite (JS `n == null || !Number.isFinite(Number(n))`).
    public func fmtReal(_ n: Double?, scale: Int = 0) -> String {
        Self.fmtReal(n, scale: scale, locale: locale)
    }

    /// `fmtReal` in `locale` alone, for a caller with no calendar to make a
    /// `Readings` from (`ChartFormat.text`): the voice reads no date.
    public static func fmtReal(_ n: Double?, scale: Int = 0, locale: Locale) -> String {
        guard let n, n.isFinite else { return "" }
        guard let digits = fixedDigits(scale) else { return JSFormat.formatNum(n, locale: locale) }
        return jsToFixed(n, digits)
    }

    /// readings.js#fmtShort: a target as short as it is true (`20`, not
    /// `20.0`): `fmtReal` with the zeros after its point dropped, and the
    /// point when nothing is left after it.
    ///
    /// 00 I-28's default is applied: the zeros are dropped from a `toFixed`
    /// figure only. In en-US that is every input the JS strips (`formatNum`
    /// never ends in a zero after its point); in a locale that groups with a
    /// full stop the JS reads `1.000` (a thousand) as `1`, and this does not
    /// (04 §6 question 2). The rule is goalText.js#fmtShort's too, and one
    /// function serves both.
    public func fmtShort(_ n: Double?, scale: Int = 0) -> String {
        guard let n else { return "" }
        return GoalText.fmtShort(n, digits: Self.fixedDigits(scale), locale: locale)
    }

    /// The decimals `toFixed` writes for `scale`: `Math.min(scale, 3)` when
    /// `scale > 0`, nil for the `formatNum` path.
    static func fixedDigits(_ scale: Int) -> Int? {
        scale > 0 ? min(scale, 3) : nil
    }

    // MARK: - The reading under a name (04 §2.11.3)

    /// readings.js#trackerReading: the reading under a tracker's name, a
    /// figure with a unit and a scope, per substrate and input method:
    ///
    ///     time                     "4h 10m this week"
    ///     list                     "3 notes this week"
    ///     dataset                  "2 sessions this week" (days with a row)
    ///     game                     "2 played · 1 won"
    ///     project                  "5 of 9 steps" (linked steps from `ctx`)
    ///     a counter                "3 of 8 today" (out of its pace), "3 today"
    ///     a toggle                 "3 of 4 done this week", "5 done this week"
    ///                              (past what a streak asks), "Not done yet today"
    ///     a rating                 "good · 4", "Not rated today"
    ///     a reach goal's figure    "14.2 of 20 km"
    ///     an amount logged today   "6.2 h today"
    ///     anything else            "71.2 kg this week" (the week's sum)
    ///
    /// A toggle counts out of the times a streak asks for, else out of the
    /// days answered in the period; with neither, nothing has been answered
    /// yet (never `0 of 0`). A connected number tracker appends ` · auto`.
    ///
    /// A project read with no `ctx` counts a linked step as not done and
    /// warns once for `readings.trackerReading`.
    public func trackerReading(_ t: TrackerRef, entries: [EntryRef], now: Date, ctx: ProjectContext?) -> String {
        let substrate = t.substrate
        let auto = substrate == .number && Connections.hasConnection(t) ? " · auto" : ""
        let week = dates.weekWindow(anchor: now, now: now)
        let thisWeek = Self.between(entries, week.cols[0].key, week.cols[6].key)
        let today = dates.dayKey(now)

        switch substrate {
        case .time?:
            return "\(DurationText.formatDurationPadded(Self.seconds(thisWeek))) this week\(auto)"
        case .list?:
            return "\(TrackerPage.plural(thisWeek.count, "note", "notes")) this week\(auto)"
        case .dataset?:
            // new Set(thisWeek.map((e) => e.value?.date)).size: dates told
            // apart by code unit.
            let days = Set(thisWeek.compactMap { $0.value["date"]?.stringValue.map { Array($0.utf16) } }).count
            return "\(TrackerPage.plural(days, "session", "sessions")) this week\(auto)"
        case .game?:
            let wins = GameAnalytics.winLossRecord(thisWeek).first { $0.label == .win }?.count ?? 0
            return "\(thisWeek.count) played · \(wins) won\(auto)"
        case .project?:
            let steps = project.projectSteps(t, ctx: ctx, where: "readings.trackerReading", now: now)
            return "\(steps.done) of \(steps.total) steps"
        default:
            break
        }

        // A number tracker, and a record of a substrate this app does not know.
        let scale = TrackerPage.scaleOf(t)
        let unit = TrackerPage.unitOf(t)
        let input = Self.inputOf(t)
        let g = t.value["goal"]?.objectValue
        let todayReal = valueOn(entries, today).map { fromStored(jsNumberOrZero($0), scale: scale) }

        if input == "counter" {
            let n = todayReal ?? 0
            if let target = Self.truthy(Kept.paceFor(t)) {
                return "\(fmtReal(n, scale: scale)) of \(fmtShort(target, scale: scale)) today\(auto)"
            }
            return "\(fmtReal(n, scale: scale)) today\(auto)"
        }
        if input == "toggle" {
            let period = Self.period(of: g)
            let scope = Metrics.periodThis[period.name] ?? "today"
            let bounds = periodBounds(period, now, now: now)
            let within = Self.between(entries, bounds.from, bounds.to)
            let done = within.filter { jsNumberOrZero($0.value["value"]) > 0 }.count
            // Out of the times a streak asks for, else out of the days
            // answered; with neither, nothing has been answered yet.
            let of = g?["type"]?.stringValue == "streak" ? Metrics.habitTarget(t) : within.count
            if of == 0 { return "Not done yet \(scope)\(auto)" }
            return done > of ? "\(done) done \(scope)\(auto)" : "\(done) of \(of) done \(scope)\(auto)"
        }
        if input == "rating" {
            guard let real = todayReal else { return "Not rated today\(auto)" }
            let word = Self.ratingWord(t, real)
            return "\(word.map { "\($0) · " } ?? "")\(fmtReal(real, scale: scale))\(auto)"
        }

        if g?["type"]?.stringValue == "reach", let stored = Self.present(g?["targetValue"]) {
            let status = project.engine.deriveGoalStatus(t, entries: entries, now: now)
            let target = fromStored(jsNumberOrZero(stored), scale: scale)
            return TrackerPage.withUnit("\(fmtReal(status.current ?? 0, scale: scale)) of \(fmtShort(target, scale: scale))", unit) + auto
        }
        if let real = todayReal { return "\(TrackerPage.withUnit(fmtReal(real, scale: scale), unit)) today\(auto)" }
        let sum = thisWeek.reduce(0.0) { $0 + (TrackerPage.realOf($1, scale: scale) ?? 0) }
        return "\(TrackerPage.withUnit(fmtReal(sum, scale: scale), unit)) this week\(auto)"
    }

    // MARK: - A period's running figure (04 §2.11.4)

    /// readings.js#runningTotal: the tracker's total in the period its goal
    /// counts by (its cadence's frequency, else the day) that `date` falls
    /// in, scoped in words: `today`, `this week` when the period holds
    /// `now`, else `that day`, `that week`.
    ///
    ///     time      "1h 31m today"
    ///     list      "2 notes that day"
    ///     dataset   "2 rows that day"
    ///     game      "3 played this week"
    ///     project   "3 of 4 steps" (linked steps from `ctx`)
    ///     a rating  ""
    ///     a toggle  "2 of 3 done this week" (out of the entries in the period)
    ///     a reach   "14.1 of 20 this week" (the latest, the mean or the sum,
    ///               as the goal aggregates)
    ///     else      "21 glasses that week"
    ///
    /// `date` is a day key, `""` for the day `now` is in. A key that is no
    /// day is an Invalid Date to the JS: its period holds no entry and is
    /// never `now`'s. A project read with no `ctx` warns once for
    /// `readings.runningTotal`.
    public func runningTotal(_ t: TrackerRef, entries: [EntryRef], date: String, now: Date, ctx: ProjectContext?) -> RunningTotal {
        let g = t.value["goal"]?.objectValue
        let period = Self.period(of: g)
        let cadence = Metrics.periodLabel[period.name] ?? "day"
        // parseDayKey(String(date || dayKey(now)))
        let day = dates.parseDayKey(date.isEmpty ? dates.dayKey(now) : date)
        let bounds = periodBounds(period, day, now: now)
        let word = JSText.utf8Equal(bounds.from, periodBounds(period, now, now: now).from)
            ? Metrics.periodThis[period.name] ?? "today"
            : "that \(Metrics.periodLabel[period.name] ?? "day")"
        let within = Self.between(entries, bounds.from, bounds.to)
        let scale = TrackerPage.scaleOf(t)

        switch t.substrate {
        case .time?:
            return RunningTotal(text: "\(DurationText.formatDurationPadded(Self.seconds(within))) \(word)", cadence: cadence)
        case .list?:
            return RunningTotal(text: "\(TrackerPage.plural(within.count, "note", "notes")) \(word)", cadence: cadence)
        case .dataset?:
            return RunningTotal(text: "\(TrackerPage.plural(within.count, "row", "rows")) \(word)", cadence: cadence)
        case .game?:
            return RunningTotal(text: "\(within.count) played \(word)", cadence: cadence)
        case .project?:
            let steps = project.projectSteps(t, ctx: ctx, where: "readings.runningTotal", now: now)
            return RunningTotal(text: "\(steps.done) of \(steps.total) steps", cadence: cadence)
        default:
            break
        }

        let input = Self.inputOf(t)
        if input == "rating" { return RunningTotal(text: "", cadence: cadence) }
        let values = within.compactMap { TrackerPage.realOf($0, scale: scale) }
        if input == "toggle" {
            let done = values.filter { $0 > 0 }.count
            return RunningTotal(text: "\(done) of \(within.isEmpty ? done : within.count) done \(word)", cadence: cadence)
        }
        let cur: Double
        switch g?["aggregation"]?.stringValue {
        case "latest": cur = values.last ?? 0
        case "mean": cur = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
        default: cur = values.reduce(0, +)
        }
        if g?["type"]?.stringValue == "reach", let stored = Self.present(g?["targetValue"]) {
            let target = fromStored(jsNumberOrZero(stored), scale: scale)
            return RunningTotal(text: "\(fmtReal(cur, scale: scale)) of \(fmtShort(target, scale: scale)) \(word)", cadence: cadence)
        }
        return RunningTotal(text: "\(TrackerPage.withUnit(fmtReal(cur, scale: scale), TrackerPage.unitOf(t))) \(word)", cadence: cadence)
    }

    // MARK: - One entry, the trackers not yet logged (04 §2.11.5)

    /// readings.js#entryText: one entry as words, for a day's line, from its
    /// feed-shaped row: a project step's title, a duration (`1h 06m`), the
    /// first words of a note (28 code units), the first text or choice a
    /// dataset row carries (24), a match result (`Won`, `Lost`, `Drew`),
    /// `Done` / `Not done`, a rating with its word, or a figure with its
    /// unit. The substrate is the row's, else the tracker's; the input
    /// method is the tracker's; the scale and the unit are the row's.
    public func entryText(_ t: TrackerRef, item: FeedItem) -> String {
        let substrate = Self.nonEmpty(item.substrate) ?? t.substrate?.rawValue
        if item.type == .milestone { return Self.nonEmpty(item.title) ?? "Step done" }
        switch substrate {
        case "time":
            return DurationText.formatDurationPadded(jsNumberOrZero(item.value))
        case "list":
            let text = Self.nonEmpty(item.title) ?? Self.nonEmpty(item.note) ?? Self.nonEmpty(item.choice) ?? "A note"
            return Self.firstWords(text, max: 28)
        case "dataset":
            // A dataset entry IS one row: name it by its first word-ish field.
            let fields = item.entry?.value["fields"]?.arrayValue ?? []
            let f = fields.first { jsTruthy($0.objectValue?["text"]) || jsTruthy($0.objectValue?["choice"]) }?.objectValue
            return Self.firstWords(jsTruthyText(f?["text"]) ?? jsTruthyText(f?["choice"]) ?? "A row", max: 24)
        case "game":
            let r = item.entry?.value["result"]
            guard jsTruthy(r) else { return "A match" }
            // RESULT_WORD[r] || r: the table is read by String(r).
            let word = jsString(r)
            return Self.resultWord[word] ?? word
        default:
            break
        }
        let scale = item.scale
        let input = Self.inputOf(t)
        let real = fromStored(jsNumberOrZero(item.value), scale: scale)
        if input == "toggle" { return real > 0 ? "Done" : "Not done" }
        if input == "rating" {
            let word = Self.ratingWord(t, real)
            return "\(word.map { "\($0) · " } ?? "")\(fmtReal(real, scale: scale))"
        }
        return TrackerPage.withUnit(fmtReal(real, scale: scale), item.unit)
    }

    /// readings.js#notYetToday: the live (not archived), non-project
    /// trackers with nothing logged today, in order.
    public func notYetToday(_ trackers: [TrackerRef], _ byTracker: [String: [EntryRef]], now: Date) -> [NotYetTodayRow] {
        let key = dates.dayKey(now)
        return trackers
            .filter { !$0.tracker.isArchived && $0.substrate != .project }
            .filter { t in TrackerPage.onDay(byTracker[t.uri] ?? [], key).isEmpty }
            .map { NotYetTodayRow(uri: $0.uri, name: jsTruthyText($0.value["name"]) ?? "Untitled", label: jsTruthyText($0.value["color"])) }
    }

    // MARK: - A page's head figure (04 §2.11.5)

    /// readings.js#soloFigure: a tracker page's head figure, or nil when
    /// there is nothing to print (never a false 0).
    ///
    /// - time: today's seconds, a running clock's `liveSeconds` with them
    ///   (`1h 31m`, `today`), so the head and the session list agree;
    /// - project: `3 of 4`, `steps` (linked steps from `ctx`; with none a
    ///   linked step reads not done, warning once for `readings.soloFigure`);
    ///   nil with no steps;
    /// - list, dataset, game: the entries from Monday to today
    ///   (`3`, `notes this week` / `rows this week` / `played this week`);
    /// - number, a reach goal with a target above 0: its figure against the
    ///   target, judged at `now` (`14.1 of 20`, `km this week`; `so far`
    ///   with no unit; `today` for a latest reading or a daily cadence);
    /// - number, else the last figure logged today (`6.2`, `h`), against a
    ///   counter's pace (`1 of 2`, `today`).
    public func soloFigure(_ t: TrackerRef, entries: [EntryRef], now: Date, liveSeconds: Double = 0, ctx: ProjectContext?) -> SoloFigure? {
        let today = dates.dayKey(now)
        let onToday = TrackerPage.onDay(entries, today)

        switch t.substrate {
        case .time?:
            let secs = Self.seconds(onToday) + jsMathMax(0, liveSeconds)
            guard secs != 0, !secs.isNaN else { return nil }
            return SoloFigure(fig: DurationText.formatDurationPadded(secs), sub: "today")
        case .project?:
            guard let steps = t.value["milestones"]?.arrayValue, !steps.isEmpty else { return nil }
            let counted = project.projectSteps(t, ctx: ctx, where: "readings.soloFigure", now: now)
            return SoloFigure(fig: "\(counted.done) of \(counted.total)", sub: "steps")
        case .list?, .dataset?, .game?:
            let from = dates.weekWindow(anchor: now, now: now).cols[0].key
            let n = Self.between(entries, from, today).count
            guard n > 0 else { return nil }
            let one = n == 1
            let word = switch t.substrate {
            case .list?: "\(one ? "note" : "notes") this week"
            case .dataset?: "\(one ? "row" : "rows") this week"
            default: "played this week"
            }
            return SoloFigure(fig: String(n), sub: word)
        default:
            break
        }

        let scale = TrackerPage.scaleOf(t)
        let unit = TrackerPage.unitOf(t)
        let status = project.engine.deriveGoalStatus(t, entries: entries, now: now)
        if status.type == "reach", let target = status.target, target.isFinite, target > 0 {
            let g = t.value["goal"]?.objectValue
            let freq = Self.period(of: g)
            let scope = g?["aggregation"]?.stringValue == "latest" || freq.exact == "daily"
                ? "today" : "this \(Metrics.periodLabel[freq.name] ?? "week")"
            return SoloFigure(fig: "\(fmtReal(status.current ?? 0, scale: scale)) of \(fmtShort(target, scale: scale))",
                              sub: "\(unit.isEmpty ? "so far" : unit) \(scope)")
        }
        guard let last = onToday.last else { return nil }
        let stored = jsNumber(last.value["value"])
        guard stored.isFinite else { return nil }
        let real = fromStored(stored, scale: scale)
        if t.value["inputMethod"]?.stringValue == "counter", let pace = Self.truthy(Kept.paceFor(t)) {
            return SoloFigure(fig: "\(fmtReal(real, scale: scale)) of \(fmtShort(pace, scale: scale))", sub: unit.isEmpty ? "today" : unit)
        }
        return SoloFigure(fig: fmtReal(real, scale: scale), sub: unit.isEmpty ? "today" : unit)
    }

    /// readings.js#figureFor: one number entry's figure: `Done` / `Not done`
    /// for a toggle, a rating's word before its figure (`good · 4`), else
    /// the figure with its unit, singular for a connected count of one
    /// (`8.0 km`, `1 post`; `Connections.unitFor`).
    public func figureFor(_ t: TrackerRef, entry: EntryRef?) -> String {
        let scale = TrackerPage.scaleOf(t)
        let method = Self.inputOf(t)
        let real = fromStored(jsNumberOrZero(entry?.value["value"]), scale: scale)
        if method == "toggle" { return real > 0 ? "Done" : "Not done" }
        if method == "rating" {
            let figure = fmtShort(real, scale: scale)
            return Self.ratingWord(t, real).map { "\($0) · \(figure)" } ?? figure
        }
        return TrackerPage.withUnit(fmtReal(real, scale: scale), Connections.unitFor(t, real))
    }

    /// readings.js#weekNumberFigures: a number tracker's figures over the
    /// window's days up to today (`Dates.weekWindow(anchor:now:)`'s week).
    /// `kept` is how many of those days `Kept.keptOnDate` says were kept,
    /// and `short` the rest; both nil without a goal. A project here is
    /// read with no context, as the JS reads it.
    public func weekNumberFigures(_ t: TrackerRef, entries: [EntryRef], window: WeekWindow, now: Date) -> WeekNumberFigures {
        let scale = TrackerPage.scaleOf(t)
        let unit = TrackerPage.unitOf(t)
        let today = dates.dayKey(now)
        let days = window.cols.filter { jsTextAtLeast(today, $0.key) }
        let inWindow = entries.filter { e in
            guard let d = e.value["date"]?.stringValue else { return false }
            return days.contains { JSText.utf8Equal($0.key, d) }
        }
        let values = inWindow.map { fromStored(jsNumberOrZero($0.value["value"]), scale: scale) }
        let total = values.reduce(0, +)
        // Math.max(...values)
        let best = values.isEmpty ? nil : values.reduce(-Double.infinity, jsMathMax)
        let mean = values.isEmpty ? nil : total / Double(values.count)

        var keptDays: Int?
        var short: Int?
        if t.hasActiveGoal {
            let n = days.filter { kept.keptOnDate(t, entries: entries, date: $0.key, now: now) == true }.count
            keptDays = n
            short = Swift.max(0, days.count - n)
        }
        return WeekNumberFigures(
            kept: keptDays, short: short, days: days.count,
            total: TrackerPage.withUnit(fmtReal(total, scale: scale), unit),
            best: best.map { TrackerPage.withUnit(fmtReal($0, scale: scale), unit) },
            mean: mean.map { TrackerPage.withUnit(fmtShort(jsRound($0 * 10) / 10, scale: Swift.max(scale, 1)), unit) },
            unit: unit)
    }

    // MARK: - The amount picker (04 §2.11.5)

    /// readings.js#quickInputFor: the one-tap input a tracker takes outside
    /// a form, or nil when it takes none: no tracker, an archived one, one
    /// that is not a number tracker (only `number` has a per-day figure),
    /// and one that logs itself. The retired `timer` reads as `.value`.
    ///
    /// "Logs itself" is `Connections.logsItself` (00 C-8), where the JS reads
    /// `hasConnection`: a tracker Apple Health fills in takes no hand
    /// logging either. A sensitive type's link is in no record, only in
    /// this device's Health state, so `healthDevice` is asked for with no
    /// default; nil is a device that keeps none.
    public static func quickInputFor(_ t: TrackerRef?, healthDevice: HealthDeviceState?) -> QuickInput? {
        guard let t, !t.tracker.isArchived, t.substrate == .number else { return nil }
        if Connections.logsItself(t, device: healthDevice?.trackers[t.uri]) { return nil }
        return inputOf(t).flatMap(QuickInput.init(rawValue:)) ?? .value
    }

    /// readings.js#pickerBounds: the scaled-integer span an amount picker
    /// covers for today, or nil when the tracker takes no quick input
    /// (`quickInputFor`). One rule for every picker:
    ///
    ///     toggle  0...1
    ///     rating  the rating's min...max (1...5 when unset), one step a point
    ///     else    the guardrails (`entry.min`, `entry.max`, numbers only)
    ///             when set; otherwise 0 up to 1.5 × the largest of the
    ///             daily pace, the best day so far, today and ten units,
    ///             grown to `ceiling` when a typed figure went past it (a
    ///             guardrail `max` is never grown); a counter steps by its
    ///             own step, everything else by its guardrail step or about
    ///             a hundredth of the span
    ///
    /// `target` is the goal's per-day pace (`Kept.paceFor`), stored: the
    /// notch to drag toward. `now` picks which day is today.
    public func pickerBounds(_ t: TrackerRef, entries: [EntryRef], ceiling: Double = 0, now: Date,
                             healthDevice: HealthDeviceState?) -> PickerBounds? {
        guard let input = Self.quickInputFor(t, healthDevice: healthDevice) else { return nil }
        let v = t.value
        let scale = TrackerPage.scaleOf(t)
        let today = valueOn(entries, dates.dayKey(now))
        let logged = today != nil
        let value = today ?? 0
        let one = Self.stored(1, scale: scale)

        switch input {
        case .toggle:
            return PickerBounds(input: input, value: value, logged: logged, min: 0, max: 1, step: 1, target: nil, scale: scale)
        case .rating:
            let r = v["rating"]?.objectValue ?? [:]
            let low = jsNumber(r["min"])
            let high = jsNumber(r["max"])
            let rmin = low.isFinite ? low : 1
            let rmax = high.isFinite ? high : 5
            return PickerBounds(input: input, value: value, logged: logged, min: Self.stored(rmin, scale: scale),
                                max: Self.stored(jsMathMax(rmax, rmin + 1), scale: scale), step: one, target: nil, scale: scale)
        case .counter, .value:
            break
        }

        let cfg = v["entry"]?.objectValue ?? [:]
        let target = Kept.paceFor(t).map { Self.stored($0, scale: scale) }
        let min = Self.finite(cfg["min"]) ?? 0
        var max: Double
        if let guardrail = Self.finite(cfg["max"]) {
            max = guardrail
        } else {
            let best = Metrics.allTimeMaxScaled(entries.map(\.dayValue))
            let base = [jsNumberOrZero(target), jsNumberOrZero(best), jsNumberOrZero(value), one * 10].reduce(-Double.infinity, jsMathMax)
            max = jsMathMax((base * 1.5).rounded(.up), jsNumberOrZero(ceiling))
        }
        if max <= min { max = min + one }
        let step: Double
        if input == .counter {
            let own = jsNumber(cfg["step"])
            let stored = Self.stored(own > 0 ? own : 1, scale: scale)
            step = stored == 0 || stored.isNaN ? 1 : stored
        } else if let own = Self.finite(cfg["step"]), own > 0 {
            step = own
        } else {
            step = jsMathMax(1, jsRound((max - min) / 100))
        }
        return PickerBounds(input: input, value: value, logged: logged, min: min, max: max, step: step, target: target, scale: scale)
    }

    /// readings.js#typedStored: a typed figure's EXACT stored value, before
    /// any picker snaps or clamps it (what the person typed is what is
    /// written): every character but `0-9 . e E + -` dropped, then read as
    /// `parseFloat` reads it, the longest prefix that is a number
    /// (`5.25 km` at scale 2 is 525, `1.2.3` is 1.2, `12e` is 12). nil when
    /// that is no finite number, and where the stored figure is past what an
    /// `Int` holds (the JS writes 1e300 there).
    public static func typedStored(_ text: String?, scale: Int = 0) -> Int? {
        let allowed = Set("0123456789.eE+-".unicodeScalars)
        var kept = String.UnicodeScalarView()
        kept.append(contentsOf: (text ?? "").unicodeScalars.filter { allowed.contains($0) })
        let n = parseFloat(String(kept))
        guard n.isFinite else { return nil }
        return toStored(n, scale: scale)
    }

    /// readings.js#nextCeiling: the picker ceiling after a write of
    /// `value`: 1.25 × it, rounded, when it went past `max`, else 0.
    public static func nextCeiling(_ value: Double, max: Double) -> Double {
        value > max ? jsRound(value * 1.25) : 0
    }

    /// readings.js#numberWrite: how a picked amount (stored) is written for
    /// today. A tracker with a summing reach goal ADDS the difference to
    /// the day's running total (`.add`); every other one SETS the day
    /// (`.set`). Hand `storedValue` and `op` to `TrackerStore.logNumber`,
    /// and write nothing when `storedValue` is nil. `now` picks today.
    public func numberWrite(_ t: TrackerRef, entries: [EntryRef], value: Double, now: Date) -> NumberWrite {
        let goal = t.value["goal"]?.objectValue
        let isSum = goal?["type"]?.stringValue == "reach" && goal?["aggregation"]?.stringValue == "sum"
        let todayStored = jsNumberOrZero(valueOn(entries, dates.dayKey(now)))
        return isSum ? NumberWrite(value: value - todayStored, op: .add) : NumberWrite(value: value, op: .set)
    }

    /// readings.js#itemReading: an AppView feed item's reading (someone
    /// else's entry): its choice, title or note for a list or a dataset
    /// row, a duration with its category, a step's title, `Done` / `Not
    /// done` for a toggle (a value of 1 or more), else the figure at full
    /// precision with its unit (`JSFormat.formatReading`). `""` for no item.
    public func itemReading(_ item: FeedItem?) -> String {
        guard let item else { return "" }
        let substrate = item.substrate
        if substrate == "list" || substrate == "dataset" {
            return Self.nonEmpty(item.choice) ?? Self.nonEmpty(item.title) ?? Self.nonEmpty(item.note)
                ?? (substrate == "dataset" ? "A row" : "A note")
        }
        if substrate == "time" {
            let d = DurationText.formatDurationPadded(jsNumberOrZero(item.value))
            return item.choice.isEmpty ? d : "\(d) · \(item.choice)"
        }
        if substrate == "project" { return Self.nonEmpty(item.title) ?? "A step" }
        if item.inputMethod == "toggle" { return jsNumberOrZero(item.value) >= 1 ? "Done" : "Not done" }
        return JSFormat.formatReading(fromStored(jsNumberOrZero(item.value), scale: item.scale), unit: item.unit, dash: "", locale: locale)
    }

    // MARK: - readings.js's own helpers (04 §2.11.2)

    /// `RESULT_WORD`: a match's result in words. readings.js's own table
    /// (game.js and checkinFlow.js keep theirs).
    static let resultWord = ["win": "Won", "loss": "Lost", "draw": "Drew"]

    /// `inputMethodOf(t) || 'value'`, as `===` compares it: the word the
    /// record holds, `value` when it holds nothing truthy, and nil for a
    /// value that is truthy and no string (`["toggle"]`, `5`), which equals
    /// no input method.
    static func inputOf(_ t: TrackerRef) -> String? {
        let v = t.value["inputMethod"]
        guard jsTruthy(v) else { return "value" }
        return v?.stringValue
    }

    /// A goal's cadence frequency as readings.js reads it
    /// (`habitPeriod`, `g?.cadence?.frequency || 'daily'`): `name` is the
    /// key the period tables are read by (`String(frequency)`); `exact` is
    /// what `===` compares, nil for a frequency that is truthy and no string,
    /// which equals no period.
    struct Period {
        let name: String
        let exact: String?
    }

    static func period(of goal: JSONObject?) -> Period {
        let frequency = goal?["cadence"]?.objectValue?["frequency"]
        guard jsTruthy(frequency) else { return Period(name: "daily", exact: "daily") }
        return Period(name: jsString(frequency), exact: frequency?.stringValue)
    }

    /// `periodBounds`: the first and last day keys of the period `day` falls
    /// in: its Monday-to-Sunday week, its month, its year, else the day
    /// itself. A nil `day` is the JS's Invalid Date, whose keys are
    /// `NaN-NaN-NaN` (a year's `NaN-01-01` and `NaN-12-31`).
    func periodBounds(_ period: Period, _ day: Date?, now: Date) -> (from: String, to: String) {
        guard let day else {
            return period.exact == "yearly" ? ("NaN-01-01", "NaN-12-31") : ("NaN-NaN-NaN", "NaN-NaN-NaN")
        }
        switch period.exact {
        case "weekly":
            let w = dates.weekWindow(anchor: day, now: now)
            return (w.cols[0].key, w.cols[6].key)
        case "monthly":
            let p = cal.parts(of: day)
            return (cal.dayKey(cal.make(p.year, p.month0, 1)), cal.dayKey(cal.make(p.year, p.month0 + 1, 0)))
        case "yearly":
            let y = cal.parts(of: day).year
            return ("\(y)-01-01", "\(y)-12-31")
        default:
            let key = cal.dayKey(day)
            return (key, key)
        }
    }

    /// `between`: the entries whose `date` is a string from `from` to `to`,
    /// compared by code unit.
    static func between(_ entries: [EntryRef], _ from: String, _ to: String) -> [EntryRef] {
        entries.filter { e in
            guard let d = e.value["date"]?.stringValue else { return false }
            return jsTextAtLeast(d, from) && jsTextAtLeast(to, d)
        }
    }

    /// The entries' seconds added up: `Number(value) || 0` each.
    static func seconds(_ entries: [EntryRef]) -> Double {
        entries.reduce(0.0) { $0 + jsNumberOrZero($1.value["value"]) }
    }

    /// `valuesByDate(entries)[key]`: the value of the last entry dated
    /// `key`, nil when there is none or it holds no number.
    func valueOn(_ entries: [EntryRef], _ key: String) -> Double? {
        metrics.valuesByDate(entries.map(\.dayValue))[key] ?? nil
    }

    /// readings.js's `ratingWord`: a rating's label for a figure,
    /// `labels[Math.round(value) - min] || ''`, with `min` 1 when the record
    /// has none that is a finite number. nil for none (the JS's `''`); a
    /// label that is truthy is there, whatever it spells, so `[]` is `""`
    /// and the reading is ` · 1` (`${word} · `). kept.js and checkinFlow.js
    /// keep their own.
    static func ratingWord(_ t: TrackerRef, _ value: Double) -> String? {
        let r = t.value["rating"]?.objectValue ?? [:]
        let labels = r["labels"]?.arrayValue ?? []
        let low = jsNumber(r["min"])
        let index = jsRound(value) - (low.isFinite ? low : 1)
        // A JS array's index is a whole number; -0 is 0.
        guard let i = Int(exactly: index), labels.indices.contains(i) else { return nil }
        return jsTruthyText(labels[i])
    }

    /// readings.js's `firstWords`: the text with each run of whitespace one
    /// space, trimmed, and cut to `max - 1` code units and `…` when it is
    /// longer than `max`. Unlike checkinFlow.js's, nothing is trimmed before
    /// the `…`. Where the cut falls inside a surrogate pair the JS keeps the
    /// lone high surrogate, which a Swift `String` cannot hold: it is
    /// dropped (`JSText.utf16Prefix`).
    static func firstWords(_ text: String, max: Int = 18) -> String {
        let s = JSText.trim(JSText.collapseWS(text))
        guard !s.isEmpty else { return "" }
        return JSText.utf16Count(s) > max ? JSText.utf16Prefix(s, max - 1) + "…" : s
    }

    /// JS `parseFloat` of a string that holds only `0-9 . e E + -`: the
    /// longest prefix that spells a decimal number (an optional sign,
    /// digits with an optional point, at least one digit, then an exponent
    /// when it has digits), NaN when there is none.
    static func parseFloat(_ text: String) -> Double {
        let b = Array(text.utf8)
        func isDigit(_ i: Int) -> Bool { i < b.count && b[i] >= UInt8(ascii: "0") && b[i] <= UInt8(ascii: "9") }
        func isSign(_ i: Int) -> Bool { i < b.count && (b[i] == UInt8(ascii: "+") || b[i] == UInt8(ascii: "-")) }
        var i = isSign(0) ? 1 : 0
        var digits = 0
        while isDigit(i) {
            i += 1
            digits += 1
        }
        if i < b.count, b[i] == UInt8(ascii: ".") {
            var j = i + 1
            var fraction = 0
            while isDigit(j) {
                j += 1
                fraction += 1
            }
            if digits + fraction > 0 { i = j }
            digits += fraction
        }
        guard digits > 0 else { return .nan }
        if i < b.count, b[i] == UInt8(ascii: "e") || b[i] == UInt8(ascii: "E") {
            var j = i + 1
            if isSign(j) { j += 1 }
            if isDigit(j) {
                while isDigit(j) { j += 1 }
                i = j
            }
        }
        return jsStringToNumber(String(decoding: b[..<i], as: UTF8.self))
    }

    /// `Math.round(x * 10 ** scale)`: scale.js#toStored as the double the
    /// JS holds (`toStored` answers nil past `Int`). `scale` is 0...6.
    static func stored(_ x: Double, scale: Int) -> Double {
        jsRound(x * Scale.pow10[Scale.clamp(scale)])
    }

    /// `Number.isFinite(x) ? x : nil`: a number the record holds as one, and
    /// finite (text is never coerced).
    static func finite(_ value: JSONValue?) -> Double? {
        guard let x = value?.doubleValue, x.isFinite else { return nil }
        return x
    }

    /// JS `x != null`: the value when the key is there and not `null`.
    static func present(_ value: JSONValue?) -> JSONValue? {
        guard let value, !value.isNull else { return nil }
        return value
    }

    /// JS truthiness of a figure: set, and neither 0 nor NaN.
    static func truthy(_ x: Double?) -> Double? {
        guard let x, x != 0, !x.isNaN else { return nil }
        return x
    }

    /// JS `x || …` of a string: the string when it is not empty.
    static func nonEmpty(_ s: String?) -> String? {
        guard let s, !s.isEmpty else { return nil }
        return s
    }
}
