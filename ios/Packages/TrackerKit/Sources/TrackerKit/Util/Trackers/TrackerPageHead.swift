// The head of a tracker's page (docs/ios/port/05-utils-trackers.md §2.5.2,
// §2.5.13; `src/utils/trackerPage.js#heroModel`, `#workoutWeek`): "This week",
// "14.1 of 20 km", the bar and the line under it. A workout's week is read
// here once, for its page's head, its list row, its board tile and Home, so
// their words never disagree. `figureSpec` (TrackerPageMetrics) says the same
// branches as a metric would: change the two together.

import Foundation

/// A workout's distance over its week: "27.5" and "km", "27.5 km".
public struct WorkoutDistance: Sendable, Hashable {
    public var value: String
    public var unit: String
    public var text: String

    public init(value: String, unit: String, text: String) {
        self.value = value
        self.unit = unit
        self.text = text
    }
}

/// How a workout stands on its weekly distance goal.
public struct WorkoutGoal: Sendable, Hashable {
    /// "17.3".
    public var current: String
    /// "40 km".
    public var target: String
    /// 0 to 1.
    public var progress: Double
    /// "22.7 km"; "" once met.
    public var left: String
    public var met: Bool

    public init(current: String, target: String, progress: Double, left: String, met: Bool) {
        self.current = current
        self.target = target
        self.progress = progress
        self.left = left
        self.met = met
    }
}

/// How a workout stands on its weekly streak: "2 of 3 runs".
public struct WorkoutStreak: Sendable, Hashable {
    public var done: Int
    /// Its times a week, at least 1.
    public var of: Int

    public init(done: Int, of: Int) {
        self.done = done
        self.of = of
    }
}

/// A workout's week, the one reading its head, list row, board tile and Home
/// print.
public struct WorkoutWeek: Sendable, Hashable {
    /// The distance column is on.
    public var hasDistance: Bool
    /// Distance is a private column whose values aren't read yet, so no
    /// distance is printed: never a 0 that would read as none.
    public var held: Bool
    /// The week's total in the reader's units, "0" for a week with none; nil
    /// when the column is off or held.
    public var distance: WorkoutDistance?
    /// The week's rows.
    public var count: Int
    /// "3 runs".
    public var countText: String
    /// Under a weekly distance reach; nil while held.
    public var goal: WorkoutGoal?
    /// Under a weekly streak.
    public var streak: WorkoutStreak?
    /// The latest row's day, any week; nil for none.
    public var lastDate: String?

    public init(hasDistance: Bool, held: Bool, distance: WorkoutDistance?, count: Int, countText: String,
                goal: WorkoutGoal?, streak: WorkoutStreak?, lastDate: String?) {
        self.hasDistance = hasDistance
        self.held = held
        self.distance = distance
        self.count = count
        self.countText = countText
        self.goal = goal
        self.streak = streak
        self.lastDate = lastDate
    }
}

/// The head's bar: `value` of `max`, and where a goal's plan stands today
/// (0 to 1) as a mark on it.
public struct HeroProgress: Sendable, Hashable {
    public var value: Double
    public var max: Double
    public var mark: Double?

    public init(value: Double, max: Double, mark: Double? = nil) {
        self.value = value
        self.max = max
        self.mark = mark
    }
}

/// The head of a tracker's page.
public struct HeroModel: Sendable, Hashable {
    /// "This week"; "Latest", "Streak", "Steps".
    public var label: String
    /// "14.1"; nil when there is nothing to print yet (a goal's 0 is a real
    /// figure, an open tracker's isn't).
    public var value: String?
    /// "of 20 km".
    public var unit: String
    public var progress: HeroProgress?
    /// "5.9 km to go this week."
    public var note: String

    public init(label: String, value: String?, unit: String, progress: HeroProgress?, note: String) {
        self.label = label
        self.value = value
        self.unit = unit
        self.progress = progress
        self.note = note
    }
}

/// The period a goal's figure counts over (the web's words; 02 has a
/// `GoalScope` of its own).
public enum PageGoalScope: String, Sendable, Hashable, CaseIterable {
    case day, week, month, year

    /// "This week".
    var label: String {
        switch self {
        case .day: "Today"
        case .week: "This week"
        case .month: "This month"
        case .year: "This year"
        }
    }

