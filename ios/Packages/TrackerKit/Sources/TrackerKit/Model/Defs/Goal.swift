// `#goal`, `#checkpoint`, `#reached` and `#cadence` (docs/ios/port/01-model.md §2.2,
// §4.6): the shared defs, byte-identical across number, time, list, dataset
// and game. The challenge's `#cadence` is byte-identical too; its `#goal` is
// the trackers' less `startDate`, `countFrom` and `checkpoints` (its own
// description aside), and it declares no `#checkpoint` (P9.2, P9.3, D-30).
// One `Goal` lens reads both. A goal's status is derived, never stored (04
// `GoalEngine`), and so is its plan's pace (`goalPace.js`).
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
    /// P9.2: when the plan began, a datetime (04 `Dates.stampDay` reads its day).
    public var startDate: String? { get { read("startDate") } set { write("startDate", newValue) } }
    /// P9.3: what a total or a count counts from (knownValues, open).
    public var countFrom: GoalCountFrom? { get { read("countFrom") } set { write("countFrom", newValue) } }
    /// P9.2: the stepping stones short of `targetValue`, in order (at most 12).
    public var checkpoints: [Checkpoint]? { get { read("checkpoints") } set { write("checkpoints", newValue) } }
    public var cadence: Cadence? { get { read("cadence") } set { write("cadence", newValue) } }
    public var startValue: Int? { get { read("startValue") } set { write("startValue", newValue) } }
    public var period: GoalPeriod? { get { read("period") } set { write("period", newValue) } }
    public var rollingWindowDays: Int? { get { read("rollingWindowDays") } set { write("rollingWindowDays", newValue) } }
    public var scope: GoalScope? { get { read("scope") } set { write("scope", newValue) } }

    /// The raw `type` string, so an unknown type stays visible.
    public var typeRaw: String? { read("type") }

    /// The raw `countFrom` string, so an unknown one stays visible (the JS
    /// counts from the start only on `=== 'start'`).
    public var countFromRaw: String? { read("countFrom") }

    /// JS `goal?.type != null`: any non-null `type`, an unknown string
    /// included, makes the goal active (01 §4.3).
    public var isActive: Bool {
        guard let t = raw["type"] else { return false }
        return t != .null
    }

    public var effectiveBasis: GoalBasis { basis ?? .value }
    public var effectiveStartValue: Int { startValue ?? 0 }
}

/// `#checkpoint` (P9.2, D-30): a figure short of a reach goal's target, with
/// an optional day to reach it by and an optional name.
public struct Checkpoint: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// Required by the lexicon, with no fallback: scaled like the goal's
    /// `targetValue`. Which entries count as checkpoints is `goalPace.js`'s
    /// (`checkpointsOf`: a finite `Number(c.value)`), read from `raw`.
    public var value: Int? { get { read("value") } set { write("value", newValue) } }
    /// The day to reach it by, a datetime (the app writes its noon UTC,
    /// 04 `Dates.dayStamp`).
    public var date: String? { get { read("date") } set { write("date", newValue) } }
    /// Its words (`"Halfway"`), string(300/60).
    public var name: String? { get { read("name") } set { write("name", newValue) } }
}

/// `#reached` (web D-46): something a tracker reached, and when it was written
/// down. `Reached` (Util/) says what goes in and what comes off; `Leveling`
/// counts them, both from the raw list, as the JS does.
public struct ReachedMark: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var kind: ReachedKind? { get { read("kind") } set { write("kind", newValue) } }
    public var kindRaw: String? { read("kind") }
    /// When it was written down, a datetime.
    public var at: String? { get { read("at") } set { write("at", newValue) } }
    /// The figure reached, scaled like the goal's `targetValue`; for a
    /// project, how many steps it had.
    public var value: Int? { get { read("value") } set { write("value", newValue) } }
    /// The goal's `startDate` at the time, if it had one.
    public var startDate: String? { get { read("startDate") } set { write("startDate", newValue) } }
    /// The checkpoint's name, if it had one.
    public var name: String? { get { read("name") } set { write("name", newValue) } }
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
