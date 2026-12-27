// Check-in reminders: the pure parts (docs/ios/port/04-utils-core.md §2.5,
// §3.11; vectors §5.7; `src/utils/reminders.js`, and the words and pauses of
// `backend/lib/push-schedule.js`, 04 §2.5.1). Whether a check-in can remind,
// the schedule its reminders are planned from, what the setup's switch says
// and what a notification says. `LocalReminderPlanner` plans the moments.
//
// The web sends the schedule to the app's server, which pushes; the iPhone
// plans local notifications from the same schedule and the same model (C-11,
// C-12), so both remind at the same moment in the same words, and the times
// never leave the phone. `isIosLike` and `pushSupportFrom` are browser
// detection and not ported.

import Foundation

/// Can a check-in remind this device?
public enum ReminderEligibility: String, Sendable {
    case ok
    /// Anytime or a count: no moment to remind at.
    case kind
    /// Set times, but this device has none for it.
    case noTime = "no-time"
}

/// One check-in's reminders on one device (`reminderSchedule`).
public struct ReminderSchedule: Sendable, Hashable, Codable {
    public var checkinId: String
    /// At most 64 code points.
    public var name: String
    /// "times" or "random": a string, as `LexEnum`'s raw value.
    public var kind: String
    public var count: Int
    /// ISO weekdays; empty is every day.
    public var days: [Int]
    /// Every time this device has; the moments use the earliest `count`.
    public var times: [String]
    /// A random check-in's window.
    public var window: CheckinWindow?
    /// The IANA zone the times are read in.
    public var timezone: String
    public var paused: Bool
    /// The account-wide pause, as the check-ins record has it.
    public var pausedUntil: String?

    public init(checkinId: String, name: String, kind: String, count: Int = 1, days: [Int] = [], times: [String] = [],
                window: CheckinWindow? = nil, timezone: String, paused: Bool = false, pausedUntil: String? = nil) {
        self.checkinId = checkinId
        self.name = name
        self.kind = kind
        self.count = count
        self.days = days
        self.times = times
        self.window = window
        self.timezone = timezone
        self.paused = paused
        self.pausedUntil = pausedUntil
    }
}

/// What the reminders switch is worked out from.
public struct ReminderRowInput: Sendable {
    /// "ok", or the web's "ios-home-screen" and "unsupported".
    public var support: String?
    /// For the check-in as edited.
    public var eligibility: ReminderEligibility = .ok
    /// "configured" (always, on an iPhone), "loading", "unconfigured" or "unknown".
    public var config: String?
    /// "default", "granted", "denied" or "unsupported".
    public var permission: String?
    /// false offline; nil reads as online.
    public var online: Bool?
    /// This device has, or has asked for, the reminder.
    public var on: Bool = false
    /// On, but it applies on Save.
    public var pending: Bool = false
    /// "on" or "off" while it is being turned on or off.
    public var busy: String?
    /// The edits waiting for Save would turn a reminder off.
    public var endsOnSave: Bool = false

    public init(support: String? = nil, eligibility: ReminderEligibility = .ok, config: String? = nil,
                permission: String? = nil, online: Bool? = nil, on: Bool = false, pending: Bool = false,
                busy: String? = nil, endsOnSave: Bool = false) {
        self.support = support
        self.eligibility = eligibility
        self.config = config
        self.permission = permission
        self.online = online
        self.on = on
        self.pending = pending
        self.busy = busy
        self.endsOnSave = endsOnSave
    }
}

/// The reminders switch on a check-in's setup.
public struct ReminderRow: Sendable, Hashable {
    /// The state's word ("off", "on", "permission", "blocked", …).
    public var state: String
    public var checked: Bool
    /// The press does nothing; `description` says why.
    public var disabled: Bool
    /// The line under it, "" for none.
    public var description: String
    /// Show `Reminders.privacy(kind:)`.
    public var showPrivacy: Bool

    public init(state: String, checked: Bool = false, disabled: Bool = true, description: String,
                showPrivacy: Bool = false) {
        self.state = state
        self.checked = checked
        self.disabled = disabled
        self.description = description
        self.showPrivacy = showPrivacy
    }
}

public enum Reminders {
    /// `REMINDER_KINDS`: the kinds with moments to remind about (D-11).
    public static let kinds: [ScheduleKind] = [.times, .random]
    public static let label = "Remind me on this device"