    /// A cadence's period; a day for one this build doesn't know.
    init(frequency raw: JSONValue?) {
        self = switch raw {
        case .string("weekly")?: .week
        case .string("monthly")?: .month
        case .string("yearly")?: .year
        default: .day
        }
    }
}

// MARK: - A workout's week

extension TrackerPage {
    /// The week's distance and its count of rows, as a metric would say them.
    static let workoutDistance = MetricDef(raw: ["basis": "field", "field": "distance", "aggregation": "sum", "period": "week"])

    static let distanceColumn = FigureOpts(field: .column("distance"))

    /// `heldColumn(tracker, entries, key, ctx)`: is a workout column's figure
    /// waiting for its private values? No figure over it is printed then: a
    /// part not read is never read as none.
    static func heldColumn(_ t: TrackerRef, _ entries: [EntryRef], _ key: String, _ context: ProjectContext?) -> Bool {
        FieldPrivacy.privateFieldKeys(t).contains { JSText.utf8Equal($0, key) }
            && FieldPrivacy.privatePartsHold(t, entries: entries, state: context?.partsState ?? PartsState()) != nil
    }

    /// `workoutWeek(tracker, entries, { now, weekOffset, ctx })`: nil for any
    /// tracker that isn't a workout. `weekOffset` reads another week (-1 last
    /// week). `context` carries the store's parts state; nil reads as none
    /// read yet, so a private distance is held.
    public static func workoutWeek(_ t: TrackerRef, _ entries: [EntryRef], now: Date, cal: JSCalendar, locale: Locale,
                                   weekOffset: Int = 0, context: ProjectContext? = nil,
                                   viewer: UnitsViewer) -> WorkoutWeek? {
        guard Workout.isWorkout(t) else { return nil }
        let page = PageReader(now: now, cal: cal, locale: locale, viewer: viewer).weeksAway(weekOffset)
        let count = page.inWeek(entries).count
        let hasDistance = t.column("distance") != nil
        let held = hasDistance && heldColumn(t, entries, "distance", context)
        let distance = hasDistance && !held ? weekDistance(t, entries, page) : nil
        let g = t.goal
        var streak: WorkoutStreak?
        if Units.isString(g?.raw["type"], "streak"), frequency(g) == .week {
            streak = WorkoutStreak(done: count, of: timesPerPeriod(g))
        }
        return WorkoutWeek(hasDistance: hasDistance, held: held, distance: distance, count: count,
                           countText: Workout.countWords(Double(count), Workout.sportEntry(of: t), locale: locale),
                           goal: distance == nil ? nil : weekGoal(t, entries, page), streak: streak,
                           lastDate: entries.latestDay)
    }

    private static func weekDistance(_ t: TrackerRef, _ entries: [EntryRef], _ page: PageReader) -> WorkoutDistance? {
        let d = page.metrics.deriveMetric(t, entries, workoutDistance, now: page.now, viewer: page.viewer, bars: false)
        if d.broken { return nil }
        if d.value != nil { return WorkoutDistance(value: d.figure, unit: d.unit, text: d.text) }
        let holder = FigureHolder(t)
        let zero = { (bare: Bool) in
            var opts = distanceColumn
            opts.bare = bare
            return Figures.measuredFigure(holder, 0, opts, viewer: page.viewer) ?? "0"
        }
        return WorkoutDistance(value: zero(true), unit: Figures.figureUnit(holder, distanceColumn, viewer: page.viewer),
                               text: zero(false))
    }

    /// A weekly reach on the distance, in the reader's units.
    private static func weekGoal(_ t: TrackerRef, _ entries: [EntryRef], _ page: PageReader) -> WorkoutGoal? {
        guard let g = t.goal, Units.isString(g.raw["type"], "reach"), Units.isString(g.raw["basis"], "field"),
              Units.isString(g.raw["key"], "distance"), Units.isString(g.raw["aggregation"], "sum"),
              goalScopeOf(g) == .week else { return nil }
        let status = page.goals.deriveGoalStatus(t, entries: entries, now: page.now)
        guard let target = status.target, target.isFinite, target > 0 else { return nil }
        let current = status.current.flatMap { $0.isNaN ? nil : $0 } ?? 0
        let met = current >= target
        let holder = FigureHolder(t)
        let figure = { (n: Double, bare: Bool) in
            var opts = distanceColumn
            if bare { opts.bare = true } else { opts.trim = true }
            return Figures.measuredFigure(holder, n, opts, viewer: page.viewer) ?? JSFormat.formatNum(n, locale: page.locale)
        }
        let left = met ? nil
            : FigureHelpers.measuredChange(holder, from: current, to: target, distanceColumn, viewer: page.viewer)
        return WorkoutGoal(current: figure(current, true), target: figure(target, false),
                           progress: max(0, min(1, current / target)), left: left?.text ?? "", met: met)
    }

