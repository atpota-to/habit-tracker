// A check-in's setup at work (docs/ios/port/11-screens-home-checkin.md §7;
// `src/hooks/useCheckinSetup.js`, `useReminders.js#useCheckinReminder`,
// `CheckinSetup.jsx`): it keeps TrackerKit's `CheckinSetupState`, which holds
// the draft and says what stops it, and `ReminderSwitch`, up with the store and
// this device, and carries out what they decide.

import Foundation
import Observation
import TrackerKit

@MainActor @Observable final class CheckinSetupViewModel {
    /// Where the page goes after a save that was refused.
    struct Stop: Equatable {
        /// One of `CheckinSetup.errorOrder`.
        var field: String
        /// Another refusal at the same place is another stop.
        var turn: Int
    }

    private(set) var state: CheckinSetupState
    /// The switch under Reminders.
    private(set) var reminder = ReminderSwitch()
    private(set) var stop: Stop?

    @ObservationIgnored private let store: TrackerStore
    @ObservationIgnored private let device: CheckinDeviceStore
    @ObservationIgnored private let health: HealthDeviceStore?
    @ObservationIgnored private let sync: SyncStatus
    @ObservationIgnored private let toasts: ToastCenter
    @ObservationIgnored private let reminders: ReminderCenter
    @ObservationIgnored private let clock: any StoreClock

    /// - Parameter health: This device's Apple Health links; nil without them.
    init(id: String, store: TrackerStore, device: CheckinDeviceStore, health: HealthDeviceStore? = nil, sync: SyncStatus,
         toasts: ToastCenter, reminders: ReminderCenter, clock: any StoreClock) {
        state = CheckinSetupState(id: id)
        self.store = store
        self.device = device
        self.health = health
        self.sync = sync
        self.toasts = toasts
        self.reminders = reminders
        self.clock = clock
    }

    // MARK: The words

    /// "Evening".
    var name: String { CheckinSetup.checkinName(state.checkin) }
    var title: String { state.isNew ? "New check-in" : state.checkin == nil ? "Check-in" : "\(name) check-in" }

    // MARK: Keeping up

    /// Everything here that is another's: the store, this device and the
    /// system's permission.
    private struct Outside: Sendable {
        var setup: CheckinSetupState.Reading
        var permission: NotificationPermission?
    }

    private var outside: Outside {
        let settings = Dictionary(uniqueKeysWithValues: device.checkins.keys.map { ($0, device.settings(for: $0)) })
        return Outside(
            setup: CheckinSetupState.Reading(
                checkins: store.checkins.map { CheckinsValue(raw: $0.value) }, known: store.checkinsKnown, trackers: store.trackers,
                health: health?.state.trackers ?? [:], settledAt: store.settledAt, online: sync.online, settings: { settings[$0] ?? CheckinDevice() }),
            permission: reminders.permission)
    }

    /// Takes the store and this device as they are now.
    func read() {
        state.update(outside.setup)
        readReminder()
    }

    /// Follows them for as long as the page is up.
    func keepUp() async {
        for await next in Observations({ [weak self] in self?.outside }) {
            guard let next else { return }
            state.update(next.setup)
            readReminder()
        }
    }

    private func readReminder() {
        let step = reminder.update(ReminderSwitch.Reading(
            checkin: state.checkin, device: state.device, draft: state.draft, isNew: state.isNew, saving: state.saving,
            permission: reminders.permission, timezone: clock.cal.timeZone.identifier,
            pausedUntil: store.checkins.map { CheckinsValue(raw: $0.value) }?.pausedUntil))
        take(step)
    }

    // MARK: Editing

    func edit(_ change: (inout CheckinDraft) -> Void) {
        state.edit(change)
        readReminder()
    }

    /// Discard: the check-in as it is stored, and the switch as it was.
    func discard() {
        state.reset()
        reminder.discard()
        readReminder()
    }

    // MARK: Reminders

    /// The switch was pressed.
    func remind(_ on: Bool) { take(reminder.press(on)) }

    private func take(_ step: ReminderSwitch.Step?) {
        switch step {
        case .ask:
            Task {
                let answer = await reminders.requestPermission()
                take(reminder.answered(answer))
            }
        case .set(let on):
            guard let id = state.checkin?.id else { return }
            device.setSettings(id, remind: on)
            read()
        case nil:
            break
        }
    }

    // MARK: Saving

    /// Saves everything the page edits, and says so. False when something
    /// stops it: `stop` says where.
    func save() async -> Bool {
        let write: CheckinSetupState.Write
        switch state.save() {
        case .refused(let errors):
            point(to: errors)
            return false
        case .write(let it):
            write = it
        }
        readReminder()
        let kept: CheckinDef? = if let id = write.id {
            await store.updateCheckin(id, [
                "name": .set(.string(write.name)), "trackers": .set(.array(write.trackers.map(JSONValue.string))),
                "schedule": .set(.object(write.schedule.raw)), "paused": .set(.bool(write.paused ?? false)),
            ])
        } else {
            await store.createCheckin(name: write.name, trackers: write.trackers, schedule: write.schedule)
        }
        switch state.saved(kept?.id, name: CheckinSetup.checkinName(kept), outside.setup) {
        case .refused(let errors):
            readReminder()
            point(to: errors)
            return false
        case .done(let saved):
            // Before this device's half is written: the switch goes by what the page showed.
            let remind = reminder.saved()
            if saved.device.touches {
                device.setSettings(saved.id, times: .some(saved.device.times), window: .some(saved.device.window), remind: remind)
            } else if let remind {
                device.setSettings(saved.id, remind: remind)
            }
            for question in saved.questions { store.setTrackerPrompt(question.tracker, question.prompt) }
            toasts.push(saved.created ? "Created the \(saved.name) check-in." : "Saved the \(saved.name) check-in.")
            return true
        }
    }

    private func point(to errors: DraftErrors) {
        guard let field = CheckinSetup.errorOrder.first(where: { errors[$0] != nil }) else { return }
        stop = Stop(field: field, turn: (stop?.turn ?? 0) + 1)
    }

    /// Call once the page is on its way out, so it is never drawn missing.
    func delete() async {
        guard let id = state.checkin?.id else { return }
        let name = name
        await reminders.cancel(checkinId: id)
        await store.deleteCheckin(id)
        toasts.push("Deleted the \(name) check-in.")
    }
}
