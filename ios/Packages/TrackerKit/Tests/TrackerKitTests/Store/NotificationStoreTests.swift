// NotificationStore (docs/ios/port/02-store.md §1.17, §2.24, §3.8, vectors
// §5.22 "Notifications"; 13 §4.2; `src/state/notificationStore.js`). The
// times marked Node are `new Date(…).getTime()` in Node 22.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct NotificationStoreTests {
    final class Connection: ConnectivityProvider {
        var isOnline = true
    }

    /// A reader whose answers a test sets, or holds back.
    final class Reader {
        var answer: (ok: Bool, items: [JSONObject]) = (true, [])
        var asked: [String] = []
        /// The reads that wait for `answerNext`.
        var waiting: [CheckedContinuation<(ok: Bool, items: [JSONObject]), Never>] = []
        var holds = false

        func load(_ did: String) async -> (ok: Bool, items: [JSONObject]) {
            asked.append(did)
            guard holds else { return answer }
            return await withCheckedContinuation { waiting.append($0) }
        }
    }

    static let key = "tracker-notif-seen-did:plc:me"

    static func row(_ ms: Int) -> JSONObject { ["indexed_at": .int(ms), "type": "like"] }

    let connection = Connection()
    let reader = Reader()
    let kv = MemoryKeyValueStore()

    private func make() -> NotificationStore {
        NotificationStore(kv: kv, connectivity: connection) { [reader] in await reader.load($0) }
    }

    /// Lets the main actor's other tasks run until `done`.
    private func settle(_ done: () -> Bool) async {
        for _ in 0 ..< 10_000 where !done() { await Task.yield() }
        #expect(done())
    }

    // MARK: Times

    @Test func times() {
        let rows: [(JSONObject, Double)] = [
            (["indexed_at": "2026-10-18T19:20:00.123456+00:00"], 1_792_351_200_123),   // Node
            (["indexed_at": "2026-10-18T19:20:00+00:00", "created_at": "2026-10-17T00:00:00Z"], 1_792_351_200_000),
            (["created_at": "2026-10-18T19:20:00.000Z"], 1_792_351_200_000),
            (["indexed_at": .null, "created_at": "2026-10-18T19:20:00.000Z"], 1_792_351_200_000),
            (["indexed_at": "", "created_at": "2026-10-18T19:20:00.000Z"], 1_792_351_200_000),
            (["indexed_at": .int(200)], 200),
            ([:], 0),
        ]
        for (n, want) in rows { #expect(NotificationStore.ts(of: n) == want, "\(n)") }
        #expect(NotificationStore.ts(of: ["indexed_at": "soon"]).isNaN)
    }

    @Test func unread() {
        let items = [Self.row(100), Self.row(200), Self.row(300)]
        #expect(NotificationStore.unreadCount(items, lastSeen: 200) == 1)
        #expect(NotificationStore.unreadCount(items, lastSeen: 0) == 3)
        #expect(NotificationStore.unreadCount([], lastSeen: 0) == 0)
        #expect(NotificationStore.unreadCount([["indexed_at": "soon"]], lastSeen: 0) == 0)
    }

    // MARK: Reading

    @Test func readsAndMarks() async {
        kv.setString("150", forKey: Self.key)
        reader.answer = (true, [Self.row(300), Self.row(100), ["indexed_at": "soon"], Self.row(200)])
        let store = make()
        store.markAllRead()
        await store.refresh()
        #expect(reader.asked.isEmpty && store.items.isEmpty && kv.string(forKey: Self.key) == "150", "no account yet")

        store.initialize(did: "did:plc:me")
        #expect(store.lastSeen == 150 && store.loading)
        await settle { !store.loading }
        #expect(reader.asked == ["did:plc:me"] && store.items.count == 4 && !store.failed)
        #expect(NotificationStore.unreadCount(store.items, lastSeen: store.lastSeen) == 2)

        store.markAllRead()
        #expect(store.lastSeen == 300 && kv.string(forKey: Self.key) == "300")
        #expect(NotificationStore.unreadCount(store.items, lastSeen: store.lastSeen) == 0)

        store.initialize(did: "did:plc:me")
        store.initialize(did: "")
        await store.refresh()
        #expect(reader.asked == ["did:plc:me", "did:plc:me"], "the same account, or none, starts nothing")
    }

    /// Nothing newer: the read time never goes back.
    @Test func neverBack() async {
        kv.setString("500", forKey: Self.key)
        reader.answer = (true, [Self.row(300)])
        let store = make()
        store.initialize(did: "did:plc:me")
        await settle { !store.loading }
        store.markAllRead()
        #expect(store.lastSeen == 500 && kv.string(forKey: Self.key) == "500")
    }

    /// What the web may have kept there reads back as its `Number(x) || 0`.
    @Test func storedTimes() async {
        for (stored, want) in [("NaN", 0.0), ("", 0), ("soon", 0), ("1792351200123", 1_792_351_200_123)] {
            kv.setString(stored, forKey: Self.key)
            let store = make()
            store.initialize(did: "did:plc:me")
            #expect(store.lastSeen == want, "\(stored)")
            await settle { !store.loading }
        }
    }

    @Test func offlineAndFailedKeepTheRows() async {
        reader.answer = (true, [Self.row(300)])
        let store = make()
        store.initialize(did: "did:plc:me")
        await settle { !store.loading }

        connection.isOnline = false
        await store.refresh()
        #expect(store.items == [Self.row(300)] && store.failed && !store.loading)
        #expect(reader.asked.count == 1, "offline it doesn't try")

        connection.isOnline = true
        reader.answer = (false, [])
        await store.refresh()
        #expect(store.items == [Self.row(300)] && store.failed && !store.loading)

        reader.answer = (true, [])
        await store.refresh()
        #expect(store.items.isEmpty && !store.failed)
    }

    @Test func offlineAtTheStart() async {
        connection.isOnline = false
        let store = make()
        store.initialize(did: "did:plc:me")
        #expect(store.failed && !store.loading && reader.asked.isEmpty)
    }

    // MARK: Accounts (P9.1)

    @Test func anotherAccount() async throws {
        reader.answer = (true, [Self.row(300)])
        let store = make()
        store.initialize(did: "did:plc:me")
        await settle { !store.loading }
        store.markAllRead()

        // A read for the account left lands after the change: dropped.
        reader.holds = true
        let old = Task { await store.refresh() }
        await settle { reader.waiting.count == 1 }
        store.initialize(did: "did:plc:b")
        #expect(store.items.isEmpty && store.lastSeen == 0 && store.loading && !store.failed)
        await settle { reader.waiting.count == 2 }
        reader.waiting[0].resume(returning: (true, [Self.row(999)]))
        await old.value
        #expect(store.items.isEmpty && store.loading)
        reader.waiting[1].resume(returning: (true, [Self.row(400)]))
        await settle { !store.loading }
        #expect(store.items == [Self.row(400)] && reader.asked.suffix(2) == ["did:plc:me", "did:plc:b"])
        #expect(kv.string(forKey: Self.key) == "300", "each account keeps its own time")
    }

    @Test func resetForgetsTheAccount() async {
        reader.answer = (true, [Self.row(300)])
        let store = make()
        store.initialize(did: "did:plc:me")
        await settle { !store.loading }
        store.markAllRead()

        reader.holds = true
        let old = Task { await store.refresh() }
        await settle { reader.waiting.count == 1 }
        store.reset()
        #expect(store.items.isEmpty && store.lastSeen == 0 && !store.loading && !store.failed)
        reader.waiting[0].resume(returning: (true, [Self.row(999)]))
        await old.value
        #expect(store.items.isEmpty && !store.loading)
        await store.refresh()
        store.markAllRead()
        #expect(reader.asked.count == 2 && kv.string(forKey: Self.key) == "300")

        reader.holds = false
        store.initialize(did: "did:plc:me")
        #expect(store.lastSeen == 300 && store.loading, "signed in again, it is the first time")
        await settle { !store.loading }
    }
}