    /// `workoutRowWords(tracker, entries, { now, ctx })`: a workout's week as
    /// its list row, Home's row and the log sheet's picker say it: "27.5 km
    /// this week", "17.3 of 40 km this week" under a weekly distance, "2 of 3
    /// runs this week" under a weekly streak, "3 runs this week" without the
    /// distance column, "No runs yet"; "" while a private distance waits for
    /// its values. nil for any tracker that isn't a workout.
    public static func workoutRowWords(_ t: TrackerRef, _ entries: [EntryRef], now: Date, cal: JSCalendar, locale: Locale,
                                       context: ProjectContext? = nil, viewer: UnitsViewer) -> String? {
        guard let w = workoutWeek(t, entries, now: now, cal: cal, locale: locale, context: context, viewer: viewer)
        else { return nil }
        let sport = Workout.sportEntry(of: t)
        if let s = w.streak { return "\(s.done) of \(Workout.countWords(Double(s.of), sport, locale: locale)) this week" }
        if w.held { return "" }
        if let g = w.goal { return "\(g.current) of \(g.target) this week" }
        if w.lastDate == nil { return "No \(sport.plural) yet" }
        return "\(w.distance?.text ?? w.countText) this week"
    }
}

// MARK: - The head

extension TrackerPage {
    /// `heroModel(tracker, entries, { now, ctx, liveSeconds })`: the head of a
    /// tracker's page. `context` carries a project's linked trackers and
    /// whether the private parts are read; `liveSeconds` is the clock running
    /// on it now.
    public static func heroModel(_ t: TrackerRef, _ entries: [EntryRef], now: Date, cal: JSCalendar, locale: Locale,
                                 context: ProjectContext? = nil, liveSeconds: Int = 0, viewer: UnitsViewer) -> HeroModel {
        let page = PageReader(now: now, cal: cal, locale: locale, viewer: viewer)
        switch t.substrate {
        case .project?: return stepsHero(t, page, context)
        case .time?: return clockHero(t, entries, page, live: Double(max(0, liveSeconds)))
        case .list?: return listHero(t, entries, page)
        case .dataset?:
            return Workout.isWorkout(t) ? workoutHero(t, entries, page, context) : formHero(t, entries, page)
        case .game?: return matchesHero(entries, page)
        case .number?, nil: return numberHero(t, entries, page)
        }
    }

    /// Nothing to print yet: a label and the line under it.
    private static func emptyHero(_ label: String, _ note: String) -> HeroModel {
        HeroModel(label: label, value: nil, unit: "", progress: nil, note: note)
    }

    // MARK: A project's steps

    private static func stepsHero(_ t: TrackerRef, _ page: PageReader, _ context: ProjectContext?) -> HeroModel {
        let steps = steps(t, page, context)
        guard !steps.isEmpty else { return emptyHero("Steps", "No steps yet.") }
        let done = steps.count(where: \.done)
        var note = "Every step is done."
        if let next = steps.first(where: { !$0.done })?.milestone.raw {
            let due = Analytics.truthyString(next["dueDate"]).map { ", due \(page.dates.shortDate(page.dates.isoToDate($0)))" }
            note = "Next: \(Analytics.truthyString(next["title"]) ?? "a step")\(due ?? "")."
        }
        return HeroModel(label: "Steps", value: "\(done) of \(steps.count)", unit: "",
                         progress: HeroProgress(value: Double(done), max: Double(steps.count)), note: note)
    }

    /// A project's steps in the order they are drawn, each linked one read
    /// from its tracker.
    static func steps(_ t: TrackerRef, _ page: PageReader, _ context: ProjectContext?) -> [ResolvedMilestone] {
        let rows = ProjectModel(engine: page.goals, log: .silent)
            .resolveMilestones(t, trackers: context?.trackers ?? [], entriesByTracker: context?.entriesByTracker ?? [:],
                               now: page.now, partsState: context?.partsState ?? PartsState())
        return ProjectModel.stepsInOrder(rows) { $0.milestone.raw["order"] }
    }

