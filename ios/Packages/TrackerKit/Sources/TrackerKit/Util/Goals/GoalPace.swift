// Pace toward a goal (docs/ios/port/04-utils-core.md §1.19, §2.21, §3.12;
// vectors §5.20; `src/utils/goalPace.js`, P9.2, P9.3, D-30): a reach goal
// that builds over time, its date to reach it by (`deadline`), its
// checkpoints, where you stand on the line from its start to that date, and
// Start again. Pure and derived, never stored: the same tracker and entries
// give the same plan on any device, offline.
//
// THE PLAN reads `GoalEngine.deriveGoalStatus` (its `current`, `target`,
// `met`) and `goalSeriesDays` (2.6.9), so the plan and the goal's status
// never disagree. Days are local day keys; a goal's stored dates are day
// stamps (noon UTC), read by `Dates.stampDay`. A dated point is reached by
// the END of its day and today is compared at its START, so the plan's
// first day reads on pace.
//
// RAW READS. As `GoalEngine`, this file reads `Goal.raw` as the JS reads
// the goal: a key names a word only when it is that string (`['sum'] !==
// 'sum'`), a figure goes through `Number(x)` (`jsNumber`), and day keys
// compare as JS strings (UTF-16 code units), `localeCompare` where the JS
// says so.
//
// A DAY KEY THE PLAN CAN'T READ (C-237). The JS's `daysFrom` gives NaN and
// `addDays` `'NaN-NaN-NaN'`; here they give nil. Where the JS carries the
// NaN into a figure or words, Swift says nothing: no line (no points, `t`
// 0, no pace along it), no rows, `''`. Where the JS's NaN is harmless (a
// string compare with `'NaN-NaN-NaN'`, a checkpoint whose NaN day merges
// into the point before it), the private `…Text` helpers keep the JS's
// string so the result is the JS's.
//
// THE WORDS take the reader's figure formatter (`GoalFigureFormatter`,
// 2.21.11), built by 05's `TrackerPage.goalFigureWords` and 06's
// `Groups.challengeFigure`, so this file imports no page words. Every word
// takes `now` (a date's year shows when it isn't `now`'s, C-31), `cal` and
// `locale` (the JS's `toLocaleDateString(undefined, …)`, the device's).

import Foundation

/// The reader's figure formatter (2.21.11): the JS `fig(real, { places,
/// bare, trim })` and `fig.amount(real)`. Built by 05's
/// `TrackerPage.goalFigureWords` (a tracker) and 06's
/// `Groups.challengeFigure` (a challenge); `GoalPace`'s words only call it.
public struct GoalFigureFormatter: Sendable {
    /// The JS options object. `places` nil is the key absent.
    public struct Options: Sendable, Hashable {
        public var places: Int?
        public var bare: Bool
        public var trim: Bool

        public init(places: Int? = nil, bare: Bool = false, trim: Bool = false) {
            self.places = places
            self.bare = bare
            self.trim = trim
        }
    }

    /// `fig(real, options)`: a real figure in the reader's units and nouns.
    public let text: @Sendable (Double, Options) -> String
    /// `fig.amount(real)`: the number it prints, in the reader's unit.
    public let amount: @Sendable (Double) -> Double

    /// `amount` defaults to the real itself, as the JS `amountOf` reads a
    /// formatter with no `amount`.
    public init(text: @escaping @Sendable (Double, Options) -> String,
                amount: @escaping @Sendable (Double) -> Double = { $0 }) {
        self.text = text
        self.amount = amount
    }

    public func callAsFunction(_ real: Double, places: Int? = nil, bare: Bool = false, trim: Bool = false) -> String {
        text(real, Options(places: places, bare: bare, trim: trim))
    }
}

/// `goalPace.js`: a namespace, as nothing here holds state. Each call takes
/// the injected `cal` (and `locale` where it prints a day).
public enum GoalPace {
    /// `MAX_CHECKPOINTS`: the most checkpoints a goal holds (the lexicon's `maxLength`).
    public static let maxCheckpoints = 12
    /// `GOAL_FIGURE_KEYS`: the goal's figures stored on its own keys.
    public static let goalFigureKeys = ["targetValue", "min", "max", "startValue"]

    // MARK: Types (3.12)

    /// A point of the plan's line: `x` days from the origin's start, `y` the figure.
    public struct PlanPoint: Sendable, Hashable {
        public var x: Int
        public var y: Double

        public init(x: Int, y: Double) {
            self.x = x
            self.y = y
        }
    }

    public enum PaceState: String, Sendable {
        case on, behind
    }

    /// `paceAlong`'s result (2.21.7).
    public struct PaceAlong: Sendable, Hashable {
        public var state: PaceState
        /// The line's figure today.
        public var expected: Double
        /// The figure compared (a count's whole number): the bar's mark.
        public var shown: Double
        public var behindBy: Double
        public var remaining: Double
        public var daysLeft: Int
        public var elapsed: Int
        public var span: Int
        /// At this rate: the figure at the end; nil before a tenth of the plan.
        public var projected: Double?
        /// The day that rate gets there, when it does by the end.
        public var reachDay: String?

        public init(state: PaceState, expected: Double, shown: Double, behindBy: Double, remaining: Double,
                    daysLeft: Int, elapsed: Int, span: Int, projected: Double? = nil, reachDay: String? = nil) {
            self.state = state
            self.expected = expected
            self.shown = shown
            self.behindBy = behindBy
            self.remaining = remaining
            self.daysLeft = daysLeft
            self.elapsed = elapsed
            self.span = span
            self.projected = projected
            self.reachDay = reachDay
        }
    }

    /// The plan's `pace`: met, past its end, or along the line.
    public enum PlanPace: Sendable, Hashable {
        case met
        case past(short: Double)
        case along(PaceAlong)

        /// The JS `state`: `"met"`, `"past"`, `"on"` or `"behind"`.
        public var state: String {
            switch self {
            case .met: "met"
            case .past: "past"
            case .along(let a): a.state.rawValue
            }
        }
    }

    public enum CheckpointState: String, Sendable {
        case later, reached, missed, next
    }

    /// One of the plan's checkpoints, short of the target, in its order.
    public struct PlanCheckpoint: Sendable, Hashable {
        /// Real (`fromStored` at the plan's target scale).
        public var value: Double
        /// A day key; nil: undated.
        public var date: String?
        /// Trimmed; `""` for none.
        public var name: String
        public var state: CheckpointState
        public var reachedOn: String?
        public var toGo: Double?
        public var short: Double?

        public init(value: Double, date: String? = nil, name: String = "", state: CheckpointState = .later,
                    reachedOn: String? = nil, toGo: Double? = nil, short: Double? = nil) {
            self.value = value
            self.date = date
            self.name = name
            self.state = state
            self.reachedOn = reachedOn
            self.toGo = toGo
            self.short = short
        }
    }

    /// The end of the line: By when (the target), or with none the last
    /// dated checkpoint in the plan.
    public struct PlanEnd: Sendable, Hashable {
        public var day: String
        public var value: Double
        /// Its index in `Plan.checkpoints`; nil when By when ends the line.
        /// The JS holds the object; two checkpoints can be equal by value.
        public var checkpoint: Int?

        public init(day: String, value: Double, checkpoint: Int? = nil) {
            self.day = day
            self.value = value
            self.checkpoint = checkpoint
        }
    }

