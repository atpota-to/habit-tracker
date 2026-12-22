// Auto-share triggers (docs/ios/port/06-utils-social.md §2.20, §3.10; vectors
// §5.17; `src/utils/shareTriggers.js`): what a tracker can post to Bluesky on,
// and how often.
//
// The triggers offered must be the ones the store's auto-share evaluates (02
// §5.15), so a tracker is never offered one it would ignore. A time tracker
// offers no record: its best is a day's total, and the store's check compares
// the one value just logged with the best before it.

import Foundation

/// One trigger in a tracker's Sharing section.
public struct TriggerOption: Sendable, Hashable, Identifiable {
    public var value: ShareTrigger
    public var label: String
    public var id: ShareTrigger { value }

    public init(value: ShareTrigger, label: String) {
        self.value = value
        self.label = label
    }
}

public enum ShareTriggers {
    // `TRIGGERS`, by what a tracker can measure; the cadence first.
    public static let streak = [TriggerOption(value: .cadence, label: "As you log"),
                                TriggerOption(value: .streak, label: "Streak milestones")]
    public static let reach = [TriggerOption(value: .cadence, label: "As you log"),
                               TriggerOption(value: .goal, label: "Hit the goal"),
                               TriggerOption(value: .record, label: "New record")]
    public static let number = [TriggerOption(value: .cadence, label: "As you log")]
    public static let list = [TriggerOption(value: .cadence, label: "As you write")]
    public static let project = [TriggerOption(value: .cadence, label: "Every milestone"),
                                 TriggerOption(value: .goal, label: "When complete")]
    public static let time = [TriggerOption(value: .cadence, label: "As you record")]
    public static let timeStreak = [TriggerOption(value: .cadence, label: "As you record"),
                                    TriggerOption(value: .streak, label: "Streak milestones")]
    public static let timeReach = [TriggerOption(value: .cadence, label: "As you record"),
                                   TriggerOption(value: .goal, label: "Hit the goal")]

    /// The counts a streak trigger posts at, for the line under it.
    public static let streakMilestonesNote = "At 7, 30, 100 days…"

    /// The triggers a tracker offers, from its substrate and its goal. A game
    /// reads as a number does.
    public static func triggersFor(_ t: TrackerRef?) -> [TriggerOption] {
        let substrate = t?.substrate, goal = t?.goal?.raw["type"]
        if substrate == .project { return project }
        if substrate == .list || substrate == .dataset { return list }
        if Units.isString(goal, "streak") { return substrate == .time ? timeStreak : streak }
        if Units.isString(goal, "reach") { return substrate == .time ? timeReach : reach }
        return substrate == .time ? time : number
    }

    /// The trigger in effect: the stored one while the tracker still offers it
    /// (a goal's change can take one away), else the cadence.
    public static func triggerFor(_ t: TrackerRef?) -> ShareTrigger {
        let stored = t?.value["share"]?.objectValue?["trigger"]
        return triggersFor(t).first { Units.isString(stored, $0.value.rawValue) }?.value ?? .cadence
    }

    /// "Post every N", a whole number from 1 to 365; anything unreadable is 1.
    public static func clampEvery(_ n: Double?) -> Int {
        guard let n, !n.isNaN else { return 1 }
        return Int(max(1, min(365, n.rounded(.down))))
    }

    /// What a cadence counts: entries, milestones, sessions or logs.
    public static func shareUnitWords(_ substrate: String?) -> (one: String, many: String) {
        switch substrate {
        case "list": ("entry", "entries")
        case "project": ("milestone", "milestones")
        case "time": ("session", "sessions")
        default: ("log", "logs")
        }
    }

    /// "3 sessions".
    public static func everyText(_ n: Int, substrate: String?) -> String {
        let words = shareUnitWords(substrate)
        return "\(n) \(n == 1 ? words.one : words.many)"
    }
}
