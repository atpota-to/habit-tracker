// One local day's figure from Apple Health (docs/ios/port/20-healthkit.md
// §5.2, its `DayValue`; renamed by 00-conventions.md §5, since 04's `DayValue`
// is an entry's day and number).

import Foundation

public struct HealthDayValue: Sendable, Hashable {
    /// The local day key, `YYYY-MM-DD`.
    public var day: String
    /// The real figure, before the tracker's scale.
    public var value: Double

    public init(day: String, value: Double) {
        self.day = day
        self.value = value
    }
}
