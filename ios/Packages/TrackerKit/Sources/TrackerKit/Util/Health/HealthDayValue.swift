// One day's figure read from Apple Health (20 §5.2), before it is a tracker's
// number. 20 calls it `DayValue`; that name is the metric pipeline's
// (`Util/Core/DayValue.swift`, 04), so this one says where it comes from
// (00 §5).

/// A local day and the figure Apple Health gives for it, in the unit of the
/// tracker's link (`HealthLink.unit`).
///
/// A day Apple Health has nothing for has no value at all: it is left out
/// of a list of these, never held as 0 (20 §0 item 1).
public struct HealthDayValue: Sendable, Hashable {
    /// The local day key, `YYYY-MM-DD`.
    public let day: String
    public let value: Double

    public init(day: String, value: Double) {
        self.day = day
        self.value = value
    }

    /// The whole number a tracker of `scale` stores for the figure (20
    /// §5.2): the figure times `multiplier`, then `toStored`. `multiplier`
    /// is the unit's (`HealthUnit.multiplier`): 100 for a percentage, which
    /// Apple Health holds as a fraction of 1, so 0.234 at scale 1 is 234.
    ///
    /// The rounding is `toStored`'s, the one every stored number of this
    /// app gets (a tie goes up). 20's sketch rounds a tie away from zero,
    /// which is the same for every figure that is not negative, and a
    /// figure read from Apple Health never is.
    ///
    /// nil where there is no such number: a figure that is not a number, or
    /// one past what an `Int` holds.
    public func stored(scale: Int, multiplier: Int = 1) -> Int? {
        toStored(value * Double(multiplier), scale: scale)
    }
}