    /// `goalPlan`'s result (2.21.6).
    public struct Plan: Sendable, Hashable {
        /// The series' aggregation: `"sum"` (a count too), `"latest"`, or
        /// the goal's own string; `""` for an aggregation that isn't a
        /// string (the JS holds the value, equal to no word).
        public var agg: String
        public var whole: Bool
        /// `"increase"` or `"decrease"`.
        public var direction: String
        /// nil only when `noReading`.
        public var current: Double?
        public var target: Double
        public var met: Bool
        public var noReading: Bool
        public var startDay: String
        public var originDay: String?
        public var baseline: Double?
        public var countFrom: String?
        public var deadlineDay: String?
        public var reachedOn: String?
        public var end: PlanEnd?
        public var pace: PlanPace?
        public var points: [PlanPoint]
        public var t: Int
        public var checkpoints: [PlanCheckpoint]

        public init(agg: String = "sum", whole: Bool = false, direction: String = "increase", current: Double? = nil,
                    target: Double = 0, met: Bool = false, noReading: Bool = false, startDay: String = "",
                    originDay: String? = nil, baseline: Double? = nil, countFrom: String? = nil,
                    deadlineDay: String? = nil, reachedOn: String? = nil, end: PlanEnd? = nil,
                    pace: PlanPace? = nil, points: [PlanPoint] = [], t: Int = 0,
                    checkpoints: [PlanCheckpoint] = []) {
            self.agg = agg
            self.whole = whole
            self.direction = direction
            self.current = current
            self.target = target
            self.met = met
            self.noReading = noReading
            self.startDay = startDay
            self.originDay = originDay
            self.baseline = baseline
            self.countFrom = countFrom
            self.deadlineDay = deadlineDay
            self.reachedOn = reachedOn
            self.end = end
            self.pace = pace
            self.points = points
            self.t = t
            self.checkpoints = checkpoints
        }
    }

    /// A row `checkpointIssuesFor` reads.
    public struct CheckpointProbe: Sendable, Hashable {
        /// nil: JS `null`, `''` or a string that reads as NaN.
        public var value: Double?
        /// A day key or `""`.
        public var date: String

        public init(value: Double?, date: String) {
            self.value = value
            self.date = date
        }
    }

    public struct CheckpointIssue: Sendable, Hashable {
        /// `""`, `"past"`, `"late"`, `"early"` or `"order"`.
        public var issue: String
        /// The figure it has to pass; only with `"order"`.
        public var prior: Double?

        public init(issue: String, prior: Double? = nil) {
            self.issue = issue
            self.prior = prior
        }
    }

    public struct PaceRow: Sendable, Hashable {
        public var title: String
        public var value: String

        public init(title: String, value: String) {
            self.title = title
            self.value = value
        }
    }

    public struct CheckpointWords: Sendable, Hashable {
        public var title: String
        public var subtitle: String
        public var value: String

        public init(title: String, subtitle: String, value: String) {
            self.title = title
            self.subtitle = subtitle
            self.value = value
        }
    }

    // MARK: Days (2.21.1)

    /// `daysFrom(a, b)`: whole local days from day key `a` to `b` (negative
    /// when `b` is earlier), rounded, so a day of 23 or 25 hours counts one;
    /// nil where either key doesn't parse (JS NaN, C-237).
    public static func daysFrom(_ a: String, _ b: String, cal: JSCalendar) -> Int? {
        let dates = dates(cal)
        guard let from = dates.parseDayKey(a), let to = dates.parseDayKey(b) else { return nil }
        let ms = JSEpoch.ms(to) - JSEpoch.ms(from)
        return Int(jsRound(Double(ms) / Double(JSEpoch.msPerDay)))
    }

    /// `addDays(day, n)`: the day key `n` local days on (it rolls months and
    /// years); nil where the key doesn't parse or the day is past JS's range
    /// (JS `'NaN-NaN-NaN'`, C-237).
    public static func addDays(_ day: String, _ n: Int, cal: JSCalendar) -> String? {
        let key = addDaysText(day, n, cal)
        return key == invalidKey ? nil : key
    }

    /// What the JS's `dayKey` of an Invalid Date prints.
    private static let invalidKey = "NaN-NaN-NaN"

    /// `addDays` as the JS's string, `'NaN-NaN-NaN'` included, for the
    /// places where that string only meets string compares and `dayStamp`
    /// (a nil `n` is the JS's NaN).
    private static func addDaysText(_ day: String, _ n: Int?, _ cal: JSCalendar) -> String {
        let dates = dates(cal)
        guard let n, let base = dates.parseDayKey(day) else { return invalidKey }
        return dates.plusDays(n, from: base)
    }

    /// `addMonths(day, n)`: the same day of the month `n` months on, clamped
    /// to the month's last day; `'NaN-NaN-NaN'` for a key that doesn't parse.
    /// `new Date(y, m, 1)` is the constructor (a year 0…99 is 1900 + y), and
    /// `setDate` keeps its wall time, as the JS does.
    private static func addMonthsText(_ day: String, _ n: Int, _ cal: JSCalendar) -> String {
        guard let d = dates(cal).parseDayKey(day) else { return invalidKey }
        let p = cal.parts(of: d)
        let first = cal.parts(of: cal.make(p.year, p.month0 + n, 1))
        let last = cal.parts(of: cal.make(first.year, first.month0 + 1, 0)).day
        let out = cal.makeRaw(first.year, first.month0, Swift.min(p.day, last), first.hour, first.minute,
                              first.second, first.millisecond)
        return cal.dayKey(out)
    }

    /// `wholeMonthsTo(from, day)`: how many whole months after `from` the day
    /// `day` ends (the day before `from` plus k months), or nil. A span the
    /// JS reads as NaN is not "under 27" there either, so the walk runs.
    private static func wholeMonthsTo(_ from: String, _ day: String, _ cal: JSCalendar) -> Int? {
        if let span = daysFrom(from, day, cal: cal), span < 27 { return nil }
        for k in 1 ... 120 {
            let end = addDaysText(addMonthsText(from, k, cal), -1, cal)
            if JSText.utf8Equal(end, day) { return k }
            if Analytics.precedes(day, end) { return nil }
        }
        return nil
    }

    /// The date readers (`parseDayKey`, `stampDay`, `plusDays`); none of
    /// them prints words, so the locale is never read.
    private static func dates(_ cal: JSCalendar) -> Dates {
        Dates(cal: cal, words: DateWords(locale: Locale(identifier: "en_US_POSIX"), cal: cal))
    }

    // MARK: Which goals build over time (2.21.2)

    /// How a reach adds up: exactly `'sum'`, `'latest'` (the default) or
    /// `'mean'`, another string, or a value that isn't one, which the JS
    /// reads as none of the three (`['sum'] !== 'sum'`).
    private enum Agg: Equatable {
        case sum, latest, mean
        case other(String)
        /// Not a string: it names no aggregation.
        case notText

        /// `goal.aggregation || 'latest'`.
        init(_ raw: JSONValue?) {
            guard jsTruthy(raw) else { self = .latest; return }
            guard case .string(let s)? = raw else { self = .notText; return }
            if JSText.utf8Equal(s, "sum") {
                self = .sum
            } else if JSText.utf8Equal(s, "latest") {
                self = .latest
            } else if JSText.utf8Equal(s, "mean") {
                self = .mean
            } else {
                self = .other(s)
            }
        }

        /// The value as `reachAggOf` and `Plan.agg` give it: a value that
        /// isn't a string is `""`, so it compares equal to no word, as the
        /// JS's value does.
        var word: String {
            switch self {
            case .sum: "sum"
            case .latest: "latest"
            case .mean: "mean"
            case .other(let s): s
            case .notText: ""
            }
        }
    }

    /// `reachAggOf`, kept exact: a count (basis count, a journal's, a game's) sums.
    private static func reachAgg(_ t: TrackerRef?, _ g: Goal?) -> Agg {
        let sub = t?.substrate
        if Units.isString(g?.raw["basis"], "count") || sub == .list || sub == .game { return .sum }
        return Agg(g?.raw["aggregation"])
    }

