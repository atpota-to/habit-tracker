// The week kept (docs/ios/port/05-utils-trackers.md §2.16; the rest of
// `src/utils/kept.js`; vectors §5.17): how many goal-carrying trackers met
// their goal on a day, a tracker's "This week" figure, and the desktop
// ledger, one row per tracker with a cell per day.
//
// A measured amount prints in its reader's units; what is kept, the pace and
// the sums stay record numbers. A workout counts its rows in its sport's
// nouns ("Done, 2 runs").
//
// `keptOnDate` reads one day of an entry list, so a list is grouped by day
// once and each day is asked with its own entries.

import Foundation

/// How many of the goals that were live on a day were met.
public struct KeptCount: Sendable, Hashable {
    public var kept: Int
    public var total: Int

    public init(kept: Int, total: Int) {
        self.kept = kept
        self.total = total
    }
}

/// What a ledger cell draws.
public enum LedgerMark: String, Sendable, CaseIterable {
    /// The day's figure on the tracker's tint.
    case figure
    case done
    /// A logged no.
    case notDone = "not-done"
    case note
    /// Today or a day gone by, with nothing logged.
    case pending, nothing
    /// A day still to come.
    case future
}

/// A column of the ledger, with how many goals were met that day.
public struct LedgerDay: Sendable, Hashable, Identifiable {
    /// The day, "2026-10-18".
    public var key: String
    /// "Sun 18".
    public var label: String
    public var today: Bool
    public var future: Bool
    public var kept: Int
    public var total: Int
    /// "2 of 6", "2 so far" on today, "" on a day to come.
    public var text: String

    public var id: String { key }

    public init(key: String, label: String, today: Bool, future: Bool, kept: Int, total: Int, text: String) {
        self.key = key
        self.label = label
        self.today = today
        self.future = future
        self.kept = kept
        self.total = total
        self.text = text
    }
}

/// One tracker's day in the ledger.
public struct LedgerCell: Sendable, Hashable, Identifiable {
    public var id: String
    public var date: String
    public var mark: LedgerMark
    /// What prints on the tint, without its unit ("8.0", "1h 06m").
    public var figure: String
    /// The day in words, with its unit; "" with nothing logged.
    public var text: String
    /// The hidden words a cell carries: a mark's name, or ", so far" after
    /// today's figure.
    public var sr: String
    /// Today, with nothing logged yet.
    public var blank: Bool
    public var future: Bool
    public var today: Bool
    /// The whole cell as one label: "Wed 16, Run: Nothing".
    public var aria: String

    public init(id: String, date: String, mark: LedgerMark, figure: String, text: String, sr: String, blank: Bool,
                future: Bool, today: Bool, aria: String) {
        self.id = id
        self.date = date
        self.mark = mark
        self.figure = figure
        self.text = text
        self.sr = sr
        self.blank = blank
        self.future = future
        self.today = today
        self.aria = aria
    }
}

/// One tracker's week in the ledger.
public struct LedgerRow: Sendable, Hashable, Identifiable {
    public var trackerUri: String
    public var name: String
    /// The tracker's stored colour id, or nil.
    public var label: String?
    /// The "This week" column (`Kept.weekSummary`).
    public var week: String
    public var cells: [LedgerCell]

    public var id: String { trackerUri }

    public init(trackerUri: String, name: String, label: String?, week: String, cells: [LedgerCell]) {
        self.trackerUri = trackerUri
        self.name = name
        self.label = label
        self.week = week
        self.cells = cells
    }
}

public extension Kept {
    private static let stillToCome = "Still to come tonight"
    private static let nothing = "Nothing"
    private static let notYet = "Not yet"

    // MARK: The day's count

