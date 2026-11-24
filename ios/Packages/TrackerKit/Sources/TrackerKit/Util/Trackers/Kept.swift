import Foundation

// utils/kept.js (05 §1.16, §2.16): a tracker's per-day benchmark, whether
// its goal was met on a given day, how many goal-carrying trackers were, and
// the week as one row per tracker for the desktop ledger (spec §5 Ledger,
// artboard DD1).
//
// A project's day reads its steps through `ProjectModel.projectSteps`, so a
// project whose linked goals are met reads as kept (data-map §7.1). The
// ledger is one row per tracker with a cell per day, plus the per-day kept
// count (`ledgerDays`) and the "This week" column (`weekSummary`), in the
// spec's voice (`1h 06m`, `Nothing`, `Still to come tonight`).
//
// A record is read from its raw value, as the JS reads it: a word by the
// string it is (`g.type === 'limit'`), a figure as `Number(x) || 0` where
// the JS writes that. The scale is `TrackerValue.effectiveScale` (00 C-52).
// A word that names a member of `Object.prototype` (a frequency of
// `constructor`) is in none of the tables here, where the JS finds that
// member.

/// keptOn's `{ kept, total }`: how many of the live, goal-carrying
/// trackers met their goal on a day, out of how many.
public struct KeptCount: Sendable, Hashable {
    public var kept: Int
    public var total: Int

    public init(kept: Int, total: Int) {
        self.kept = kept
        self.total = total
    }
}

/// One day column of the ledger with its kept count
/// (kept.js#ledgerDays: `{ key, label, today, future, kept, total, text }`).
public struct LedgerDay: Sendable, Hashable, Identifiable {
    public var key: String
    /// `Mon 12`.
    public var label: String
    public var today: Bool
    public var future: Bool
    /// 0 of 0 on a day to come.
    public var kept: Int
    public var total: Int
    /// `2 of 6`, `2 so far` on today, `""` with no goal-carrying tracker.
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

/// What a ledger cell draws (kept.js#ledgerRows' `mark`). 10's Ledger
/// primitive draws it as its own `LedgerCellContent` (00 §5).
public enum LedgerMark: String, Sendable, CaseIterable {
    /// `figure` printed on the tint.
    case figure
    /// A check.
    case done
    /// A logged no.
    case notDone = "not-done"
    /// A note icon.
    case note
    /// A day still to come.
    case future
    /// Today, with nothing logged yet.
    case pending
    /// A day gone by with nothing logged.
    case nothing
}

/// One day of one tracker's ledger row.
public struct LedgerCell: Sendable, Hashable, Identifiable {
    /// `<tracker uri>:<day key>`.
    public var id: String
    public var date: String
    public var mark: LedgerMark
    /// What the tint prints, with no unit (`8.0`, `1h 06m`); `""` for an
    /// icon or an empty cell.
    public var figure: String
    /// The day in words with its unit (`8.0 km`, `Done, 2 rows`); `""`
    /// when nothing was logged.
    public var text: String
    /// The hidden words a cell carries: its text when it shows an icon,
    /// `, so far` after today's figure, `Nothing`, `Still to come tonight`.
    public var sr: String
    /// Today, with nothing logged yet.
    public var blank: Bool
    public var future: Bool
    public var today: Bool
    /// The whole cell as one label: `Wed 16, Run: Nothing`.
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

/// One tracker's row of the ledger (kept.js#ledgerRows: `{ id,
/// trackerUri, name, label, week, cells }`).
public struct LedgerRow: Sendable, Hashable, Identifiable {
    /// The tracker's URI.
    public var id: String
    public var trackerUri: String
    /// Its name, or `Untitled`.
    public var name: String
    /// Its `color` as stored, nil for none.
    public var label: String?
    /// The "This week" column (`weekSummary`).
    public var week: String
    public var cells: [LedgerCell]