    /// `reachAggOf(tracker)`: the tracker's own goal.
    public static func reachAggOf(_ t: TrackerRef?) -> String {
        reachAggOf(t, t?.goal)
    }

    /// `reachAggOf(tracker, goal)`: `"sum"` for a count, else the goal's
    /// aggregation, `"latest"` when there is none. An aggregation that isn't
    /// a string is `""`, as `Plan.agg` holds it: the JS value equals no word
    /// (`['sum'] !== 'sum'`), so a caller's compare, or `countFromDay` given
    /// it, must not read `"sum"` from `['sum']`.
    public static func reachAggOf(_ t: TrackerRef?, _ g: Goal?) -> String {
        reachAgg(t, g).word
    }

    public static func countsWhole(_ t: TrackerRef?) -> Bool {
        countsWhole(t, t?.goal)
    }

    /// `countsWhole(tracker, goal)`: is the goal's figure a whole count? A
    /// count; an amount or a column at scale 0 that measures nothing. Never
    /// a time tracker's (seconds), a measured figure, a total.
    public static func countsWhole(_ t: TrackerRef?, _ g: Goal?) -> Bool {
        let sub = t?.substrate
        let goal = g?.raw
        if Units.isString(goal?["basis"], "count") || sub == .list || sub == .game { return true }
        if sub == .time { return false }
        if FigureHelpers.goalFigureOpts(t.map(FigureHolder.init), goal: goal) != nil { return false }
        let v = t?.value ?? [:]
        if sub == .number { return !(jsNumber(v["scale"]) > 0) }
        if sub == .dataset, Units.isString(goal?["basis"], "field") {
            // `(v.fields || []).find((x) => x && x.key === goal.key)`.
            guard let f = field(v["fields"], key: goal?["key"], truthyOnly: true) else { return false }
            return !(jsNumber(f.objectValue?["scale"]) > 0)
        }
        return false
    }

    /// The first item of a record's columns whose `key` is `===` the goal's
    /// (an item that isn't an object has none: `undefined`, which matches
    /// a goal with no key); `truthyOnly` skips falsy items (`x && …`). A
    /// list that isn't an array, where the JS throws, has no columns.
    private static func field(_ list: JSONValue?, key: JSONValue?, truthyOnly: Bool) -> JSONValue? {
        guard case .array(let items)? = list else { return nil }
        return items.first { item in
            if truthyOnly, !jsTruthy(item) { return false }
            return Units.jsSame(item.objectValue?["key"], key)
        }
    }

    public static func readsPerDay(_ t: TrackerRef?) -> Bool {
        readsPerDay(t, t?.goal)
    }

    /// `readsPerDay(tracker, goal)`: a latest reading that is a per-day
    /// benchmark (a daily cadence, a day period, a counter's day); never one
    /// coming down.
    public static func readsPerDay(_ t: TrackerRef?, _ g: Goal?) -> Bool {
        guard let goal = g?.raw, Agg(goal["aggregation"]) == .latest,
              !Units.isString(goal["direction"], "decrease") else { return false }
        return Units.isString(goal["cadence"]?.objectValue?["frequency"], "daily")
            || Units.isString(goal["period"], "day")
            || Units.isString(t?.value["inputMethod"], "counter")
    }

    public static func buildsOverTime(_ t: TrackerRef?) -> Bool {
        buildsOverTime(t, t?.goal)
    }

    /// `buildsOverTime(tracker, goal)`: may the goal take By when, checkpoints
    /// and Counts? One that is reached once, but for a workout's moving time.
    public static func buildsOverTime(_ t: TrackerRef?, _ g: Goal?) -> Bool {
        if let t, let goal = g?.raw, Units.isString(goal["basis"], "field"),
           Workout.isMovingField(t, field(t.value["fields"], key: goal["key"], truthyOnly: false)?.objectValue) {
            return false
        }
        return isReachedOnce(t, g)
    }

    /// `isReachedOnce(tracker, goal)`: a reach (never a project's) whose
    /// figure no period resets: a total in all, a count, a latest reading
    /// that isn't a per-day benchmark. Once there it is done, so it is one a
    /// tracker says it reached (`Reached`).
    public static func isReachedOnce(_ t: TrackerRef?, _ g: Goal?) -> Bool {
        guard let t, let goal = g?.raw, Units.isString(goal["type"], "reach"), t.substrate != .project else { return false }
        switch reachAgg(t, g) {
        case .mean: return false
        case .latest: return !readsPerDay(t, g)
        default: return !Units.isString(goal["scope"], "current")
        }
    }

    // MARK: The goal's figures (2.21.3)

    /// `mapGoalFigures(goal, fn)`: every stored figure (`targetValue`,
    /// `min`, `max`, `startValue`, each checkpoint's `value`) re-written by
    /// `fn(stored)`. A figure that isn't a finite number, or that `fn` leaves
    /// (nil, not finite, the same number), keeps its stored value (a string
    /// `'24'` stays a string); a moved one becomes a number. nil in, nil
    /// out; nothing moved, `g` itself.
    public static func mapGoalFigures(_ g: Goal?, _ fn: (Double) -> Double?) -> Goal? {
        guard let g else { return nil }
        var out = g.raw
        var moved = false
        for k in goalFigureKeys {
            guard let next = movedFigure(g.raw[k], fn) else { continue }
            out[k] = next
            moved = true
        }
        if case .array(let list)? = g.raw["checkpoints"], !list.isEmpty {
            var cpsMoved = false
            let cps = list.map { c -> JSONValue in
                // `!c || !Number.isFinite(Number(c.value))`: only an object has a value.
                guard var o = c.objectValue, let next = movedFigure(o["value"], fn, nullish: false) else { return c }
                o["value"] = next
                cpsMoved = true
                return .object(o)
            }
            if cpsMoved {
                out["checkpoints"] = .array(cps)
                moved = true
            }
        }
        return moved ? Goal(raw: out) : g
    }

    /// One figure through `fn`, or nil when it stays. A goal's own key
    /// skips `null` (`goal[k] == null`); a checkpoint's `null` value reads
    /// as 0 (`Number(null)`).
    private static func movedFigure(_ raw: JSONValue?, _ fn: (Double) -> Double?, nullish: Bool = true) -> JSONValue? {
        if nullish, Units.isNullish(raw) { return nil }
        let n = jsNumber(raw)
        guard n.isFinite, let next = fn(n), next.isFinite, next != n else { return nil }
        return number(next)
    }

    /// A computed number as the JSON holds it: an integral one as `.int`.
    private static func number(_ d: Double) -> JSONValue {
        JSONValue.safeInt(d).map(JSONValue.int) ?? .double(d)
    }

    /// `checkpointsOf(goal)`: the checkpoints with a number (`Number(value)`
    /// finite: a `null` or `''` value reads 0 and stays; no value drops).
    public static func checkpointsOf(_ g: Goal?) -> [JSONObject] {
        guard case .array(let list)? = g?.raw["checkpoints"] else { return [] }
        return list.compactMap { c in
            guard let o = c.objectValue, jsNumber(o["value"]).isFinite else { return nil }
            return o
        }
    }

    // MARK: Checkpoints: their order and what blocks Save (2.21.4)

    /// `orderCheckpoints(list, direction)`: by value toward the target
    /// (smallest first; largest first coming down), then by date
    /// (`localeCompare`, an undated one as `'9999'`), as V8 sorts them.
    public static func orderCheckpoints(_ list: [JSONObject], direction: String = "increase") -> [JSONObject] {
        let down = JSText.utf8Equal(direction, "decrease")
        func dateText(_ c: JSONObject) -> String {
            jsTruthy(c["date"]) ? jsString(c["date"]) : "9999"
        }
        return v8Sort(list) { a, b in
            let d = (jsNumber(a["value"]) - jsNumber(b["value"])) * (down ? -1 : 1)
            if d != 0, !d.isNaN { return d }
            return Double(jsLocaleCompare(dateText(a), dateText(b)))
        }
    }

