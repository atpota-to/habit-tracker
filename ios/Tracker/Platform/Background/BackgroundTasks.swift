// The app's turns in the background (docs/ios/port/00-conventions.md C-41,
// C-44; 11-screens-home-checkin.md §7.4). The scene registers both ids with
// `.backgroundTask(.appRefresh(…))`, and nothing registers them a second time,
// which raises at launch. This asks for the turns and does the work.

import BackgroundTasks
import TrackerKit
import UIKit

nonisolated enum BackgroundTasks {
    static let refreshID = "to.atpota.tracker.refresh"
    static let healthRefreshID = "to.atpota.tracker.health-refresh"

    /// Asks for a turn, no sooner than in a quarter of an hour. The system
    /// picks when, and one request stands at a time.
    @concurrent static func scheduleRefresh() async { await submit(refreshID) }

    private static func submit(_ id: String) async {
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try await BGTaskScheduler.shared.submitTaskRequest(request)
        } catch {
            // The simulator has no scheduler, and Background App Refresh may be off.
            LogSink.system("background")(.info, "No background turn: \(error.localizedDescription)")
        }
    }

    /// `to.atpota.tracker.refresh`: sends what is queued, reads the
    /// notifications, counts them on the icon and plans the reminders, then asks for the next turn.
    @MainActor static func refresh(_ container: AppContainer) async {
        await scheduleRefresh()
        await container.start()
        guard container.auth.isAuthenticated, container.store.did != nil else { return }
        await withBackgroundTime(refreshID) { await container.store.flush() }
        await container.notifications.refresh()
        await container.badge.sync()
        await container.reminderSync.sync()
        container.store.persistNow()
    }

    /// `to.atpota.tracker.health-refresh`: the linked trackers' days, once
    /// there are any. The turn itself sends what is queued.
    @MainActor static func healthRefresh(_ container: AppContainer) async {
        await container.start()
        await container.store.reconcileRecentDays()
        await refresh(container)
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