    public init(id: String, trackerUri: String, name: String, label: String?, week: String, cells: [LedgerCell]) {
        self.id = id
        self.trackerUri = trackerUri
        self.name = name
        self.label = label
        self.week = week
        self.cells = cells
    }
}

/// kept.js in one time zone and locale.
///
/// A project's linked steps are counted by `project`, whose
/// missing-context warning is written once for each caller's name: hand
/// in the app's one `ProjectModel`, so this reader shares it.
public struct Kept: Sendable {
    public let project: ProjectModel
    public let locale: Locale
    /// Day keys and day words in the project model's zone.
    public let dates: Dates

    public init(project: ProjectModel, locale: Locale) {
        self.project = project
        self.locale = locale
        self.dates = Dates(cal: project.cal, locale: locale)
    }

    public init(cal: JSCalendar, locale: Locale, log: LogSink = .silent) {
        self.init(project: ProjectModel(cal: cal, log: log), locale: locale)
    }

    public var cal: JSCalendar { project.cal }

    // MARK: - The ledger's words (verbatim)

    /// `STILL_TO_COME`: today, with nothing logged yet.
    public static let stillToCome = "Still to come tonight"
    /// `NOTHING`: a day gone by with nothing logged.
    public static let nothing = "Nothing"
    /// `NOT_YET`: a day to come.
    public static let notYet = "Not yet"

    /// The days in a period of a cadence, for spreading a summed target
    /// over them (`monthly: 30` here, where the goal words use 30.4).
    static let perDay: [String: Double] = ["daily": 1, "weekly": 7, "monthly": 30, "yearly": 365]

    // MARK: - The benchmark

    /// kept.js#paceFor: the per-day benchmark a tracker's goal sets, in
    /// REAL units (seconds for time): a reach target spread over its
    /// cadence when it sums (Run's weekly 20 km sum is 20 / 7), a limit's
    /// cap, a range's ceiling, a streak's times per period
    /// (`Metrics.habitTarget`). nil without a goal, and for a reach or a
    /// limit with no `targetValue` or a range with no `max`.
    ///
    /// The spread comes from the CADENCE, not `period`: a `period: week`
    /// goal with no cadence is per day. The scale is the tracker's for a
    /// number tracker, else 0.
    public static func paceFor(_ t: TrackerRef?) -> Double? {
        guard let t, let g = t.value["goal"]?.objectValue, let type = g["type"], !type.isNull else { return nil }
        let tScale = t.substrate == .number ? TrackerPage.scaleOf(t) : 0
        // { daily: 1, … }[g.cadence?.frequency || 'daily'] || 1
        let frequency = jsTruthyText(g["cadence"]?.objectValue?["frequency"]) ?? "daily"
        let per = perDay[frequency] ?? 1
        switch type.stringValue {
        case "reach":
            guard let target = present(g["targetValue"]) else { return nil }
            let real = fromStored(jsNumberOrZero(target), scale: tScale)
            return g["aggregation"]?.stringValue == "sum" ? real / per : real
        case "limit":
            return present(g["targetValue"]).map { fromStored(jsNumberOrZero($0), scale: tScale) }
        case "range":
            return present(g["max"]).map { fromStored(jsNumberOrZero($0), scale: tScale) }
        case "streak":
            return Double(Metrics.habitTarget(t))
        default:
            return nil
        }
    }

    /// JS `x != null`: the value when the key is there and not `null`.
    private static func present(_ value: JSONValue?) -> JSONValue? {
        guard let value, !value.isNull else { return nil }
        return value
    }

    /// JS truthiness of a pace: set, and neither 0 nor NaN.
    private static func truthy(_ pace: Double?) -> Double? {
        guard let pace, pace != 0, !pace.isNaN else { return nil }
        return pace
    }

    // MARK: - Was it kept