    /// `checkpointIssuesFor(list, { target, down, deadline, startDay })`:
    /// each row's blocker, in the order given: `past` (at or past the
    /// target; a NaN target checks none), `late` (after By when), `early`
    /// (before the plan's start), `order` (not past one dated before it,
    /// `prior` the figure to pass), else `""`. Days compare as strings; an
    /// undated row is never late, early, out of order or another's prior.
    public static func checkpointIssuesFor(_ list: [CheckpointProbe], target: Double, down: Bool = false,
                                           deadline: String = "", startDay: String = "") -> [CheckpointIssue] {
        let rows = list.map { (v: $0.value ?? .nan, date: $0.date) }
        return rows.indices.map { i in
            let c = rows[i]
            guard c.v.isFinite else { return CheckpointIssue(issue: "") }
            if target.isFinite, down ? c.v <= target : c.v >= target { return CheckpointIssue(issue: "past") }
            guard !c.date.isEmpty else { return CheckpointIssue(issue: "") }
            if !deadline.isEmpty, Analytics.precedes(deadline, c.date) { return CheckpointIssue(issue: "late") }
            if !startDay.isEmpty, Analytics.precedes(c.date, startDay) { return CheckpointIssue(issue: "early") }
            // Every checkpoint dated before this one comes before it on the way.
            var prior: Double?
            for (j, o) in rows.enumerated()
            where j != i && !o.date.isEmpty && Analytics.precedes(o.date, c.date) && o.v.isFinite {
                if let p = prior, down ? o.v >= p : o.v <= p { continue }
                prior = o.v
            }
            if let prior, down ? c.v >= prior : c.v <= prior { return CheckpointIssue(issue: "order", prior: prior) }
            return CheckpointIssue(issue: "")
        }
    }

    /// `checkpointProblem(goal, { startDay })`: a stored goal's first
    /// blocker, `""` when none (or not a reach). A nil `startDay` reads the
    /// goal's `startDate`; any string given, `""` included, wins.
    public static func checkpointProblem(_ g: Goal?, startDay: String? = nil, cal: JSCalendar) -> String {
        storedIssues(g, startDay: startDay, cal: cal).first { !$0.issue.isEmpty }?.issue ?? ""
    }

    /// `checkpointProblemCount(goal, { startDay })`: how many rows block.
    public static func checkpointProblemCount(_ g: Goal?, startDay: String? = nil, cal: JSCalendar) -> Int {
        storedIssues(g, startDay: startDay, cal: cal).filter { !$0.issue.isEmpty }.count
    }

    /// A stored goal's checkpoints as `checkpointIssuesFor` reads them. A
    /// count is checked rising, whatever its direction.
    private static func storedIssues(_ g: Goal?, startDay: String?, cal: JSCalendar) -> [CheckpointIssue] {
        guard let goal = g?.raw, Units.isString(goal["type"], "reach") else { return [] }
        let dates = dates(cal)
        let list = checkpointsOf(g).map {
            CheckpointProbe(value: jsNumber($0["value"]), date: dates.stampDay(raw: $0["date"]))
        }
        return checkpointIssuesFor(list, target: jsNumber(goal["targetValue"]),
                                   down: !Units.isString(goal["basis"], "count")
                                       && Units.isString(goal["direction"], "decrease"),
                                   deadline: dates.stampDay(raw: goal["deadline"]),
                                   startDay: startDay ?? dates.stampDay(raw: goal["startDate"]))
    }

    // MARK: Where the plan starts (2.21.5)

    public static func hasPlan(_ t: TrackerRef?, cal: JSCalendar) -> Bool {
        hasPlan(t, t?.goal, cal: cal)
    }

    /// `hasPlan(tracker, goal)`: the goal builds and has a date or a checkpoint.
    public static func hasPlan(_ t: TrackerRef?, _ g: Goal?, cal: JSCalendar) -> Bool {
        guard buildsOverTime(t, g) else { return false }
        return !dates(cal).stampDay(raw: g?.raw["deadline"]).isEmpty || !checkpointsOf(g).isEmpty
    }

    /// `planStartDay(tracker, days, now)`: the tracker's own goal's
    /// `startDate`, else its `createdAt` (a local day), else the first day
    /// logged, else today; never after today.
    public static func planStartDay(_ t: TrackerRef?, days: [GoalSeries.Day] = [], now: Date,
                                    cal: JSCalendar) -> String {
        let dates = dates(cal)
        let today = cal.dayKey(now)
        var day = dates.stampDay(raw: t?.goal?.raw["startDate"])
        if day.isEmpty { day = dates.stampDay(raw: t?.value["createdAt"]) }
        if day.isEmpty { day = days.first?.date ?? "" }
        if day.isEmpty { day = today }
        return Analytics.precedes(today, day) ? today : day
    }

    // MARK: On pace and behind (2.21.7)

    /// `lineAt(points, t)`: the line's figure `t` days in (piecewise linear;
    /// before the first point the first, past the last the last); nil with
    /// no points.
    public static func lineAt(_ points: [PlanPoint], _ t: Int) -> Double? {
        guard let first = points.first else { return nil }
        if t <= first.x { return first.y }
        for i in 1 ..< points.count {
            let a = points[i - 1]
            let b = points[i]
            if t <= b.x {
                if b.x == a.x { return b.y }
                return a.y + ((b.y - a.y) * Double(t - a.x)) / Double(b.x - a.x)
            }
        }
        return points[points.count - 1].y
    }

    /// `paceAlong({ points, t, current, baseline, target, direction, whole,
    /// today })`: where the line stands at the start of day `t`, on pace or
    /// behind (a count compares whole numbers; anything else within a
    /// thousandth of the plan's span), what is left over the days left, and
    /// At this rate once a tenth of the plan (3 to 14 days) has gone.
    /// `points` must hold at least one point (every caller passes two).
    public static func paceAlong(points: [PlanPoint], t: Int, current: Double, baseline: Double, target: Double,
                                 direction: String = "increase", whole: Bool = false, today: String? = nil,
                                 cal: JSCalendar) -> PaceAlong {
        let down = JSText.utf8Equal(direction, "decrease")
        let span = points[points.count - 1].x
        let raw = lineAt(points, t) ?? .nan
        // A count compares whole numbers, the line's figure rounded toward the start.
        let expected = whole ? (down ? (raw - 1e-9).rounded(.up) : (raw + 1e-9).rounded(.down)) : raw
        let tol = whole ? 0 : jsMax(1e-9, abs(target - baseline) * 0.001)
        let ahead = down ? expected - current : current - expected
        let elapsed = Swift.min(span, Swift.max(1, t + 1))
        let daysLeft = Swift.max(1, span - t)
        let remaining = jsMax(0, down ? current - target : target - current)
        let minDays = Swift.min(14, Swift.max(3, Int(jsRound(Double(span) / 10))))
        var projected: Double?
        var reachDay: String?
        if elapsed >= minDays, span > elapsed {
            let rate = (current - baseline) / Double(elapsed)
            var p = jsMax(0, current + rate * Double(span - elapsed))
            if whole { p = down ? (p - 1e-9).rounded(.up) : (p + 1e-9).rounded(.down) }
            projected = p
            let toward = down ? -rate : rate
            if toward > 0, remaining > 0 {
                let need = (remaining / toward - 1e-9).rounded(.up)
                if need <= Double(span - elapsed), let today, !today.isEmpty {
                    reachDay = addDays(today, Int(need), cal: cal)
                }
            }
        }
        let on = ahead >= -tol
        return PaceAlong(state: on ? .on : .behind, expected: raw, shown: expected,
                         behindBy: on ? 0 : whole ? jsRound(-ahead) : -ahead, remaining: remaining,
                         daysLeft: daysLeft, elapsed: elapsed, span: span, projected: projected, reachDay: reachDay)
    }