    /// `REMINDER_COPY`.
    public static let copy: [String: String] = [
        "unsupported": "This browser can’t show reminders.",
        "ios": "Add the app to your home screen first, then turn this on there.",
        "kind": "Only check-ins at set times or random moments can remind you.",
        "noTime": "Add a time on this device first.",
        "endsOnSave": "Saving turns this check-in’s reminder off.",
        "checking": "Checking this app’s server.",
        "unconfigured": "Reminders aren’t set up on this app’s server yet, so a check-in shows up when you open the app.",
        "offline": "You’re offline, so this can’t change now.",
        "unreachable": "This app’s server can’t be reached just now. Try again later.",
        "blocked": "Notifications are blocked for this site. Allow them in your browser’s settings, then turn this on.",
        "permission": "Your browser will ask to allow notifications.",
        "pending": "Turns on when you save.",
        "turningOn": "Turning on",
        "turningOff": "Turning off",
    ]

    /// The When section's privacy line while the app's server may hold this
    /// device's times, in place of `CheckinSetup.privacyLine`.
    public static let privacyLineReminding =
        "Anyone can look up when you checked in and what you said no to, but not the times."

    public static func eligibility(_ c: CheckinDef?, device: CheckinDevice?) -> ReminderEligibility {
        let s = CheckinModel.normalizeSchedule(c?.schedule)
        guard kinds.contains(s.kind) else { return .kind }
        return s.kind == .times && CheckinSetup.clockTimes(device?.times ?? []).isEmpty ? .noTime : .ok
    }

    /// The schedule a check-in's reminders come from; nil when it can't remind,
    /// its id isn't valid or there is no zone.
    public static func schedule(_ c: CheckinDef?, device: CheckinDevice?, timezone: String?,
                                pausedUntil: String? = nil) -> ReminderSchedule? {
        guard let c, let id = c.id, isValidCheckinId(id), eligibility(c, device: device) == .ok,
              let timezone, !timezone.isEmpty else { return nil }
        let s = CheckinModel.normalizeSchedule(c.schedule)
        // Whether it reads as a time at all doesn't depend on the zone.
        let until = JSDate.parseMs(pausedUntil, cal: JSCalendar(timeZone: .gmt)) == nil ? nil : pausedUntil
        return ReminderSchedule(
            checkinId: id, name: JSText.scalarPrefix(CheckinSetup.text(c.raw["name"]), 64), kind: s.kind.rawValue,
            count: s.count, days: s.days, times: s.kind == .times ? CheckinSetup.clockTimes(device?.times ?? []) : [],
            window: s.kind == .random ? CheckinSetup.windowOf(device) : nil, timezone: timezone,
            paused: c.paused == true, pausedUntil: until)
    }

    /// A stable string for a schedule, "" for none: the web's own bytes.
    public static func fingerprint(_ s: ReminderSchedule?) -> String {
        guard let s else { return "" }
        let paused: [OrderedJSON] = [.bool(s.paused), text(s.pausedUntil.flatMap { $0.isEmpty ? nil : $0 })]
        return OrderedJSON.array([.string(s.checkinId), .string(s.name)] + moments(s) + paused).stringify()
    }

    /// Do two schedules remind at the same moments? A new name or pause moves
    /// none.
    public static func sameMoments(_ a: ReminderSchedule?, _ b: ReminderSchedule?) -> Bool {
        guard let a, let b else { return a == nil && b == nil }
        return OrderedJSON.array(moments(a)).stringify() == OrderedJSON.array(moments(b)).stringify()
    }

    /// Kind, count, days, times, window and zone, as `JSON.stringify` lists them.
    private static func moments(_ s: ReminderSchedule) -> [OrderedJSON] {
        var window = OrderedJSON.null
        if let w = s.window {
            window = .object([("from", w.from), ("to", w.to)].compactMap { key, time in
                time.map { OrderedJSON.Member(key, .string($0)) }
            })
        }
        return [.string(s.kind), .int(s.count), .array(s.days.map(OrderedJSON.int)), .array(s.times.map(OrderedJSON.string)),
                window, .string(s.timezone)]
    }

    private static func text(_ s: String?) -> OrderedJSON { s.map(OrderedJSON.string) ?? .null }

    /// The one privacy sentence beside the switch on the web: what a reminder
    /// sends, and to whom.
    public static func privacy(kind: ScheduleKind?) -> String {
        "Reminders send this check-in’s \(kind == .random ? "window" : "times") and time zone to this app’s server, not to your public records."
    }