    // MARK: A clock, a list, a form, a game

    private static func clockHero(_ t: TrackerRef, _ entries: [EntryRef], _ page: PageReader, live: Double) -> HeroModel {
        let clock = DurationText.formatDurationPadded
        let week = page.inWeek(entries)
        let secs = week.reduce(0) { $0 + $1.pageNumber } + live
        if Units.isString(t.goal?.raw["type"], "reach"), goalScopeOf(t.goal) == .week,
           let target = page.goals.deriveGoalStatus(t, entries: entries, now: page.now).target, target > 0 {
            let left = max(0, target - secs)
            return HeroModel(label: "This week", value: clock(secs), unit: "of \(clock(target))",
                             progress: HeroProgress(value: min(secs, target), max: target),
                             note: left > 0 ? "\(clock(left)) to go this week." : "Goal reached this week.")
        }
        // While it runs, the page's own Running now says so.
        var note = ""
        if live == 0 {
            let today = entries.reduce(0) { page.isToday($1) ? $0 + $1.pageNumber : $0 }
            note = today == 0 ? "Nothing yet today." : "\(clock(today)) today."
        }
        return HeroModel(label: "This week", value: clock(secs), unit: "", progress: nil, note: note)
    }

    private static func listHero(_ t: TrackerRef, _ entries: [EntryRef], _ page: PageReader) -> HeroModel {
        let n = page.inWeek(entries).count
        let words = listWords(t)
        let last = entries.latestDay
        return HeroModel(label: "This week", value: "\(n)", unit: n == 1 ? words.one : words.many, progress: nil,
                         note: last.map { "Last \(words.one) \(page.lastDayWord($0))." } ?? words.none)
    }

    private static func workoutHero(_ t: TrackerRef, _ entries: [EntryRef], _ page: PageReader,
                                    _ context: ProjectContext?) -> HeroModel {
        guard let w = workoutWeek(t, entries, now: page.now, cal: page.cal, locale: page.locale, context: context,
                                  viewer: page.viewer) else { return emptyHero("This week", "") }
        let sport = Workout.sportEntry(of: t)
        func hero(_ value: String?, _ unit: String, _ note: String, _ progress: HeroProgress? = nil) -> HeroModel {
            HeroModel(label: "This week", value: value, unit: unit, progress: progress, note: note)
        }
        let last = w.lastDate.map { "Last \(sport.noun) \(page.lastDayWord($0))." } ?? "No \(sport.plural) yet."
        let counted = w.count > 0 ? "\(w.countText)." : last
        if let s = w.streak {
            let left = max(0, s.of - s.done)
            return hero("\(s.done)", "of \(Workout.countWords(Double(s.of), sport, locale: page.locale))",
                        left > 0 ? "\(Workout.countWords(Double(left), sport, locale: page.locale)) to go this week." : "Done for this week.",
                        HeroProgress(value: Double(min(s.done, s.of)), max: Double(s.of)))
        }
        // Distance's values not read yet: no figure, never a 0 that would read as none.
        if w.held { return hero(nil, "", counted) }
        if let g = w.goal {
            return hero(g.current, "of \(g.target)", g.met ? "Goal reached this week." : "\(g.left) to go this week.",
                        HeroProgress(value: g.progress, max: 1))
        }
        if w.lastDate == nil { return hero(nil, "", last) }
        if let d = w.distance { return hero(d.value, d.unit, counted) }
        return hero("\(w.count)", w.count == 1 ? sport.noun : sport.plural, last)
    }

    private static func formHero(_ t: TrackerRef, _ entries: [EntryRef], _ page: PageReader) -> HeroModel {
        // A session is a day with rows.
        let sessions = Set(page.inWeek(entries).compactMap(\.pageDay).map { Array($0.utf8) }).count
        if Units.isString(t.goal?.raw["type"], "streak"), frequency(t.goal) == .week {
            let times = timesPerPeriod(t.goal)
            let left = max(0, times - sessions)
            return HeroModel(label: "This week", value: "\(sessions)", unit: "of \(pageCount(times, "session", "sessions"))",
                             progress: HeroProgress(value: Double(min(sessions, times)), max: Double(times)),
                             note: left > 0 ? "\(pageCount(left, "session", "sessions")) to go this week." : "Done for this week.")
        }
        return HeroModel(label: "This week", value: "\(sessions)", unit: sessions == 1 ? "session" : "sessions", progress: nil,
                         note: entries.latestDay.map { "Last session \(page.lastDayWord($0))." } ?? "No sessions yet.")
    }