    // MARK: The plan (2.21.6)

    /// `goalPlan(tracker, entries, { now })`: the whole plan, or nil when
    /// the goal takes none (no date and no checkpoints, or it doesn't
    /// build), the entries aren't loaded (nil) or can't be read (a column
    /// gone). `viewer` builds the `GoalEngine`; no figure here reads it.
    public static func goalPlan(_ t: TrackerRef, entries: [EntryRef]?, now: Date, cal: JSCalendar,
                                viewer: UnitsViewer) -> Plan? {
        let goal = t.goal
        guard let goal, hasPlan(t, goal, cal: cal), let entries else { return nil }
        let engine = GoalEngine(cal: cal, viewer: viewer)
        let status = engine.deriveGoalStatus(t, entries: entries, now: now)
        guard !status.indeterminate, JSText.utf8Equal(status.type, "reach") else { return nil }
        guard let series = engine.goalSeriesDays(t, entries: entries, goal: goal) else { return nil }
        let raw = goal.raw
        let dates = dates(cal)
        let days = series.days
        // The series' own aggregation (a count of entries, rows or matches
        // sums); a number tracker's basis `count` is not one.
        let sub = t.substrate
        let counts = sub == .list || sub == .game || (sub == .dataset && Units.isString(raw["basis"], "count"))
        let agg = counts ? Agg.sum : Agg(raw["aggregation"])
        let sums = agg == .sum
        let latest = agg == .latest
        let whole = countsWhole(t, goal)
        // `status.direction === 'decrease'`: the goal's own word, exactly.
        let down = Units.isString(raw["direction"], "decrease")
        let direction = down ? "decrease" : "increase"
        let today = cal.dayKey(now)
        let counted = engine.countFromDay(goal, agg: sums ? "sum" : "", tracker: t)
        let countFrom: String? = counted.isEmpty ? nil : counted
        let startDay = countFrom.flatMap { Analytics.precedes(today, $0) ? nil : $0 }
            ?? planStartDay(t, days: days, now: now, cal: cal)
        let deadline = dates.stampDay(raw: raw["deadline"])
        let deadlineDay: String? = deadline.isEmpty ? nil : deadline

        // The goal's figure as of the END of a day: a running total, or the
        // latest reading (nil for none).
        func asOf(_ day: String) -> Double? {
            var out: Double?
            for d in days {
                if Analytics.precedes(day, d.date) { break }
                out = sums ? orZero(out) + d.value : d.value
            }
            return sums ? orZero(out) : out
        }

        let hasStartValue = !Units.isNullish(raw["startValue"]) && jsNumber(raw["startValue"]).isFinite
        // A reading goal with no reading yet stands nowhere: no pace, no checkpoint met.
        let noReading = latest && days.isEmpty && !hasStartValue
        let current: Double? = noReading ? nil : orZero(status.current)
        let target = orZero(status.target)
        let met = !noReading && status.met == true

        // Where the plan starts: the total on the start day's eve (none when
        // it counts from that day), or the reading the goal starts from.
        var baseline: Double?
        var originDay: String? = startDay
        if sums {
            baseline = countFrom != nil ? 0 : asOf(addDaysText(startDay, -1, cal))
        } else if hasStartValue {
            baseline = fromStored(jsNumber(raw["startValue"]), scale: series.targetScale)
        } else if let before = asOf(startDay) {
            baseline = before
        } else if let first = days.first(where: { Analytics.precedes(startDay, $0.date) }) {
            baseline = first.value
            originDay = first.date
        }
        if baseline == nil { originDay = nil }

        let reachedOn: String? = met
            ? reachedSince(sums ? days : days.filter { d in originDay.map { !Analytics.precedes(d.date, $0) } ?? true },
                           sums: sums, value: target, down: down)
            : nil

        // The checkpoints: real figures, short of the target, in their order.
        let cps = orderCheckpoints(checkpointsOf(goal), direction: direction).map { c -> PlanCheckpoint in
            let date = dates.stampDay(raw: c["date"])
            return PlanCheckpoint(value: fromStored(jsNumber(c["value"]), scale: series.targetScale),
                                  date: date.isEmpty ? nil : date,
                                  name: jsTruthy(c["name"]) ? JSText.trim(jsString(c["name"])) : "")
        }.filter { down ? $0.value > target : $0.value < target }
        // A checkpoint dated before the plan began shapes nothing and can't
        // have been missed: it reads as undated.
        func inPlan(_ c: PlanCheckpoint) -> Bool {
            guard let date = c.date, let originDay, !originDay.isEmpty else { return false }
            return !Analytics.precedes(date, originDay)
        }

        // The end of the line: the goal's date, else the last dated checkpoint.
        var end: PlanEnd?
        if let deadlineDay, let originDay {
            if !Analytics.precedes(deadlineDay, originDay) { end = PlanEnd(day: deadlineDay, value: target) }
        } else if deadlineDay == nil {
            let last = v8Sort(cps.indices.filter { inPlan(cps[$0]) }) { a, b in
                let order = Analytics.keyOrder(cps[a].date!, cps[b].date!)
                if order != 0 { return Double(order) }
                return down ? cps[b].value - cps[a].value : cps[a].value - cps[b].value
            }.last
            if let last { end = PlanEnd(day: cps[last].date!, value: cps[last].value, checkpoint: last) }
        }

        // The line: the start, each checkpoint dated inside the plan (never
        // turning back: a running best, the stricter of two on one day), the
        // end. An origin, end or today that doesn't parse (today outside the
        // years 1000 to 9999, where the JS's `dayKey` writes a year that
        // isn't four digits) draws no line and leaves no pace (C-237); a
        // checkpoint's that doesn't merges
        // into the point before it, as the JS's NaN `x` does, which carries
        // no NaN.
        func better(_ a: Double, _ b: Double) -> Double { down ? jsMin(a, b) : jsMax(a, b) }
        var points: [PlanPoint] = []
        var t = 0
        let endDays = end.flatMap { e in originDay.flatMap { daysFrom($0, e.day, cal: cal) } }
        let todayDays = originDay.flatMap { daysFrom($0, today, cal: cal) }
        let lineBroken = end != nil && originDay != nil && (endDays == nil || todayDays == nil)
        if let end, let originDay, let baseline, let endDays, let todayDays {
            points = [PlanPoint(x: 0, y: baseline)]
            var best = baseline
            let inside = v8Sort(cps.indices.filter { i in
                inPlan(cps[i]) && Analytics.precedes(cps[i].date!, end.day) && i != end.checkpoint
            }) { a, b in Double(Analytics.keyOrder(cps[a].date!, cps[b].date!)) }
            for i in inside {
                let c = cps[i]
                let day = c.date!
                // A checkpoint gone by short of its figure bends the line
                // through where the goal stood that day.
                let then = Analytics.precedes(day, today) ? asOf(day) : nil
                let y = then.map { down ? $0 > c.value : $0 < c.value } == true ? then! : c.value
                best = better(best, y)
                if let px = daysFrom(originDay, day, cal: cal).map({ $0 + 1 }), px > points[points.count - 1].x {
                    points.append(PlanPoint(x: px, y: best))
                } else {
                    points[points.count - 1].y = better(points[points.count - 1].y, best)
                }
            }
            points.append(PlanPoint(x: endDays + 1, y: better(best, end.value)))
            t = todayDays
        }

        var pace: PlanPace?
        if let end, let current, !lineBroken {
            let endReached = end.checkpoint != nil ? (down ? current <= end.value : current >= end.value) : met
            let gone = Analytics.precedes(end.day, today)
            if end.checkpoint != nil, met || endReached || gone {
                pace = nil
            } else if met {
                pace = .met
            } else if gone {
                pace = .past(short: jsMax(0, down ? current - target : target - current))
            } else if points.count >= 2, let baseline {
                pace = .along(paceAlong(points: points, t: t, current: current, baseline: baseline, target: end.value,
                                        direction: direction, whole: whole, today: today, cal: cal))
            }
        }

        var nextGiven = false
        let checkpoints = cps.map { c -> PlanCheckpoint in
            var out = c
            guard let current else { return out }
            var reached = firstAt(days, sums: sums, value: c.value, down: down, from: latest ? originDay : nil)
            // A reading already at or past it when the plan began: reached then.
            if reached == nil, latest, let baseline, down ? baseline <= c.value : baseline >= c.value {
                reached = originDay ?? startDay
            }
            if let reached {
                out.state = .reached
                out.reachedOn = reached
            } else if inPlan(c), Analytics.precedes(c.date!, today) {
                out.state = .missed
                out.short = asOf(c.date!).map { jsMax(0, down ? $0 - c.value : c.value - $0) }
            } else if !nextGiven {
                nextGiven = true
                out.state = .next
                out.toGo = jsMax(0, down ? current - c.value : c.value - current)
            }
            return out
        }

        return Plan(agg: agg.word, whole: whole, direction: direction, current: current, target: target, met: met,
                    noReading: noReading, startDay: startDay, originDay: originDay, baseline: baseline,
                    countFrom: countFrom, deadlineDay: deadlineDay, reachedOn: reachedOn, end: end, pace: pace,
                    points: points, t: t, checkpoints: checkpoints)
    }

