// A goal for the year (D-60; docs/ios/port/05-utils-trackers.md §2.33.0;
// `src/utils/yearGoal.js`; vectors `Fixtures/ideas.json`): how a preset's
// "24 a year" becomes a goal.
//
// The goal engine has no yearly period. A goal for the year is D-30's pace
// toward a goal: a total with a date, from the day it is made to 31 December.
//
//   - The plan starts today and ends on 31 December of this year.
//   - Its target is the year's figure times the share of the year still to
//     come, today included: all of it on 1 January, about a fifth of it in
//     the middle of October. A share is rounded as someone would set it
//     (`roundFigure`), never below 1.
//   - In December there is too little of the year left to plan over, so the
//     plan runs to 31 December of NEXT year, for the whole figure.

import Foundation

/// `yearPlan(now)`'s answer: the plan a yearly goal made on a day runs over.
public struct YearPlan: Sendable, Hashable {
    /// The year it ends in.
    public let year: Int
    /// Day keys: "2026-10-18", "2026-12-31".
    public let start: String
    public let end: String
    /// How much of the year's figure the plan asks for: 1 for all of it.
    public let share: Double
    /// The plan is next year's (made in December).
    public let next: Bool

    public init(year: Int, start: String, end: String, share: Double, next: Bool) {
        self.year = year
        self.start = start
        self.end = end
        self.share = share
        self.next = next
    }
}

public enum YearGoal {
    /// `yearPlan(now)`, by the calendar's own days.
    public static func plan(now: Date, cal: JSCalendar) -> YearPlan {
        let p = cal.parts(of: now)
        let y = p.year
        let next = p.month0 == 11
        let year = next ? y + 1 : y
        let days = isLeap(y) ? 366 : 365
        // Whole days of the year gone before today, counted on the local
        // date's own fields, so a clock change never makes a day 23 hours.
        let gone = (JSEpoch.localMs(y, p.month0, p.day, 0, 0, 0, 0) - JSEpoch.localMs(y, 0, 1, 0, 0, 0, 0)) / JSEpoch.msPerDay
        return YearPlan(year: year, start: cal.dayKey(now), end: "\(year)-12-31",
                        share: next ? 1 : Double(days - gone) / Double(days), next: next)
    }

    /// `roundFigure(x)`: a figure as someone would set it: a whole number, to
    /// two significant figures from 100 up (205.5 is 210, 10,274 is 10,000),
    /// and never below 1.
    public static func roundFigure(_ x: Double) -> Double {
        guard x.isFinite, x >= 1 else { return 1 }
        var step = 1.0
        while x / step >= 100 { step *= 10 }
        return Swift.max(1, jsRound(x / step) * step)
    }

    /// `yearFigure(perYear, plan, inOwner)`: what `perYear` comes to over
    /// `plan`: the figure itself over a whole year, else its share, rounded.
    /// `inOwner` turns the preset's figure into its owner's unit first, and a
    /// converted figure is always rounded, so nobody's goal is "621.37 mi".
    public static func figure(_ perYear: Double, plan: YearPlan, inOwner: ((Double) -> Double)? = nil) -> Double {
        let n = perYear.isNaN ? 0 : perYear
        let whole = inOwner.map { $0(n) } ?? n
        if plan.share >= 1, whole == n { return n }
        return roundFigure(whole * plan.share)
    }

    /// `yearStamps(plan)`: the plan's two days as a goal stores them.
    public static func stamps(_ plan: YearPlan) -> (startDate: String?, deadline: String?) {
        (Dates.dayStamp(plan.start), Dates.dayStamp(plan.end))
    }

    private static func isLeap(_ y: Int) -> Bool { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }
}