    private static func matchesHero(_ entries: [EntryRef], _ page: PageReader) -> HeroModel {
        let week = page.inWeek(entries)
        let wins = week.count { Units.isString($0.value["result"], "win") }
        return HeroModel(label: "This week", value: "\(week.count)", unit: "played", progress: nil,
                         note: week.isEmpty ? "No matches this week." : "\(pageCount(wins, "win", "wins")) this week.")
    }

    // MARK: A number

    private static func numberHero(_ t: TrackerRef, _ entries: [EntryRef], _ page: PageReader) -> HeroModel {
        // Books and Films with no goal: this year's count, this month's under it.
        if t.goal == nil, let h = Library.libraryHero(t, entries: entries, now: page.now, cal: page.cal) {
            return HeroModel(label: h.label, value: h.value, unit: h.unit, progress: nil, note: h.note)
        }
        let amount = PageAmount(t, page)
        let today = entries.stored(on: page.today).map { fromStored($0, scale: amount.scale) }
        let input = t.inputWord()
        if t.hasTarget("reach") { return reachHero(entries, amount, today: today) }
        if Units.isString(t.goal?.raw["type"], "streak") { return streakHero(entries, amount, today: today, input) }
        if t.hasTarget("limit") { return limitHero(entries, amount) }
        if Units.isString(t.goal?.raw["type"], "range") { return rangeHero(entries, amount) }
        if input == "rating" { return ratingHero(entries, amount, today: today) }
        if input == "toggle" { return daysHero(entries, page, today: today) }
        // A count, and one that counts another app's records ("2 posts"):
        // today and the week, never a reading's latest and its month.
        if input == "counter" || Connections.countsRecords(t) {
            let sum = page.inWeek(entries).reduce(0) { $0 + (amount.real(of: $1) ?? 0) }
            let day = today ?? 0
            return HeroModel(label: "Today", value: amount.full(day), unit: Connections.unitFor(t, day), progress: nil,
                             note: "\(amount.withUnit(amount.full(sum), of: sum)) this week.")
        }
        return readingHero(entries, amount)
    }

    private static func nothingYet(_ t: TrackerRef) -> String {
        Connections.hasConnection(t) ? "Nothing synced yet." : "Nothing logged yet."
    }

    private static func reachHero(_ entries: [EntryRef], _ amount: PageAmount, today: Double?) -> HeroModel {
        let t = amount.tracker, page = amount.reader, g = t.goal
        let target = amount.real(g?.raw["targetValue"])
        let scope = goalScopeOf(g)
        let raw = g?.raw["aggregation"]
        let how = jsTruthy(raw) ? raw?.stringValue ?? "" : "latest"
        let latest = how == "latest"
        // A per-day benchmark reads today (0 is a real figure before the first
        // glass); any other latest target reads the last reading, as the goal
        // engine does, and nothing at all before there is one.
        let current: Double
        if latest, scope == .day {
            current = today ?? 0
        } else if latest, !entries.contains(where: { $0.pageDay != nil && amount.real(of: $0) != nil }) {
            return emptyHero("Latest", nothingYet(t))
        } else {
            current = page.goals.deriveGoalStatus(t, entries: entries, now: page.now).current ?? 0
        }
        // A total counting from its start says from when: "Since Jan 1".
        let from = latest ? "" : GoalPace.dayText(page.goals.countFromDay(g, agg: how, tracker: t), now: page.now, cal: page.cal, locale: page.locale)
        let label = if let scope { scope.label }
            else if latest { "Latest" }
            else if how == "mean" { "Average" }
            else if from.isEmpty { "So far" }
            else { "Since \(from)" }
        let down = Units.isString(g?.raw["direction"], "decrease")
        let left = max(0, jsRound((target - current) * 1000) / 1000)
        let when = scope == nil ? "" : " \(scopeWords(scope))"
        // Whether it is met, and how far to go, is decided on the record's
        // numbers; only the figures read in the person's units.
        let note = if down, current <= target { "At or under \(amount.target(target))." }
            else if down { "\(amount.change(from: target, to: current)?.text ?? amount.withUnit(amount.full(current - target), of: current - target)) to lose." }
            else if left > 0 { "\(amount.change(from: current, to: target)?.text ?? amount.withUnit(amount.full(left), of: left)) to go\(when)." }
            else { "Goal reached\(when)." }
        // A goal with a date: the note says the pace, and the bar marks where
        // the line stands today.
        let plan = GoalPace.goalPlan(t, entries: entries, now: page.now, cal: page.cal, viewer: page.viewer)
        let paced = GoalPace.paceNote(plan, fig: goalFigureWords(t, goal: g, locale: page.locale, viewer: page.viewer),
                                      toGo: String(note.dropLast()), now: page.now, cal: page.cal, locale: page.locale)
        let bar = target > 0 && !down
            ? HeroProgress(value: min(current, target), max: target, mark: GoalPace.paceMark(plan)) : nil
        return HeroModel(label: label, value: amount.bare(current), unit: "of \(amount.target(target))", progress: bar,
                         note: paced.flatMap { $0.isEmpty ? nil : $0 } ?? note)
    }