    /// `firstAt(days, agg, value, down, from)`: the first day from `from`
    /// on where the figure is at or past `value` (a running total still
    /// counts the days before `from`).
    private static func firstAt(_ days: [GoalSeries.Day], sums: Bool, value: Double, down: Bool,
                                from: String?) -> String? {
        var run = 0.0
        for d in days {
            if sums { run += d.value }
            let fig = sums ? run : d.value
            if let from, !from.isEmpty, Analytics.precedes(d.date, from) { continue }
            if down ? fig <= value : fig >= value { return d.date }
        }
        return nil
    }

    /// `reachedSince(days, agg, value, down)`: the first day of the last run
    /// at or past `value`.
    static func reachedSince(_ days: [GoalSeries.Day], sums: Bool, value: Double, down: Bool) -> String? {
        var run = 0.0
        var since: String?
        for d in days {
            if sums { run += d.value }
            let fig = sums ? run : d.value
            let at = down ? fig <= value : fig >= value
            if at {
                if since == nil { since = d.date }
            } else {
                since = nil
            }
        }
        return since
    }

    // MARK: Start again (2.21.8)

    /// `restartedGoal(tracker, { now, countFrom })`: the same plan, moved to
    /// begin today, or the day after a By when gone by within the last 31
    /// days (after the old start); if the moved By when would still be
    /// before today, today. A date a whole number of months from the old
    /// start stays that many months from the new one; any other moves by as
    /// many days; a checkpoint moved past the new By when is held at it.
    /// Every moved date is a day stamp. `countFrom` is written only for a
    /// total or a count. nil where the JS gives the goal itself back (no
    /// goal, or no plan); a goal that moved is a new value even when it
    /// equals the old, so callers test nil, never `==`.
    public static func restartedGoal(_ t: TrackerRef, now: Date, countFrom: String? = nil, cal: JSCalendar) -> Goal? {
        guard let goal = t.goal, hasPlan(t, goal, cal: cal) else { return nil }
        let dates = dates(cal)
        let raw = goal.raw
        let today = cal.dayKey(now)
        var from = dates.stampDay(raw: raw["startDate"])
        if from.isEmpty { from = dates.stampDay(raw: t.value["createdAt"]) }
        if from.isEmpty { from = today }
        let deadline = dates.stampDay(raw: raw["deadline"])
        var start = today
        if !deadline.isEmpty, Analytics.precedes(deadline, today) {
            let after = addDaysText(deadline, 1, cal)
            if Analytics.precedes(from, after), let gap = daysFrom(after, today, cal: cal), gap <= 31 { start = after }
        }

        func moved(_ begin: String) -> JSONObject {
            // A stored date moved to the new start; one `stampDay` can't read
            // is kept as stored. nil is the JS's `undefined` (no such key).
            func move(_ iso: JSONValue?) -> JSONValue? {
                let day = dates.stampDay(raw: iso)
                if day.isEmpty { return iso }
                let key = wholeMonthsTo(from, day, cal).map { addDaysText(addMonthsText(begin, $0, cal), -1, cal) }
                    ?? addDaysText(day, daysFrom(from, begin, cal: cal), cal)
                return Dates.dayStamp(key).map(JSONValue.string)
            }
            var out = raw
            out["startDate"] = Dates.dayStamp(begin).map(JSONValue.string)
            if jsTruthy(raw["deadline"]) { out["deadline"] = move(raw["deadline"]) }
            // A checkpoint moved by days never lands after a date moved by months.
            let movedDeadline = out["deadline"]
            let end = dates.stampDay(raw: movedDeadline)
            if case .array(let list)? = raw["checkpoints"] {
                out["checkpoints"] = .array(list.map { c in
                    guard var o = c.objectValue, jsTruthy(o["date"]) else { return c }
                    let d = move(o["date"])
                    o["date"] = !end.isEmpty && Analytics.precedes(end, dates.stampDay(raw: d)) ? movedDeadline : d
                    return .object(o)
                })
            }
            if let countFrom, !countFrom.isEmpty, reachAgg(t, goal) == .sum { out["countFrom"] = .string(countFrom) }
            return out
        }

        let out = moved(start)
        // Begun on a day already gone, its date must still lie ahead: else today.
        if !JSText.utf8Equal(start, today), jsTruthy(out["deadline"]),
           Analytics.precedes(dates.stampDay(raw: out["deadline"]), today) {
            return Goal(raw: moved(today))
        }
        return Goal(raw: out)
    }

    /// `startAgainGoal(tracker, now)`: the goal Start again writes, a total
    /// or a count counting from its new start, a reading as it was.
    public static func startAgainGoal(_ t: TrackerRef, now: Date, cal: JSCalendar) -> Goal? {
        restartedGoal(t, now: now, countFrom: reachAgg(t, t.goal) == .sum ? "start" : nil, cal: cal)
    }

    /// `startAgainWords(tracker, now)`: "Started again, it would run from
    /// Dec 8 to Mar 7, 2027."; `""` with no plan to start again.
    public static func startAgainWords(_ t: TrackerRef, now: Date, cal: JSCalendar, locale: Locale) -> String {
        guard let next = startAgainGoal(t, now: now, cal: cal) else { return "" }
        let dates = dates(cal)
        let from = dates.stampDay(raw: next.raw["startDate"])
        let to = dates.stampDay(raw: next.raw["deadline"])
        guard !from.isEmpty, !to.isEmpty else { return "" }
        return "Started again, it would run from \(dayText(from, now: now, cal: cal, locale: locale)) to "
            + "\(dayText(to, now: now, cal: cal, locale: locale))."
    }

    /// `canStartAgain(plan)`: a plan with a By when that has gone by
    /// unmet, or a total or a count met before it.
    public static func canStartAgain(_ plan: Plan?) -> Bool {
        guard let plan, let deadline = plan.deadlineDay, !deadline.isEmpty else { return false }
        if case .past? = plan.pace { return true }
        return JSText.utf8Equal(plan.agg, "sum") && plan.met
    }

    // MARK: The words (2.21.9)

