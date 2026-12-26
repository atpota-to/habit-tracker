// Keeps this device's reminders in step with the account you're in
// (docs/ios/port/11-screens-home-checkin.md §7.4; 00-conventions.md C-12,
// C-129, C-197; `src/hooks/useReminders.js#useAppReminders`, `syncReminders`):
// what it reminds about is read from the store and this device's settings, and
// planned again whenever any of it changes, the app comes to the front or has
// a turn in the background, the clock or the time zone moves, or the
// permission does.
//
// As on the web, a check-in's switch goes off here once the check-in is gone,
// can't remind any more, or the app may not notify.

import Foundation
import Observation
import TrackerKit
import UIKit

@MainActor final class ReminderSync: AccountChangeHandler {
    private let center: ReminderCenter
    private let store: TrackerStore
    private let device: CheckinDeviceStore
    private let clock: any StoreClock
    private var watches: [Task<Void, Never>] = []
    private var running: Task<Void, Never>?
    /// Something changed while it ran: once more.
    private var again = false
    /// The account left, while the stores are still its own.
    private var left: String?

    init(center: ReminderCenter, store: TrackerStore, device: CheckinDeviceStore, clock: any StoreClock) {
        self.center = center
        self.store = store
        self.device = device
        self.clock = clock
    }

    // MARK: When

    /// From the app's start on.
    func follow() {
        guard watches.isEmpty else { return }
        let seen = Observations { [store, device, clock] in Self.seen(store: store, device: device, clock: clock) }
        watches.append(Task { [weak self] in
            var last: Seen?
            for await next in seen where next != last {
                last = next
                await self?.sync()
            }
        })
        for name in [Notification.Name.NSSystemTimeZoneDidChange, .NSSystemClockDidChange, UIApplication.significantTimeChangeNotification] {
            watches.append(Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: name).map({ _ in () }) {
                    // The zone is read once and kept until it is told to forget it.
                    if name == .NSSystemTimeZoneDidChange { NSTimeZone.resetSystemTimeZone() }
                    await self?.sync()
                }
            })
        }
    }

    isolated deinit { for watch in watches { watch.cancel() } }

    /// Plans again. One run at a time; what is asked for during one is done
    /// once more after it, and waited for.
    func sync() async {
        if let running {
            again = true
            return await running.value
        }
        let task = Task {
            repeat {
                again = false
                await syncOnce()
            } while again
            running = nil
        }
        running = task
        await task.value
    }

    private func syncOnce() async {
        let permission = await center.readPermission()
        guard let did = store.did, isHere(did), let facts = Self.facts(store: store, device: device, clock: clock) else { return }
        let flagged = device.checkins.keys.filter { device.settings(for: $0).remind == true }
        for id in permission == .granted ? facts.ended : flagged { device.setSettings(id, remind: false) }
        let plan = permission == .granted ? await Self.plan(facts, now: clock.now(), cal: clock.cal) : []
        // The account may have changed meanwhile; from here to the plan's
        // hand-over nothing waits.
        guard isHere(did) else { return }
        await center.apply(plan)
        // What it was a reminder of is done, or doesn't remind here any more.
        let reminding = Set(permission == .granted ? facts.schedules.map(\.checkinId) : [])
        await center.removeDelivered { notice in
            guard let id = notice.checkinId, reminding.contains(id) else { return true }
            guard let date = notice.date, let n = notice.n, let rkey = occurrenceRkey(checkinId: id, date: date, n: n) else { return false }
            return facts.finished.contains(rkey)
        }
    }

    /// The stores are this account's, and it isn't on its way out.
    private func isHere(_ did: String) -> Bool { did == store.did && did == device.did && did != left }

    /// A week of many check-ins takes a moment to work out, so not on the main
    /// actor.
    @concurrent private nonisolated static func plan(_ facts: ReminderFacts, now: Date, cal: JSCalendar) async -> [PlannedReminder] {
        facts.plan(now: now, cal: cal)
    }

    // MARK: What

    private struct Seen: Equatable, Sendable {
        var did: String?
        var facts: ReminderFacts?
    }

    private static func seen(store: TrackerStore, device: CheckinDeviceStore, clock: any StoreClock) -> Seen {
        Seen(did: store.did, facts: facts(store: store, device: device, clock: clock))
    }

    private static func facts(store: TrackerStore, device: CheckinDeviceStore, clock: any StoreClock) -> ReminderFacts? {
        guard store.did != nil else { return nil }
        let known = store.checkinsKnown
        return ReminderFacts(checkins: store.checkins.map { CheckinsValue(raw: $0.value) }, known: known,
                             loaded: known && store.settledAt != nil,
                             device: Dictionary(uniqueKeysWithValues: device.checkins.keys.map { ($0, device.settings(for: $0)) }),
                             occurrences: store.checkinRecords, timezone: clock.cal.timeZone.identifier)
    }

    // MARK: The account

    /// A sign-out reaches the centre through the device store
    /// (`removeReminders`), and an account that isn't the one you're in has no
    /// reminders.
    func leaving(_ did: String, _ why: StoreSignOut.Leaving) async {
        // One erased while its deletion kept the stores closed was bound to nothing.
        guard why == .switched || why == .erased(inUse: true) else { return }
        left = did
        await center.removeAll()
    }

    func arrived(_ did: String) async {
        left = nil
        await sync()
    }

    /// Somebody signed in with nobody here, or it turned out nobody is.
    func bound(_ did: String?) {
        left = nil
        guard did == nil else { return }
        Task { await center.removeAll() }
    }
}