    /// What a streak goal counts: "day", "week", "month".
    static func streakPeriod(_ goal: Goal?) -> String {
        let cadence = goal?.raw["cadence"]?.objectValue?["frequency"]
        return Analytics.truthyString(cadence).flatMap { Metrics.periodLabel[$0] } ?? "day"
    }

    private static func streakHero(_ entries: [EntryRef], _ amount: PageAmount, today: Double?, _ input: String) -> HeroModel {
        let t = amount.tracker, page = amount.reader
        let n = page.goals.deriveGoalStatus(t, entries: entries, now: page.now).current ?? 0
        let word = streakPeriod(t.goal)
        let note = if input == "toggle" { (today ?? 0) >= 1 ? "Done today." : "Not done yet today." }
            else if let today { "\(amount.measured(today) ?? amount.withUnit(amount.full(today), of: today)) today." }
            else { "Nothing yet today." }
        return HeroModel(label: "Streak", value: jsNumberString(n), unit: n == 1 ? word : "\(word)s", progress: nil, note: note)
    }

    private static func limitHero(_ entries: [EntryRef], _ amount: PageAmount) -> HeroModel {
        let t = amount.tracker, page = amount.reader
        let target = amount.real(t.goal?.raw["targetValue"])
        let current = page.goals.deriveGoalStatus(t, entries: entries, now: page.now).current ?? 0
        if target == 0 {
            return HeroModel(label: "Clean for", value: jsNumberString(current), unit: "days", progress: nil, note: "")
        }
        let scope = frequency(t.goal)
        let gap = amount.between(min(current, target), max(current, target))
        return HeroModel(label: scope.label, value: amount.bare(current), unit: "of \(amount.target(target))",
                         progress: HeroProgress(value: min(current, target), max: target),
                         note: current <= target ? "\(gap) left \(scopeWords(scope))." : "Over by \(gap) \(scopeWords(scope)).")
    }

    private static func rangeHero(_ entries: [EntryRef], _ amount: PageAmount) -> HeroModel {
        let page = amount.reader
        let status = page.goals.deriveGoalStatus(amount.tracker, entries: entries, now: page.now)
        guard let current = status.current else { return emptyHero("Latest", "Nothing logged yet.") }
        return HeroModel(label: "Latest", value: amount.bare(current), unit: amount.readerUnit(current), progress: nil,
                         note: status.met == true ? "In your range." : "Outside your range.")
    }

    private static func ratingHero(_ entries: [EntryRef], _ amount: PageAmount, today: Double?) -> HeroModel {
        let values = amount.reader.inWeek(entries).compactMap(amount.real(of:))
        let mean = values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        let note: String
        if let today {
            let word = ratingWord(amount.tracker, today)
            note = "Today: \(word.isEmpty ? "" : "\(word), ")\(amount.short(today))."
        } else {
            note = values.isEmpty ? "Nothing rated this week." : "Not rated today."
        }
        return HeroModel(label: "This week",
                         value: mean.map { JSFormat.formatNum(jsRound($0 * 10) / 10, locale: amount.reader.locale) },
                         unit: mean == nil ? "" : "average", progress: nil, note: note)
    }

