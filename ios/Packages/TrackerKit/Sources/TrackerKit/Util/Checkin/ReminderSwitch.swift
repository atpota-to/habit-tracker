// The reminders switch on a check-in's setup
// (docs/ios/port/11-screens-home-checkin.md §7.4;
// `src/hooks/useReminders.js#useCheckinReminder`): what a press does, and the
// choice that waits for the page's Save. When the check-in as edited asks at
// other moments than the one saved, or it is new, turning the switch on waits
// ("Turns on when you save"), so this device never reminds at times that were
// never saved.
//
// The web tells its server; here the answer is only this device's own flag,
// and `ReminderFacts` plans from that. The app asks the system for permission
// and writes the flag; this says when:
//
//     switch state.press(on) {
//     case .ask: act(state.answered(await center.requestPermission()))
//     case .set(let on): device.setSettings(id, remind: on)
//     case nil: break
//     }

import Foundation

public struct ReminderSwitch: Sendable {
    /// The page and this device, as they are now.
    public struct Reading: Sendable {
        /// As it is stored; nil for a new one.
        public var checkin: CheckinDef?
        /// This device's settings for it.
        public var device: CheckinDevice
        /// As it is edited.
        public var draft: CheckinDraft?
        public var isNew: Bool
        /// The page's Save is under way.
        public var saving: Bool
        /// nil until the system has said.
        public var permission: NotificationPermission?
        public var timezone: String
        /// The account-wide pause.
        public var pausedUntil: String?

        public init(checkin: CheckinDef?, device: CheckinDevice = CheckinDevice(), draft: CheckinDraft?, isNew: Bool = false,
                    saving: Bool = false, permission: NotificationPermission?, timezone: String, pausedUntil: String? = nil) {
            self.checkin = checkin
            self.device = device
            self.draft = draft
            self.isNew = isNew
            self.saving = saving
            self.permission = permission
            self.timezone = timezone
            self.pausedUntil = pausedUntil
        }
    }

    /// What a press leaves for the app to do.
    public enum Step: Sendable, Hashable {
        /// Ask the system for permission, then call `answered`.
        case ask
        /// Turn this device's reminder on or off now.
        case set(Bool)
    }

    public private(set) var row = ReminderRow(state: "checking", description: "", showPrivacy: true)
    /// A choice that waits for Save: on, or left off. nil for none.
    public private(set) var wanted: Bool?

    private var reading: Reading?
    private var asking = false
    /// Save would change when it reminds, or make it.
    private var waitsForSave = true

    public init() {}

    /// The page, this device or the permission changed. Returns `.set(true)`
    /// when a choice was waiting for Save and its reason went: the edits were
    /// undone.
    public mutating func update(_ r: Reading) -> Step? {
        reading = r
        derive()
        guard wanted == true, !waitsForSave, !r.saving, !asking else { return nil }
        wanted = nil
        return .set(true)
    }

    /// The switch was pressed.
    public mutating func press(_ on: Bool) -> Step? {
        guard let r = reading, !row.disabled else { return nil }
        defer { derive() }
        if on {
            if r.permission == .granted { return turnOn() }
            asking = true
            return .ask
        }
        // A choice still waiting for Save is just dropped.
        guard !r.isNew, r.device.remind == true else {
            wanted = r.isNew ? false : nil
            return nil
        }
        wanted = nil
        return .set(false)
    }

    /// The system's answer to `.ask`.
    public mutating func answered(_ permission: NotificationPermission) -> Step? {
        defer { derive() }
        asking = false
        reading?.permission = permission
        return permission == .granted ? turnOn() : nil
    }

    private mutating func turnOn() -> Step? {
        wanted = waitsForSave ? true : nil
        return waitsForSave ? nil : .set(true)
    }

    /// The page saved: what this device's flag for the check-in becomes, nil
    /// to leave it (`afterSave`). A check-in that can't remind any more loses
    /// it with the next `ReminderFacts`.
    public mutating func saved() -> Bool? {
        defer { derive() }
        let flag = reading?.device.remind == true
        let want = wanted ?? flag
        wanted = nil
        return want || flag ? want : nil
    }

    /// The page's Discard: a choice that was waiting goes too.
    public mutating func discard() {
        wanted = nil
        derive()
    }

    private mutating func derive() {
        guard let r = reading else { return }
        let saved = Reminders.schedule(r.checkin, device: r.device, timezone: r.timezone, pausedUntil: r.pausedUntil)
        var checkin = r.checkin, device = r.device
        if let draft = r.draft {
            var edited = CheckinDef(raw: [:])
            edited.id = r.checkin?.id ?? CheckinSetupState.newId
            edited.name = draft.name
            edited.schedule = CheckinSetup.scheduleFromDraft(draft)
            edited.paused = draft.paused
            checkin = edited
            let fields = CheckinSetup.deviceFromDraft(draft)
            if fields.touches {
                device.times = fields.times
                device.window = fields.window
            }
        }
        let schedule = Reminders.schedule(checkin, device: device, timezone: r.timezone, pausedUntil: r.pausedUntil)
        let eligibility = checkin == nil ? .ok : Reminders.eligibility(checkin, device: device)
        waitsForSave = r.isNew || saved == nil || !Reminders.sameMoments(schedule, saved)
        let flag = r.device.remind == true
        // Reminding now, and what waits for Save can't: Save ends it.
        let ends = flag && !r.isNew && eligibility != .ok && Reminders.eligibility(r.checkin, device: r.device) == .ok
        row = Reminders.deviceRow(eligibility: eligibility, permission: r.permission, on: wanted ?? flag, pending: wanted == true,
                                  asking: asking, endsOnSave: ends)
    }
}
