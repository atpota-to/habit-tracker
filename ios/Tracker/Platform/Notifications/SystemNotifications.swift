// The app's side of `UNUserNotificationCenter`
// (docs/ios/port/03-services.md §2.9; 00-conventions.md C-12, C-41).

import AppIntents
import Foundation
import TrackerIntents
import TrackerKit
import UserNotifications

nonisolated final class SystemNotifications: NotificationSystem {
    static let category = "CHECKIN"
    static let startAction = "START"
    static let laterAction = "LATER"

    /// The centre holds its delegate weakly.
    @MainActor private var delegate: ReminderDelegate?

    @MainActor init() {}

    private var center: UNUserNotificationCenter { .current() }

    @MainActor func start(open: @escaping @MainActor (String) -> Void) {
        let delegate = ReminderDelegate(open: open)
        self.delegate = delegate
        center.delegate = delegate
        // Start opens the check-in; Later only puts the notification away.
        center.setNotificationCategories([UNNotificationCategory(
            identifier: Self.category,
            actions: [UNNotificationAction(identifier: Self.startAction, title: "Start", options: .foreground),
                      UNNotificationAction(identifier: Self.laterAction, title: "Later", options: [])],
            intentIdentifiers: [])])
    }

    func permission() async -> NotificationPermission {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied
        case .authorized, .provisional, .ephemeral: .granted
        @unknown default: .denied
        }
    }

    func requestPermission() async -> NotificationPermission {
        do {
            _ = try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            LogSink.system("reminders")(.error, "Asking for notifications failed: \(error.localizedDescription)")
        }
        // Read again whatever it said: a prompt that was never answered isn't a no.
        return await permission()
    }

    func waiting() async -> [ReminderNotice] {
        await center.pendingNotificationRequests().map(ReminderNotice.init)
    }

    func shown() async -> [ReminderNotice] {
        await center.deliveredNotifications().map { ReminderNotice($0.request) }
    }

    func add(_ reminder: PlannedReminder) async -> Bool {
        do {
            try await center.add(Self.request(reminder))
            return true
        } catch {
            LogSink.system("reminders")(.error, "A reminder wasn't kept: \(error.localizedDescription)")
            return false
        }
    }

    func removeWaiting(_ identifiers: [String]) { center.removePendingNotificationRequests(withIdentifiers: identifiers) }
    func removeShown(_ identifiers: [String]) { center.removeDeliveredNotifications(withIdentifiers: identifiers) }
    func setBadge(_ count: Int) { center.setBadgeCount(count, withCompletionHandler: nil) }

    static func request(_ r: PlannedReminder, in zone: TimeZone = .current) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = r.title
        content.body = r.body
        content.threadIdentifier = r.threadId
        content.categoryIdentifier = category
        content.sound = .default
        content.interruptionLevel = .active
        // A Focus may keep some quiet, and Siri knows which check-in it is about.
        content.filterCriteria = NotificationKind.checkin.rawValue
        content.appEntityIdentifiers = [EntityIdentifier(for: CheckinEntity.self, identifier: r.checkinId)]
        content.userInfo = r.userInfo.compactMapValues { value -> Any? in
            switch value {
            case .string(let s): s
            case .int(let n): n
            default: nil
            }
        }
        return UNNotificationRequest(identifier: r.identifier, content: content, trigger: trigger(at: r.fireAt, in: zone))
    }

    /// Once, at the wall-clock time the moment is at in `zone`. The time names
    /// no zone, so that after a flight, before the app has run again, a
    /// reminder still comes when the check-in asks: at 20:30 there. It names
    /// its calendar, or a phone kept in the Buddhist one would wait for 2026
    /// of that era.
    static func trigger(at ms: Int, in zone: TimeZone) -> UNCalendarNotificationTrigger {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        var wall = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date(timeIntervalSince1970: Double(ms) / 1000))
        calendar.timeZone = .autoupdatingCurrent
        wall.calendar = calendar
        return UNCalendarNotificationTrigger(dateMatching: wall, repeats: false)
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
        guard let path = Self.path(action: response.actionIdentifier,
                                   userInfo: response.notification.request.content.userInfo) else { return }
        await open(path)
    }

    /// Where a press goes; nil for one that only puts the notification away.
    static func path(action: String, userInfo: [AnyHashable: Any]) -> String? {
        guard action == UNNotificationDefaultActionIdentifier || action == SystemNotifications.startAction else { return nil }
        return userInfo["url"] as? String
    }

    /// Shown over the app too, as the web's push is.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
