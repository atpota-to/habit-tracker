// When the account is read, how often, and when what was read is applied
// (docs/ios/port/02-store.md §2.10; C-325; `scripts/check-sync.mjs`, the cases
// on a launch's one read and on a session that ended): a launch reads the
// account once whenever it hears which spaces there are, the app coming back
// to the front doesn't begin a read beside one that is out, and nothing read
// straight from the host is applied once its session is over.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

@MainActor @Suite struct ResyncTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }

    private func put(_ collection: TrackerCollection, _ rkey: String, _ value: JSONObject = ["name": "Run"], space: String? = nil) {
        world.host.put(value, did: V.me, collection: collection.nsid, rkey: rkey, space: space)
    }

    /// How often the account has been read: once for each read of its entries.
    private var reads: Int { world.services.calls.filter { $0.reads(.entry) && $0.space == nil }.count }

    private func holdEntries() -> FakeStoreServices.Gate { world.services.hold { $0.reads(.entry) && $0.space == nil } }

    // MARK: The spaces

    /// Learnt while the reads are out: the merge, which comes after them,
    /// reads the spaces too.
    @Test func spacesHeardOfWhileTheLaunchReads() async {
        put(.number, "run")
        put(.number, "pulse", space: V.personal)
        let entries = holdEntries()
        await world.signIn()
        await world.settle { entries.isWaiting }
        world.openSpaces()
        await world.settle()
        entries.open()
        await world.settle { store.status == .ready }
        await world.settle()
        #expect(Set(store.trackers.map(\.rkey)) == ["run", "pulse"])
        #expect(reads == 1)
    }

    /// Known from the last launch, or there are none: one read too.
    @Test(arguments: [true, false]) func spacesKnownFromTheStart(have: Bool) async {
        put(.number, "run")
        put(.number, "pulse", space: V.personal)
        store.initialize(did: V.me, handle: "me.test")
        if have { world.openSpaces() }
        await world.settle { store.status == .ready }
        #expect(store.trackers.count == (have ? 2 : 1) && reads == 1)
        // The probe's answer says the same again.
        world.spaces.update {
            $0.status = have ? .ready : .unsupported
            $0.supported = have
        }
        await world.settle()
        #expect(reads == 1)
    }

    /// Joined while the spaces themselves were being read: what landed is
    /// without it, so the same resync reads once more.
    @Test func aGroupJoinedAsTheSpacesAreRead() async {
        put(.number, "pulse", space: V.personal)
        put(.number, "miles", space: V.group)
        world.allowSpaces()
        let bundle = world.services.hold { $0.space == V.personal }
        await world.signIn()
        await world.settle { bundle.isWaiting }
        world.openSpaces()
        await world.settle()
        #expect(reads == 1)
        bundle.open()
        await world.settle { store.trackers.count == 2 }
        #expect(reads == 2)
    }

    /// The load that was to bring them failed: the news of the spaces is a
    /// second try, as it was when it began a load of its own.
    @Test func theLoadFailsAsTheSpacesAreHeardOf() async {
        put(.number, "pulse", space: V.personal)
        let entries = holdEntries()
        await world.signIn()
        await world.settle { entries.isWaiting }
        world.allowSpaces()
        entries.open(StoreWorld.error(503))
        await world.settle { store.status == .ready }
        #expect(store.trackers.map(\.rkey) == ["pulse"] && reads == 2)
    }

    /// The requests of a phone that slept may never end: after two minutes
    /// the resync they belong to holds nothing up.
    @Test func aReadLeftHanging() async {
        put(.number, "pulse", space: V.personal)
        let entries = holdEntries()
        await world.signIn()
        await world.settle { entries.isWaiting }
        world.timers.advance(by: .seconds(121))
        world.allowSpaces()
        await world.settle { store.status == .ready }
        #expect(store.trackers.map(\.rkey) == ["pulse"] && reads == 2)
        // Nor does its answer, when it comes, take anything back.
        put(.number, "later")
        await store.refresh()
        #expect(store.trackers.count == 2)
        entries.open()
        await world.settle()
        #expect(store.trackers.count == 2)
    }

    // MARK: Back to the front

    @Test func theAppComesBackWhileAReadIsOut() async {
        put(.number, "run")
        let entries = holdEntries()
        await world.signIn()
        await world.settle { entries.isWaiting }
        world.timers.advance(by: .seconds(31))
        store.foregroundResync()
        await world.settle()
        #expect(reads == 1, "that one's answer is as new")
        entries.open()
        await world.settle { store.status == .ready }
        await world.settle()
        #expect(reads == 1)
        // It is over: the next one is its own.
        world.timers.advance(by: .seconds(31))
        store.foregroundResync()
        await world.settle { reads == 2 }
    }

    /// The one it stood aside for brought nothing: another begins. Without one
    /// a page could say for as long as the app is open that it didn't load.
    @Test func theOneThatWasOutBroughtNothing() async {
        put(.number, "run")
        let entries = holdEntries()
        await world.signIn()
        await world.settle { entries.isWaiting }
        world.timers.advance(by: .seconds(31))
        store.foregroundResync()
        entries.open(StoreWorld.error(503))
        await world.settle { store.status == .ready }
        #expect(reads == 2 && store.trackers.map(\.rkey) == ["run"])
        // Nobody came back meanwhile: one that fails is left at that.
        let again = holdEntries()
        Task { await store.refresh() }
        await world.settle { again.isWaiting }
        again.open(StoreWorld.error(503))
        await world.settle()
        #expect(reads == 3)
    }

    @Test func theOneThatWasOutIsTakenForLost() async {
        put(.number, "run")
        let entries = holdEntries()
        await world.signIn()
        await world.settle { entries.isWaiting }
        world.timers.advance(by: .seconds(121))
        store.foregroundResync()
        await world.settle { store.status == .ready }
        #expect(reads == 2)
        entries.open()
        await world.settle()
        #expect(reads == 2 && store.trackers.map(\.rkey) == ["run"])
    }

    // MARK: A session that ended

    /// What the session says when it is asked, and how often it was.
    private final class Session: Sendable {
        private let state = Mutex((stands: true, asked: 0, gate: FakeStoreServices.Gate?.none))
        var asked: Int { state.withLock { $0.asked } }
        func say(_ stands: Bool) { state.withLock { $0.stands = stands } }
        func hold() -> FakeStoreServices.Gate {
            let gate = FakeStoreServices.Gate()
            state.withLock { $0.gate = gate }
            return gate
        }
        func stands() async -> Bool {
            let (stands, gate) = state.withLock { state in
                state.asked += 1
                defer { state.gate = nil }
                return (state.stands, state.gate)
            }
            try? await gate?.wait()
            return stands
        }
    }

    private func signedIn() async -> Session {
        let session = Session()
        world.services.sayStands { await session.stands() }
        put(.number, "run")
        put(.entry, "e1", ["tracker": .string(V.uri("number", "run")), "trackerKind": "number", "value": 1, "date": "2026-10-18"])
        await world.signIn()
        await world.settle { store.status == .ready }
        return session
    }

    @Test func theSessionIsAskedOnceALoadButTheLaunchs() async {
        let session = await signedIn()
        #expect(session.asked == 0, "the launch has just asked")
        await store.refresh()
        #expect(session.asked == 1)
        await store.refresh()
        #expect(session.asked == 2 && reads == 3)
    }

    /// An account emptied elsewhere answers its public reads like any other,
    /// with nothing in it. Nothing of that is applied, and the page, which
    /// was whole, doesn't say it failed.
    @Test func nothingIsAppliedOnceTheSessionIsRefused() async throws {
        let session = await signedIn(), loaded = store.loadedAt
        try await world.host.deleteRecord(did: V.me, collection: TrackerCollection.number.nsid, rkey: "run")
        try await world.host.deleteRecord(did: V.me, collection: TrackerCollection.entry.nsid, rkey: "e1")
        world.clock.advance(seconds: 60)
        session.say(false)
        await store.refresh()
        #expect(store.trackers.map(\.rkey) == ["run"] && store.entries(for: V.uri("number", "run")).count == 1)
        #expect(store.status == .ready && store.loadedAt == loaded)
        session.say(true)
        await store.refresh()
        #expect(store.trackers.isEmpty)
    }

    /// Nothing painted: it is a load that failed, never an account with
    /// nothing in it, which would open first run.
    @Test func refusedWithNothingPainted() async {
        let session = Session()
        world.services.sayStands { await session.stands() }
        put(.preferences, "self", ["theme": "dark"])
        world.services.fail { $0.reads(.entry) ? StoreWorld.error(503) : nil }
        await world.signIn()
        #expect(store.status == .error && store.loadedAt == nil)
        store.preferences = nil
        world.services.answer()
        session.say(false)
        await store.refresh()
        #expect(store.status == .error && store.loadedAt == nil && store.preferences == nil && session.asked == 1)
        session.say(true)
        await store.refresh()
        #expect(store.status == .ready && store.preferences?.value["theme"] == "dark")
    }

    /// What it says is waited for, and what is logged meanwhile stays.
    @Test func whatIsLoggedWhileTheSessionIsAskedAbout() async {
        let session = await signedIn(), run = store.trackers[0]
        put(.number, "swim")
        let gate = session.hold()
        let load = Task { await store.load() }
        await world.settle { gate.isWaiting }
        await world.settle()
        #expect(store.trackers.count == 1)
        world.log(run, 3, on: "2026-10-17")
        gate.open()
        await load.value
        #expect(store.trackers.count == 2 && store.entries(for: run.uri).count == 2)
    }

    /// An older load whose answer about the session comes late never lands on
    /// a newer one.
    @Test func anOlderLoadWaitsLonger() async {
        let session = await signedIn(), gate = session.hold()
        let older = Task { await store.load() }
        await world.settle { gate.isWaiting }
        put(.number, "swim")
        await store.load()
        #expect(store.trackers.count == 2)
        gate.open()
        await older.value
        #expect(store.trackers.count == 2)
    }

    @Test func signedOutWhileTheSessionIsAskedAbout() async {
        let session = await signedIn(), gate = session.hold()
        let load = Task { await store.load() }
        await world.settle { gate.isWaiting }
        store.reset(forgetSnapshot: true)
        gate.open()
        await load.value
        await world.settle()
        #expect(store.did == nil && store.trackers.isEmpty && store.status == .idle && !world.hasSnapshot(V.me))
    }
}
