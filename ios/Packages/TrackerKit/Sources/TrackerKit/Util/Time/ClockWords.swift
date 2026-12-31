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

    // MARK: A time tracker's page (§8.1; `TimeParts.jsx`, `TimeFoot.jsx`)

    /// The elapsed time as VoiceOver says it: "Reading, running for 1 hour 6
    /// minutes". Its seconds are left to be seen.
    public static func running(_ name: String, seconds: Int) -> String {
        let parts = [(seconds / 3600, "hour"), (seconds % 3600 / 60, "minute")]
            .filter { $0.0 > 0 }.map { "\($0.0) \($0.1)\($0.0 == 1 ? "" : "s")" }
        return "\(name), running for \(parts.isEmpty ? "under a minute" : parts.joined(separator: " "))"
    }

    /// Under it: "Fiction", with "since 19:58" where no heading says so, and
    /// "only on this device" for a clock that can't sync.
    public static func line(_ clock: ClockModel, saysSince: Bool, isLocal: Bool) -> String {
        [
            some(clock.category) ?? TimeTracking.noCategory, saysSince && !clock.since.isEmpty ? "since \(clock.since)" : nil,
            isLocal ? "only on this device" : nil,
        ].compactMap(\.self).joined(separator: " · ")
    }

    /// After the other tracker's name: " is running (1h 06m). Starting Piano
    /// stops it and logs it."
    public static func elsewhere(_ clock: ClockModel, starting name: String?) -> String {
        " is running (\(DurationText.formatDurationPadded(Double(clock.seconds)))). Starting \(some(name) ?? "this one") stops it and logs it."
    }

    public static func discarded(seconds: Int) -> String {
        "Discarded the \(DurationText.formatDurationPadded(Double(seconds))) session"
    }

    /// What the foot's category is for.
    public static func categoryLabel(_ name: String?, isRunning: Bool) -> String {
        let name = some(name) ?? "this tracker"
        return isRunning ? "Category of the running \(name) session" : "Category for the next \(name) session"
    }

    /// The foot's button: "Stop Reading", "Start Reading, Fiction".
    public static func pressLabel(_ name: String?, isRunning: Bool, category: String) -> String {
        let name = some(name) ?? "this tracker"
        return isRunning ? "Stop \(name)" : "Start \(name)\(category.isEmpty ? "" : ", \(category)")"
    }

    /// "Kept the stop at 20:30", of a choice titled "Stopped at 20:30".
    public static func kept(_ choice: ConflictOption) -> String {
        let lead = "Stopped at "
        let at = choice.title.hasPrefix(lead) ? String(choice.title.dropFirst(lead.count)) : choice.title
        return "Kept the stop at \(at.isEmpty ? "that time" : at)"
    }

    private static func some(_ s: String?) -> String? { s.flatMap { $0.isEmpty ? nil : $0 } }
}
