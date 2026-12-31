// The Notifications page (docs/ios/port/13-screens-social-you.md §4.3): what
// stays New while it is open, when it counts as read, and what it draws while
// a read is out, failed or offline. The moment before it is read is a gate the
// test opens.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

@MainActor struct NotificationsPageModelTests {
    private static let key = "tracker-notif-seen-\(StoreVectors.me)"
    /// Midnight in Greenwich as 17 October began.
    private static let old = 1_792_195_200_000.0

    /// What the page waits through before it marks the list read.
    private final class Moment: Sendable {
        private let waits = Mutex((isOver: false, asked: [Duration]()))
        var asked: [Duration] { waits.withLock { $0.asked } }
        func pass() { waits.withLock { $0.isOver = true } }
        func wait(_ duration: Duration) async throws {
            waits.withLock { $0.asked.append(duration) }
            while !waits.withLock({ $0.isOver }) {
                try Task.checkCancellation()
                try await Task.sleep(for: .microseconds(200))
            }
        }
    }

    private final class Reader {
        var answer: (ok: Bool, items: [JSONObject]) = (true, [])
        var asked = 0
    }

    private let reader = Reader()
    private let moment = Moment()

    private static func row(_ type: String, _ iso: String, _ actor: String = "did:plc:mira") -> JSONObject {
        ["type": .string(type), "actor_did": .string(actor), "actor_handle": "mira.test", "indexed_at": .string(iso)]
    }

    private func rig(dark: Bool = false) async throws -> (SocialWorld, NotificationStore, NotificationsPageModel) {
        let social = try await SocialWorld(dark: dark)
        await social.world.signIn()
        let store = NotificationStore(kv: social.world.device.kv, connectivity: social.world.network) { [reader] _ in
            reader.asked += 1
            return reader.answer
        }
        social.world.device.kv.setString(String(Int(Self.old)), forKey: Self.key)
        store.initialize(did: StoreVectors.me)
        return (social, store, NotificationsPageModel(social.cx, store, wait: moment.wait))
    }

    @Test func whatIsNewStaysNewWhileItIsOpen() async throws {
        reader.answer = (true, [Self.row("follow", "2026-10-18T19:00:00.000Z"), Self.row("like", "2026-10-17T21:00:00.000Z"),
                                Self.row("like", "2026-10-10T21:00:00.000Z")])
        let (social, store, page) = try await rig()
        #expect(page.body == .loading)
        page.start()
        await social.until { page.body == .days && !moment.asked.isEmpty }
        #expect(moment.asked == [.milliseconds(800)] && store.unread == 2)
        let days = page.days(now: social.world.clock.now())
        #expect(days.map(\.label) == ["Today", "Yesterday", "Saturday 10 October"] && days.map(\.rows.count) == [1, 1, 1])
        moment.pass()
        await social.until { store.unread == 0 }
        #expect(days.flatMap(\.rows).map { page.isNew($0.n) } == [true, true, false])
        page.stop()
        // Opened again, they are read.
        page.start()
        #expect(days.flatMap(\.rows).map { page.isNew($0.n) } == [false, false, false])
        page.stop()
    }

    @Test func leftWithinTheMomentItIsUnread() async throws {
        reader.answer = (true, [Self.row("follow", "2026-10-18T19:00:00.000Z")])
        let (social, store, page) = try await rig()
        page.start()
        await social.until { !moment.asked.isEmpty }
        page.stop()
        moment.pass()
        await social.settle()
        #expect(store.unread == 1 && store.lastSeen == Self.old)
    }

    @Test func nothingFailedAndOffline() async throws {
        let (social, _, page) = try await rig()
        page.start()
        await social.until { page.body == .nothing }

        // A read that fails says so; the next one keeps that up while it is out.
        reader.answer = (false, [])
        page.retry()
        await social.until { page.body == .failed }
        await social.set(online: false)
        #expect(page.body == .offline)
        // Back online after a failure it reads by itself.
        reader.answer = (true, [Self.row("like", "2026-10-18T19:00:00.000Z")])
        let asked = reader.asked
        await social.set(online: true)
        await social.until { page.body == .days }
        #expect(reader.asked == asked + 1 && !page.isStale)

        // Rows from earlier stay under the line that says so.
        reader.answer = (false, [])
        page.retry()
        await social.until { page.isStale }
        #expect(page.body == .days)
        page.stop()
    }

    @Test func offlineFromTheStart() async throws {
        let (social, _, page) = try await rig()
        await social.set(online: false)
        reader.answer = (false, [])
        page.start()
        await social.settle()
        #expect(page.body == .offline)
        page.stop()
    }

    @Test func noAppView() async throws {
        let (_, _, page) = try await rig(dark: true)
        #expect(page.body == .comingOnline)
    }

    /// The groups' rows come from the app, so they show while the AppView is
    /// dark, and nobody asks Bluesky who a group is.
    @Test func aGroupsRowsNeedNoAppView() async throws {
        reader.answer = (true, [["type": "group_invite", "actor_did": "did:plc:crew", "group_name": "Thursday crew",
                                 "created_at": "2026-10-18T19:00:00.000Z"], Self.row("follow", "2026-10-18T18:00:00.000Z")])
        let (social, _, page) = try await rig(dark: true)
        social.net.answer("app.bsky.actor.getProfiles") { _ in ["profiles": []] }
        page.start()
        await social.until { page.body == .days && !social.net.asked("app.bsky.actor.getProfiles").isEmpty }
        let asked = social.net.asked("app.bsky.actor.getProfiles")
        #expect(asked.contains { $0.contains("did:plc:mira") } && !asked.contains { $0.contains("did:plc:crew") })
        page.stop()
    }

    /// The people behind them, by their profiles once those are read.
    @Test func whoDidIt() async throws {
        let mira: JSONValue = ["did": "did:plc:mira", "handle": "mira.test", "displayName": "Mira Okafor"]
        let row = Self.row("follow", "2026-10-18T19:00:00.000Z")
        reader.answer = (true, [row, ["type": "like", "indexed_at": "2026-10-18T18:00:00.000Z"]])
        let (social, _, page) = try await rig()
        social.net.answer("app.bsky.actor.getProfiles") { _ in ["profiles": [mira]] }
        page.start()
        await social.until { page.actor(NotificationRow(json: row)).displayName == "Mira Okafor" }
        #expect(page.actor(NotificationRow(json: ["type": "like"])).displayName.isEmpty)
        page.stop()
    }
}
