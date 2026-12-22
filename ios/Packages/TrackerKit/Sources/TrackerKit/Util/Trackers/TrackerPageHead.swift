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
                           countText: Workout.countWords(Double(count), Workout.sportEntry(of: t)),
                           goal: distance == nil ? nil : weekGoal(t, entries, page), streak: streak,
                           lastDate: entries.latestDay)
    }

    private static func weekDistance(_ t: TrackerRef, _ entries: [EntryRef], _ page: PageReader) -> WorkoutDistance? {
        let d = page.metrics.deriveMetric(t, entries, workoutDistance, now: page.now, viewer: page.viewer)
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
        if let s = w.streak { return "\(s.done) of \(Workout.countWords(Double(s.of), sport)) this week" }
        if w.held { return "" }
        if let g = w.goal { return "\(g.current) of \(g.target) this week" }
        if w.lastDate == nil { return "No \(sport.plural) yet" }
        return "\(w.distance?.text ?? w.countText) this week"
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
