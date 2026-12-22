// Check-in reminders on an iPhone or an iPad
// (docs/ios/port/11-screens-home-checkin.md §7.4; 03-services.md §2.9;
// 00-conventions.md C-12, I-5; `src/hooks/useReminders.js#syncOnce`): what the
// setup's switch says there, and what this device's reminders are planned
// from. `Reminders` holds the web's words, whose server and browser have no
// twin here.

import Foundation

/// Whether the app may show notifications, as the web names it.
public enum NotificationPermission: String, Sendable, CaseIterable {
    /// Nobody has been asked yet.
    case notAsked = "default"
    case granted
    case denied
}

extension Reminders {
    /// The words this device's switch has of its own.
    public static let deviceCopy: [String: String] = [
        "blocked": "Notifications are off for this app. Allow them in Settings, then turn this on.",
        "permission": "iOS will ask to allow notifications.",
    ]

    /// The one privacy sentence beside the switch: the times never leave.
    public static let devicePrivacy = "Reminders are set on this device. Their times stay here."

    /// The switch on this device: the first reason that applies wins (the
    /// check-in, then the permission).
    /// - Parameters:
    ///   - permission: nil until the system has said.
    ///   - on: this device reminds, or will on Save.
    ///   - pending: on, and it waits for Save.
    ///   - asking: the system is asking for permission just now.
    ///   - endsOnSave: the edits waiting for Save would turn a reminder off.
    public static func deviceRow(eligibility: ReminderEligibility, permission: NotificationPermission?, on: Bool,
                                 pending: Bool = false, asking: Bool = false, endsOnSave: Bool = false) -> ReminderRow {
        func cannot(_ state: String, _ words: String) -> ReminderRow {
            let line = [copy[words], endsOnSave ? copy["endsOnSave"] : nil].compactMap(\.self).joined(separator: " ")
            return ReminderRow(state: state, description: line)
        }
        switch eligibility {
        case .kind: return cannot("kind", "kind")
        case .noTime: return cannot("no-time", "noTime")
        case .ok: break
        }
        guard let permission else { return ReminderRow(state: "checking", checked: on, description: "", showPrivacy: true) }
        if permission == .denied { return ReminderRow(state: "blocked", description: deviceCopy["blocked"] ?? "") }
        func live(_ state: String, checked: Bool, _ words: String = "") -> ReminderRow {
            ReminderRow(state: state, checked: checked, disabled: false, description: words, showPrivacy: true)
        }
        if asking { return ReminderRow(state: "turning-on", checked: true, description: deviceCopy["permission"] ?? "", showPrivacy: true) }
        if on, pending { return live("pending", checked: true, copy["pending"] ?? "") }
        if permission == .notAsked { return live("permission", checked: false, deviceCopy["permission"] ?? "") }
        return live(on ? "on" : "off", checked: on)
    }

    /// What a press of the switch led to, said once: the line under it changes
    /// without focus moving (`Reminders.jsx#SAID`).
    public static func said(_ row: ReminderRow) -> String {
        switch row.state {
        case "on": "Reminders are on for this device."
        case "off", "permission": "Reminders are off for this device."
        default: row.description
        }
    }
}

/// What this device's reminders are planned from: one account's check-ins
/// whose switch is on here. Equal facts make the same plan, but for the time
/// passing.
public struct ReminderFacts: Sendable, Equatable {
    public var schedules: [ReminderSchedule]
    /// The finished occurrences of those check-ins, by rkey.
    public var finished: Set<String>
    /// The check-ins whose switch goes off on this device: one that is gone,
    /// or can't remind any more.
    public var ended: [String]

    public init(schedules: [ReminderSchedule] = [], finished: Set<String> = [], ended: [String] = []) {
        self.schedules = schedules
        self.finished = finished
        self.ended = ended
    }

    /// nil until the check-ins are known, when nothing planned may be touched.
    /// - Parameters:
    ///   - known: the check-ins record was read, or confirmed absent, now or
    ///     by an earlier launch.
    ///   - loaded: this session read it too. Only then is a check-in that
    ///     isn't in it gone.
    ///   - device: this device's settings, by check-in.
    ///   - occurrences: the account's `…checkin` records.
    public init?(checkins: CheckinsValue?, known: Bool, loaded: Bool, device: [String: CheckinDevice],
                 occurrences: [RepoRecord], timezone: String) {
        guard known else { return nil }
        self.init()
        let list = checkins?.checkins ?? []
        for id in device.keys.sorted() where device[id]?.remind == true {
            guard let checkin = list.first(where: { JSText.utf8Equal($0.id ?? "", id) }) else {
                if loaded { ended.append(id) }
                continue
            }
            if let schedule = Reminders.schedule(checkin, device: device[id], timezone: timezone, pausedUntil: checkins?.pausedUntil) {
                schedules.append(schedule)
            } else {
                ended.append(id)
            }
        }
        // An occurrence's rkey is `<checkin>-<date>-<n>`.
        let mine = schedules.map { "\($0.checkinId)-" }
        finished = Set(occurrences.lazy.filter { r in jsTruthy(r.value["finishedAt"]) && mine.contains { r.rkey.hasPrefix($0) } }.map(\.rkey))
    }

    /// The reminders to have waiting from `now` on.
    public func plan(now: Date, cal: JSCalendar) -> [PlannedReminder] {
        LocalReminderPlanner(cal: cal).plan(schedules, now: JSEpoch.ms(now)) { finished.contains($0) }
    }
}