    /// kept.js#keptOnDate: was a tracker's goal met ON one local day (a day
    /// key)? nil when it has no goal.
    ///
    /// - A project is kept when every step is done, its linked steps read
    ///   from `ctx` (without one a linked step reads not done, and
    ///   `ProjectModel.missingLinkCtx` warns once for `kept.keptOnDate`).
    /// - A time tracker sums the day's seconds; a list, a dataset or a game
    ///   counts the day's entries. A limit is kept at or under its cap,
    ///   anything else at or over the pace (more than 0 with none).
    /// - A number tracker reads the day's last entry: a limit is kept at or
    ///   under its cap (nothing logged counts as 0); with nothing logged it
    ///   is not kept; a range holds the figure between its ends; a toggle
    ///   is a yes; anything else is at or over the pace (more than 0 with
    ///   none).
    ///
    /// `now` is the moment a linked step's goal is judged at (the JS hands
    /// the goal engine no moment there, so its own clock decides).
    public func keptOnDate(_ t: TrackerRef, entries: [EntryRef], date key: String, now: Date, ctx: ProjectContext? = nil) -> Bool? {
        guard t.hasActiveGoal else { return nil }
        return keptOnDay(t, TrackerPage.onDay(entries, key), pace: Self.paceFor(t), now: now, ctx: ctx)
    }

    /// `keptOnDate` once `onDay` has run: `day` is the day's entries in
    /// their order, `pace` the tracker's `paceFor`. The readers that judge
    /// many days of one tracker go through `judge`, which groups the
    /// entries by day once (`EntryDays`).
    private func keptOnDay(_ t: TrackerRef, _ day: [EntryRef], pace: Double?, now: Date, ctx: ProjectContext?) -> Bool? {
        guard t.hasActiveGoal else { return nil }
        let g = t.value["goal"]?.objectValue ?? [:]
        let type = g["type"]?.stringValue

        switch t.substrate {
        case .project?:
            let steps = project.projectSteps(t, ctx: ctx, where: "kept.keptOnDate", now: now)
            return steps.total > 0 && steps.done == steps.total
        case .time?:
            let secs = day.reduce(0.0) { $0 + jsNumberOrZero($1.value["value"]) }
            if type == "limit" { return secs <= (pace ?? .infinity) }
            return Self.truthy(pace).map { secs >= $0 } ?? (secs > 0)
        case .list?, .dataset?, .game?:
            let n = Double(day.count)
            if type == "limit" { return n <= (pace ?? .infinity) }
            return Self.truthy(pace).map { n >= $0 } ?? (n > 0)
        default:
            // A number tracker, and a record of a substrate this app does not know.
            let scale = TrackerPage.scaleOf(t)
            let v = day.last.flatMap { TrackerPage.realOf($0, scale: scale) }
            if type == "limit" { return (v ?? 0) <= (pace ?? .infinity) }
            guard let v else { return false }
            if type == "range" {
                let min = Self.present(g["min"]).map { fromStored(jsNumberOrZero($0), scale: scale) } ?? -.infinity
                let max = Self.present(g["max"]).map { fromStored(jsNumberOrZero($0), scale: scale) } ?? .infinity
                return v >= min && v <= max
            }
            if t.value["inputMethod"]?.stringValue == "toggle" { return v > 0 }
            return Self.truthy(pace).map { v >= $0 } ?? (v > 0)
        }
    }

    /// `keptOnDate` of the local day `date` falls on.
    public func keptOnDate(_ t: TrackerRef, entries: [EntryRef], date: Date, now: Date, ctx: ProjectContext? = nil) -> Bool? {
        keptOnDate(t, entries: entries, date: dates.dayKey(date), now: now, ctx: ctx)
    }

    /// kept.js#keptOn: over the live (not archived), goal-carrying trackers
    /// on one day, how many were kept. A project's linked steps read from
    /// these trackers and entries.
    public func keptOn(_ trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], date key: String, now: Date) -> KeptCount {
        let ctx = ProjectContext(trackers: trackers, entriesByTracker: entriesByTracker)
        var count = KeptCount(kept: 0, total: 0)
        for t in trackers where !t.tracker.isArchived && t.hasActiveGoal {
            count.total += 1
            if keptOnDate(t, entries: entriesByTracker[t.uri] ?? [], date: key, now: now, ctx: ctx) == true { count.kept += 1 }
        }
        return count
    }

