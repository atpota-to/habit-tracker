// Scratch: never committed.
import Foundation
import Testing
@testable import Tracker
import TrackerKit
import UserNotifications

@MainActor struct RvLogPending {
    @Test func readBack() async throws {
        var out = ""
        let center = UNUserNotificationCenter.current()
        out += "status \(await center.notificationSettings().authorizationStatus.rawValue) zone \(TimeZone.current.identifier)\n"
        let system = SystemNotifications()
        var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
        var mine: [PlannedReminder] = []
        for (y, m, d, h, min) in [(2027, 1, 4, 20, 30), (2027, 1, 5, 7, 0), (2027, 3, 14, 2, 30), (2027, 3, 14, 20, 30), (2027, 11, 7, 1, 30), (2027, 12, 31, 23, 59)] {
            let at = Int(cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!.timeIntervalSince1970 * 1000)
            let date = String(format: "%04d-%02d-%02d", y, m, d)
            mine.append(PlannedReminder(identifier: "checkin.rvlog.\(date).\(h)", fireAt: at, title: "Time for your evening check-in", body: "",
                threadId: "checkin-rvlog", userInfo: ["v": 1, "url": "/check-in/rvlog", "checkinId": "rvlog", "date": .string(date), "n": 1, "at": .int(at)],
                checkinId: "rvlog", date: date, n: 1))
        }
        for r in mine { out += "add \(r.identifier) \(await system.add(r))\n" }
        let held = await center.pendingNotificationRequests()
        for r in mine {
            guard let q = held.first(where: { $0.identifier == r.identifier }) else { out += "\(r.identifier) NOT HELD\n"; continue }
            let next = (q.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
            let got = next.map { Int($0.timeIntervalSince1970 * 1000) } ?? -1
            out += "\(r.identifier) planned \(r.fireAt) system \(got) \(got == r.fireAt ? "SAME" : "DIFF") notice \(ReminderNotice(q) == ReminderNotice(r))\n"
        }
        system.removeWaiting(mine.map(\.identifier))
        try? await Task.sleep(for: .seconds(1))
        out += "left \(await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix("checkin.rvlog") }.count)\n"
        try out.write(toFile: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/rv-log/pending.txt", atomically: true, encoding: .utf8)
    }
}