    /// `PERIODS`: a rate's periods and their days.
    private static let periods: [(word: String, days: Double)] = [("day", 1), ("week", 7), ("month", 30.4375)]

    /// `dayText(day, now)`: "Dec 31" in the reader's locale, with its year
    /// when it isn't `now`'s ("Jan 2, 2027"); `""` for none or a key that
    /// doesn't parse, never "Invalid Date".
    public static func dayText(_ day: String?, now: Date, cal: JSCalendar, locale: Locale) -> String {
        guard let day, !day.isEmpty, let d = dates(cal).parseDayKey(day) else { return "" }
        let template: DateTemplate = cal.parts(of: d).year != cal.parts(of: now).year
            ? .monthDayYearShort : .monthDayShort
        return DateWords(locale: locale, cal: cal).string(d, template)
    }

    /// `whenText(day, now)`: "today", "yesterday" or the date.
    public static func whenText(_ day: String?, now: Date, cal: JSCalendar, locale: Locale) -> String {
        let today = cal.dayKey(now)
        if let day {
            if JSText.utf8Equal(day, today) { return "today" }
            if JSText.utf8Equal(day, addDaysText(today, -1, cal)) { return "yesterday" }
        }
        return dayText(day, now: now, cal: cal, locale: locale)
    }

    /// `cap(t)`: the first UTF-16 unit upper-cased (a surrogate is left as
    /// it is, as the JS's `t[0].toUpperCase()` leaves a lone one).
    static func cap(_ t: String) -> String {
        guard let first = t.unicodeScalars.first else { return t }
        guard first.value <= 0xFFFF else { return t }
        return String(first).uppercased() + String(t.unicodeScalars.dropFirst())
    }

    /// `spanText(days)`: the days left as the lot's words.
    private static func spanText(_ days: Double) -> String {
        if days < 21 { return "\(jsNumberString(days)) days" }
        if days < 61 { return "\(jsNumberString(jsRound(days / 7))) weeks" }
        return "\(jsNumberString(jsRound(days / 30.44))) months"
    }

    /// `rateWords(remaining, daysLeft, fig, { reading })`: To get there.
    /// The first of a day, a week or a month (each no longer than the days
    /// left) that reads 1 or more in the reader's unit, else the lot over
    /// the time left; a reading per week (per day in its last week), the
    /// lot when that would print as 0.0; on the last day, the lot today;
    /// `""` when nothing is left.
    public static func rateWords(_ remaining: Double, daysLeft: Double, fig: GoalFigureFormatter,
                                 reading: Bool = false) -> String {
        guard remaining > 0 else { return "" }
        if daysLeft <= 1 { return "\(fig(remaining)) today" }
        let per = remaining / daysLeft
        let lot = "\(fig(remaining)) in \(spanText(daysLeft))"
        if reading {
            let period = daysLeft > 7 ? periods[1] : periods[0]
            return abs(fig.amount(per * period.days)) >= 0.05
                ? "\(fig(per * period.days, places: 1)) a \(period.word)" : lot
        }
        guard let first = periods.first(where: { $0.days <= daysLeft && fig.amount(per * $0.days) >= 1 }) else {
            return lot
        }
        return "\(fig(per * first.days, places: 1)) a \(first.word)"
    }

    /// `printsSomething(fig, x)`: the bare figure isn't what none prints as.
    private static func printsSomething(_ fig: GoalFigureFormatter, _ x: Double) -> Bool {
        fig(x, bare: true) != fig(0, bare: true)
    }

    /// `behindShows(plan, fig)`: behind by enough to print (a count by at
    /// least 1, anything else by a figure that prints).
    private static func behindShows(_ plan: Plan, _ fig: GoalFigureFormatter) -> Bool {
        guard case .along(let p)? = plan.pace, p.state == .behind else { return false }
        return plan.whole ? p.behindBy >= 1 : printsSomething(fig, p.behindBy)
    }

    /// "to lose" coming down, else "to go".
    private static func toWord(_ plan: Plan) -> String {
        JSText.utf8Equal(plan.direction, "decrease") ? "to lose" : "to go"
    }

    /// `endText(plan, fig, now)`: where the pace runs to: By when ("Dec 31"),
    /// or the checkpoint that ends the line ("Halfway by Jun 30", "12 books
    /// by Jun 30"); `""` with no end.
    public static func endText(_ plan: Plan?, fig: GoalFigureFormatter, now: Date, cal: JSCalendar,
                               locale: Locale) -> String {
        guard let e = plan?.end else { return "" }
        let date = dayText(e.day, now: now, cal: cal, locale: locale)
        guard let index = e.checkpoint else { return date }
        let name = plan.flatMap { $0.checkpoints.indices.contains(index) ? $0.checkpoints[index].name : nil } ?? ""
        return "\(name.isEmpty ? fig(e.value, trim: true) : name) by \(date)"
    }

    /// `paceShort(plan, fig, now, { carriesFigure })`: the pace in a few
    /// words, lower case ("on pace", "3 books behind the pace", "9 books to
    /// go, past Dec 31", or "past Dec 31" after a line that prints the
    /// figure); `""` when met, with no pace, or on the plan's first day.
    public static func paceShort(_ plan: Plan?, fig: GoalFigureFormatter, now: Date, cal: JSCalendar, locale: Locale,
                                 carriesFigure: Bool = false) -> String {
        guard let plan, let p = plan.pace else { return "" }
        let end = endText(plan, fig: fig, now: now, cal: cal, locale: locale)
        switch p {
        case .met:
            return ""
        case .past(let short):
            return carriesFigure ? "past \(end)" : "\(fig(short)) \(toWord(plan)), past \(end)"
        case .along(let a):
            if plan.t < 1 { return "" }
            if a.state == .on || !behindShows(plan, fig) { return "on pace" }
            return "\(fig(a.behindBy)) behind the pace"
        }
    }

    /// `paceNote(plan, fig, toGo, now)`: the head's note, its "to go" clause
    /// (`toGo`, without its full stop) then the pace; nil when the plan says
    /// nothing the head doesn't (met, no pace).
    public static func paceNote(_ plan: Plan?, fig: GoalFigureFormatter, toGo: String, now: Date, cal: JSCalendar,
                                locale: Locale) -> String? {
        guard let plan, let p = plan.pace else { return nil }
        let end = endText(plan, fig: fig, now: now, cal: cal, locale: locale)
        switch p {
        case .met:
            return nil
        case .past:
            return "\(toGo), past \(end)."
        case .along(let a):
            if a.state == .on || !behindShows(plan, fig) { return "\(toGo), on pace for \(end)." }
            return "\(toGo), \(fig(a.behindBy)) behind the pace for \(end)."
        }
    }

    /// `paceLine(plan, fig, now)`: the Pace section's line ("On pace for
    /// Dec 31.", "3 books behind the pace for Dec 31.", "3 books to go, past
    /// Dec 31."); `""` once met or with no pace.
    public static func paceLine(_ plan: Plan?, fig: GoalFigureFormatter, now: Date, cal: JSCalendar,
                                locale: Locale) -> String {
        guard let plan, let p = plan.pace else { return "" }
        let end = endText(plan, fig: fig, now: now, cal: cal, locale: locale)
        switch p {
        case .met:
            return ""
        case .past(let short):
            return cap("\(fig(short)) \(toWord(plan)), past \(end).")
        case .along(let a):
            if a.state == .on || !behindShows(plan, fig) { return "On pace for \(end)." }
            return cap("\(fig(a.behindBy)) behind the pace for \(end).")
        }
    }