    /// Does this device remind about any check-in?
    public static func deviceReminds(_ settings: [String: CheckinDevice]) -> Bool {
        settings.values.contains { $0.remind == true }
    }

    /// The switch: the first reason that applies wins (the browser, the
    /// check-in, the server, the permission, the network).
    public static func row(_ i: ReminderRowInput) -> ReminderRow {
        func off(_ state: String, _ words: String, checked: Bool = false, showPrivacy: Bool = false) -> ReminderRow {
            ReminderRow(state: state, checked: checked, description: copy[words] ?? "", showPrivacy: showPrivacy)
        }
        // An edit that can't remind, over a check-in that does: Save ends it.
        func ends(_ row: ReminderRow) -> ReminderRow {
            guard i.endsOnSave, let words = copy["endsOnSave"] else { return row }
            var ending = row
            ending.description += " \(words)"
            return ending
        }
        // iPhone first: a browser tab there hides the notification API.
        if i.support == "ios-home-screen" { return off("ios", "ios") }
        if i.support == "unsupported" || i.permission == "unsupported" { return off("unsupported", "unsupported") }
        switch i.eligibility {
        case .kind: return ends(off("kind", "kind"))
        case .noTime: return ends(off("no-time", "noTime"))
        case .ok: break
        }
        if i.config == "unconfigured" { return off("unconfigured", "unconfigured") }
        if i.config == "loading" { return off("checking", "checking", checked: i.on) }
        if i.config != "configured" {
            return i.online == false ? off("offline", "offline", checked: i.on) : off("unreachable", "unreachable", checked: i.on)
        }
        if i.permission == "denied" { return off("blocked", "blocked") }
        if i.busy == "on" { return off("turning-on", "turningOn", checked: true, showPrivacy: true) }
        if i.busy == "off" { return off("turning-off", "turningOff", showPrivacy: true) }
        if i.online == false { return off("offline", "offline", checked: i.on) }
        func live(_ state: String, checked: Bool, _ words: String = "") -> ReminderRow {
            ReminderRow(state: state, checked: checked, disabled: false, description: copy[words] ?? "", showPrivacy: true)
        }
        if i.on, i.pending { return live("pending", checked: true, "pending") }
        if i.on, i.permission == "granted" { return live("on", checked: true) }
        if i.permission == "default" { return live("permission", checked: false, "permission") }
        return live("off", checked: false)
    }

    // MARK: What a notification says (`push-schedule.js`)

    /// `STALE_MS`: a reminder more than this late isn't worth sending.
    public static let staleSeconds: TimeInterval = 30 * 60

    /// `reminderText(name).title`: "Time for your evening check-in". A name
    /// that already ends in "check-in" isn't doubled, a capitalised first word
    /// is lowered and the rest kept as typed ("AM meds" stays), and no name is
    /// "Time for your check-in".
    public static func notificationTitle(_ name: String?) -> String {
        var units = Array(JSText.trim(name ?? "").utf8)
        for suffix in ["check-in", "checkin"] where units.count >= suffix.utf8.count {
            // `/check-?in$/i`: ASCII letters only, either case.
            if zip(units.suffix(suffix.utf8.count), suffix.utf8).allSatisfy({ $0 == $1 || (0x41 ... 0x5a).contains($0) && $0 | 0x20 == $1 }) {
                units.removeLast(suffix.utf8.count)
                break
            }
        }
        var said = Array(JSText.trim(String(decoding: units, as: UTF8.self)).utf8)
        if said.isEmpty { return "Time for your check-in" }
        if said.count > 1, (0x41 ... 0x5a).contains(said[0]), (0x61 ... 0x7a).contains(said[1]) { said[0] |= 0x20 }
        return "Time for your \(String(decoding: said, as: UTF8.self)) check-in"
    }

    /// The web's `tag`: one stack per check-in.
    public static func notificationThread(_ checkinId: String) -> String { "checkin-\(checkinId)" }

    /// Where a press goes.
    public static func deepLink(_ checkinId: String) -> String { "/check-in/\(URIComponent.encode(checkinId))" }

    /// Paused at a moment: this check-in is, or the whole account until
    /// `pausedUntil`. `cal` reads a time with no offset as `Date.parse` does.
    public static func isPausedAt(paused: Bool, pausedUntil: String?, at: Date, cal: JSCalendar) -> Bool {
        if paused { return true }
        guard let until = JSDate.parseMs(pausedUntil, cal: cal) else { return false }
        return until > Double(JSEpoch.ms(at))
    }
}