    /// `keptOn(trackers, entriesByTracker, date, now)`: over the trackers with
    /// a goal that aren't archived, how many met it on one day.
    static func keptOn(_ trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], date key: String, now: Date,
                       cal: JSCalendar, viewer: UnitsViewer, log: LogSink = .silent) -> KeptCount {
        let ctx = ProjectContext(trackers: trackers, entriesByTracker: entriesByTracker)
        var count = KeptCount(kept: 0, total: 0)
        for t in trackers where !jsTruthy(t.value["archivedAt"]) && t.hasActiveGoal {
            count.total += 1
            if keptOnDate(t, entries: entriesByTracker[t.uri] ?? [], date: key, now: now, cal: cal, viewer: viewer,
                          ctx: ctx, log: log) == true { count.kept += 1 }
        }
        return count
    }

    // MARK: The ledger

    /// `ledgerDays(trackers, entriesByTracker, { window, now })`: the ledger's
    /// columns, each with its count of goals met.
    static func ledgerDays(_ trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], window: WeekWindow, now: Date,
                           cal: JSCalendar, locale: Locale, viewer: UnitsViewer, log: LogSink = .silent) -> [LedgerDay] {
        let dates = Dates(cal: cal, words: DateWords(locale: locale, cal: cal))
        let todayKey = cal.dayKey(now)
        return windowKeys(window, cal).map { key in
            let today = key == todayKey, future = Analytics.precedes(todayKey, key)
            let count = future ? KeptCount(kept: 0, total: 0)
                : keptOn(trackers, entriesByTracker: entriesByTracker, date: key, now: now, cal: cal, viewer: viewer, log: log)
            let text = count.total == 0 ? "" : today ? "\(count.kept) so far" : "\(count.kept) of \(count.total)"
            return LedgerDay(key: key, label: dates.dayName(key), today: today, future: future, kept: count.kept,
                             total: count.total, text: text)
        }
    }

    /// `ledgerRows(trackers, entriesByTracker, { window, now, ctx })`: a row
    /// per tracker, a cell per day of the window. `ctx` works out a project's
    /// linked steps; without it these trackers do.
    static func ledgerRows(_ trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], window: WeekWindow, now: Date,
                           cal: JSCalendar, locale: Locale, viewer: UnitsViewer, ctx: ProjectContext? = nil,
                           log: LogSink = .silent) -> [LedgerRow] {
        let dates = Dates(cal: cal, words: DateWords(locale: locale, cal: cal))
        let todayKey = cal.dayKey(now)
        let days = windowKeys(window, cal).map { key in
            (key: key, name: dates.dayName(key), today: key == todayKey, future: Analytics.precedes(todayKey, key))
        }
        let keys = Set(days.map(\.key)), links = ctx ?? ProjectContext(trackers: trackers, entriesByTracker: entriesByTracker)
        return trackers.map { t in
            let name = jsTruthy(t.value["name"]) ? jsString(t.value["name"]) : "Untitled"
            let entries = entriesByTracker[t.uri] ?? []
            // The few of the week, found once for its cells and what they add up to.
            let within = entries.filter { $0.value["date"]?.stringValue.map(keys.contains) ?? false }
            let byDay = byDay(within)
            let cells = days.map { day in
                let cell = day.future ? nil : cellFor(t, byDay[day.key] ?? [], viewer: viewer, locale: locale)
                let soFar = cell?.mark == .figure && day.today ? ", so far" : ""
                let missing = day.today ? stillToCome : nothing
                let text = cell?.text ?? ""
                return LedgerCell(
                    id: "\(t.uri):\(day.key)", date: day.key,
                    mark: cell?.mark ?? (day.future ? .future : day.today ? .pending : .nothing),
                    figure: cell?.figure ?? "", text: text,
                    sr: cell.map { $0.mark == .figure ? soFar : $0.text } ?? (day.future ? "" : missing),
                    blank: text.isEmpty && day.today, future: day.future, today: day.today,
                    aria: "\(day.name), \(name): \(text.isEmpty ? (day.future ? notYet : missing) : text)\(soFar)")
            }
            let week = weekSummary(t, entries: entries, within: within, window: window, now: now, cal: cal, locale: locale,
                                   viewer: viewer, ctx: links, log: log)
            return LedgerRow(trackerUri: t.uri, name: name, label: jsTruthy(t.value["color"]) ? jsString(t.value["color"]) : nil,
                             week: week, cells: cells)
        }
    }

    /// `cellFor(tracker, list)`: a day's entries as a mark, its figure and its
    /// words; nil with none.
    private static func cellFor(_ t: TrackerRef, _ day: [EntryRef], viewer: UnitsViewer,
                                locale: Locale) -> (mark: LedgerMark, figure: String, text: String)? {
        guard let last = day.last else { return nil }
        let n = day.count
        switch t.substrate {
        case .time?:
            let spent = DurationText.formatDurationPadded(day.reduce(0) { $0 + Analytics.numberOr0($1.value["value"]) })
            return (.figure, spent, spent)
        case .list?:
            return (.note, "", n == 1 ? "A note" : plural(n, "note", "notes"))
        case .dataset?:
            let rows = Workout.isWorkout(t) ? Workout.countWords(Double(n), Workout.sportEntry(of: t), locale: locale) : plural(n, "row", "rows")
            return (.done, "", n == 1 ? "Done" : "Done, \(rows)")
        case .game?, .project?, nil:
            return (.figure, "\(n)", "\(n) played")
        case .number?:
            break
        }
        let figures = Figure(t, viewer: viewer, locale: locale)
        let real = fromStored(Analytics.numberOr0(last.value["value"]), scale: figures.scale)
        switch input(t) {
        case "toggle":
            return real > 0 ? (.done, "", "Done") : (.notDone, "", "Not done")
        case "rating":
            let figure = figures.real(real), word = ratingWord(t, real)
            return (.figure, figure, word.isEmpty ? figure : "\(word) · \(figure)")
        default:
            if let measured = figures.measured(real) {
                return (.figure, figures.measured(real, FigureOpts(bare: true)) ?? "", measured)
            }
            return (.figure, figures.real(real), figures.withUnit(figures.real(real), of: real))
        }
    }

    // MARK: This week

    /// `weekSummary(tracker, entries, { window, now, ctx })`: what a tracker's
    /// row adds up to over the window's days up to today: "14.1 of 20 km",
    /// "5-day streak", "4 days at 8", "3 runs", "Average 3.3", "−0.4 kg",
    /// "2 of 4 steps". "" when there is nothing to say. `within` is those of
    /// the entries in the window, where the caller has them.
    static func weekSummary(_ t: TrackerRef?, entries: [EntryRef], within held: [EntryRef]? = nil, window: WeekWindow, now: Date,
                            cal: JSCalendar, locale: Locale, viewer: UnitsViewer, ctx: ProjectContext? = nil,
                            log: LogSink = .silent) -> String {
        guard let t else { return "" }
        if t.substrate == .project {
            let project = ProjectModel(engine: GoalEngine(cal: cal, viewer: viewer), log: log)
            let (done, total) = project.projectSteps(t, ctx: ctx, where: "kept.weekSummary", now: now)
            return total > 0 ? "\(done) of \(total) steps" : ""
        }
        let todayKey = cal.dayKey(now)
        let keys = windowKeys(window, cal).filter { !Analytics.precedes(todayKey, $0) }
        let goal = t.hasActiveGoal ? t.goal?.raw : nil
        let frequency = goal?["cadence"]?.objectValue?["frequency"]
        let daily = !jsTruthy(frequency) || Units.isString(frequency, "daily")
        let runs = daily && Units.isString(goal?["type"], "streak")
        // The entries in the window in the order they came, as the first and
        // the last reading are read.
        let inWindow = Set(keys)
        let within = (held ?? entries).filter { $0.value["date"]?.stringValue.map(inWindow.contains) ?? false }
        // Only a run reaches back past them.
        let byDay = byDay(runs ? entries : within)
        func kept(_ key: String) -> Bool {
            keptOnDate(t, entries: byDay[key] ?? [], date: key, now: now, cal: cal, viewer: viewer, ctx: ctx, log: log) == true
        }
        func keptDays() -> Int { keys.count(where: kept) }

        if runs {
            let run = dailyRun(byDay, now: now, cal: cal, kept: kept)
            if run > 0 { return "\(run)-day streak" }
        }

        let reach = goal.flatMap { Units.isString($0["type"], "reach") && !Units.isNullish($0["targetValue"]) ? $0 : nil }
        let weekly = Units.isString(frequency, "weekly")
        switch t.substrate {
        case .list?:
            return within.isEmpty ? "No notes" : plural(within.count, "note", "notes")
        case .game?:
            let won = within.count { Units.isString($0.value["result"], "win") }
            return within.isEmpty ? "" : "\(within.count) played · \(won) won"
        case .dataset?:
            if let reach, weekly, Units.isString(reach["basis"], "count") {
                return "\(within.count) of \(Readings.fmtShort(Analytics.numberOr0(reach["targetValue"]), scale: 0, locale: locale))"
            }
            if Workout.isWorkout(t) {
                return within.isEmpty ? "" : Workout.countWords(Double(within.count), Workout.sportEntry(of: t), locale: locale)
            }
            let sessions = Set(within.compactMap { $0.value["date"]?.stringValue }).count
            return sessions > 0 ? plural(sessions, "session", "sessions") : ""
        default:
            break
        }

        let isTime = t.substrate == .time
        let figures = Figure(t, viewer: viewer, locale: locale)
        let how = isTime ? "clock" : input(t)
        let values = within.map { jsNumber($0.value["value"]) }.filter(\.isFinite).map { fromStored($0, scale: isTime ? 0 : figures.scale) }
        let sum = values.reduce(0, +)

        if how == "rating" {
            guard !values.isEmpty else { return "" }
            return "Average \(Readings.fmtShort(jsRound(sum / Double(values.count) * 10) / 10, scale: 1, locale: locale))"
        }
        if let reach, how != "toggle" {
            let target = fromStored(Analytics.numberOr0(reach["targetValue"]), scale: isTime ? 0 : figures.scale)
            if weekly, Units.isString(reach["aggregation"], "sum") {
                if isTime {
                    return "\(DurationText.formatDurationPadded(sum)) of \(DurationText.formatDurationPadded(target))"
                }
                return figures.of(sum, target)
            }
            if daily {
                let n = keptDays()
                let at = isTime ? DurationText.formatDurationPadded(target) : figures.short(target)
                return "\(n > 0 ? plural(n, "day", "days") : "No days") at \(at)"
            }
        }
        if goal != nil { return "\(keptDays()) of \(plural(keys.count, "day", "days"))" }
        guard let first = values.first, let last = values.last else { return "" }
        if how == "toggle" { return "\(values.count { $0 > 0 }) of \(plural(keys.count, "day", "days"))" }
        if isTime { return DurationText.formatDurationPadded(sum) }
        if how != "value" { return figures.full(sum) }
        return values.count == 1 ? figures.full(first) : figures.change(from: first, to: last)
    }

    /// `dailyRun(tracker, entries, now, ctx)`: the days kept in a row ending
    /// today, or yesterday while today is still open.
    private static func dailyRun(_ byDay: [String: [EntryRef]], now: Date, cal: JSCalendar, kept: (String) -> Bool) -> Int {
        var day = now
        if !kept(cal.dayKey(day)) { day = cal.addingDays(-1, to: day) }
        let first = byDay.keys.reduce(cal.dayKey(day)) { Analytics.precedes($1, $0) ? $1 : $0 }
        var run = 0
        // As `habitStreak`: a day kept is one of `byDay`'s, so its count ends
        // the walk where the day before is the same day again (31 December
        // 2011 in Apia). The JS never returns there.
        while run < byDay.count, case let key = cal.dayKey(day), !Analytics.precedes(key, first), kept(key) {
            run += 1
            day = cal.addingDays(-1, to: day)
        }
        return run
    }

    // MARK: Helpers

    /// `windowKeys(window)`: its days, oldest first.
    private static func windowKeys(_ window: WeekWindow, _ cal: JSCalendar) -> [String] {
        var keys: [String] = [], day = window.start
        while day < window.end {
            keys.append(cal.dayKey(day))
            day = cal.addingDays(1, to: day)
        }
        return keys
    }

    /// The entries that name a day, each day's in the order they came.
    private static func byDay(_ entries: [EntryRef]) -> [String: [EntryRef]] {
        var days: [String: [EntryRef]] = [:]
        for e in entries {
            guard let day = e.value["date"]?.stringValue, !day.isEmpty else { continue }
            days[day, default: []].append(e)
        }
        return days
    }

    /// `inputMethodOf(tracker) || 'value'`, as stored.
    private static func input(_ t: TrackerRef) -> String {
        let raw = t.value["inputMethod"]
        return jsTruthy(raw) ? jsString(raw) : "value"
    }

    private static func plural(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n == 1 ? one : many)" }

    /// `ratingWordOf(tracker, real)`: the word its scale gives a rating.
    private static func ratingWord(_ t: TrackerRef, _ real: Double) -> String {
        let rating = t.value["rating"]?.objectValue
        let low = jsNumber(rating?["min"])
        guard let labels = rating?["labels"]?.arrayValue, let i = Int(exactly: jsRound(real) - (low.isFinite ? low : 1)),
              labels.indices.contains(i), jsTruthy(labels[i]) else { return "" }
        return jsString(labels[i])
    }

    /// How a number tracker's figures print: in its reader's units when it
    /// measures, else at its own scale with its own unit.
    private struct Figure {
        let tracker: TrackerRef
        let holder: FigureHolder
        let scale: Int
        let isMeasured: Bool
        let viewer: UnitsViewer
        let locale: Locale

        init(_ t: TrackerRef, viewer: UnitsViewer, locale: Locale) {
            tracker = t
            holder = FigureHolder(t)
            scale = Scale.clamp(t.value["scale"])
            isMeasured = t.substrate == .number && Figures.isMeasured(holder)
            self.viewer = viewer
            self.locale = locale
        }

        /// `measuredFigure(tracker, real, opts)`: nil for a free-text one.
        func measured(_ real: Double, _ opts: FigureOpts = FigureOpts()) -> String? {
            isMeasured ? Figures.measuredFigure(holder, real, opts, viewer: viewer) : nil
        }
        /// `fmtFigure(n, scale)`: every decimal, no unit.
        func real(_ n: Double) -> String { Readings.fmtReal(n, scale: Double(scale), locale: locale) }
        /// `s`, which prints `n`, with its unit ("1 post").
        func withUnit(_ s: String, of n: Double) -> String {
            let unit = Connections.unitFor(tracker, n)
            return unit.isEmpty ? s : "\(s) \(unit)"
        }

        /// "14.1 km".
        func full(_ n: Double) -> String { measured(n) ?? withUnit(real(n), of: n) }
        /// A target, as short as it is true: "20 km".
        func short(_ n: Double) -> String {
            measured(n, FigureOpts(trim: true)) ?? withUnit(Readings.fmtShort(n, scale: Double(scale), locale: locale), of: n)
        }
        /// "14.1 of 20 km".
        func of(_ n: Double, _ target: Double) -> String {
            (isMeasured ? FigureHelpers.measuredOf(holder, n, target, viewer: viewer) : nil)
                ?? withUnit("\(real(n)) of \(Readings.fmtShort(target, scale: Double(scale), locale: locale))", of: target)
        }
        /// "−0.4 kg", or "No change" when it prints as none.
        func change(from first: Double, to last: Double) -> String {
            if isMeasured, let change = FigureHelpers.measuredChange(holder, from: first, to: last, viewer: viewer) {
                return change.zero ? "No change" : "\(change.sign)\(change.text)"
            }
            let p = Scale.pow10[scale]
            let diff = jsRound((last - first) * p) / p
            return diff == 0 ? "No change" : withUnit("\(diff > 0 ? "+" : "\u{2212}")\(real(abs(diff)))", of: abs(diff))
        }
    }
}
