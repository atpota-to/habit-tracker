// "Kept" (docs/ios/port/05-utils-trackers.md §2.16; `src/utils/kept.js`): a
// tracker's per-day benchmark, and whether its goal was met on a given day.
// Here are the two functions 04's `Readings` reads (04 §2.11.6): the week's
// counts and the desktop ledger's rows join with the rest of 05's `Kept`.
//
// A project's day reads its steps through `ProjectModel.projectSteps`, so
// one whose linked goals are met now reads as kept.

import Foundation

public enum Kept {
    /// `value.scale || 0` as `fromStored` clamps it.
    private static func scale(_ t: TrackerRef) -> Int { Scale.clamp(t.value["scale"]) }

    private static let perCadence: [String: Double] = ["daily": 1, "weekly": 7, "monthly": 30, "yearly": 365]
    private static let perPeriod: [String: Double] = ["day": 1, "week": 7, "month": 30, "year": 365]

    private static func days(_ table: [String: Double], _ key: JSONValue?) -> Double? {
        key?.stringValue.flatMap { Analytics.codeUnitLookup(table, $0) }
    }

    /// `paceFor(tracker)`: what its goal asks of one day, a real number
    /// (seconds for time): a reach that sums spread over its cadence, else
    /// its period; a streak's times; a limit's cap; a range's ceiling. nil
    /// without a goal, and for a total or a count in all, which builds over
    /// time and sets no day's (D-30).
    public static func paceFor(_ t: TrackerRef) -> Double? {
        guard let g = t.goal?.raw, !Units.isNullish(g["type"]) else { return nil }
        let substrate = t.substrate
        let places = substrate == .number ? scale(t) : 0
        func real(_ raw: JSONValue?) -> Double? {
            Units.isNullish(raw) ? nil : fromStored(Analytics.numberOr0(raw), scale: places)
        }
        if Units.isString(g["type"], "reach"), let target = real(g["targetValue"]) {
            // A count sums, as the engine reads it.
            let counted = Units.isString(g["basis"], "count") || substrate == .list || substrate == .game
            if !counted, !Units.isString(g["aggregation"], "sum") { return target }
            let frequency = g["cadence"]?.objectValue?["frequency"]
            if jsTruthy(frequency) { return target / (days(perCadence, frequency) ?? 1) }
            return days(perPeriod, g["period"]).map { target / $0 }
        }
        if Units.isString(g["type"], "limit"), let cap = real(g["targetValue"]) { return cap }
        if Units.isString(g["type"], "range"), let ceiling = real(g["max"]) { return ceiling }
        return Units.isString(g["type"], "streak") ? Double(Metrics.habitTarget(t)) : nil
    }

    /// `keptOnDate(tracker, entries, date, now, ctx)`: was its goal met on one
    /// local day? nil without a goal. `ctx` lets a project work out its linked
    /// steps, which read as not done without it (and `missingLinkCtx` says
    /// so).
    public static func keptOnDate(_ t: TrackerRef, entries: [EntryRef], date key: String, now: Date, cal: JSCalendar,
                                  viewer: UnitsViewer, ctx: ProjectContext? = nil, log: LogSink = .silent) -> Bool? {
        guard t.hasActiveGoal, let g = t.goal?.raw else { return nil }
        let substrate = t.substrate
        if substrate == .project {
            let project = ProjectModel(engine: GoalEngine(cal: cal, viewer: viewer), log: log)
            let (done, total) = project.projectSteps(t, ctx: ctx, where: "kept.keptOnDate", now: now)
            return total > 0 && done == total
        }
        let pace = paceFor(t)
        let limit = Units.isString(g["type"], "limit")
        let day = entries.filter { Units.isString($0.value["date"], key) }
        /// `pace ? n >= pace : n > 0`.
        func reached(_ n: Double) -> Bool {
            guard let pace, pace != 0, !pace.isNaN else { return n > 0 }
            return n >= pace
        }
        switch substrate {
        case .time?, .list?, .dataset?, .game?:
            let n = substrate == .time ? day.reduce(0) { $0 + Analytics.numberOr0($1.value["value"]) } : Double(day.count)
            return limit ? n <= (pace ?? .infinity) : reached(n)
        default:
            break
        }
        let places = scale(t)
        let stored = day.last.map { jsNumber($0.value["value"]) }.flatMap { $0.isFinite ? $0 : nil }
        let v = stored.map { fromStored($0, scale: places) }
        if limit { return (v ?? 0) <= (pace ?? .infinity) }
        guard let v else { return false }
        if Units.isString(g["type"], "range") {
            func end(_ raw: JSONValue?, _ missing: Double) -> Double {
                Units.isNullish(raw) ? missing : fromStored(Analytics.numberOr0(raw), scale: places)
            }
            return v >= end(g["min"], -.infinity) && v <= end(g["max"], .infinity)
        }
        return Units.isString(t.value["inputMethod"], "toggle") ? v > 0 : reached(v)
    }
}
