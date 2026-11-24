import Foundation

// utils/reminders.js (04 §1.5, §2.5, §3.11): the pure parts of a check-in's
// reminders. Which check-ins can remind, the schedule a device would send,
// its fingerprint, and the setup row's state and words. And the few parts of
// the server's twin, backend/lib/push-schedule.js (04 §2.5.1), that a native
// local notification needs to say and fire what a web push would: its title,
// its thread, the page it opens and the pause rule.
//
// D-1 keeps a check-in's clock times on the device. A web device sends them
// to the app's server for push; the iOS app plans local notifications
// itself (00 C-12, C-75), so nothing here sends anything. The moments a
// reminder fires at are `CheckinModel.occurrencesFor(...)` with an `at`
// (04 §2.5), which the server's `momentsForDay` equals to the millisecond.
//
// Not ported: `isIosLike` and `pushSupportFrom`, which detect a browser. The
// app maps its notification authorization into `ReminderRowInput` (04 §2.5).
//
// Where this is narrower than the JS, on purpose:
// - a device's window is a `CheckinWindow`, which keeps `start` over `from`
//   (and `end` over `to`) when a stored window has both spellings, as
//   checkin.js reads it; `windowFor` here reads `from` first. The device
//   store writes `{ from, to }` only;
// - a device's `times` are strings (`CheckinDevice`): the JS would read a
//   list such as `['7:00']` among them through its text;
// - a `pausedUntil` is a date when `JSDate.parse` reads one, which is
//   narrower than V8's `Date.parse` (01 §3.6): `2026-02-30T00:00:00Z`, which
//   V8 rolls into March, is dropped here and kept there;
// - `fingerprint` writes a check-in id, name or zone as `JSON.stringify`
//   does, except a lone surrogate, which a Swift string cannot hold.

/// reminderEligibility: can this check-in remind this device?
public enum ReminderEligibility: String, Sendable, CaseIterable {
    /// A `times` check-in with a time here, or a `random` one.
    case ok
    /// `anytime` or `count`: there is no moment to remind at.
    case kind
    /// `times`, but this device has no time for it yet.
    case noTime = "no-time"
}

/// What a web device sends the app's server for one check-in
/// (`reminderSchedule`; the server reads it with `normalizeScheduleInput`).
///
/// `kind` is the raw string the server stores (`times` or `random`).
/// `times` is every time this device has (the moments use the earliest
/// `count`), `window` the one a `random` check-in draws in, and
/// `pausedUntil` the account-wide pause of the check-ins record.
public struct ReminderSchedule: Sendable, Hashable, Codable {
    public var checkinId: String
    /// The trimmed name, cut to 64 code points.
    public var name: String
    public var kind: String
    public var count: Int
    /// ISO weekdays; empty is every day.
    public var days: [Int]
    public var times: [String]
    public var window: CheckinWindow?
    public var timezone: String
    public var paused: Bool
    public var pausedUntil: String?

