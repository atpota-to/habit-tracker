// The line under a tracker's name in the list, and its metrics under that
// (docs/ios/port/05-utils-trackers.md §2.13.2, §2.13.3;
// `src/utils/boardTiles.js#rowReading`, `#metricLines`; vectors §5.9): "14.1
// of 20 km this week · 3 km behind the pace · off your profile".

import Foundation

public extension BoardTiles {
    /// `rowReading(tracker, entries, opts)`: a figure with its unit and its
    /// scope, its goal's pace (D-30), then what fills it in and who can see
    /// it when that isn't public ("Not rated yet · off your profile").
    ///
    /// - Parameters:
    ///   - ctx: a project's linked trackers, and whether the private parts
    ///     are read.
    ///   - running: the store's clock, on any tracker.
    ///   - device: the tracker's entry in this device's Health links; one
    ///     Health fills in reads `automatic`, as a connected one does.
    static func rowReading(_ t: TrackerRef, _ entries: [EntryRef], now: Date, ctx: ProjectContext? = nil, running: RunningClock? = nil,
                           liveSeconds: Int? = nil, device: HealthDeviceEntry?, viewer: UnitsViewer, cal: JSCalendar,
                           locale: Locale) -> String {
        let page = PageReader(now: now, cal: cal, locale: locale, viewer: viewer)
        if jsTruthy(t.value["archivedAt"]) {
            return JSText.trim("Archived \(page.dates.shortDate(JSText.utf16Prefix(jsString(t.value["archivedAt"]), 10)))")
        }
        let base = RowReader(t: t, entries: entries, page: page, ctx: ctx, running: running, liveSeconds: liveSeconds ?? 0).figure()
        var bits = [base, TrackerPage.paceClause(t, entries, now: now, cal: cal, locale: locale, partsState: ctx?.partsState, line: base,
                                                 viewer: viewer)]
        // Books and Films are logged by hand through their sheet.
        if Connections.logsItself(t, device: device), Library.libraryOf(t) == nil { bits.append("automatic") }
        switch TrackerPage.visibilityOf(t).kind {
        case .offProfile: bits.append("off your profile")
        case .space: bits.append("private space")
        case .public: break
        }
        return bits.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// `metricLines(tracker, entries, opts)`: a tracker's metrics as small
    /// lines under its row: the first `max`, then how many are folded. One
    /// that repeats the row's own figure is left out (one fact, one place),
    /// and so is a broken one. nil when there is none to show: no metrics, an
    /// archived tracker, a workout with nothing logged, or entries not loaded
    /// (nil), which isn't "nothing this week".
    ///
    /// - Parameter wait: a line whose figure can't be worked out yet, or on
    ///   this device: one over a private column whose values aren't read.
    static func metricLines(_ t: TrackerRef, _ entries: [EntryRef]?, now: Date, cal: JSCalendar, locale: Locale,
                            running: RunningClock? = nil, liveSeconds: Int = 0, max: Int = 3, wait: ((MetricDef) -> Bool)? = nil,
                            viewer: UnitsViewer) -> TrackerRowDetails? {
        guard let entries, !jsTruthy(t.value["archivedAt"]) else { return nil }
        let list = TrackerMetrics.metricsOf(t)
        if list.isEmpty || TrackerPage.noWorkoutsYet(t, entries) { return nil }
        let live = running.flatMap { clock in
            JSText.utf8Equal(clock.trackerUri, t.uri) ? LiveSession(seconds: Double(liveSeconds), category: clock.category) : nil
        }
        let metrics = PageReader(now: now, cal: cal, locale: locale, viewer: viewer).metrics
        let row = TrackerPage.figureSpec(t, entries, now: now, cal: cal, locale: locale, where: .row, running: running, viewer: viewer)
        var seen: Set<String> = []
        var lines: [TrackerRowDetails.Line] = []
        let derived = metrics.deriveMetrics(t, entries, now: now, live: live, viewer: viewer, bars: false)
        for (i, (metric, d)) in zip(list, derived).enumerated() {
            if d.broken || TrackerPage.repeatsFigure(row, metric) || wait?(metric) == true { continue }
            let key = !d.key.isEmpty && !seen.contains(d.key) ? d.key : "\(d.key.isEmpty ? "metric" : d.key)-\(i)"
            seen.insert(key)
            var text = d.text
            if text.isEmpty {
                let nothing = TrackerPage.metricNothingWords(d.label, d.period.flatMap(MetricPeriod.init(rawValue:)) ?? .all)
                text = nothing.prefix(1).lowercased() + nothing.dropFirst()
            }
            lines.append(.init(id: key, label: d.label, text: text, target: d.targetWords.isEmpty ? nil : d.targetWords))
        }
        guard !lines.isEmpty else { return nil }
        let shown = Swift.max(0, max), folded = lines.count - shown
        return TrackerRowDetails(lines: Array(lines.prefix(shown)), more: folded > 0 ? "and \(folded) more" : nil)
    }
}

// MARK: - Reading one row

/// `rowFigure(tracker, entries, …)`: the figure with its scope.
private struct RowReader {
    let t: TrackerRef
    let entries: [EntryRef]
    let page: PageReader
    let ctx: ProjectContext?
    let running: RunningClock?
    let liveSeconds: Int

