// The figure an accountability post carries (docs/ios/port/06-utils-social.md
// §2.19, §3.10; vectors §5.17; `src/utils/shareLog.js`): what an auto-share and
// "Preview a post" put after the tracker's name, worded by
// `ShareText.accountabilityPost`.
//
// A TOTAL IS NEVER WORDED AS IF IT WERE ONE LOG: a summed goal reads through
// the goal engine, which honours the goal's window, so a "20 km a week" tracker
// posts "Run this week: 14.1 of 20 km", one that counts from its start says
// from when ("Books since 1 Jan: 7 of 24 books", D-30), and only a total over
// everything is "so far".
//
// The post is composed once for everyone in the composer's units (D-25), and
// the composer is the tracker's owner, so `viewer` is the owner's and their pin
// is honoured.
//
// A FORM POSTS NO FIGURE, a workout included ("Logged Running"), so nothing a
// private column holds can reach one. The owner's rows are joined with their
// private parts: any figure added for a form later must read public inputs
// alone, from `FieldPrivacy.broadcastRows`.

import Foundation

public enum ShareLog {
    /// The window a goal's figure covers: "today", "this week", "this month",
    /// "in the last 7 days", else "".
    public static func goalPeriodWords(_ g: Goal?) -> String {
        guard let raw = g?.raw, Units.isString(raw["scope"], "current") else { return "" }
        switch raw["period"]?.stringValue {
        case "day": return "today"
        case "week": return "this week"
        case "month": return "this month"
        case "rolling":
            let days = jsNumber(raw["rollingWindowDays"])
            return "in the last \(jsNumberString(days.isNaN || days == 0 ? 7 : days)) days"
        default: return ""
        }
    }

    /// The figure for a tracker's post. `valueScaled`, a stored value, stands
    /// in for the derived one (a new best).
    public static func logShareFigure(_ t: TrackerRef?, entries: [EntryRef], valueScaled: Int? = nil, now: Date,
                                      engine: GoalEngine, metrics: Metrics, locale: Locale, cal: JSCalendar,
                                      viewer: UnitsViewer) -> ShareFigure {
        guard let t else { return ShareFigure() }
        let viewer = viewer.forOthers
        switch t.substrate {
        case .number:
            return number(t, entries, valueScaled: valueScaled, now: now, engine: engine, metrics: metrics, locale: locale, cal: cal,
                          viewer: viewer)
        case .time:
            var out = ShareFigure()
            if Units.isString(t.goal?.raw["type"], "streak") {
                out.streak = metrics.habitStreak(Analytics.dailyItemCounts(entries), period: Metrics.habitPeriod(t),
                                                 target: Metrics.habitTarget(t), now: now)
            }
            if let valueScaled {
                out.valueText = DurationText.formatDuration(Double(valueScaled))
                return out
            }
            let today = cal.dayKey(now)
            if let seconds = Analytics.dailyDurationTotals(entries).first(where: { $0.date == today })?.value, seconds > 0 {
                out.valueText = DurationText.formatDuration(seconds)
            }
            return out
        default:
            return ShareFigure()
        }
    }

    private static func number(_ t: TrackerRef, _ entries: [EntryRef], valueScaled: Int?, now: Date, engine: GoalEngine, metrics: Metrics,
                               locale: Locale, cal: JSCalendar, viewer: UnitsViewer) -> ShareFigure {
        let own = Analytics.truthyString(t.value["unit"]) ?? "", holder = FigureHolder(t)
        func withUnit(_ n: Double, _ unit: String) -> String {
            JSFormat.formatNum(n, locale: viewer.locale) + (unit.isEmpty ? "" : " \(unit)")
        }
        if let valueScaled {
            return ShareFigure(valueText: Figures.measuredFigureStored(holder, Double(valueScaled), viewer: viewer)
                ?? withUnit(fromStored(valueScaled, scale: t.value["scale"]?.intValue), own))
        }
        let goal = t.goal
        if Units.isString(goal?.raw["type"], "streak") {
            return ShareFigure(streak: metrics.habitStreak(entries.map(\.dayValue), period: Metrics.habitPeriod(t),
                                                           target: Metrics.habitTarget(t), now: now))
        }
        let s = engine.deriveGoalStatus(t, entries: entries, now: now)
        guard !s.indeterminate, let current = s.current, current.isFinite else { return ShareFigure() }
        let unit = s.unit.isEmpty ? own : s.unit
        // A status's figures are record numbers; a limit of 0 counts clean days.
        let measured = s.unit != "days" && Figures.isMeasured(holder)
        func figure(_ n: Double, _ opts: FigureOpts = .init()) -> String? {
            measured ? Figures.measuredFigure(holder, n, opts, viewer: viewer) : nil
        }
        let reading = figure(current) ?? withUnit(current, unit)
        guard let goal, Units.isString(goal.raw["type"], "reach") else { return ShareFigure(valueText: reading) }
        switch goal.raw["aggregation"]?.stringValue {
        case "sum":
            var out = ShareFigure(valueText: reading)
            if let target = s.target, target > 0 {
                out.valueText = measured
                    ? "\(figure(current, FigureOpts(bare: true)) ?? "") of \(figure(target, FigureOpts(trim: true)) ?? "")"
                    : "\(JSFormat.formatNum(current, locale: viewer.locale)) of \(withUnit(target, unit))"
            }
            out.period = goalPeriodWords(goal)
            if out.period.isEmpty {
                let since = GoalPace.dayText(engine.countFromDay(goal, agg: "sum", tracker: t), now: now, cal: cal, locale: locale)
                if !since.isEmpty { out.period = "since \(since)" }
            }
            out.total = out.period.isEmpty
            return out
        case "mean":
            return ShareFigure(valueText: "\(reading) avg", period: goalPeriodWords(goal))
        default:
            return ShareFigure(valueText: reading)
        }
    }
}
