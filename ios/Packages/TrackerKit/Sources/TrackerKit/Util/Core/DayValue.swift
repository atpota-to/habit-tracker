// The metric pipeline's input (docs/ios/port/04-utils-core.md §3.2; 00-conventions
// §3.10): `{ value: { date, value } }` as `metrics.js` reads an entry.
//
// `EntryRef.dayValue` reads one entry record into it.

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

public extension EntryRef {
    /// The entry's `date` (a string, else nil) and `value` (a number of either
    /// kind, else nil: absent, `null` or not a number).
    var dayValue: DayValue {
        DayValue(date: value["date"]?.stringValue, value: value["value"]?.doubleValue)
    }
}