    /// `keptOnDate` of one tracker for many days, its entries grouped by
    /// day and its pace read once (a scan of every entry for each day
    /// judged would cost the days times the entries). The same answer as
    /// `keptOnDate(t, entries:, date:, now:, ctx:)` for each key.
    private func judge(_ t: TrackerRef, entries: [EntryRef], now: Date, ctx: ProjectContext?) -> (String) -> Bool? {
        guard t.hasActiveGoal else { return { _ in nil } }
        let days = EntryDays(entries)
        let pace = Self.paceFor(t)
        return { key in self.keptOnDay(t, days[key], pace: pace, now: now, ctx: ctx) }
    }

    /// `keptOn` of the local day `date` falls on.
    public func keptOn(_ trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], date: Date, now: Date) -> KeptCount {
        keptOn(trackers, entriesByTracker: entriesByTracker, date: dates.dayKey(date), now: now)
    }

    // MARK: - The week

    /// kept.js#weekSummary: a tracker's "This week" figure, what its row
    /// adds up to over the window's days up to today, in the spec's voice
    /// (artboard DD1). `""` when there is nothing to say.
    ///
    ///     a project                      "2 of 4 steps" (linked steps from `ctx`)
    ///     a daily streak goal            "5-day streak" (when the run is not 0)
    ///     a list                         "2 notes", "No notes"
    ///     a game                         "3 played · 1 won"
    ///     a dataset row count per week   "2 of 3"
    ///     a dataset, no count goal       "2 sessions"
    ///     a rating                       "Average 3.3"
    ///     a weekly sum (number or time)  "14.1 of 20 km", "2h 06m of 3h"
    ///     a daily target                 "4 days at 8", "No days at 30m"
    ///     any other goal                 "4 of 6 days"
    ///     a toggle, no goal              "4 of 7 days"
    ///     a measurement, no goal         "−0.4 kg" (first to last), "71.2 kg", "No change"
    ///     an amount or a time, no goal   the total: "21 glasses", "4h 31m"
    ///
    /// `window` is any span (`Dates.weekWindow`'s week, in the app); its
    /// days are walked as `setDate` walks them. nil reads no days.
    public func weekSummary(_ t: TrackerRef?, entries: [EntryRef], window: WeekWindow?, now: Date, ctx: ProjectContext? = nil) -> String {
        guard let t else { return "" }
        let todayKey = dates.dayKey(now)
        let keys = windowKeys(window).filter { jsTextAtLeast(todayKey, $0) }
        // inWin.has(e?.value?.date): a date of the same code units as a key.
        let within = entries.filter { e in
            guard let d = e.value["date"]?.stringValue else { return false }
            return keys.contains { JSText.utf8Equal($0, d) }
        }
        let substrate = t.substrate
        let g: JSONObject? = t.hasActiveGoal ? t.value["goal"]?.objectValue : nil
        let type = g?["type"]?.stringValue
        // g?.cadence?.frequency || 'daily', compared with `===`: a frequency
        // that is no string is no period.
        let frequency = g?["cadence"]?.objectValue?["frequency"]
        let freq: String? = jsTruthy(frequency) ? frequency?.stringValue : "daily"
        func keptDays() -> Int {
            let kept = judge(t, entries: entries, now: now, ctx: ctx)
            return keys.filter { kept($0) == true }.count
        }

        if substrate == .project {
            let steps = project.projectSteps(t, ctx: ctx, where: "kept.weekSummary", now: now)
            return steps.total != 0 ? "\(steps.done) of \(steps.total) steps" : ""
        }
        if type == "streak", freq == "daily" {
            let n = dailyRun(entries, kept: judge(t, entries: entries, now: now, ctx: ctx), now: now)
            if n > 0 { return "\(n)-day streak" }
        }
        if substrate == .list { return within.isEmpty ? "No notes" : TrackerPage.plural(within.count, "note", "notes") }
        if substrate == .game {
            let won = within.filter { $0.value["result"]?.stringValue == "win" }.count
            return within.isEmpty ? "" : "\(within.count) played · \(won) won"
        }
        if substrate == .dataset {
            if type == "reach", g?["basis"]?.stringValue == "count", freq == "weekly", let target = Self.present(g?["targetValue"]) {
                return "\(within.count) of \(fmtShort(jsNumberOrZero(target), scale: 0))"
            }
            let sessions = Set(within.compactMap { $0.value["date"]?.stringValue }).count
            return sessions > 0 ? TrackerPage.plural(sessions, "session", "sessions") : ""
        }

        let isTime = substrate == .time
        let scale = isTime ? 0 : TrackerPage.scaleOf(t)
        let unit = isTime ? "" : TrackerPage.unitOf(t)
        let input = isTime ? "clock" : jsTruthyText(t.value["inputMethod"]) ?? "value"
        let values = within.compactMap { TrackerPage.realOf($0, scale: scale) }
        let duration = DurationText.formatDurationPadded
        func fmt(_ n: Double) -> String {
            isTime ? duration(n) : TrackerPage.withUnit(fmtShort(n, scale: scale), unit)
        }
        let sum = values.reduce(0, +)

        if input == "rating" {
            guard !values.isEmpty else { return "" }
            return "Average \(fmtShort(jsRound(sum / Double(values.count) * 10) / 10, scale: 1))"
        }
        if type == "reach", let stored = Self.present(g?["targetValue"]), input != "toggle" {
            let target = fromStored(jsNumberOrZero(stored), scale: scale)
            if freq == "weekly", g?["aggregation"]?.stringValue == "sum" {
                return isTime ? "\(duration(sum)) of \(duration(target))"
                    : TrackerPage.withUnit("\(fmtFigure(sum, scale: scale)) of \(fmtShort(target, scale: scale))", unit)
            }
            if freq == "daily" {
                let n = keptDays()
                return "\(n > 0 ? TrackerPage.plural(n, "day", "days") : "No days") at \(fmt(target))"
            }
        }
        if g != nil { return "\(keptDays()) of \(TrackerPage.plural(keys.count, "day", "days"))" }
        if input == "toggle" {
            let done = values.filter { $0 > 0 }.count
            return values.isEmpty ? "" : "\(done) of \(TrackerPage.plural(keys.count, "day", "days"))"
        }
        guard let first = values.first else { return "" }
        if input == "value", !isTime {
            if values.count == 1 { return TrackerPage.withUnit(fmtFigure(first, scale: scale), unit) }
            // Math.round((last - first) * 10 ** scale) / 10 ** scale
            let p = Scale.pow10[scale]
            let diff = jsRound((values[values.count - 1] - first) * p) / p
            if diff == 0 { return "No change" }
            return TrackerPage.withUnit("\(diff > 0 ? "+" : "\u{2212}")\(fmtFigure(abs(diff), scale: scale))", unit)
        }
        return isTime ? duration(sum) : TrackerPage.withUnit(fmtFigure(sum, scale: scale), unit)
    }

