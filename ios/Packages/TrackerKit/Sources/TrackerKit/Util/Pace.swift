import Foundation

// utils/pace.js (04 §1.14, §2.15): where a reach goal or a project should be
// today on a straight line from its start to its target, in real (unscaled)
// numbers.
//
// The JS takes a Date or an ISO string in one parameter; here each is its
// own overload. A string is read as `new Date(s)` reads it (`JSDate.parse`,
// narrower than V8 on purpose: 01 §3.6), and text that is no date is an
// Invalid Date, as in the JS: the pace is then still worked out, in NaN,
// and reads as not on pace. Only a date that is missing gives no pace.
//
// Days are counted as the JS counts them: local midnight to local midnight
// in raw milliseconds over 86 400 000, rounded (04 §2.0.1), so a change of
// clocks between the two never adds or drops a day.

/// What `targetPace` answers. Every figure is nil when there is no pace.
///
/// A start or a target date that is text and no date is an Invalid Date in
/// the JS, and the pace is worked out all the same: `hasPace` is true,
/// `onPace` false and every figure NaN. Such a pace is still equal to
/// itself (`==` and `hash(into:)` call NaN equal to NaN, `FigureEquality`),
/// and `Int(_:)` of one of its figures traps: read it through
/// `jsInt(saturating:)`, or test `isFinite` first.
public struct TargetPace: Sendable, Hashable {
    /// False without a start date and a target date.
    public var hasPace: Bool
    public var onPace: Bool?
    /// Where the line is today.
    public var expectedToday: Double?
    /// What the line gains a day.
    public var requiredRate: Double?
    /// Where today's own rate ends up on the target day.
    public var projectedFinishValue: Double?
    /// `current` less `expectedToday`.
    public var deltaFromExpected: Double?

    public init(hasPace: Bool, onPace: Bool? = nil, expectedToday: Double? = nil, requiredRate: Double? = nil,
                projectedFinishValue: Double? = nil, deltaFromExpected: Double? = nil) {
        self.hasPace = hasPace
        self.onPace = onPace
        self.expectedToday = expectedToday
        self.requiredRate = requiredRate
        self.projectedFinishValue = projectedFinishValue
        self.deltaFromExpected = deltaFromExpected
    }

    /// Field by field, with a figure that is NaN equal to one that is NaN.
    public static func == (a: TargetPace, b: TargetPace) -> Bool {
        a.hasPace == b.hasPace && a.onPace == b.onPace
            && FigureEquality.same(a.expectedToday, b.expectedToday) && FigureEquality.same(a.requiredRate, b.requiredRate)
            && FigureEquality.same(a.projectedFinishValue, b.projectedFinishValue)
            && FigureEquality.same(a.deltaFromExpected, b.deltaFromExpected)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(hasPace)
        hasher.combine(onPace)
        for figure in [expectedToday, requiredRate, projectedFinishValue, deltaFromExpected] {
            FigureEquality.hash(figure, into: &hasher)
        }
    }
}

/// What `projectPace` answers.
///
/// As `TargetPace`: over a date that is text and no date, `hasPace` is
/// true, `onPace` false and `expectedPct` NaN, and the value is still equal
/// to itself.
public struct ProjectPaceResult: Sendable, Hashable {
    /// False without a start date and a target date.
    public var hasPace: Bool
    public var onPace: Bool?
    /// The share of the time gone, 0...1. NaN over a date that is no date.
    public var expectedPct: Double?

    public init(hasPace: Bool, onPace: Bool? = nil, expectedPct: Double? = nil) {
        self.hasPace = hasPace
        self.onPace = onPace
        self.expectedPct = expectedPct
    }

    /// Field by field, with an `expectedPct` that is NaN equal to one that
    /// is NaN.
    public static func == (a: ProjectPaceResult, b: ProjectPaceResult) -> Bool {
        a.hasPace == b.hasPace && a.onPace == b.onPace && FigureEquality.same(a.expectedPct, b.expectedPct)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(hasPace)
        hasher.combine(onPace)
        FigureEquality.hash(expectedPct, into: &hasher)
    }
}

/// utils/pace.js in one time zone.
public struct Pace: Sendable {
    public let cal: JSCalendar

    public init(cal: JSCalendar) {
        self.cal = cal
    }

    /// pace.js#daysBetween: the local days from `a`'s day to `b`'s, below 0
    /// when `b` is the earlier.
    public func daysBetween(_ a: Date, _ b: Date) -> Int {
        Int(days(from: JSTime.ms(a), to: JSTime.ms(b)))
    }

    // MARK: - A target

    /// pace.js#targetPace: where a value going from `startValue` to
    /// `targetValue` between two dates should be on `today`'s day, against
    /// where it is (`current`).
    ///
    /// The span is one day at least, and `today` is held inside it. Any
    /// `direction` but the exact `increase` is on pace at or under the line.
    public func targetPace(startValue: Double = 0, targetValue: Double, startDate: Date?, targetDate: Date?,
                           direction: String = "increase", current: Double = 0, today: Date) -> TargetPace {
        guard let startDate, let targetDate else { return TargetPace(hasPace: false) }
        return targetPace(startValue: startValue, targetValue: targetValue, start: JSTime.ms(startDate),
                          target: JSTime.ms(targetDate), increase: direction == "increase", current: current, today: today)
    }

