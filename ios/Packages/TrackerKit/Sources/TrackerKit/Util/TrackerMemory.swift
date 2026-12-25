// What was last worked out of each tracker. What watches the account hears of
// every change to it, and nearly always it is one tracker's entries that
// changed: only that tracker is read again.

import Foundation

/// Kept while a tracker's record, its entries and the `Context` they were read
/// in (the day, the reader's units) are the same.
struct TrackerMemory<Context: Equatable, Value> {
    private struct Known {
        var tracker: TrackerRef?
        var entries: [EntryRef]
        var value: Value
    }

    private var context: Context?
    private var known: [String: Known] = [:]

    /// Forgets everything read in another context, and once a good many are
    /// gone, those that aren't here any more.
    mutating func begin(_ context: Context, count: Int) {
        guard self.context != context || known.count > count + 50 else { return }
        self.context = context
        known = [:]
    }

    /// - Parameter t: nil for entries whose tracker is gone.
    mutating func value(_ uri: String, _ t: TrackerRef?, _ entries: [EntryRef], _ make: () -> Value) -> Value {
        // The same list is told at once from its storage; one read again from
        // the account, and equal, entry by entry.
        if let last = known[uri], last.tracker == t, last.entries.count == entries.count { return last.value }
        let value = make()
        known[uri] = Known(tracker: t, entries: entries, value: value)
        return value
    }
}
