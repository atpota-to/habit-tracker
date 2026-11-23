// `#goal` and `#cadence` (01 §2.2, §4.6): an optional objective on a
// tracker's data, and the schedule a streak or a limit keeps.
//
// The number, time, list, dataset and game lexicons and the challenge
// lexicon each declare both, with one shape (a parity contract: an edit
// lands in all six). One lens serves them all.

/// A tracker's or a challenge's `goal`.
///
/// Every key is optional. An object with no `type` is no goal: the tracker
/// is open (`isActive`). A streak is kept on a `cadence`. A reach goal
/// gets to `targetValue` by `aggregation` in `direction`, from
/// `startValue`, maybe by a `deadline`. A range stays between `min` and
/// `max`. A limit stays at or under `targetValue` within its `cadence`.
/// `basis` says what is measured, and `key` names the dataset field or
/// rollup when it is one.
///
/// The numbers are scaled integers at the tracker's scale, or at the bound
/// field's for a dataset. `deadline` is a full datetime string, never a
/// bare date.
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

    /// The `type` string as the record has it, a type this app does not
    /// know included, where `type` reads nil.
    public var typeRaw: String? { read("type") }

    /// JS `goal?.type != null` (kinds.js#hasActiveGoal): whether this is a
    /// goal and not an open tracker's leftover object. It goes by the key
    /// being there, so a type this app does not know still counts, as does
    /// anything else that is not `null`.
    public var isActive: Bool {
        guard let type = raw["type"] else { return false }
        return !type.isNull
    }

    /// `basis`, or the lexicon's default: the entry's value.
    public var effectiveBasis: GoalBasis { basis ?? .value }

    /// `startValue`, or 0, where a reach goal counts from when it names no
    /// start.
    public var effectiveStartValue: Int { startValue ?? 0 }
}

/// A goal's `cadence`: `frequency` is the period, `timesPerPeriod` how
/// many times in each, and `rate` (0 to 100) the share of periods a
/// forgiving streak has to meet. For a limit it is the window the cap
/// applies to.
public struct Cadence: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var frequency: CadenceFrequency? { get { read("frequency") } set { write("frequency", newValue) } }
    public var timesPerPeriod: Int? { get { read("timesPerPeriod") } set { write("timesPerPeriod", newValue) } }
    public var rate: Int? { get { read("rate") } set { write("rate", newValue) } }

    /// `timesPerPeriod`, or the lexicon's default: once.
    public var effectiveTimesPerPeriod: Int { timesPerPeriod ?? 1 }
}
