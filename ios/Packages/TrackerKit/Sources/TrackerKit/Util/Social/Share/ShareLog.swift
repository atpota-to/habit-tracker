import Foundation

// utils/shareLog.js (06 §1.24, §2.19): the figure an accountability post
// carries after the tracker's name, which the store's auto-share and a
// tracker's "Preview a post" hand to `ShareText.accountabilityPost`.
//
// A figure is never worded as one log when it is a total: a summed reach
// goal reads through the goal engine, which honours the goal's window, so a
// "20 km a week" tracker posts "Run this week: 14.1 of 20 km", never every
// kilometre ever run.
//
//   number, streak goal     the streak (the post says "· 6-day streak")
//   number, reach, sum      "14.1 of 20 km", with `period` ("this week",
//                           from the goal's scope) or `total` (no window:
//                           "Run so far: …")
//   number, reach, mean     "3.3 avg" (in its window when it has one)
//   number, reach, latest   the latest reading, "8 glasses"
//   number, other or none   the latest reading
//   time                    today's summed duration, unpadded ("1h 6m");
//                           the streak for a streak goal, counting sessions
//                           a day
//   valueScaled given       that one value (a new best), no window
//   list, dataset, game,    no figure (the note, or the caller's words)
//   project
//
// Pure: no store, no clock (`now` is a parameter), no hasConnection (a
// connected tracker's figure is its own entries', like any other).

public enum ShareLog {
    /// shareLog.js#goalPeriodWords: the window a goal's figure covers, in
    /// words: `today`, `this week`, `this month`, `in the last 7 days`, else
    /// `""`. Only a goal scoped to the `current` period has one.
    ///
    /// A rolling window's days are `Number(rollingWindowDays) || 7`, written
    /// as JS writes a number (`14`, `1.5`, `1e+21`): a missing, `null`,
    /// zero or unreadable count is 7.
    public static func goalPeriodWords(_ g: Goal?) -> String {
        guard let raw = g?.raw, jsStrictEquals(raw["scope"], .string("current")) else { return "" }
        let period = raw["period"]
        if jsStrictEquals(period, .string("day")) { return "today" }
        if jsStrictEquals(period, .string("week")) { return "this week" }
        if jsStrictEquals(period, .string("month")) { return "this month" }
        if jsStrictEquals(period, .string("rolling")) {
            let days = jsNumber(raw["rollingWindowDays"])
            return "in the last \(jsNumberString(days.isNaN || days == 0 ? 7 : days)) days"
        }
        return ""
    }

    /// shareLog.js#logShareFigure: the figure for `t`'s post, from its
    /// entries at `now`. A nil tracker has none (every field its default).
    ///
    /// `valueScaled` is one stored value (a new best, or the session just
    /// logged): it stands in for the derived figure and has no window. For
    /// a number tracker it is read at the tracker's `scale`; for a time
    /// tracker it is seconds, and a streak goal still counts the streak.
    ///
    /// Everything is read in `cal`'s one zone, as the JS reads the
    /// process's: the goal (through `GoalEngine`, so a summed goal is the
    /// sum in its own window), a streak (through `Metrics`) and a time
    /// tracker's today (`cal`'s day key of `now`). `locale` writes the
    /// numbers (`formatNum`).
    ///
    /// Where this is narrower than the JS: a number entry's `value` that is
    /// not a JSON number counts as none in a streak, as everywhere in the
    /// metric pipeline (`EntryRef.dayValue`, 04 §6 question 6).
    public static func logShareFigure(_ t: TrackerRef?, entries: [EntryRef], valueScaled: Int? = nil, now: Date,
                                      locale: Locale, cal: JSCalendar) -> ShareFigure {
        var out = ShareFigure()
        guard let t else { return out }
        let engine = GoalEngine(cal: cal)
        let metrics = Metrics(cal: cal)
        let v = t.value
        // kinds.js#goalOf; a goal that is no object has no `type`.
        let goal = v["goal"]?.objectValue
        let type = goal?["type"]

        switch t.substrate {
        case .number?:
            // `v.unit || ''`: nil exactly when the JS value is falsy. A truthy
            // one that prints as "" (a list) still writes its space.
            let unit = jsTruthyText(v["unit"])
            if let valueScaled {
                // fromStored(valueScaled, v.scale || 0)
                out.valueText = withUnit(fromStored(valueScaled, scale: Scale.clamp(v["scale"])), unit, locale)
                return out
            }
            if jsStrictEquals(type, .string("streak")) {
                out.streak = metrics.habitStreak(entries.map(\.dayValue), period: Metrics.habitPeriod(t),
                                                 target: Metrics.habitTarget(t), now: now)
                return out
            }
            let s = engine.deriveGoalStatus(t, entries: entries, now: now)
            guard !s.indeterminate, let current = s.current, current.isFinite else { return out }
            // s.unit || unit. The engine's unit is `v.unit || ''` printed (or
            // a word of its own), so where it is "" the tracker's is read
            // again, list or not.
            let u = s.unit.isEmpty ? unit : s.unit
            if jsStrictEquals(type, .string("reach")) {
                // goal.aggregation || 'latest': anything but sum and mean reads as latest.
                let aggregation = goal?["aggregation"]
                if jsStrictEquals(aggregation, .string("sum")) {
                    // Number(s.target) > 0; a target that is none is not above 0.
                    out.valueText = (s.target ?? 0) > 0
                        ? "\(JSFormat.formatNum(current, locale: locale)) of \(withUnit(s.target ?? 0, u, locale))"
                        : withUnit(current, u, locale)
                    out.period = goalPeriodWords(goal.map(Goal.init(raw:)))
                    out.total = out.period.isEmpty
                } else if jsStrictEquals(aggregation, .string("mean")) {
                    out.valueText = "\(withUnit(current, u, locale)) avg"
                    out.period = goalPeriodWords(goal.map(Goal.init(raw:)))
                } else {
                    out.valueText = withUnit(current, u, locale)
                }
                return out
            }
            out.valueText = withUnit(current, u, locale)
            return out

        case .time?:
            if jsStrictEquals(type, .string("streak")) {
                out.streak = metrics.habitStreak(Analytics.dailyItemCounts(entries), period: Metrics.habitPeriod(t),
                                                 target: Metrics.habitTarget(t), now: now)
            }
            if let valueScaled {
                out.valueText = DurationText.formatDuration(Double(valueScaled))
                return out
            }
            let today = cal.dayKey(now)
            let day = Analytics.dailyDurationTotals(entries).first { $0.date.map { JSText.utf8Equal($0, today) } ?? false }
            // `?.value?.value || 0`: none and NaN are 0, so no figure.
            let secs = day?.value ?? 0
            if secs > 0 { out.valueText = DurationText.formatDuration(secs) }
            return out

        default:
            return out
        }
    }

    /// shareLog.js#withUnit: `formatNum(n)`, then the unit after a space
    /// when there is one. `unit` is nil exactly when the JS's is falsy, so
    /// a list's `""` keeps the space (`"8 "`).
    private static func withUnit(_ n: Double, _ unit: String?, _ locale: Locale) -> String {
        let number = JSFormat.formatNum(n, locale: locale)
        return unit.map { number + " " + $0 } ?? number
    }
}