    /// kept.js's `dailyRun`: the run of kept days ending today, or
    /// yesterday while today is still open, as the goal engine counts a
    /// daily streak but from `now`. It counts back no further than the
    /// earliest entry's day (a `date` that is a string; the JS compares
    /// another truthy value too, which no record holds). `kept` is the
    /// tracker's `judge`.
    private func dailyRun(_ entries: [EntryRef], kept: (String) -> Bool?, now: Date) -> Int {
        var d = now
        if kept(dates.dayKey(d)) != true { d = cal.addingDays(-1, to: d) }
        var first = dates.dayKey(d)
        for e in entries {
            if let date = e.value["date"]?.stringValue, !date.isEmpty, jsTextAfter(first, date) { first = date }
        }
        var n = 0
        while true {
            let key = dates.dayKey(d)
            guard jsTextAtLeast(key, first), kept(key) == true else { break }
            n += 1
            let before = cal.addingDays(-1, to: d)
            // At the first moment a JS date holds there is no day before.
            guard before < d else { break }
            d = before
        }
        return n
    }

    /// kept.js's `windowKeys`: the day keys of a span, oldest first, from
    /// its start a `setDate` day at a time while before its end.
    func windowKeys(_ window: WeekWindow?) -> [String] {
        guard let window else { return [] }
        var keys: [String] = []
        var d = window.start
        while d < window.end {
            keys.append(dates.dayKey(d))
            let next = cal.addingDays(1, to: d)
            // At the last moment a JS date holds there is no day after.
            guard next > d else { break }
            d = next
        }
        return keys
    }

