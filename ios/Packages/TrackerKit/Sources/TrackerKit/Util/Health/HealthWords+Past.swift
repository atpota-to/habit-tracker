// What the link sheet's "How far back?" says, and the list of past workouts
// (docs/ios/port/26-health-history.md §1). A tracker's section says the rest,
// in `HealthWords.section` and `actionLabel`.

import Foundation

extension HealthWords {
    public static let pastTitle = "How far back?"
    /// Over the date row.
    public static let pastFirstDay = "First day"
    /// The error toast.
    public static let pastNoAnswer = "Apple Health didn’t answer. Try again."

    /// Over the cards.
    public static func pastLegend(_ p: HealthPreset) -> String { "" }

    /// `description` is "" for none.
    public static func pastCard(_ card: HealthPastCard, _ p: HealthPreset, _ c: Context) -> HealthCardWords {
        HealthCardWords(title: "", description: "")
    }

    /// A limited window, then what goes and what stays (§1.2 parts 3 and 4).
    public static func pastNotes(_ step: HealthPastStep, _ p: HealthPreset, tracker: String, _ c: Context) -> [String] { [] }

    /// - Parameter count: how many workouts; 0 for days and sessions.
    public static func pastBox(from: String, count: Int, _ p: HealthPreset, _ c: Context) -> HealthCardWords {
        HealthCardWords(title: "", description: "")
    }

    /// - Parameter box: the box's number while it is on, else 0.
    public static func pastPrimary(_ step: HealthPastStep, box: Int, _ p: HealthPreset, _ c: Context) -> String { "" }

    /// The list's legend, and announced; for 0, that there are none (§1.3).
    public static func pastFound(_ n: Int, _ p: HealthPreset) -> String { "" }

    /// Announced.
    public static func pastTicked(_ n: Int, _ p: HealthPreset) -> String { "" }

    /// - Parameter areTicked: all of the listed ones are.
    public static func pastTickAll(_ areTicked: Bool) -> String { areTicked ? "Untick all" : "Tick all" }

    /// Why one can't be ticked; nil when it can.
    public static func pastRow(_ standing: HealthPastWorkout.Standing) -> String? { nil }

    /// The list couldn't be read.
    public static func pastUnread(_ p: HealthPreset) -> String { "" }

    /// The one line where nothing is shared from before the start (§1.4).
    public static func pastNothing(_ step: HealthPastStep, _ p: HealthPreset, _ c: Context) -> String { "" }

    /// `HealthSectionAction.stopPast`'s toast.
    public static func pastStopped(_ p: HealthPreset?) -> String {
        "Earlier \(pastPlural(p)) are no longer copied in. Those already copied stay."
    }

    /// The outcome's row (§1.5).
    /// - Parameter past: the step, when its box was ticked.
    public static func copyingRow(_ p: HealthPreset, past: HealthPastStep?, _ c: Context) -> HealthRowWords { copyingRow(p) }

    /// "days", "sessions" or "runs", after "earlier"; "days" where the type
    /// isn't given.
    static func pastPlural(_ p: HealthPreset?) -> String {
        guard let p else { return "days" }
        return p.sport != nil ? plural(p) : p.isEvent ? "sessions" : "days"
    }
}
