// A check-in's reminders on this device (docs/ios/port/03-services.md §2.9,
// §3.9; 00-conventions.md C-41, C-197): local notifications under
// `checkin.<id>.<date>.<n>`. A tapped one opens its check-in; signing out and a
// change of account take every one down.

import TrackerKit
import UserNotifications

@MainActor final class ReminderCenter {
    private let center = UNUserNotificationCenter.current()
    /// The centre holds its delegate weakly, and wants it before launch ends:
    /// a tap that opened the app is lost otherwise.
    private let delegate: ReminderDelegate
    private static let prefix = "checkin."

    /// - Parameter open: opens a web path (`/check-in/evening`).
    init(open: @escaping @MainActor (String) -> Void) {
        delegate = ReminderDelegate(open: open)
        center.delegate = delegate
    }

    /// Every check-in reminder, waiting or already shown.
    func removeAll() async {
        let waiting = await center.pendingNotificationRequests().map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: waiting.filter { $0.hasPrefix(Self.prefix) })
        let shown = await center.deliveredNotifications().map(\.request.identifier)
        center.removeDeliveredNotifications(withIdentifiers: shown.filter { $0.hasPrefix(Self.prefix) })
    }
}

/// Called off the main actor, so not on it.
nonisolated final class ReminderDelegate: NSObject, UNUserNotificationCenterDelegate {
    private let open: @MainActor (String) -> Void

    init(open: @escaping @MainActor (String) -> Void) {
        self.open = open
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier != UNNotificationDismissActionIdentifier,
              let path = response.notification.request.content.userInfo["url"] as? String else { return }
        await open(path)
    }

    /// Shown over the app too, as the web's push is.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