    public init(checkinId: String, name: String, kind: String, count: Int, days: [Int], times: [String], window: CheckinWindow?,
                timezone: String, paused: Bool, pausedUntil: String?) {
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

/// What the reminders switch on a check-in's setup is shown from
/// (`reminderRow`'s input). Every word is the JS's own:
///
/// - `support`: `pushSupportFrom`'s word (`ios-home-screen`, `unsupported`,
///   `ok`). The app passes `ok`.
/// - `eligibility`: for the check-in as edited.
/// - `config`: `loading`, `configured`, `unconfigured` or another word for
///   unknown. The app passes `configured`: it schedules locally.
/// - `permission`: `default`, `granted`, `denied` or `unsupported`; the
///   app's `.notDetermined` is `default`, `.denied` is `denied`, and
///   `.authorized`, `.provisional` and `.ephemeral` are `granted`.
/// - `online`: false when offline; nil (unknown) reads as online.
/// - `on`: this device has, or has asked for, the reminder.
/// - `pending`: on, but it applies on Save.
/// - `busy`: `on` or `off` while it turns on or off.
/// - `endsOnSave`: the device reminds about it now, and the edits waiting
///   for Save would turn that off.
public struct ReminderRowInput: Sendable, Hashable {
    public var support: String?
    public var eligibility: ReminderEligibility
    public var config: String?
    public var permission: String?
    public var online: Bool?
    public var on: Bool
    public var pending: Bool
    public var busy: String?
    public var endsOnSave: Bool

    public init(support: String? = nil, eligibility: ReminderEligibility = .ok, config: String? = nil, permission: String? = nil,
                online: Bool? = nil, on: Bool = false, pending: Bool = false, busy: String? = nil, endsOnSave: Bool = false) {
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

/// The reminders switch as drawn (`reminderRow`'s output). `disabled` means
/// a press does nothing (the switch stays reachable, so its reason can be
/// read); `description` is the line under it, empty for none.
public struct ReminderRow: Sendable, Hashable {
    /// `ios`, `unsupported`, `kind`, `no-time`, `unconfigured`, `checking`,
    /// `offline`, `unreachable`, `blocked`, `turning-on`, `turning-off`,
    /// `pending`, `on`, `permission` or `off`.
    public var state: String
    public var checked: Bool
    public var disabled: Bool
    public var description: String
    public var showPrivacy: Bool

    public init(state: String, checked: Bool, disabled: Bool, description: String, showPrivacy: Bool) {
        self.state = state
        self.checked = checked
        self.disabled = disabled
        self.description = description
        self.showPrivacy = showPrivacy
    }
}

/// utils/reminders.js, and the parts of backend/lib/push-schedule.js a
/// native reminder needs.
public enum Reminders {
    /// REMINDER_KINDS: the schedule kinds that have moments (D-11).
    public static let kinds: [ScheduleKind] = [.times, .random]

    /// REMINDER_LABEL.
    public static let label = "Remind me on this device"

    // REMINDER_COPY, line by line (verbatim).
    static let unsupported = "This browser can’t show reminders."
    static let ios = "Add the app to your home screen first, then turn this on there."
    static let kindLine = "Only check-ins at set times or random moments can remind you."
    static let noTime = "Add a time on this device first."
    static let endsOnSave = "Saving turns this check-in’s reminder off."
    static let checking = "Checking this app’s server."
    static let unconfigured = "Reminders aren’t set up on this app’s server yet, so a check-in shows up when you open the app."
    static let offline = "You’re offline, so this can’t change now."
    static let unreachable = "This app’s server can’t be reached just now. Try again later."
    static let blocked = "Notifications are blocked for this site. Allow them in your browser’s settings, then turn this on."
    static let permission = "Your browser will ask to allow notifications."
    static let pending = "Turns on when you save."
    static let turningOn = "Turning on"
    static let turningOff = "Turning off"

    /// REMINDER_COPY, by the JS's keys.
    public static let copy: [String: String] = [
        "unsupported": unsupported, "ios": ios, "kind": kindLine, "noTime": noTime, "endsOnSave": endsOnSave, "checking": checking,
        "unconfigured": unconfigured, "offline": offline, "unreachable": unreachable, "blocked": blocked, "permission": permission,
        "pending": pending, "turningOn": turningOn, "turningOff": turningOff,
    ]

    /// PRIVACY_LINE_REMINDING: the When section's line while this device
    /// reminds about any check-in, in place of `CheckinSetup.privacyLine`.
    public static let privacyLineReminding = "Anyone can look up when you checked in and what you said no to, but not the times."

    /// NAME_MAX: the name is cut to 64 code points.
    static let nameMax = 64

    // MARK: Which check-ins can remind

    /// reminderEligibility.
    public static func eligibility(_ c: CheckinDef?, device: CheckinDevice?) -> ReminderEligibility {
        let s = CheckinModel.normalizeSchedule(c?.schedule)
        guard kinds.contains(s.kind) else { return .kind }
        if s.kind == .times, cleanTimes(device?.times).isEmpty { return .noTime }
        return .ok
    }

    /// reminderSchedule: what a device would send for one check-in, or nil
    /// when it cannot remind (no valid id, `eligibility` not `ok`, no
    /// zone). A `pausedUntil` that is no date is dropped.
    public static func schedule(_ c: CheckinDef?, device: CheckinDevice?, timezone: String?, pausedUntil: String? = nil) -> ReminderSchedule? {
        guard let c, let id = c.raw["id"]?.stringValue, isValidCheckinId(id) else { return nil }
        guard eligibility(c, device: device) == .ok else { return nil }
        guard let timezone, !timezone.isEmpty else { return nil }
        let s = CheckinModel.normalizeSchedule(c.schedule)
        // Only whether it parses matters here, and that reads no zone.
        let until = pausedUntil.flatMap { JSDate.parse($0, cal: utc) != nil ? $0 : nil }
        return ReminderSchedule(
            checkinId: id,
            name: JSText.scalarPrefix(JSText.trim(jsTruthyText(c.raw["name"]) ?? ""), nameMax),
            kind: s.kind.rawValue, count: s.count, days: s.days,
            times: s.kind == .times ? cleanTimes(device?.times) : [],
            window: s.kind == .random ? windowFor(device) : nil,
            timezone: timezone, paused: c.raw["paused"] == .bool(true), pausedUntil: until)
    }

    /// reminderFingerprint: a stable string for a schedule, the JS's own
    /// bytes (`JSON.stringify` of its fields in a fixed order); empty for
    /// none.
    public static func fingerprint(_ s: ReminderSchedule?) -> String {
        guard let s else { return "" }
        let until = s.pausedUntil.flatMap { $0.isEmpty ? nil : OrderedJSON.string($0) } ?? .null
        return OrderedJSON.array([
            .string(s.checkinId), .string(s.name), .string(s.kind), .int(s.count), .array(s.days.map(OrderedJSON.int)),
            .array(s.times.map(OrderedJSON.string)), ordered(s.window), .string(s.timezone), .bool(s.paused), until,
        ]).stringify()
    }

    /// sameMoments: do two schedules fire at the same moments? Their kind,
    /// count, days, times, window and zone (a new name or pause moves no
    /// moment). Two missing ones are the same; one missing is not.
    public static func sameMoments(_ a: ReminderSchedule?, _ b: ReminderSchedule?) -> Bool {
        guard let a, let b else { return a == nil && b == nil }
        func pick(_ s: ReminderSchedule) -> String {
            OrderedJSON.array([
                .string(s.kind), .int(s.count), .array(s.days.map(OrderedJSON.int)), .array(s.times.map(OrderedJSON.string)),
                ordered(s.window), .string(s.timezone),
            ]).stringify()
        }
        return JSText.utf8Equal(pick(a), pick(b))
    }

    /// reminderPrivacy: the one sentence beside the switch. A `random`
    /// check-in sends its window, any other its times.
    public static func privacy(kind: ScheduleKind?) -> String {
        "Reminders send this check-in’s \(kind == .random ? "window" : "times") and time zone to this app’s server, not to your public records."
    }

    /// deviceReminds: does this device remind about any check-in? `settings`
    /// is the device's settings by check-in id.
    public static func deviceReminds(_ settings: [String: CheckinDevice]) -> Bool {
        settings.values.contains { $0.remind == true }
    }

    // MARK: The row

    /// reminderRow: the switch's state and words. The first reason that
    /// applies wins: the browser, then the check-in, then the server, then
    /// permission, then the network.
    public static func row(_ i: ReminderRowInput) -> ReminderRow {
        func off(_ state: String, _ description: String, checked: Bool = false, showPrivacy: Bool = false) -> ReminderRow {
            ReminderRow(state: state, checked: checked, disabled: true, description: description, showPrivacy: showPrivacy)
        }
        // An edit that cannot remind, over a check-in that does: Save is what ends it.
        func ends(_ line: String) -> String {
            i.endsOnSave ? "\(line) \(endsOnSave)" : line
        }
        func live(_ state: String, checked: Bool, _ description: String) -> ReminderRow {
            ReminderRow(state: state, checked: checked, disabled: false, description: description, showPrivacy: true)
        }
        if i.support == "ios-home-screen" { return off("ios", ios) }
        if i.support == "unsupported" || i.permission == "unsupported" { return off("unsupported", unsupported) }
        if i.eligibility == .kind { return off("kind", ends(kindLine)) }
        if i.eligibility == .noTime { return off("no-time", ends(noTime)) }
        if i.config == "unconfigured" { return off("unconfigured", unconfigured) }
        if i.config == "loading" { return off("checking", checking, checked: i.on) }
        if i.config != "configured" {
            return i.online == false ? off("offline", offline, checked: i.on) : off("unreachable", unreachable, checked: i.on)
        }
        if i.permission == "denied" { return off("blocked", blocked) }
        if i.busy == "on" { return off("turning-on", turningOn, checked: true, showPrivacy: true) }
        if i.busy == "off" { return off("turning-off", turningOff, showPrivacy: true) }
        if i.online == false { return off("offline", offline, checked: i.on) }
        if i.on, i.pending { return live("pending", checked: true, pending) }
        if i.on, i.permission == "granted" { return live("on", checked: true, "") }
        if i.permission == "default" { return live("permission", checked: false, permission) }
        return live("off", checked: false, "")
    }

    // MARK: The server's twin (backend/lib/push-schedule.js)

    /// STALE_MS: a reminder more than 30 minutes late is skipped, not sent
    /// (`isStale(at, now)` is `now - at > staleSeconds`).
    public static let staleSeconds: TimeInterval = 30 * 60

    /// reminderText(name).title: `Time for your evening check-in`. A name
    /// that already ends in `check-in` (or `checkin`) is not doubled, and
    /// none reads `Time for your check-in`. A first word that starts with a
    /// capital and a small letter is lowered (checkinFlow.js#lower), so
    /// `AM meds` and `PT with Sam` stay as typed. The body is always empty.
    public static func notificationTitle(_ name: String?) -> String {
        // .replace(/\s*check-?in$/i, ''), then .trim(): the suffix, ASCII
        // letters of either case, and the whitespace before it.
        var base = JSText.trim(name ?? "")
        let lower = Array(base.utf8).map { $0 >= 0x41 && $0 <= 0x5A ? $0 + 0x20 : $0 }
        for suffix in ["check-in", "checkin"] where lower.count >= suffix.utf8.count && lower.suffix(suffix.utf8.count).elementsEqual(suffix.utf8) {
            base = String(decoding: Array(base.utf8).dropLast(suffix.utf8.count), as: UTF8.self)
            break
        }
        base = JSText.trim(base)
        let said = startsCapitalSmall(base) ? base.prefix(1).lowercased() + base.dropFirst() : base
        return said.isEmpty ? "Time for your check-in" : "Time for your \(said) check-in"
    }

    /// The notification thread of a check-in's reminders, the web push's
    /// `tag`: `checkin-<id>`, one stack per check-in.
    public static func notificationThread(_ checkinId: String) -> String {
        "checkin-\(checkinId)"
    }

    /// The page a reminder opens, the web push's `url`:
    /// `/check-in/` and the id as `encodeURIComponent` writes it.
    public static func deepLink(_ checkinId: String) -> String {
        "/check-in/" + URIComponent.encode(checkinId)
    }

    /// isPausedAt: is a reminder at `at` paused? The check-in is (`paused`),
    /// or the account is until `pausedUntil`. A pause is judged at the
    /// moment, so the native planner leaves such a moment out.
    ///
    /// `cal` reads a `pausedUntil` written with no offset as local time, as
    /// `Date.parse` does (`CheckinModel.isPaused` reads it so too).
    public static func isPausedAt(paused: Bool, pausedUntil: String?, at: Date, cal: JSCalendar) -> Bool {
        if paused { return true }
        guard let until = JSDate.parse(pausedUntil, cal: cal) else { return false }
        return JSTime.ms(until) > JSTime.ms(at)
    }

    // MARK: Inside

    private static let utc = JSCalendar(timeZone: .gmt)

    /// reminders.js#cleanTimes: the valid times (`cleanClock`, the same rule
    /// as `CheckinSetup.cleanClock`), each once, sorted. No cap of 24 here.
    static func cleanTimes(_ list: [String]?) -> [String] {
        var out: [String] = []
        for clock in list ?? [] {
            guard let clean = CheckinSetup.cleanClock(clock), !out.contains(clean) else { continue }
            out.append(clean)
        }
        // `HH:MM` is ASCII, so bytes order it as the JS's `sort()` does.
        return out.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
    }

    /// windowFor: this device's window, else the default 10:00 to 20:00. The
    /// same rule as `CheckinSetup.windowOf` (reminders.js keeps a copy).
    static func windowFor(_ device: CheckinDevice?) -> CheckinWindow {
        CheckinSetup.windowOf(device)
    }

    /// A window as `JSON.stringify` writes `{ from, to }`: a side that is
    /// none is left out, as an `undefined` one is.
    private static func ordered(_ w: CheckinWindow?) -> OrderedJSON {
        guard let w else { return .null }
        var members: [OrderedJSON.Member] = []
        if let from = w.from { members.append(.init("from", .string(from))) }
        if let to = w.to { members.append(.init("to", .string(to))) }
        return .object(members)
    }

    /// JS `/^[A-Z][a-z]/`.
    private static func startsCapitalSmall(_ s: String) -> Bool {
        let b = Array(s.utf8.prefix(2))
        return b.count == 2 && (0x41...0x5A).contains(b[0]) && (0x61...0x7A).contains(b[1])
    }
}
