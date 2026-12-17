// `#goal` and `#cadence` (docs/ios/port/01-model.md §2.2, §4.6): the shared
// defs, byte-identical across number, time, list, dataset, game and the
// challenge. A goal's status is derived, never stored (04 `GoalEngine`).
//
// Written in K1.2 (a) because `Kinds`' `hasActiveGoal` reads it; K1.2 (b)
// writes the other def lenses beside it.

import Foundation

/// `#goal`. "None" is the absence of the whole object, or of its `type`.
public struct Goal: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var type: GoalType? { get { read("type") } set { write("type", newValue) } }
    public var basis: GoalBasis? { get { read("basis") } set { write("basis", newValue) } }
    public var key: String? { get { read("key") } set { write("key", newValue) } }
    public var aggregation: GoalAggregation? { get { read("aggregation") } set { write("aggregation", newValue) } }
    public var direction: GoalDirection? { get { read("direction") } set { write("direction", newValue) } }
    public var targetValue: Int? { get { read("targetValue") } set { write("targetValue", newValue) } }
    public var min: Int? { get { read("min") } set { write("min", newValue) } }
    public var max: Int? { get { read("max") } set { write("max", newValue) } }
    public var deadline: String? { get { read("deadline") } set { write("deadline", newValue) } }
    public var cadence: Cadence? { get { read("cadence") } set { write("cadence", newValue) } }
    public var startValue: Int? { get { read("startValue") } set { write("startValue", newValue) } }
    public var period: GoalPeriod? { get { read("period") } set { write("period", newValue) } }
    public var rollingWindowDays: Int? { get { read("rollingWindowDays") } set { write("rollingWindowDays", newValue) } }
    public var scope: GoalScope? { get { read("scope") } set { write("scope", newValue) } }

    /// The raw `type` string, so an unknown type stays visible.
    public var typeRaw: String? { read("type") }

    /// JS `goal?.type != null`: any non-null `type`, an unknown string
    /// included, makes the goal active (01 §4.3).
    public var isActive: Bool {
        guard let t = raw["type"] else { return false }
        return t != .null
    }

    public var effectiveBasis: GoalBasis { basis ?? .value }
    public var effectiveStartValue: Int { startValue ?? 0 }
}

/// `#cadence`.
public struct Cadence: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var frequency: CadenceFrequency? { get { read("frequency") } set { write("frequency", newValue) } }
    public var timesPerPeriod: Int? { get { read("timesPerPeriod") } set { write("timesPerPeriod", newValue) } }
    public var rate: Int? { get { read("rate") } set { write("rate", newValue) } }

    public var effectiveTimesPerPeriod: Int { timesPerPeriod ?? 1 }
}