    /// The same from a record's own ISO strings. Text that is no date is
    /// an Invalid Date: the pace is there, every figure NaN, and not on pace.
    @_disfavoredOverload
    public func targetPace(startValue: Double = 0, targetValue: Double, startDate: String?, targetDate: String?,
                           direction: String = "increase", current: Double = 0, today: Date) -> TargetPace {
        guard let startDate, let targetDate else { return TargetPace(hasPace: false) }
        return targetPace(startValue: startValue, targetValue: targetValue, start: time(startDate), target: time(targetDate),
                          increase: direction == "increase", current: current, today: today)
    }

    /// pace.js#targetPaceForTracker: the pace of a tracker's reach goal,
    /// from `goal.targetValue`, `direction`, `startValue` and `deadline`
    /// (else the record's `targetDate`) and the record's `startDate`, at
    /// the tracker's scale. `current` is the real reading, which the caller
    /// derives. No pace unless the goal is a reach with a target, a start
    /// date and a date to be there by.
    ///
    /// A date that is not a string counts as missing.
    public func targetPace(for t: TrackerRef, current: Double = 0, today: Date) -> TargetPace {
        let v = t.value
        let goal = v["goal"]?.objectValue ?? [:]
        guard goal["type"]?.stringValue == "reach", let target = goal["targetValue"], !target.isNull,
              let startDate = v["startDate"]?.stringValue,
              let targetDate = goal["deadline"]?.stringValue ?? v["targetDate"]?.stringValue
        else { return TargetPace(hasPace: false) }
        let scale = Scale.clamp(v["scale"])
        let direction = goal["direction"]
        return targetPace(startValue: fromStored(jsNumberOrZero(goal["startValue"]), scale: scale),
                          targetValue: fromStored(jsNumber(target), scale: scale),
                          start: time(startDate), target: time(targetDate),
                          // goal.direction || 'increase'
                          increase: !jsTruthy(direction) || direction?.stringValue == "increase",
                          current: current, today: today)
    }

    private func targetPace(startValue: Double, targetValue: Double, start: Double, target: Double, increase: Bool,
                            current: Double, today: Date) -> TargetPace {
        let (totalDays, elapsed) = span(start: start, target: target, today: today)
        let requiredRate = (targetValue - startValue) / totalDays
        let expectedToday = startValue + requiredRate * elapsed
        let observedRate = elapsed > 0 ? (current - startValue) / elapsed : 0
        let remaining = totalDays - elapsed
        return TargetPace(hasPace: true, onPace: increase ? current >= expectedToday : current <= expectedToday,
                          expectedToday: expectedToday, requiredRate: requiredRate,
                          projectedFinishValue: current + observedRate * remaining,
                          deltaFromExpected: current - expectedToday)
    }

    // MARK: - A project

    /// pace.js#projectPace: the share of the time between two dates that is
    /// gone on `today`'s day, against the share of the work done
    /// (`actualPct`, 0...1).
    public func projectPace(startDate: Date?, targetDate: Date?, actualPct: Double = 0, today: Date) -> ProjectPaceResult {
        guard let startDate, let targetDate else { return ProjectPaceResult(hasPace: false) }
        return projectPace(start: JSTime.ms(startDate), target: JSTime.ms(targetDate), actualPct: actualPct, today: today)
    }

    /// The same from a record's own ISO strings (`startDate`, `targetDate`).
    /// Text that is no date is an Invalid Date: the pace is there, NaN, and
    /// not on pace.
    @_disfavoredOverload
    public func projectPace(startDate: String?, targetDate: String?, actualPct: Double = 0, today: Date) -> ProjectPaceResult {
        guard let startDate, let targetDate else { return ProjectPaceResult(hasPace: false) }
        return projectPace(start: time(startDate), target: time(targetDate), actualPct: actualPct, today: today)
    }

    private func projectPace(start: Double, target: Double, actualPct: Double, today: Date) -> ProjectPaceResult {
        let (totalDays, elapsed) = span(start: start, target: target, today: today)
        let expectedPct = elapsed / totalDays
        return ProjectPaceResult(hasPace: true, onPace: actualPct >= expectedPct, expectedPct: expectedPct)
    }

    // MARK: - Days

    /// `Math.max(1, daysBetween(start, target))` and
    /// `Math.max(0, Math.min(totalDays, daysBetween(start, today)))`.
    private func span(start: Double, target: Double, today: Date) -> (totalDays: Double, elapsed: Double) {
        let totalDays = jsMathMax(1, days(from: start, to: target))
        return (totalDays, jsMathMax(0, jsMathMin(totalDays, days(from: start, to: JSTime.ms(today)))))
    }

    /// `new Date(iso).getTime()`: NaN for text that is no date.
    private func time(_ iso: String) -> Double {
        JSDate.parse(iso, cal: cal).map(JSTime.ms) ?? .nan
    }

    /// pace.js#startOfDay: the local midnight of a time value's day; NaN
    /// stays NaN.
    private func startOfDay(_ time: Double) -> Double {
        time.isNaN ? .nan : JSTime.ms(cal.startOfDay(JSTime.date(ms: time)))
    }

    /// pace.js#daysBetween over time values.
    private func days(from a: Double, to b: Double) -> Double {
        jsRound((startOfDay(b) - startOfDay(a)) / JSTime.msPerDay)
    }
}