    /// The label a rating reads as: `labels[value - min]`, "" without one.
    private static func ratingWord(_ t: TrackerRef, _ rating: Double) -> String {
        let r = t.value["rating"]?.objectValue
        let min = r?["min"].map { jsNumber($0) }.flatMap { $0.isFinite ? $0 : nil } ?? 1
        guard case .array(let labels)? = r?["labels"], let at = Int(exactly: jsRound(rating) - min),
              labels.indices.contains(at) else { return "" }
        return Connections.text(labels[at])
    }

    private static func daysHero(_ entries: [EntryRef], _ page: PageReader, today: Double?) -> HeroModel {
        let days = page.dates.weekWindow(anchor: page.now, now: page.now).cols
            .count { !Analytics.precedes(page.today, $0.key) }
        let kept = page.inWeek(entries).count { $0.pageNumber > 0 }
        return HeroModel(label: "This week", value: "\(kept)", unit: "of \(pageCount(days, "day", "days"))",
                         progress: HeroProgress(value: Double(kept), max: Double(days)),
                         note: (today ?? 0) >= 1 ? "Done today." : "Not done yet today.")
    }

    /// An amount with no goal is a reading: the latest, and how it moved this
    /// month. The latest is the last in the store's order (it keeps them by
    /// day).
    private static func readingHero(_ entries: [EntryRef], _ amount: PageAmount) -> HeroModel {
        let page = amount.reader
        let monthFrom = "\(JSText.utf16Prefix(page.today, 7))-01"
        var last: (day: String, value: Double)?, first: Double?
        var inMonth = 0
        for e in entries {
            guard let day = e.pageDay, let value = amount.real(of: e) else { continue }
            last = (day, value)
            guard !Analytics.precedes(day, monthFrom) else { continue }
            inMonth += 1
            if first == nil { first = value }
        }
        guard let last else { return emptyHero("Latest", nothingYet(amount.tracker)) }
        var note = JSText.utf8Equal(last.day, page.today) ? "Logged today." : "Logged \(page.lastDayWord(last.day))."
        if inMonth >= 2, let first {
            if let change = amount.change(from: first, to: last.value) {
                note = change.zero ? "No change this month." : "\(change.sign)\(change.text) this month."
            } else {
                let delta = jsRound((last.value - first) * 1000) / 1000
                note = delta == 0 ? "No change this month."
                    : "\(delta > 0 ? "+" : FigureHelpers.minusSign)\(amount.withUnit(amount.full(abs(delta)), of: abs(delta))) this month."
            }
        }
        return HeroModel(label: "Latest", value: amount.bare(last.value), unit: amount.readerUnit(last.value), progress: nil, note: note)
    }
}

// MARK: - The period a goal counts over

extension TrackerPage {
    /// `goalScopeOf(goal)`: the period a reach goal's figure counts over, as
    /// the goal engine scopes it; nil for all time, and for a latest reading
    /// that isn't per day. The head, the board tile, the list row and the log
    /// sheet's "reaches 20" all read this.
    public static func goalScopeOf(_ g: Goal?) -> PageGoalScope? {
        guard let goal = g?.raw else { return nil }
        if !jsTruthy(goal["aggregation"]) || Units.isString(goal["aggregation"], "latest") {
            return latestPerDay(g) ? .day : nil
        }
        guard Units.isString(goal["scope"], "current"), case .string(let period)? = goal["period"],
              let scope = PageGoalScope(rawValue: period), scope != .year else { return nil }
        return scope
    }

    /// `scopeWords(scope)`: "today", "this week", "this month"; "" for all
    /// time.
    public static func scopeWords(_ scope: PageGoalScope?) -> String {
        switch scope {
        case .day?: "today"
        case .week?: "this week"
        case .month?: "this month"
        case .year?: "this year"
        case nil: ""
        }
    }

    /// A streak's or a limit's cadence, a day without one.
    static func frequency(_ g: Goal?) -> PageGoalScope {
        PageGoalScope(frequency: g?.raw["cadence"]?.objectValue?["frequency"])
    }

    /// A streak's times a period, at least 1.
    static func timesPerPeriod(_ g: Goal?) -> Int {
        let raw = g?.raw["cadence"]?.objectValue?["timesPerPeriod"]
        let n = Units.isNullish(raw) ? 0 : jsNumber(raw)
        guard n.isFinite, n >= 1 else { return 1 }
        return Int(min(n.rounded(.down), 1_000_000_000))
    }
}
