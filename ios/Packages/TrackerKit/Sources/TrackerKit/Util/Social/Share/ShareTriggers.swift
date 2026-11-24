// utils/shareTriggers.js (06 §2.20, §3.10): what a tracker can post to
// Bluesky on, and how often.
//
// The triggers offered match what the store's `maybeAutoShare` evaluates
// (`share.trigger`: cadence, goal, record, streak), so a tracker is never
// offered a trigger the store would ignore.

/// A trigger a tracker's Sharing section offers, and its label.
public struct TriggerOption: Sendable, Hashable {
    public var value: ShareTrigger
    public var label: String

    public init(value: ShareTrigger, label: String) {
        self.value = value
        self.label = label
    }
}

/// shareTriggers.js.
public enum ShareTriggers {
    // `TRIGGERS`, verbatim: by what a tracker can measure, cadence first.
    // Time offers no `record`: a time best is a day's total, and the store's
    // record check compares one logged value with the best one before it.
    public static let streak = [TriggerOption(value: .cadence, label: "As you log"), TriggerOption(value: .streak, label: "Streak milestones")]
    public static let reach = [TriggerOption(value: .cadence, label: "As you log"), TriggerOption(value: .goal, label: "Hit the goal"),
                               TriggerOption(value: .record, label: "New record")]
    public static let number = [TriggerOption(value: .cadence, label: "As you log")]
    public static let list = [TriggerOption(value: .cadence, label: "As you write")]
    public static let project = [TriggerOption(value: .cadence, label: "Every milestone"), TriggerOption(value: .goal, label: "When complete")]
    public static let time = [TriggerOption(value: .cadence, label: "As you record")]
    public static let timeStreak = [TriggerOption(value: .cadence, label: "As you record"), TriggerOption(value: .streak, label: "Streak milestones")]
    public static let timeReach = [TriggerOption(value: .cadence, label: "As you record"), TriggerOption(value: .goal, label: "Hit the goal")]

    /// `STREAK_MILESTONES_NOTE`: the counts a streak trigger posts at, for
    /// the line under it.
    public static let streakMilestonesNote = "At 7, 30, 100 days…"

    /// triggersFor: the triggers a tracker offers, by its substrate and its
    /// goal's type. A project offers its own; a list or a dataset writes; a
    /// time tracker records; anything else (a game, a number, no tracker)
    /// offers by its goal: a streak, a reach, or as it logs.
    public static func triggersFor(_ t: TrackerRef?) -> [TriggerOption] {
        let substrate = t?.substrate
        if substrate == .project { return project }
        if substrate == .list || substrate == .dataset { return list }
        // `goalOf(tracker)?.type`, compared as the JS compares it.
        let type = t?.value["goal"]?.objectValue?["type"]?.stringValue
        if substrate == .time {
            return type == "streak" ? timeStreak : type == "reach" ? timeReach : time
        }
        return type == "streak" ? streak : type == "reach" ? reach : number
    }

    /// triggerFor: the trigger in effect, the stored `share.trigger` while
    /// the tracker still offers it (a goal's change can take one away), else
    /// `cadence`.
    public static func triggerFor(_ t: TrackerRef?) -> ShareTrigger {
        guard let stored = t?.value["share"]?.objectValue?["trigger"]?.stringValue,
              let offered = triggersFor(t).first(where: { JSText.utf8Equal($0.value.rawValue, stored) })
        else { return .cadence }
        return offered.value
    }

    /// clampEvery: "Post every N", a whole number from 1 to 365 (JS
    /// `Math.max(1, Math.min(365, Math.floor(Number(n) || 1)))`). Nil, NaN
    /// and 0 are 1; a fraction is floored. A caller holding a string reads
    /// it with `jsNumber` first (06 §5.0).
    public static func clampEvery(_ n: Double?) -> Int {
        let x = jsNumberOrOne(n ?? .nan).rounded(.down)
        return x >= 365 ? 365 : x <= 1 ? 1 : Int(x)
    }

    /// shareUnitWords: the unit a cadence counts for a substrate: entries,
    /// milestones, sessions, else logs.
    public static func shareUnitWords(_ substrate: String?) -> (one: String, many: String) {
        switch substrate {
        case "list"?: ("entry", "entries")
        case "project"?: ("milestone", "milestones")
        case "time"?: ("session", "sessions")
        default: ("log", "logs")
        }
    }

    /// everyText: an every-N count in its tracker's unit, "3 sessions".
    public static func everyText(_ n: Int, substrate: String?) -> String {
        let unit = shareUnitWords(substrate)
        return "\(n) \(n == 1 ? unit.one : unit.many)"
    }
}
