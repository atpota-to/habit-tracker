// A check-in's reminders on this device (docs/ios/port/03-services.md §2.9,
// §3.9; 11-screens-home-checkin.md §7.4; 00-conventions.md C-12, C-41, C-197):
// local notifications under `checkin.<id>.<date>.<n>`, one for every moment of
// the coming week. A tapped one opens its check-in; signing out and a change
// of account take every one down.
//
// It puts up the plan it is given, and only what changed in it. What the plan
// is made from, and when it is made again, is `ReminderSync`'s.

import Observation
import TrackerKit
import UserNotifications

@MainActor @Observable final class ReminderCenter {
    /// Whether the app may notify; nil until the system has said.
    private(set) var permission: NotificationPermission?
    /// The reminders waiting to be shown, by identifier.
    private(set) var waiting: Set<String> = []

    /// Reminders can reach this device now: they are allowed, and some are
    /// waiting. Only then do Home and a check-in say it will remind you
    /// (`useRemindersLive`).
    var isLive: Bool { permission == .granted && !waiting.isEmpty }

    @ObservationIgnored private let system: any NotificationSystem
    /// One step at a time: `apply` reads what is waiting and then changes it.
    @ObservationIgnored private var last: Task<Void, Never>?
    /// Counts the removals: a plan made before one is never put up after it.
    @ObservationIgnored private var removals = 0
    /// Counts the readings of the permission, which may answer out of order.
    @ObservationIgnored private var readings = 0

    static let prefix = "checkin."

    /// - Parameter open: opens a web path (`/check-in/evening`).
    init(system: any NotificationSystem = SystemNotifications(), open: @escaping @MainActor (String) -> Void) {
        self.system = system
        // Before launch ends: a tap that opened the app is lost otherwise.
        system.start(open: open)
    }

    // MARK: The permission

    @discardableResult
    func readPermission() async -> NotificationPermission {
        await read { await self.system.permission() }
    }

    /// Asks the person, the first time; after that the system answers with
    /// what they said.
    func requestPermission() async -> NotificationPermission {
        await read { await self.system.requestPermission() }
    }

    private func read(_ ask: () async -> NotificationPermission) async -> NotificationPermission {
        readings += 1
        let turn = readings
        let answer = await ask()
        // A reading begun later has said something newer.
        guard turn == readings || permission == nil else { return permission ?? answer }
        if permission != answer { permission = answer }
        return answer
    }

    // MARK: The reminders

    /// Has these waiting, and no others: what is there already stays, one
    /// whose moment or words changed is replaced.
    func apply(_ plan: [PlannedReminder]) async {
        let turn = removals
        await serial {
            guard turn == self.removals else { return }
            let held = await self.mine(self.system.waiting())
            let planned = Dictionary(plan.map { ($0.identifier, $0) }) { first, _ in first }
            // The old ones first: the system keeps 64 at most.
            let stale = held.filter { planned[$0.identifier].map(ReminderNotice.init) != $0 }.map(\.identifier)
            if !stale.isEmpty { self.system.removeWaiting(stale) }
            let kept = Set(held.map(\.identifier)).subtracting(stale)
            var now = kept
            for reminder in plan where !kept.contains(reminder.identifier) {
                guard turn == self.removals else { return }
                if await self.system.add(reminder) { now.insert(reminder.identifier) }
            }
            if turn == self.removals, self.waiting != now { self.waiting = now }
        }
    }

    /// Every reminder of one check-in, waiting or already shown.
    func cancel(checkinId: String) async {
        await remove { $0.checkinId == checkinId }
    }

    /// Every check-in reminder, waiting or already shown.
    func removeAll() async {
        removals += 1
        waiting = []
        await remove { _ in true }
    }

    private func remove(_ which: @escaping (ReminderNotice) -> Bool) async {
        await serial {
            // Read again, since one whose moment came waits no more.
            let held = await self.mine(self.system.waiting())
            let going = held.filter(which).map(\.identifier)
            if !going.isEmpty { self.system.removeWaiting(going) }
            let left = Set(held.map(\.identifier)).subtracting(going)
            if left != self.waiting { self.waiting = left }
            await self.takeDown(which)
        }
    }

    /// Takes the reminder of an occurrence that is finished off the screen.
    func removeDelivered(checkinId: String, date: String, n: Int) async {
        await removeDelivered { $0.checkinId == checkinId && $0.date == date && $0.n == n }
    }

    func removeDelivered(_ which: @escaping (ReminderNotice) -> Bool) async {
        await serial { await self.takeDown(which) }
    }

    private func takeDown(_ which: (ReminderNotice) -> Bool) async {
        let shown = await mine(system.shown()).filter(which).map(\.identifier)
        if !shown.isEmpty { system.removeShown(shown) }
    }

    private func mine(_ notices: [ReminderNotice]) -> [ReminderNotice] {
        notices.filter { $0.identifier.hasPrefix(Self.prefix) }
    }

    private func serial(_ step: @escaping @MainActor () async -> Void) async {
        let before = last
        let task = Task {
            await before?.value
            await step()
        }
        last = task
        await task.value
    }
}

/// One of the app's notifications, as far as the reminders care: which it is,
/// when it comes and what it says.
nonisolated struct ReminderNotice: Sendable, Hashable {
    var identifier: String
    var title: String
    /// Epoch milliseconds.
    var at: Int?
    /// The occurrence it is for.
    var checkinId: String?
    var date: String?
    var n: Int?

    init(_ r: PlannedReminder) {
        (identifier, title, at, checkinId, date, n) = (r.identifier, r.title, r.fireAt, r.checkinId, r.date, r.n)
    }

    init(_ r: UNNotificationRequest) {
        let payload = r.content.userInfo
        (identifier, title, at) = (r.identifier, r.content.title, payload["at"] as? Int)
        (checkinId, date, n) = (payload["checkinId"] as? String, payload["date"] as? String, payload["n"] as? Int)
    }
}

/// What the reminders and the icon's count ask of the system:
/// `UNUserNotificationCenter`, or a stand-in where a sample account or a test runs.
nonisolated protocol NotificationSystem: Sendable {
    /// Takes the taps from now on: `open` gets the web path of the check-in.
    @MainActor func start(open: @escaping @MainActor (String) -> Void)
    func permission() async -> NotificationPermission
    func requestPermission() async -> NotificationPermission
    func waiting() async -> [ReminderNotice]
    func shown() async -> [ReminderNotice]
    /// false when the system refused it.
    func add(_ reminder: PlannedReminder) async -> Bool
    func removeWaiting(_ identifiers: [String])
    func removeShown(_ identifiers: [String])
    /// The number on the app's icon; 0 is none.
    func setBadge(_ count: Int)
}
