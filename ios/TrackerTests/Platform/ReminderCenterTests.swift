// The reminders on this device (docs/ios/port/03-services.md §2.9, §3.9;
// 11-screens-home-checkin.md §7.4; 00-conventions.md C-12, C-197): what is put
// up and taken down over a stand-in for the notification centre, the plan
// following the account, and the request the real one gets.

import AppIntents
import Foundation
import Testing
import TrackerIntents
import TrackerKit
import UserNotifications

@testable import Tracker

@MainActor struct ReminderCenterTests {
    private static let london = TimeZone(identifier: "Europe/London") ?? .gmt

    private func reminder(_ id: String, _ date: String, _ n: Int = 1, at: Int = 1_792_351_800_000, title: String? = nil) -> PlannedReminder {
        let title = title ?? Reminders.notificationTitle(id)
        return PlannedReminder(identifier: "checkin.\(id).\(date).\(n)", fireAt: at, title: title, body: "",
                               threadId: Reminders.notificationThread(id),
                               userInfo: ["v": 1, "url": .string(Reminders.deepLink(id)), "checkinId": .string(id), "date": .string(date),
                                          "n": .int(n), "at": .int(at)],
                               checkinId: id, date: date, n: n)
    }

    // MARK: The centre

    /// The same plan again changes nothing; a new time or name replaces one.
    @Test func onlyWhatChangedIsTouched() async {
        let system = PreviewNotifications()
        let center = ReminderCenter(system: system) { _ in }
        let evening = [reminder("evening", "2026-10-18"), reminder("evening", "2026-10-19", at: 1_792_438_200_000)]
        await center.readPermission()
        #expect(!center.isLive)
        await center.apply(evening)
        #expect(system.log == ["+ checkin.evening.2026-10-18.1", "+ checkin.evening.2026-10-19.1"])
        #expect(center.isLive && center.waiting.count == 2)
        await center.apply(evening)
        #expect(system.log.count == 2)

        await center.apply([reminder("evening", "2026-10-18", at: 1_792_353_600_000), evening[1], reminder("morning", "2026-10-19")])
        #expect(system.log.dropFirst(2) == ["- checkin.evening.2026-10-18.1", "+ checkin.evening.2026-10-18.1", "+ checkin.morning.2026-10-19.1"])
        await center.apply([reminder("evening", "2026-10-18", at: 1_792_353_600_000, title: "Time for your night check-in")])
        #expect(center.waiting == ["checkin.evening.2026-10-18.1"])
        #expect(await system.waiting().map(\.title) == ["Time for your night check-in"])
    }

    @Test func oneCheckinOrAll() async {
        let system = PreviewNotifications()
        let center = ReminderCenter(system: system) { _ in }
        await center.apply([reminder("evening", "2026-10-18"), reminder("evening", "2026-10-19"), reminder("morning", "2026-10-19")])
        system.show("checkin.evening.2026-10-18.1")
        await center.cancel(checkinId: "evening")
        #expect(center.waiting == ["checkin.morning.2026-10-19.1"])
        #expect(await system.shown().isEmpty)
        system.show("checkin.morning.2026-10-19.1")
        await center.removeDelivered(checkinId: "morning", date: "2026-10-18", n: 1)
        #expect(await system.shown().count == 1)
        await center.removeDelivered(checkinId: "morning", date: "2026-10-19", n: 1)
        #expect(await system.shown().isEmpty)
        await center.apply([reminder("evening", "2026-10-20")])
        await center.removeAll()
        #expect(center.waiting.isEmpty)
        #expect(await system.waiting().isEmpty)
    }

    /// A plan made for the account left is never put up after its goodbye.
    @Test func aRemovalWinsOverAPlanUnderWay() async {
        let system = HeldNotifications(at: "checkin.evening.2026-10-14.1")
        let center = ReminderCenter(system: system) { _ in }
        let applied = Task { await center.apply((10 ... 28).map { reminder("evening", "2026-10-\($0)") }) }
        // Four are up and the fifth is on its way.
        for await _ in system.arrived { break }
        #expect(await system.waiting().count == 4)
        // Begun by the next line, and waiting for its turn.
        let removed = Task.immediate { await center.removeAll() }
        system.goOn()
        await applied.value
        await removed.value
        #expect(center.waiting.isEmpty)
        #expect(await system.waiting().isEmpty)
        #expect(!system.inner.log.contains("+ checkin.evening.2026-10-15.1"))
    }

