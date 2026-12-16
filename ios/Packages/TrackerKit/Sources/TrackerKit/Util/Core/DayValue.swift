// The metric pipeline's input (docs/ios/port/04-utils-core.md §3.2; 00-conventions
// §3.10): `{ value: { date, value } }` as `metrics.js` reads an entry.
//
// `EntryRef.dayValue` (date: `value.date`; value: `raw["value"]?.doubleValue`)
// joins this file with the model (K1.2), which defines `EntryRef`.

import Foundation

/// One entry's day and number. `value == nil`: absent, JSON null or not a number.
public struct DayValue: Sendable, Hashable {
    public var date: String?
    public var value: Double?

    public init(date: String?, value: Double?) {
        self.date = date
        self.value = value
    }
}