    func figure() -> String {
        switch t.substrate {
        case .project?:
            let rows = TrackerPage.steps(t, page, ctx)
            return rows.isEmpty ? "No steps yet" : "\(rows.count(where: \.done)) of \(rows.count) steps"
        case .time?: return clock()
        case .list?:
            let words = TrackerPage.listWords(t)
            if let last = entries.latestDay { return "Last \(words.one) \(page.lastDayWord(last))" }
            return words.none.hasSuffix(".") ? String(words.none.dropLast()) : words.none
        case .dataset?:
            return TrackerPage.workoutRowWords(t, entries, now: page.now, cal: page.cal, locale: page.locale, context: ctx,
                                               viewer: page.viewer) ?? sessions()
        case .game?:
            let week = page.inWeek(entries), won = week.count { Units.isString($0.value["result"], "win") }
            return "\(week.count) played this week\(week.isEmpty ? "" : " · \(won) won")"
        case .number?, nil: return number()
        }
    }

    private func clock() -> String {
        if let running, JSText.utf8Equal(running.trackerUri, t.uri) {
            return "Running · \(DurationText.formatDurationPadded(Double(max(0, liveSeconds))))"
        }
        let today = entries.reduce(0) { page.isToday($1) ? $0 + $1.pageNumber : $0 }
        if today != 0 { return "\(DurationText.formatDurationPadded(today)) today" }
        let week = page.inWeek(entries).reduce(0) { $0 + $1.pageNumber }
        return week == 0 ? "Nothing this week" : "\(DurationText.formatDurationPadded(week)) this week"
    }

    private func sessions() -> String {
        let n = Set(page.inWeek(entries).compactMap(\.pageDay)).count, g = t.goal
        if Units.isString(g?.raw["type"], "streak"), TrackerPage.frequency(g) == .week {
            return "\(n) of \(pageCount(TrackerPage.timesPerPeriod(g), "session", "sessions")) this week"
        }
        return "\(pageCount(n, "session", "sessions")) this week"
    }

    private func number() -> String {
        // Books and Films with no goal: the head's figure, "5 books this
        // year".
        if t.goal == nil, Library.libraryOf(t) != nil {
            return Library.libraryRowWords(t, entries: entries, now: page.now, cal: page.cal)
        }
        let amount = PageAmount(t, page)
        let today = entries.stored(on: page.today).map { fromStored($0, scale: amount.scale) }
        switch t.inputWord() {
        case "counter":
            let n = amount.full(today ?? 0)
            guard let target = Kept.paceFor(t), target != 0, !target.isNaN else { return "\(amount.withUnit(n)) today" }
            return "\(n) of \(amount.withUnit(amount.short(target)))"
        case "toggle": return toggle(today)
        case "rating":
            guard let today else { return "Not rated yet" }
            let word = ratingWord(today)
            return "\(word.isEmpty ? "" : "\(word) · ")\(amount.short(today)) today"
        default: break
        }
        if t.hasTarget("reach") { return reach(amount, today) }
        // Counting records from another app reads as a count: today's.
        if Connections.countsRecords(t) {
            return "\(amount.withUnit(amount.full(today ?? 0), Connections.unitFor(t, today ?? 0))) today"
        }
        guard let last = entries.last(where: { $0.pageDay != nil && amount.real(of: $0) != nil }), let real = amount.real(of: last) else {
            return "Nothing logged yet"
        }
        let day = page.lastDayWord(last.pageDay)
        let said = amount.measured(real) ?? amount.withUnit(amount.full(real))
        return day == "today" || day == "yesterday" ? "\(said) \(day)" : "\(said) on \(day)"
    }

    private var goalCurrent: Double {
        let n = page.goals.deriveGoalStatus(t, entries: entries, now: page.now).current ?? 0
        return n.isNaN ? 0 : n
    }

    private func toggle(_ today: Double?) -> String {
        if Units.isString(t.goal?.raw["type"], "streak") {
            let n = goalCurrent
            if n > 0 { return "\(jsNumberString(n))-\(TrackerPage.frequency(t.goal) == .week ? "week" : "day") streak" }
        }
        if (today ?? 0) >= 1 { return "Done today" }
        let kept = page.inWeek(entries).count { $0.pageNumber > 0 }
        guard kept > 0 else { return "Not done yet" }
        let sofar = page.dates.weekWindow(anchor: page.now, now: page.now).cols.count { !Analytics.precedes(page.today, $0.key) }
        return "\(kept) of \(sofar) days this week"
    }

    /// The scale's word for a rating: "Good"; "" without one.
    private func ratingWord(_ real: Double) -> String {
        let range = t.value["rating"]?.objectValue, low = jsNumber(range?["min"])
        let i = jsRound(real) - (low.isFinite ? low : 1)
        guard let labels = range?["labels"]?.arrayValue, i >= 0, i < Double(labels.count), i == i.rounded() else { return "" }
        return Analytics.truthyString(labels[Int(i)]) ?? ""
    }

    /// Against a target: a day's benchmark reads today, any other what the
    /// goal engine reads (its period's sum or average, the last reading).
    private func reach(_ amount: PageAmount, _ today: Double?) -> String {
        let g = t.goal, target = amount.real(g?.raw["targetValue"]), period = TrackerPage.goalScopeOf(g)
        func against(_ n: Double) -> String {
            FigureHelpers.measuredOf(amount.holder, n, target, viewer: page.viewer)
                ?? "\(amount.full(n)) of \(amount.withUnit(amount.short(target)))"
        }
        let aggregation = Analytics.truthyString(g?.raw["aggregation"]) ?? "latest"
        if aggregation == "latest" {
            if period == .day { return "\(against(today ?? 0)) today" }
            if !entries.contains(where: { $0.pageDay != nil && amount.real(of: $0) != nil }) { return "Nothing logged yet" }
        }
        let scope = period == nil ? "" : " \(TrackerPage.scopeWords(period))"
        let tail = aggregation == "mean" ? " on average\(scope)" : aggregation == "sum" ? scope : ""
        return "\(against(goalCurrent))\(tail)"
    }
}