    @Test func whatIsRefusedIsNotWaiting() async {
        let system = PreviewNotifications(.denied)
        let center = ReminderCenter(system: system) { _ in }
        #expect(await center.requestPermission() == .denied)
        await center.apply([reminder("evening", "2026-10-18")])
        #expect(center.permission == .denied && center.waiting.isEmpty && !center.isLive)
    }

    // MARK: The request

    /// At the wall-clock time, in a calendar of its own and in no zone.
    @Test func aRequestIsOneMoment() throws {
        let planned = reminder("evening", "2026-10-18")
        let request = SystemNotifications.request(planned, in: Self.london)
        #expect(request.identifier == "checkin.evening.2026-10-18.1")
        let content = request.content
        #expect(content.title == "Time for your evening check-in" && content.body.isEmpty)
        #expect(content.threadIdentifier == "checkin-evening" && content.categoryIdentifier == "CHECKIN")
        #expect(content.interruptionLevel == .active && content.sound != nil)
        #expect(content.filterCriteria == "checkin" && content.appEntityIdentifiers == [EntityIdentifier(for: CheckinEntity.self, identifier: "evening")])
        #expect(content.userInfo["url"] as? String == "/check-in/evening" && content.userInfo["at"] as? Int == planned.fireAt)
        #expect(ReminderNotice(request) == ReminderNotice(planned))

        let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
        let wall = trigger.dateComponents
        #expect(!trigger.repeats && wall.timeZone == nil && wall.calendar?.identifier == .gregorian)
        // 2026-10-18T19:30Z is 20:30 in London.
        #expect([wall.year, wall.month, wall.day, wall.hour, wall.minute] == [2026, 10, 18, 20, 30])
    }

    @Test func whereAPressGoes() {
        let payload: [AnyHashable: Any] = ["url": "/check-in/evening"]
        #expect(ReminderDelegate.path(action: UNNotificationDefaultActionIdentifier, userInfo: payload) == "/check-in/evening")
        #expect(ReminderDelegate.path(action: SystemNotifications.startAction, userInfo: payload) == "/check-in/evening")
        #expect(ReminderDelegate.path(action: SystemNotifications.laterAction, userInfo: payload) == nil)
        #expect(ReminderDelegate.path(action: UNNotificationDismissActionIdentifier, userInfo: payload) == nil)
        #expect(ReminderDelegate.path(action: SystemNotifications.startAction, userInfo: [:]) == nil)
    }

    // MARK: In step with the account

    private struct App {
        let container: AppContainer
        let system: PreviewNotifications
    }

