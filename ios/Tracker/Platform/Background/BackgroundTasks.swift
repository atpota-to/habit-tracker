// The app's turns in the background (docs/ios/port/00-conventions.md C-41,
// C-44; 11-screens-home-checkin.md §7.4). The scene registers both ids with
// `.backgroundTask(.appRefresh(…))`, and nothing registers them a second time,
// which raises at launch. This asks for the turns and does the work.

import BackgroundTasks
import Observation
import TrackerKit
import UIKit

nonisolated enum BackgroundTasks {
    static let refreshID = "app.ethogram.refresh"
    static let healthRefreshID = "app.ethogram.health-refresh"

    /// Asks for a turn, no sooner than in a quarter of an hour. The system
    /// picks when, and one request stands at a time.
    @concurrent static func scheduleRefresh() async { await submit(refreshID, after: 15 * 60) }

    /// The same for Apple Health's days, in six hours (20 §5.5): the system
    /// wakes the app for a change when it likes, or not at all.
    @concurrent static func scheduleHealthRefresh() async { await submit(healthRefreshID, after: 6 * 3600) }

    private static func submit(_ id: String, after seconds: TimeInterval) async {
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = Date(timeIntervalSinceNow: seconds)
        do {
            try await BGTaskScheduler.shared.submitTaskRequest(request)
        } catch {
            // The simulator has no scheduler, and Background App Refresh may be off.
            LogSink.system("background")(.info, "No background turn: \(error.localizedDescription)")
        }
    }

    /// `app.ethogram.refresh`: sends what is queued, reads the
    /// notifications, counts them on the icon, plans the reminders and has the
    /// widgets say today's, then asks for the next turn.
    @MainActor static func refresh(_ container: AppContainer) async {
        await scheduleRefresh()
        await container.start()
        guard container.auth.isAuthenticated, container.store.did != nil else { return }
        await withBackgroundTime(refreshID) { await container.store.flush() }
        await container.notifications.refresh()
        await container.badge.sync()
        await container.reminderSync.sync()
        // No scene is there to watch the clock, and it may be another day.
        container.glance?.flush()
        await container.glance?.clockChanged()
        container.store.persistNow()
    }

    /// `app.ethogram.health-refresh`: the linked trackers' days, while
    /// there are any. The turn itself sends what is queued.
    @MainActor static func healthRefresh(_ container: AppContainer) async {
        if !container.store.healthDevice.state.linkedMetrics().isEmpty { await scheduleHealthRefresh() }
        await container.start()
        await hasLoaded(container)
        await container.store.reconcileRecentDays()
        await refresh(container)
    }

    /// Something changed in Apple Health, which may be why the app was started
    /// (20 §5.4). What comes of it is queued by the end of this, and sent in
    /// time of its own. The account is read only for what is copied to it: a
    /// wake is about thirty seconds, which years of entries don't fit in.
    ///
    /// - Returns: whether it needn't be said again: Apple Health answered, and
    ///   the account's records were there for what needs them.
    @MainActor static func healthChanged(_ change: HealthChange, _ container: AppContainer) async -> Bool {
        await container.start(reading: false)
        let store = container.store
        // Nobody is signed in: whoever next is has their last days read.
        guard store.did != nil else { return container.auth.isReady }
        if store.healthNeedsAccount(change.metrics, ofRoutes: change.isOfRoutes) {
            store.readIfUnread()
            await hasLoaded(container)
        }
        let isDone = change.isOfRoutes ? await store.healthRoutesChanged(days: change.days, wereDeleted: !change.deleted.isEmpty)
            : await store.healthChanged(change.metrics, days: change.days, deleted: change.deleted)
        if UIApplication.shared.applicationState == .background {
            store.persistNow()
            Task { await withBackgroundTime(healthRefreshID) { await store.flush() } }
        }
        return isDone
    }

    /// Waits for the account's first read, however it ends; not for one that
    /// can't be made.
    @MainActor private static func hasLoaded(_ container: AppContainer) async {
        let store = container.store, sync = container.sync
        for await isOver in Observations({ store.settledAt != nil || store.did == nil || !sync.online }) where isOver { return }
    }

    /// One request of a deletion, which is finished when the app leaves the
    /// screen under it. The rest waits for the app: nothing here begins, or
    /// goes on with, a deletion.
    @MainActor static func finishing(_ request: @Sendable () async -> Void) async {
        await withBackgroundTime("app.ethogram.delete-account", request)
    }

    /// Runs `work` in time of its own, so a turn ending in the middle of a
    /// write doesn't stop the app there. What the system won't wait for stays
    /// queued.
    @MainActor private static func withBackgroundTime(_ name: String, _ work: @MainActor () async -> Void) async {
        let time = BackgroundTime()
        time.id = UIApplication.shared.beginBackgroundTask(withName: name) { time.end() }
        await work()
        time.end()
    }

    @MainActor private final class BackgroundTime {
        var id = UIBackgroundTaskIdentifier.invalid

        func end() {
            guard id != .invalid else { return }
            UIApplication.shared.endBackgroundTask(id)
            id = .invalid
        }
    }
}
