// Let it go on Home, and its Undo (docs/ios/port/11-screens-home-checkin.md
// §3.4; `useHomeModel.js#letGo`).

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct LetGoTests {
    let kv = MemoryKeyValueStore()

    private func make() throws -> CheckinDeviceStore {
        let zone = try #require(TimeZone(identifier: "Europe/London"))
        let clock = FixedStoreClock(now: Date(timeIntervalSince1970: 1_792_351_200), timeZone: zone, locale: Locale(identifier: "en_US"))
        let store = CheckinDeviceStore(kv: kv, clock: clock, timers: ManualStoreTimers())
        store.bind(did: "did:plc:me")
        return store
    }

    private func card(_ reason: CatchUpReason, _ uris: [String]) -> CatchUpCardModel {
        CatchUpCardModel(key: "evening|2026-10-17|0", checkinId: "evening", name: "Evening check-in", date: "2026-10-17", n: 0,
                         rkey: "evening-2026-10-17-0", reason: reason, title: "", text: "", color: .grey, uris: uris, names: uris)
    }

    @Test func anUnfinishedOneIsRemembered() throws {
        let store = try make()
        let undo = store.letGo(card(.unfinished, ["a"]))
        #expect(store.letGoSet == ["evening|2026-10-17|0"])
        undo()
        #expect(store.letGoSet.isEmpty)
    }

    /// Later's list empties, and comes back in its order.
    @Test func laterLeavesItsList() throws {
        let store = try make()
        for uri in ["a", "b"] { store.setLater("evening", date: "2026-10-17", trackerUri: uri, on: true) }
        let undo = store.letGo(card(.later, ["a", "b"]))
        #expect(store.later(for: "evening", date: "2026-10-17").isEmpty && store.letGoSet.isEmpty)
        undo()
        #expect(store.later(for: "evening", date: "2026-10-17") == ["a", "b"])
    }

    /// One put off that the card doesn't name (archived since) stays put off.
    @Test func anotherPutOffStays() throws {
        let store = try make()
        for uri in ["a", "gone", "b"] { store.setLater("evening", date: "2026-10-17", trackerUri: uri, on: true) }
        let undo = store.letGo(card(.later, ["a", "b"]))
        #expect(store.later(for: "evening", date: "2026-10-17") == ["gone"])
        undo()
        #expect(Set(store.later(for: "evening", date: "2026-10-17")) == ["a", "gone", "b"])
    }
}
