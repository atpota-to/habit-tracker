// The words a clock's toasts say (docs/ios/port/12-screens-trackers.md §1.4,
// §13; 00 §4, C-76; `src/hooks/useTrackerClock.js`). Every stop says what it
// logged. The app's `ClockActions` stops and starts the clock and shows them:
// a stop for 2.5 s, a start that stopped another tracker's clock for 3.5 s.

import Foundation

public enum ClockWords {
    /// "Logged 1h 06m of Reading". `name` is the tracker's; without one it is
    /// "the other tracker".
    public static func stopped(seconds: Int, of name: String?) -> String {
        "Logged \(DurationText.formatDurationPadded(Double(seconds))) of \(some(name) ?? "the other tracker")"
    }

    /// "Logged 1h 06m of Reading. Piano is running now.": starting `name`
    /// stopped the clock on `other`.
    public static func startedOver(seconds: Int, of other: String?, now name: String?) -> String {
        "\(stopped(seconds: seconds, of: other)). \(some(name) ?? "This tracker") is running now."
    }

    /// `lastCategoryFor(tracker)`: the category a start with none given begins
    /// in: the last session's, while the tracker still has it.
    public static func lastCategory(of tracker: TrackerRef, entries: [EntryRef]) -> String? {
        let kept = (tracker.value["categories"]?.arrayValue ?? []).compactMap(\.stringValue)
        guard !kept.isEmpty else { return nil }
        for entry in entries.reversed() {
            guard let category = some(entry.value["choice"]?.stringValue) else { continue }
            if kept.contains(where: { JSText.utf8Equal($0, category) }) { return category }
        }
        return nil
    }

    private static func some(_ s: String?) -> String? { s.flatMap { $0.isEmpty ? nil : $0 } }
}
