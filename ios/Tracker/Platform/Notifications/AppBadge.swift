// The number on the app's icon (docs/ios/port/13-screens-social-you.md §18):
// how much is new since you last read Notifications, the You tab's count. The
// app asks to notify for its reminders and never for this, so there is a number
// only once that was allowed.

import Observation
import TrackerKit

@MainActor final class AppBadge {
    private let system: any NotificationSystem
    private let notifications: NotificationStore
    private var watch: Task<Void, Never>?

    init(system: any NotificationSystem, notifications: NotificationStore) {
        self.system = system
        self.notifications = notifications
    }

    /// From the app's start on. An account that left takes its number along.
    func follow() {
        guard watch == nil else { return }
        let counts = Observations { [notifications] in notifications.unread }
        watch = Task { [weak self] in
            var last: Int?
            for await count in counts where count != last {
                last = count
                await self?.sync()
            }
        }
    }

    isolated deinit { watch?.cancel() }

    /// Puts the count up again: it may have been allowed in Settings meanwhile.
    func sync() async {
        guard await system.permission() == .granted else { return }
        // As it is by now, so a count asked for earlier never lands last.
        system.setBadge(notifications.unread)
    }
}
