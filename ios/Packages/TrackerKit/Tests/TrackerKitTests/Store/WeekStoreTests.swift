// The last week over a store (docs/ios/port/22-foundation-models.md §11.3): when
// it is known, and what is kept of what was written of it.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct WeekStoreTests {
    private static let words = WeekReflection(notes: ["You drank 6 glasses on Tuesday."], question: "What would help?")

    /// A Tuesday: last week ran from the 5th to the 11th.
    private func world(on old: StoreWorld? = nil) -> StoreWorld {
        StoreWorld(on: old?.device, services: old?.services, now: "2026-10-13T10:00:00.000Z", launch: old == nil ? 0 : 1)
    }

    private func water(in world: StoreWorld) {
        let substrate = TrackerCollection.number, entry = TrackerCollection.entry
        world.host.put(["$type": .string(substrate.nsid), "name": "Water", "inputMethod": "counter", "unit": "glasses",
                        "createdAt": "2026-10-01T08:00:00.000Z"], did: StoreWorld.me, collection: substrate.nsid, rkey: "water")
        world.host.put(["$type": .string(entry.nsid), "tracker": .string("at://\(StoreWorld.me)/\(substrate.nsid)/water"), "trackerKind": "number",
                        "date": "2026-10-06", "value": 6, "createdAt": "2026-10-06T08:00:00.000Z"],
                       did: StoreWorld.me, collection: entry.nsid, rkey: "one")
    }

    @Test func knownOnceALoadIsBack() async {
        let world = world()
        water(in: world)
        #expect(world.store.lastWeek() == nil)
        world.store.initialize(did: StoreWorld.me, handle: nil)
        #expect(world.store.lastWeek() == nil)
        await world.settle()
        #expect(world.store.lastWeek()?.facts.map(\.line) == ["Water: 1 day, 6 glasses"])
    }

    @Test func keptUntilTheWeekChangesOrTheAccountGoes() async throws {
        let world = world(), store = world.store
        water(in: world)
        await world.signIn()
        let week = try #require(store.lastWeek())
        #expect(store.keptReflection(of: week) == nil)
        store.keep(Self.words, of: week)
        store.persistNow()
        // The next launch.
        let next = self.world(on: world)
        await next.signIn()
        #expect(next.store.keptReflection(of: week) == Self.words)
        let tracker = try #require(next.store.trackers.first)
        #expect(next.store.logNumber(tracker, value: 2, date: "2026-10-07").ok)
        let more = try #require(next.store.lastWeek())
        #expect(more != week && next.store.keptReflection(of: more) == nil)
        // Another account's place, and signing out.
        next.store.reset()
        #expect(next.snapshots.week(did: StoreWorld.me) != nil && next.store.keptReflection(of: week) == nil)
        next.store.forgetAccountOnDevice(StoreWorld.me)
        #expect(next.snapshots.week(did: StoreWorld.me) == nil)
        next.snapshots.keepWeek(nil, did: StoreWorld.me)
    }
}