    // MARK: - The ledger

    /// kept.js#ledgerDays: the ledger's day columns with the per-day kept
    /// count: how many of the live, goal-carrying trackers met their goal
    /// that day (`2 of 6`), `so far` on today (`2 so far`), nothing on a
    /// day to come.
    public func ledgerDays(_ trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], window: WeekWindow?, now: Date) -> [LedgerDay] {
        let todayKey = dates.dayKey(now)
        // keptOn for each day, with each tracker's entries grouped once.
        let ctx = ProjectContext(trackers: trackers, entriesByTracker: entriesByTracker)
        let judges = trackers.filter { !$0.tracker.isArchived && $0.hasActiveGoal }
            .map { judge($0, entries: entriesByTracker[$0.uri] ?? [], now: now, ctx: ctx) }
        return windowKeys(window).map { key in
            let today = JSText.utf8Equal(key, todayKey)
            let future = jsTextAfter(key, todayKey)
            let count = future ? KeptCount(kept: 0, total: 0)
                : KeptCount(kept: judges.filter { $0(key) == true }.count, total: judges.count)
            let text = count.total != 0 ? (today ? "\(count.kept) so far" : "\(count.kept) of \(count.total)") : ""
            return LedgerDay(key: key, label: dates.dayName(key), today: today, future: future, kept: count.kept, total: count.total, text: text)
        }
    }

    /// kept.js#ledgerRows: the ledger as one row per tracker, in order, a
    /// cell per day of the window, and the row's "This week" figure.
    ///
    /// A cell holds the day as it stands (`LedgerCell`). `ctx` resolves a
    /// project's linked steps, these trackers and entries when nil. With no
    /// window there are no rows.
    public func ledgerRows(_ trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], window: WeekWindow?, now: Date,
                           ctx: ProjectContext? = nil) -> [LedgerRow] {
        guard let window else { return [] }
        let todayKey = dates.dayKey(now)
        let days = windowKeys(window)
        let links = ctx ?? ProjectContext(trackers: trackers, entriesByTracker: entriesByTracker)
        return trackers.map { t in
            let name = jsTruthyText(t.value["name"]) ?? "Untitled"
            let entries = entriesByTracker[t.uri] ?? []
            let byDay = EntryDays(entries)
            let cells = days.map { key -> LedgerCell in
                let future = jsTextAfter(key, todayKey)
                let today = JSText.utf8Equal(key, todayKey)
                let c = future ? nil : cellFor(t, byDay[key])
                let mark = c?.mark ?? (future ? .future : today ? .pending : .nothing)
                let text = c?.text ?? ""
                let sr = c.map { $0.mark == .figure ? (today ? ", so far" : "") : $0.text }
                    ?? (future ? "" : today ? Self.stillToCome : Self.nothing)
                let said = text.isEmpty ? (future ? Self.notYet : today ? Self.stillToCome : Self.nothing) : text
                let soFar = c?.mark == .figure && today ? ", so far" : ""
                return LedgerCell(id: "\(t.uri):\(key)", date: key, mark: mark, figure: c?.figure ?? "", text: text, sr: sr,
                                  blank: text.isEmpty && today, future: future, today: today,
                                  aria: "\(dates.dayName(key)), \(name): \(said)\(soFar)")
            }
            let week = weekSummary(t, entries: entries, window: window, now: now, ctx: links)
            return LedgerRow(id: t.uri, trackerUri: t.uri, name: name, label: jsTruthyText(t.value["color"]), week: week, cells: cells)
        }
    }

    /// kept.js's `cellFor`: one day's cell from its entries, nil when
    /// nothing was logged. A time tracker prints the day's sum; a list a
    /// note; a dataset a check; a game, and anything else that is no number
    /// tracker, its count played. A number tracker reads its last entry: a
    /// toggle is a check or a logged no, a rating prints its figure after
    /// its label, anything else its figure with the unit in words.
    private func cellFor(_ t: TrackerRef, _ list: [EntryRef]) -> (mark: LedgerMark, figure: String, text: String)? {
        guard let last = list.last else { return nil }
        let n = list.count
        switch t.substrate {
        case .time?:
            let d = DurationText.formatDurationPadded(list.reduce(0.0) { $0 + jsNumberOrZero($1.value["value"]) })
            return (.figure, d, d)
        case .list?:
            return (.note, "", n == 1 ? "A note" : TrackerPage.plural(n, "note", "notes"))
        case .dataset?:
            return (.done, "", n == 1 ? "Done" : "Done, \(TrackerPage.plural(n, "row", "rows"))")
        case .number?:
            break
        default:
            return (.figure, "\(n)", "\(n) played")
        }
        let scale = TrackerPage.scaleOf(t)
        let real = fromStored(jsNumberOrZero(last.value["value"]), scale: scale)
        let input = jsTruthyText(t.value["inputMethod"]) ?? "value"
        if input == "toggle" { return real > 0 ? (.done, "", "Done") : (.notDone, "", "Not done") }
        let figure = fmtFigure(real, scale: scale)
        if input == "rating" {
            let word = Self.ratingWordOf(t, real)
            return (.figure, figure, (word.isEmpty ? "" : "\(word) · ") + figure)
        }
        return (.figure, figure, TrackerPage.withUnit(figure, TrackerPage.unitOf(t)))
    }

    /// kept.js's `ratingWordOf`: a rating's label for a figure,
    /// `labels[Math.round(real) - min]` with `min` 1 when the record has
    /// none; `""` for none.
    static func ratingWordOf(_ t: TrackerRef, _ real: Double) -> String {
        let r = t.value["rating"]?.objectValue ?? [:]
        let labels = r["labels"]?.arrayValue ?? []
        let low = jsNumber(r["min"])
        let index = jsRound(real) - (low.isFinite ? low : 1)
        // A JS array's index is a whole number; -0 is 0.
        guard let i = Int(exactly: index), labels.indices.contains(i) else { return "" }
        return jsTruthyText(labels[i]) ?? ""
    }

    // MARK: - Figures

    /// kept.js's `fmtFigure`: `""` for nil and for what is not finite;
    /// `toFixed(min(scale, 3))` above scale 0, which groups nothing;
    /// `formatNum` at 0, which does (readings.js#fmtReal's rule).
    func fmtFigure(_ n: Double?, scale: Int) -> String {
        guard let n, n.isFinite else { return "" }
        guard let digits = Readings.fixedDigits(scale) else { return JSFormat.formatNum(n, locale: locale) }
        return jsToFixed(n, digits)
    }

    /// kept.js's `fmtShort`: a target as short as it is true (`20`, not
    /// `20.0`): `fmtFigure` with the zeros after its point dropped, and the
    /// point when nothing is left after it. As readings.js's, the zeros are
    /// dropped from a `toFixed` figure only (00 I-28).
    func fmtShort(_ n: Double, scale: Int) -> String {
        GoalText.fmtShort(n, digits: Readings.fixedDigits(scale), locale: locale)
    }
}

/// A tracker's entries by day: `TrackerPage.onDay(entries, key)` for every
/// key at once, each day's entries in their order. A day is the `date` text
/// told apart by code unit (`===`), as `onDay` compares it; an entry whose
/// `date` is no string is on no day.
struct EntryDays {
    private var byDate = JSStringMap<[EntryRef]>()

    init(_ entries: [EntryRef]) {
        for e in entries {
            guard let date = e.value["date"]?.stringValue else { continue }
            byDate.update(date, default: []) { $0.append(e) }
        }
    }

    /// The entries dated `key`, `[]` for none.
    subscript(_ key: String) -> [EntryRef] {
        byDate[key] ?? []
    }
}
