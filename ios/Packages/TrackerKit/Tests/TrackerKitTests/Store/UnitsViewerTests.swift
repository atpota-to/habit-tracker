// Who the figures are drawn for, and the setting behind it (docs/ios/port/
// 02-store.md §2.27, §5.34; `src/state/trackerStore.js#syncUnitsViewer`,
// `#setUnits`, `#savePreferences`).

import Foundation
import Observation
import Synchronization
import Testing
@testable import TrackerKit

@MainActor @Suite struct UnitsViewerTests {
    typealias V = StoreVectors

    struct Row: Sendable, CustomTestStringConvertible {
        var locale: String
        var preference: String?
        /// Signed out; signed in; after the load.
        var device: UnitSystem, loaded: UnitSystem
        var testDescription: String { "\(locale), \(preference ?? "no preferences")" }
    }

    @Test(arguments: [Row(locale: "en_GB", preference: nil, device: .metric, loaded: .metric),
                      Row(locale: "en_US", preference: nil, device: .imperial, loaded: .imperial),
                      Row(locale: "en_GB", preference: "imperial", device: .metric, loaded: .imperial)])
    func aSession(_ row: Row) async throws {
        let world = StoreWorld(locale: row.locale)
        let store = world.store, preferences = TrackerCollection.preferences.nsid
        if let units = row.preference {
            world.host.put(["$type": .string(preferences), "units": .string(units)], did: V.me, collection: preferences, rkey: "self")
        }
        #expect(store.unitsViewer == UnitsViewer(system: row.device, did: nil, locale: world.clock.locale))
        store.initialize(did: V.me, handle: nil)
        #expect(store.unitsViewer == UnitsViewer(system: row.device, did: V.me, locale: world.clock.locale))
        await world.settle()
        #expect(store.unitsViewer == UnitsViewer(system: row.loaded, did: V.me, locale: world.clock.locale) && world.queued.isEmpty)

        #expect(UnitSystem(rawValue: "bogus") == nil)
        await store.setUnits(.imperial)
        let op = try #require(world.queued.first)
        #expect(world.queued.count == 1 && op.collection == preferences && op.rkey == "self" && op.type == .put && op.space == nil)
        #expect(Set((op.record ?? [:]).keys) == ["units", "$type", "createdAt", "updatedAt"])
        #expect(op.record?["units"] == "imperial" && op.record?["$type"] == .string(preferences))
        #expect(op.record?["createdAt"] == "2026-10-18T19:20:00.000Z" && op.record?["updatedAt"] == op.record?["createdAt"])
        #expect(store.unitsViewer.system == .imperial)
        await store.setUnits(.metric)
        #expect(store.unitsViewer.system == .metric && world.queued.count == 1 && world.queued[0].record?["units"] == "metric")

        store.reset()
        #expect(store.unitsViewer == UnitsViewer(system: row.device, did: nil, locale: world.clock.locale))
    }

    /// The device's region changed while the app ran: read again, and every
    /// view reading it is told.
    @Test func theRegionChanges() async {
        let world = StoreWorld(locale: "en_US")
        let store = world.store
        await world.signIn()
        #expect(store.unitsViewer == UnitsViewer(system: .imperial, did: V.me))
        let told = Mutex(false)
        withObservationTracking { _ = store.unitsViewer } onChange: { told.withLock { $0 = true } }
        world.clock.setLocale("en_GB")
        store.localeChanged()
        #expect(told.withLock { $0 } && store.unitsViewer.system == .metric)
    }

    /// The clock the views are given changes when its locale or its zone does.
    @Test func whatTheViewsAreGiven() async {
        let world = StoreWorld(locale: "en_US"), store = world.store
        #expect(store.locale == world.clock.locale && store.timeZone == world.clock.cal.timeZone)
        let told = Mutex(0)
        withObservationTracking { _ = store.locale } onChange: { told.withLock { $0 += 1 } }
        withObservationTracking { _ = store.timeZone } onChange: { told.withLock { $0 += 1 } }
        withObservationTracking { _ = store.viewsClock } onChange: { told.withLock { $0 += 1 } }
        world.clock.setLocale("de_DE")
        world.clock.setTimeZone("Asia/Tokyo")
        store.localeChanged()
        #expect(told.withLock { $0 } == 3 && store.locale.identifier == "de_DE" && store.timeZone.identifier == "Asia/Tokyo")
    }