    private func launch(_ words: String) async throws -> App {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        let system = PreviewNotifications(arguments.push)
        let container = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: Self.london), notifications: system)
        await container.start()
        try await wait { container.store.loadedAt != nil }
        return App(container: container, system: system)
    }

    private func wait(_ isDone: () -> Bool) async throws {
        for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone())
    }

    /// The artboards' account, on Sunday 18 October before its evening
    /// check-in: that evening, and the week after it.
    @Test func theAccountsWeek() async throws {
        let app = try await launch("-fixture default")
        let center = app.container.reminders
        try await wait { center.isLive }
        let ids = center.waiting.sorted()
        #expect(ids.contains("checkin.evening.2026-10-18.1") && ids.contains("checkin.morning.2026-10-19.1"))
        #expect(ids.allSatisfy { $0.hasPrefix("checkin.evening.") || $0.hasPrefix("checkin.morning.") })

        // Finished: tonight's goes, tomorrow's stays, and what was shown with it.
        app.system.show("checkin.evening.2026-10-18.1")
        app.container.store.startOccurrence("evening", date: "2026-10-18", n: 1)
        app.container.store.finishOccurrence("evening-2026-10-18-1")
        try await wait { !center.waiting.contains("checkin.evening.2026-10-18.1") }
        await app.container.reminderSync.sync()
        #expect(center.waiting.contains("checkin.evening.2026-10-19.1"))
        #expect(await app.system.shown().isEmpty)

        // Paused for the week: nothing is left to remind of.
        let result = await app.container.store.pauseCheckins(until: app.container.clock.now().addingTimeInterval(8 * 86400))
        #expect(result.ok)
        try await wait { center.waiting.isEmpty }
        await app.container.store.resumeCheckins()
        try await wait { center.isLive }

        // Off for one.
        app.container.device.setSettings("evening", remind: false)
        try await wait { center.waiting.allSatisfy { $0.hasPrefix("checkin.morning.") } }
        #expect(center.isLive)
    }

    /// A press on it opens the check-in.
    @Test func aPressOpensTheCheckin() async throws {
        let app = try await launch("-fixture default")
        app.container.router.gate(.ready)
        app.system.press("/check-in/evening")
        #expect(app.container.router.flow == .checkin(id: "evening"))
    }

    /// Turned off in Settings: so is every switch, as on the web.
    @Test func turnedOffInSettings() async throws {
        let app = try await launch("-fixture default")
        let center = app.container.reminders, device = app.container.device
        try await wait { center.isLive }
        app.system.set(.denied)
        app.container.becameActive()
        try await wait { center.waiting.isEmpty && center.permission == .denied }
        #expect(!center.isLive && device.settings(for: "evening").remind != true && device.settings(for: "morning").remind != true)
        #expect(device.settings(for: "evening").times == ["20:30"])
    }

    /// Another account: the reminders of the one left go, and the next one's
    /// come from its own settings. Back again, they are planned again.
    @Test func anotherAccount() async throws {
        let app = try await launch("-fixture default")
        let center = app.container.reminders
        try await wait { center.isLive }
        let week = center.waiting
        let did = try #require(app.container.store.did)
        app.container.store.persistNow()
        await app.container.signOut.switchStores(to: "did:plc:next")
        #expect(center.waiting.isEmpty)
        #expect(await app.system.waiting().isEmpty)
        await app.container.reminderSync.sync()
        #expect(center.waiting.isEmpty)
        await app.container.signOut.switchStores(to: did)
        try await wait { center.waiting == week }
    }

    @Test func signedOut() async throws {
        let app = try await launch("-fixture default")
        let center = app.container.reminders
        try await wait { center.isLive }
        await app.container.signOut.resetAfterSignOut(carryOn: false)
        #expect(center.waiting.isEmpty)
        #expect(await app.system.waiting().isEmpty)
    }
}

/// The stand-in, stopping at one reminder until it is told to go on.
private nonisolated final class HeldNotifications: NotificationSystem {
    let inner = PreviewNotifications()
    let arrived: AsyncStream<Void>
    private let held: String
    private let arrival: AsyncStream<Void>.Continuation
    private let gate: AsyncStream<Void>
    private let opening: AsyncStream<Void>.Continuation

    init(at identifier: String) {
        held = identifier
        (arrived, arrival) = AsyncStream.makeStream()
        (gate, opening) = AsyncStream.makeStream()
    }

    func goOn() { opening.finish() }

    func add(_ reminder: PlannedReminder) async -> Bool {
        if reminder.identifier == held {
            arrival.yield()
            for await _ in gate {}
        }
        return await inner.add(reminder)
    }

    @MainActor func start(open: @escaping @MainActor (String) -> Void) { inner.start(open: open) }
    func permission() async -> NotificationPermission { await inner.permission() }
    func requestPermission() async -> NotificationPermission { await inner.requestPermission() }
    func waiting() async -> [ReminderNotice] { await inner.waiting() }
    func shown() async -> [ReminderNotice] { await inner.shown() }
    func removeWaiting(_ identifiers: [String]) { inner.removeWaiting(identifiers) }
    func removeShown(_ identifiers: [String]) { inner.removeShown(identifiers) }
    func setBadge(_ count: Int) { inner.setBadge(count) }
}
