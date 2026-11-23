// The one shape the metric and chart pipeline reads (04 §3.2, §3.4): the JS
// `{ value: { date, value } }`, which is an entry record and also what the
// projections make of entries (a day's count of items, its seconds, a
// field's value, a rollup's).

/// A day and its number, as `metrics.js` and `analytics.js` read an entry.
///
/// `date` is the local day key, nil for a record without one. `value` is
/// the stored number, nil where the record has none: no `value` key, a JSON
/// `null`, or anything that is not a number (the web never writes a string
/// there, and one is read as absent: 04 §6 question 6).
public struct DayValue: Sendable, Hashable {
    public var date: String?
    public var value: Double?

    public init(date: String?, value: Double?) {
        self.date = date
        self.value = value
    }
}

public extension EntryRef {
    /// The entry as the metric pipeline reads it: `value.date` and
    /// `value.value`. A dataset row has no `value` key (R15) and reads nil.
    var dayValue: DayValue {
        DayValue(date: entry.date, value: value["value"]?.doubleValue)
    }
}