    /// `paceRows(plan, fig, now)`: Reached (once met), or At this rate (only
    /// where it agrees with the pace's words) and To get there. A met
    /// plan whose `reachedOn` prints as `""` (an entry's day that doesn't
    /// parse) gives no rows, where the JS throws a TypeError (C-237).
    public static func paceRows(_ plan: Plan?, fig: GoalFigureFormatter, now: Date, cal: JSCalendar,
                                locale: Locale) -> [PaceRow] {
        guard let plan, let p = plan.pace else { return [] }
        switch p {
        case .met:
            guard let on = plan.reachedOn, !on.isEmpty else { return [] }
            let w = whenText(on, now: now, cal: cal, locale: locale)
            return w.isEmpty ? [] : [PaceRow(title: "Reached", value: cap(w))]
        case .past:
            return []
        case .along(let a):
            var rows: [PaceRow] = []
            let behind = behindShows(plan, fig)
            if !behind, let day = a.reachDay, !day.isEmpty, let end = plan.end {
                rows.append(PaceRow(title: "At this rate",
                                    value: "\(fig(end.value, trim: true)) by \(dayText(day, now: now, cal: cal, locale: locale))"))
            } else if behind, (a.reachDay ?? "").isEmpty, let projected = a.projected, let end = plan.end {
                rows.append(PaceRow(title: "At this rate",
                                    value: "\(fig(projected)) by \(dayText(end.day, now: now, cal: cal, locale: locale))"))
            }
            let rate = rateWords(a.remaining, daysLeft: Double(a.daysLeft), fig: fig,
                                 reading: JSText.utf8Equal(plan.agg, "latest"))
            if !rate.isEmpty { rows.append(PaceRow(title: "To get there", value: rate)) }
            return rows
        }
    }

    /// `checkpointRow(plan, c, fig, now)`: a named checkpoint's name is the
    /// title and its figure (and date) the subtitle; else the figure is the
    /// title. The value: "Reached Apr 10", "Missed by 2 books", the next
    /// one's "3 books to go", the rest `""`.
    public static func checkpointRow(_ plan: Plan, _ c: PlanCheckpoint, fig: GoalFigureFormatter, now: Date,
                                     cal: JSCalendar, locale: Locale) -> CheckpointWords {
        var figure = fig(c.value, trim: true)
        if let date = c.date, !date.isEmpty { figure += " by \(dayText(date, now: now, cal: cal, locale: locale))" }
        let value: String
        switch c.state {
        case .reached: value = "Reached \(whenText(c.reachedOn, now: now, cal: cal, locale: locale))"
        case .missed: value = c.short.map { "Missed by \(fig($0))" } ?? "Missed"
        case .next: value = "\(fig(c.toGo ?? 0)) \(toWord(plan))"
        case .later: value = ""
        }
        return c.name.isEmpty ? CheckpointWords(title: figure, subtitle: "", value: value)
            : CheckpointWords(title: c.name, subtitle: figure, value: value)
    }

    /// `paceMark(plan)`: where the line stands today as a share of the
    /// head's bar (0…1); nil with no pace along the line, coming down, or no
    /// positive target.
    public static func paceMark(_ plan: Plan?) -> Double? {
        guard let plan, case .along(let p)? = plan.pace else { return nil }
        if JSText.utf8Equal(plan.direction, "decrease") || !(plan.target > 0) { return nil }
        return jsMax(0, jsMin(1, p.shown / plan.target))
    }

    // MARK: A challenge (2.21.10)

    /// `challengePaceWords({ current, target, startDay, endDay, now, fig,
    /// whole, reaches })`: a challenge's pace over its own days, from
    /// nothing at its start. `""` when it says nothing: no target, met, not
    /// running, too early for a projection while on pace, or a day that
    /// doesn't parse (C-237). A nil or `""` day is no day.
    public static func challengePaceWords(current: Double, target: Double, startDay: String?, endDay: String?,
                                          now: Date, fig: GoalFigureFormatter, whole: Bool = false,
                                          reaches: String = "", cal: JSCalendar) -> String {
        guard current.isFinite, target.isFinite, target > 0, current < target else { return "" }
        guard let startDay, !startDay.isEmpty, let endDay, !endDay.isEmpty,
              !Analytics.precedes(endDay, startDay) else { return "" }
        let today = cal.dayKey(now)
        if Analytics.precedes(today, startDay) || Analytics.precedes(endDay, today) { return "" }
        guard let span = daysFrom(startDay, endDay, cal: cal), let t = daysFrom(startDay, today, cal: cal) else {
            return ""
        }
        let points = [PlanPoint(x: 0, y: 0), PlanPoint(x: span + 1, y: target)]
        let p = paceAlong(points: points, t: t, current: current, baseline: 0, target: target, whole: whole,
                          today: today, cal: cal)
        let behind = p.state == .behind && (whole ? p.behindBy >= 1 : printsSomething(fig, p.behindBy))
        let there = reaches.isEmpty ? "gets you there" : "reaches \(reaches)"
        // The last day: what is left today, on pace or not.
        if p.daysLeft <= 1, p.remaining > 0 {
            return "\(behind ? "Behind the pace" : "On pace"), \(rateWords(p.remaining, daysLeft: 1, fig: fig)) \(there)."
        }
        // On pace: what the rate comes to only when it gets there.
        if !behind {
            guard let projected = p.projected else { return "" }
            return projected >= target ? "On pace, \(fig(projected)) at this rate." : "On pace."
        }
        let rate = rateWords(p.remaining, daysLeft: Double(p.daysLeft), fig: fig)
        return rate.isEmpty ? "Behind the pace." : "Behind the pace, \(rate) \(there)."
    }

    // MARK: JS numbers

    /// `x || 0` on a number: nil, NaN and -0 are 0.
    private static func orZero(_ x: Double?) -> Double {
        guard let x, !x.isNaN, x != 0 else { return 0 }
        return x
    }

    /// `Math.max(a, b)`: NaN if either is, +0 over -0.
    private static func jsMax(_ a: Double, _ b: Double) -> Double {
        if a.isNaN || b.isNaN { return .nan }
        if a == 0, b == 0 { return a.sign == .plus ? a : b }
        return a > b ? a : b
    }

    /// `Math.min(a, b)`: NaN if either is, -0 over +0.
    private static func jsMin(_ a: Double, _ b: Double) -> Double {
        if a.isNaN || b.isNaN { return .nan }
        if a == 0, b == 0 { return a.sign == .minus ? a : b }
        return a < b ? a : b
    }

    /// `Array#sort(compare)` as V8 runs it: under 64 items one run, found
    /// (a strictly descending one reversed) and then grown by binary
    /// insertion, so a comparator that isn't consistent (a value that reads
    /// NaN, ordered by date against one ordered by value) orders as the web
    /// orders. A NaN result reads 0. From 64 items a consistent comparator
    /// orders the same under any stable sort.
    static func v8Sort<T>(_ items: [T], _ compare: (T, T) -> Double) -> [T] {
        let n = items.count
        guard n >= 2 else { return items }
        func order(_ x: T, _ y: T) -> Double {
            let v = compare(x, y)
            return v.isNaN ? 0 : v
        }
        guard n < 64 else { return items.stableSorted { order($0, $1) < 0 } }
        var a = items
        // CountAndMakeRun.
        var run = 2
        let descending = order(a[1], a[0]) < 0
        var previous = a[1]
        while run < n {
            let o = order(a[run], previous)
            if descending ? o >= 0 : o < 0 { break }
            previous = a[run]
            run += 1
        }
        if descending { a[0 ..< run].reverse() }
        // BinaryInsertionSort.
        for start in run ..< n {
            let pivot = a[start]
            var left = 0
            var right = start
            while left < right {
                let mid = left + ((right - left) >> 1)
                if order(pivot, a[mid]) < 0 { right = mid } else { left = mid + 1 }
            }
            var p = start
            while p > left {
                a[p] = a[p - 1]
                p -= 1
            }
            a[left] = pivot
        }
        return a
    }
}