    // MARK: The preferences

    /// Merged over what the account has, which stays as it was made.
    @Test func merged() async {
        let world = StoreWorld()
        let preferences = TrackerCollection.preferences.nsid
        world.host.put(["$type": .string(preferences), "theme": "dark", "createdAt": "2026-10-01T08:00:00.000Z"],
                       did: V.me, collection: preferences, rkey: "self")
        await world.signIn()
        let cid = world.store.preferences?.cid
        await world.store.savePreferences(["haptics": .set(false), "theme": .remove])
        #expect(world.store.preferences?.value == ["$type": .string(preferences), "haptics": false,
                                                   "createdAt": "2026-10-01T08:00:00.000Z", "updatedAt": "2026-10-18T19:20:00.000Z"])
        #expect(cid != nil && world.store.preferences?.cid == cid)
    }

    /// Never read, and there is no reading them now: nothing is written over
    /// them.
    @Test func neverRead() async {
        let world = StoreWorld()
        world.services.fail { $0.reads(.preferences) ? StoreWorld.error(502) : nil }
        await world.signIn()
        #expect(!world.store.isKnown(.preferences))
        await world.store.setUnits(.imperial)
        #expect(world.queued.isEmpty && world.store.preferences == nil)
        #expect(world.messages == ["Your settings haven’t loaded yet. Try again in a moment."])
        #expect(world.toasts.toasts[0].kind == .info)
        world.timers.advance(ms: 4000)
        #expect(world.messages.isEmpty)

        // Read by the write itself, once for two at a time.
        world.services.answer()
        world.host.put(["theme": "dark"], did: V.me, collection: TrackerCollection.preferences.nsid, rkey: "self")
        world.services.forgetCalls()
        async let one: Void = world.store.setUnits(.imperial)
        async let two: Void = world.store.savePreferences(["haptics": .set(false)])
        _ = await (one, two)
        #expect(world.services.calls.filter { $0.reads(.preferences) }.count == 1)
        let value = world.store.preferences?.value
        #expect(value?["theme"] == "dark" && value?["units"] == "imperial" && value?["haptics"] == false && world.queued.count == 1)
    }

    /// A write of it from an earlier launch is what the host will have, so it
    /// is what the next one goes over.
    @Test func aWriteStillQueued() async throws {
        let world = StoreWorld()
        try world.outbox.add(V.op("old", "preferences", "self", ["theme": "light", "units": "imperial"]))
        world.host.put(["theme": "dark"], did: V.me, collection: TrackerCollection.preferences.nsid, rkey: "self")
        world.services.fail { $0.writes || $0.reads(.entry) ? StoreWorld.error(503) : nil }
        await world.signIn()
        world.store.known = []
        world.store.preferences = nil
        #expect(await world.store.confirmSingleton(.preferences))
        #expect(world.store.preferences?.value == ["theme": "light", "units": "imperial"] && world.store.preferences?.cid == nil)

        try world.outbox.add(V.delete("gone", "preferences", "self"))
        world.store.known = []
        world.store.preferences = nil
        #expect(await world.store.confirmSingleton(.preferences))
        #expect(world.store.preferences == nil && world.store.known == [.preferences])
    }

    /// Another account is bound before the answer comes.
    @Test func signedOutMeanwhile() async {
        let world = StoreWorld()
        world.services.fail { $0.reads(.preferences) ? StoreWorld.error(502) : nil }
        await world.signIn()
        world.services.answer()
        let gate = world.services.hold { $0.reads(.preferences) }
        let write = Task { await world.store.setUnits(.imperial) }
        await world.settle()
        #expect(gate.isWaiting)
        world.store.reset()
        gate.open()
        await write.value
        #expect(world.store.preferences == nil && world.store.known.isEmpty && world.outbox.ops(for: V.me).isEmpty)
        #expect(world.messages.isEmpty)
    }
}
