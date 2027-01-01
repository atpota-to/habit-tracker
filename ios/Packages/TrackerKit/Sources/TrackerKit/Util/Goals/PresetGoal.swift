// A preset's goal descriptor as the goal a record stores (D-60;
// docs/ios/port/05-utils-trackers.md §2.33.0; `src/utils/presetGoal.js`;
// vectors `Fixtures/ideas.json` and the preset-fields fixture).
//
// A preset writes its goal in REAL figures, in its own unit:
//
//   { type: streak, frequency?, timesPerPeriod?, rate? }   "every day", "3 a week"
//   { type: reach, aggregation?, targetValue, period?, scope?, basis?, key?, direction? }
//        an average, a total over a week or a month, a total in all
//   { type: reach, perYear, fromStart?, basis?, key? }
//        a total for the year: `YearGoal` says how much of it is asked for by
//        31 December. `fromStart` counts only from the day it is made
//   { type: range, min, max }                 "7 to 9 hrs"
//   { type: limit, targetValue, frequency? }  "under 7 a week"; 0 is "not once"
//
// A time tracker's figures are hours (stored as seconds): its `store` says so.

import Foundation

extension Drafts {
    /// How a measured preset's goal reads for an owner whose unit isn't the
    /// one it is written in (km, read by someone in miles).
    struct OwnerFigures {
        /// The preset's figure in the owner's unit.
        let to: (Double) -> Double
        /// A figure in the owner's unit as the stored integer.
        let store: (Double) -> Double?
    }

    /// `presetOwnerFigures(metric, pick, scale)`: nil when the owner reads the
    /// preset's own unit.
    static func ownerFigures(_ metric: MeasureUnit, _ pick: MeasureUnit?, scale: Int) -> OwnerFigures? {
        guard let pick, pick != metric else { return nil }
        return OwnerFigures(to: { pick.fromBase(metric.toBase($0)) }, store: { figure in
            let n = jsRound(pick.toBase(figure) * Scale.pow10[scale])
            return n.isFinite ? n : nil
        })
    }

    /// `presetHoursStored(hours)`: a time goal's figure as whole seconds.
    static func hoursStored(_ hours: Double) -> Double? {
        let n = jsRound((hours.isNaN ? 0 : hours) * 3600)
        return n.isFinite ? n : nil
    }

    /// `presetGoal(g, { now, store, owner, count })`: the stored goal, nil for
    /// none. `store` turns a real figure in the preset's unit into the stored
    /// integer; a yearly figure is rounded in the owner's unit, then stored
    /// from it; `count` is a list or a game, whose reach counts entries.
    static func presetGoal(_ g: JSONObject?, now: Date, cal: JSCalendar, store: (Double) -> Double?,
                           owner: OwnerFigures? = nil, count: Bool = false) -> Goal? {
        guard let g, jsTruthy(g["type"]) else { return nil }

        if Units.isString(g["type"], "streak") {
            var cadence: JSONObject = ["frequency": truthyValue(g["frequency"]) ?? "daily"]
            if let times = g["timesPerPeriod"], jsNumber(times) > 1 { cadence["timesPerPeriod"] = times }
            if let rate = g["rate"], !rate.isNull { cadence["rate"] = rate }
            return Goal(raw: ["type": "streak", "cadence": .object(cadence)])
        }

        if Units.isString(g["type"], "range") {
            guard let min = g["min"], !min.isNull, let max = g["max"], !max.isNull else { return nil }
            var goal: JSONObject = ["type": "range"]
            goal["min"] = store(jsNumber(min)).map(number)
            goal["max"] = store(jsNumber(max)).map(number)
            return Goal(raw: goal)
        }

        if Units.isString(g["type"], "limit") {
            let real = jsNumber(g["targetValue"])
            var goal: JSONObject = ["type": "limit", "direction": "decrease",
                                    "cadence": .object(["frequency": truthyValue(g["frequency"]) ?? "daily"])]
            goal["targetValue"] = store(real.isNaN ? 0 : real).map(number)
            return Goal(raw: goal)
        }

        guard Units.isString(g["type"], "reach") else { return nil }
        let basis: JSONValue = count ? "count" : truthyValue(g["basis"]) ?? "value"
        let counted = Units.isString(basis, "count")
        var goal: JSONObject = ["type": "reach", "basis": basis, "aggregation": truthyValue(g["aggregation"]) ?? "sum",
                                "direction": truthyValue(g["direction"]) ?? "increase"]
        goal["key"] = truthyValue(g["key"])
        if let perYear = g["perYear"], !perYear.isNull {
            // A total for the year: a count is a whole number of entries; a
            // figure is rounded where its owner reads it.
            let plan = YearGoal.plan(now: now, cal: cal)
            let figure = YearGoal.figure(jsNumber(perYear), plan: plan, inOwner: counted ? nil : owner?.to)
            goal["targetValue"] = (counted ? figure : owner.map { $0.store(figure) } ?? store(figure)).map(number)
            let stamps = YearGoal.stamps(plan)
            goal["startDate"] = stamps.startDate.map(JSONValue.string)
            goal["deadline"] = stamps.deadline.map(JSONValue.string)
            if jsTruthy(g["fromStart"]) { goal["countFrom"] = "start" }
            return Goal(raw: goal)
        }
        if let target = g["targetValue"], !target.isNull {
            let real = jsNumber(target)
            goal["targetValue"] = (counted ? jsRound(real) : store(real)).map(number)
        }
        // A total over a period ("100 km a month") is that period's.
        goal["period"] = truthyValue(g["period"])
        goal["scope"] = truthyValue(g["scope"])
        return Goal(raw: goal)
    }

    static func truthyValue(_ v: JSONValue?) -> JSONValue? { jsTruthy(v) ? v : nil }
}
