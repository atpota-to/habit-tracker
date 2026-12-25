// Sending the queue and reading the account back, over a host in memory
// (docs/ios/port/02-store.md §5.18, §5.24, §5.26; `src/state/
// trackerStore.js#_drainOutbox`, `#load`). The writes are the later items' own
// (`StoreWorld.create` and the rest stand in for them).

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct DrainLoadTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }
    var sync: SyncStatus { world.sync }

    private func put(_ collection: TrackerCollection, _ rkey: String, _ value: JSONObject) {
        world.host.put(value, did: V.me, collection: collection.nsid, rkey: rkey)
    }

    private func onHost(_ collection: TrackerCollection, _ rkey: String) -> JSONObject? {
        world.host.record(did: V.me, collection: collection.nsid, rkey: rkey)?.value
    }

    static let dropped = "A change couldn’t be saved and was reverted."
    static let leaked = "A change that would have made private space data public wasn’t saved."

    // MARK: §5.18

    /// Row 1: a write made offline goes once the device is back online, then
    /// the account is read.
    @Test func offlineThenOnline() async {
        put(.number, "run", ["name": "Run"])
        await world.signIn()
        let run = store.trackers[0]
        world.network.isOnline = false
        world.services.forgetCalls()
        world.log(run, 5)
        #expect(store.entries(for: run.uri).map { $0.value["value"] } == [5])
        #expect(world.queued.count == 1 && sync.pending == 1)
        await world.flush()
        #expect(world.services.calls.isEmpty && !sync.online && world.queued.count == 1)

        world.network.isOnline = true
        sync.set(online: true)
        store.connectivityChanged(online: true)
        await world.settle()
        let calls = world.services.calls
        #expect(calls.filter(\.writes).count == 1 && calls.first?.puts(.entry) == true)
        #expect(calls.first?.record?["value"] == 5 && world.queued.isEmpty)
        #expect(calls.contains { $0.reads(.entry) } && sync.online && sync.pending == 0)
    }

    /// Row 1, with nobody signed in.
    @Test func onlineSignedOut() async {
        sync.set(online: false)
        sync.set(online: true)
        store.connectivityChanged(online: true)
        await world.settle()
        #expect(sync.online && world.services.calls.isEmpty && store.status == .idle)
    }

    /// Row 2: a put the host turns down for good is dropped, said once, and
    /// the account read back.
    @Test func refusedForGood() async {
        await world.signIn()
        let read = store.loadedAt
        world.clock.advance(seconds: 60)
        world.services.fail { $0.writes ? StoreWorld.error(400) : nil }
        world.createFolder("body")
        store.folderPartsAt = Date()
        await world.flush()
        #expect(world.queued.isEmpty && world.messages == [Self.dropped] && world.toasts.toasts[0].kind == .error)
        #expect(store.loadedAt! > read! && store.folders.isEmpty)
        #expect(store.refused.isEmpty && store.folderPartsAt == nil)
    }

    @Test func aRefusedEntry() async {
        put(.number, "run", ["name": "Run"])
        await world.signIn()
        store.partsAt = Date()
        world.services.fail { $0.writes ? StoreWorld.error(400) : nil }
        world.log(store.trackers[0], 5)
        await world.flush()
        #expect(store.partsAt == nil && store.refused.isEmpty && store.entries(for: store.trackers[0].uri).isEmpty)
    }

    /// Row 2, a delete: dropped without a word, and nothing is read.
    @Test func aRefusedDelete() async {
        put(.number, "run", ["name": "Run"])
        await world.signIn()
        world.services.fail { $0.writes ? StoreWorld.error(400) : nil }
        world.services.forgetCalls()
        world.delete(store.trackers[0])
        await world.flush()
        #expect(world.queued.isEmpty && world.messages.isEmpty)
        #expect(world.services.calls.map(\.kind) == [.delete])
    }

    /// Rows 3 and 4: worth trying again, so it stays, and nothing after it is
    /// tried.
    @Test(arguments: [(503, nil), (401, "FRONTEND_SESSION_INVALID"), (nil, nil), (429, nil)] as [(Int?, String?)])
    func worthTryingAgain(_ status: Int?, _ code: String?) async {
        await world.signIn()
        world.services.fail { $0.writes ? StoreWorld.error(status, code: code) : nil }
        world.services.forgetCalls()
        world.create(.number, "run")
        world.create(.number, "swim")
        await world.flush()
        #expect(world.queued.count == 2 && world.services.writes.count == 1)
        #expect(!sync.syncing && sync.pending == 2 && world.messages.isEmpty)
        world.services.answer()
        await world.flush()
        #expect(world.queued.isEmpty && onHost(.number, "run") != nil && onHost(.number, "swim") != nil)
    }

    /// Row 5: a public record that names a space is never sent, however it
    /// came to be queued.
    @Test func whatWouldPublishASpace() async throws {
        await world.signIn()
        try world.outbox.add(V.op("x", "project", "p", ["name": "P", "milestones": [["trackerUri": .string("\(V.personal)/\(V.me)/\(V.ns).number/pulse")]]]))
        world.services.forgetCalls()
        await world.flush()
        #expect(world.services.writes.isEmpty && world.queued.isEmpty && world.messages == [Self.leaked])
        #expect(world.services.calls.contains { $0.reads(.entry) })
    }

    /// A private part bound anywhere but the personal space: a put is the same
    /// leak, a delete only goes.
    @Test(arguments: [OutboxOp.Kind.put, .delete])
    func aPartOutOfPlace(_ kind: OutboxOp.Kind) async throws {
        await world.signIn()
        let op = kind == .put ? V.op("x", "entryPart", "r", ["fields": []]) : V.delete("x", "entryPart", "r", space: V.group)
        try world.outbox.add(op)
        world.services.forgetCalls()
        await world.flush()
        #expect(world.services.writes.isEmpty && world.queued.isEmpty)
        #expect(world.messages == (kind == .put ? [Self.leaked] : []))
        #expect(world.services.calls.contains { $0.reads(.entry) })
    }

    /// Row 6: an edit over a write on its way stays queued, and is sent next.
    @Test func editedOnItsWay() async {
        await world.signIn()
        world.create(.number, "run", name: "Run")
        let gate = world.services.hold { $0.puts(.number) }
        async let first: Void = store.flush()
        await world.settle()
        #expect(gate.isWaiting && sync.syncing)
        world.create(.number, "run", name: "Run far")
        #expect(world.queued.count == 1)
        gate.open()
        await first
        await world.settle()
        #expect(world.queued.map { $0.record?["name"] } == ["Run far"] && onHost(.number, "run")?["name"] == "Run")
        world.timers.advance(ms: 200)
        await world.settle()
        #expect(world.queued.isEmpty && onHost(.number, "run")?["name"] == "Run far")
    }

    /// Row 7: two at once are one pass, and both wait for it.
    @Test func twoAtOnce() async {
        await world.signIn()
        world.create(.number, "run")
        let gate = world.services.hold { $0.puts(.number) }
        world.services.forgetCalls()
        var done = 0
        for _ in 0 ..< 2 {
            Task { await store.flush(); done += 1 }
        }
        await world.settle()
        #expect(done == 0 && world.services.writes.count == 1)
        gate.open()
        await world.settle()
        #expect(done == 2 && world.services.writes.count == 1 && world.queued.isEmpty)
    }

    /// Row 8: a load lays what is still queued over what the host says.
    @Test func whatIsQueuedStands() async {
        await world.signIn()
        world.createFolder("body")
        await store.load()
        #expect(store.folders.map(\.rkey) == ["body"] && onHost(.folder, "body") == nil)
        // Sent while the read of its collection was out: still there.
        let gate = world.services.hold { $0.reads(.folder) }
        async let load: Void = store.load()
        await world.settle()
        world.services.host.remove(did: V.me, collection: TrackerCollection.folder.nsid, rkey: "body")
        await world.flush()
        world.services.host.remove(did: V.me, collection: TrackerCollection.folder.nsid, rkey: "body")
        gate.open()
        await load
        #expect(world.queued.isEmpty && store.folders.map(\.rkey) == ["body"])
        await store.load()
        #expect(store.folders.isEmpty)
    }

    /// A load that finds what is already here leaves every list in the storage
    /// it was in, and one new entry changes its own tracker's alone.
    @Test func whatALoadFindsUnchanged() async throws {
        for name in ["run", "water"] {
            put(.number, name, ["name": .string(name)])
            for day in 10 ... 14 {
                put(.entry, "\(name)\(day)", ["tracker": .string(V.uri("number", name)), "date": .string("2026-10-\(day)"), "value": .int(day)])
            }
        }
        put(.folder, "body", ["name": "Body"])
        await world.signIn()
        func storage(_ list: [RepoRecord]?) -> UnsafePointer<RepoRecord>? { list?.withUnsafeBufferPointer(\.baseAddress) }
        let run = V.uri("number", "run"), water = V.uri("number", "water"), first = store.slices
        #expect(first.entriesByTracker[run]?.count == 5 && first.folders.count == 1)

        await store.load()
        #expect(store.slices == first)
        #expect(storage(store.trackers) == storage(first.trackers) && storage(store.folders) == storage(first.folders))
        for uri in [run, water] { #expect(storage(store.entriesByTracker[uri]) == storage(first.entriesByTracker[uri])) }

        put(.entry, "run15", ["tracker": .string(run), "date": "2026-10-15", "value": 15])
        await store.load()
        #expect(store.entriesByTracker[run]?.count == 6)
        #expect(storage(store.entriesByTracker[water]) == storage(first.entriesByTracker[water]))
        // Less of an account is less here too.
        world.host.remove(did: V.me, collection: TrackerCollection.number.nsid, rkey: "water")
        for day in 10 ... 14 { world.host.remove(did: V.me, collection: TrackerCollection.entry.nsid, rkey: "water\(day)") }
        await store.load()
        #expect(store.trackers.map(\.rkey) == ["run"] && Set(store.entriesByTracker.keys) == [run])
    }

    /// Row 9: a list that couldn't be read keeps what the store holds, and the
    /// load isn't whole.
    @Test func aPartialLoad() async {
        put(.folder, "body", ["name": "Body"])
        put(.number, "run", ["name": "Run"])
        put(.time, "reading", ["name": "Reading"])
        await world.signIn()
        let read = store.loadedAt
        #expect(read != nil && store.settledAt == read)
        world.clock.advance(seconds: 60)
        put(.folder, "mind", ["name": "Mind"])
        put(.number, "swim", ["name": "Swim"])
        put(.time, "piano", ["name": "Piano"])
        world.services.fail { $0.reads(.folder) || $0.reads(.number) ? StoreWorld.error(502) : nil }
        await store.load()
        #expect(store.loadedAt == read && store.settledAt == world.clock.now() && store.status == .ready)
        #expect(store.folders.map(\.rkey) == ["body"])
        #expect(Set(store.trackers.map(\.rkey)) == ["run", "reading", "piano"])
        world.services.answer()
        await store.load()
        #expect(store.loadedAt == world.clock.now() && store.folders.count == 2 && store.trackers.count == 4)
    }

    /// Row 9: without the entries there is no load.
    @Test func theEntriesFail() async {
        world.services.fail { $0.reads(.entry) ? StoreWorld.error(502, "Upstream failure") : nil }
        put(.number, "run", ["name": "Run"])
        await world.signIn()
        #expect(store.status == .error && store.error == "Upstream failure" && store.trackers.isEmpty)
        #expect(store.settledAt == world.clock.now() && store.loadedAt == nil)
        world.services.answer()
        await store.load()
        #expect(store.status == .ready && store.error == nil && store.trackers.count == 1)
        world.clock.advance(seconds: 60)
        put(.number, "swim", ["name": "Swim"])
        world.services.fail { $0.reads(.entry) ? StoreWorld.error(502, "Upstream failure") : nil }
        await store.load()
        #expect(store.status == .ready && store.error == nil && store.trackers.count == 1)
        #expect(store.settledAt == world.clock.now() && store.loadedAt! < store.settledAt!)
    }

    /// Row 10: a singleton that couldn't be read is not known, and the one
    /// held stays; one the host doesn't have is known to be absent.
    @Test func aSingletonThatFails() async {
        world.services.fail { $0.reads(.preferences) ? StoreWorld.error(500) : nil }
        await world.signIn()
        #expect(store.preferences == nil && !store.known.contains(.preferences) && store.loadedAt == nil)
        #expect(store.known == Set(SingletonSlice.allCases).subtracting([.preferences]))
        world.services.answer()
        put(.preferences, "self", ["theme": "dark"])
        await store.load()
        #expect(store.preferences?.value["theme"] == "dark" && store.known.contains(.preferences))
        world.services.fail { $0.reads(.preferences) ? StoreWorld.error(500) : nil }
        await store.load()
        #expect(store.preferences?.value["theme"] == "dark" && store.known.contains(.preferences))
        world.services.answer()
        world.host.remove(did: V.me, collection: TrackerCollection.preferences.nsid, rkey: "self")
        await store.load()
        #expect(store.preferences == nil && store.known.contains(.preferences))
    }

    /// Row 11: the first of two loads to begin lands last, and is dropped.
    @Test func superseded() async {
        await world.signIn()
        let slow = world.services.hold { $0.reads(.entry) }
        async let first: Void = store.load()
        await world.settle()
        #expect(slow.isWaiting)
        put(.number, "run", ["name": "Run"])
        await store.load()
        #expect(store.trackers.map(\.rkey) == ["run"])
        world.host.remove(did: V.me, collection: TrackerCollection.number.nsid, rkey: "run")
        slow.open()
        await first
        #expect(store.trackers.map(\.rkey) == ["run"])
    }

    /// Row 12: signed out while it ran, a load is dropped whole.
    @Test func resetMidLoad() async {
        put(.number, "run", ["name": "Run"])
        put(.preferences, "self", ["theme": "dark"])
        let slow = world.services.hold { $0.reads(.follow) }
        await world.signIn()
        #expect(slow.isWaiting && store.status == .loading)
        store.reset()
        #expect(store.status == .idle && store.preferences == nil)
        slow.open()
        await world.settle()
        #expect(store.status == .idle && store.trackers.isEmpty && store.known.isEmpty && store.settledAt == nil)
    }

    // MARK: Never a write lost

    /// A write an earlier launch queued, sent while this one's first load is
    /// out, was missed by its reads: it stands, and so does a clock started
    /// then.
    @Test func anEarlierLaunchsWrite() async {
        put(.number, "water", ["name": "Water", "inputMethod": "counter"])
        put(.time, "read", ["name": "Read"])
        await world.signInThenOffline()
        let water = store.trackers.first { $0.rkey == "water" }!, read = store.trackers.first { $0.rkey == "read" }!
        store.stepCounter(water, delta: 5)
        store.startClock(read)
        let clock = store.runningTimer
        store.persistNow()

        let next = StoreWorld(on: world.device, services: world.services, launch: 1)
        world.services.fail { $0.writes ? StoreWorld.error(503) : nil }
        let entries = world.services.hold { $0.reads(.entry) }, timer = world.services.hold { $0.reads(.timer) }
        await next.signIn()
        #expect(entries.isWaiting && timer.isWaiting && next.queued.count == 2)
        world.services.answer()
        await next.flush()
        #expect(next.queued.isEmpty && onHost(.timer, "self") != nil)
        // The reads answer with what the host held as they left.
        let day = next.store.entries(for: water.uri)[0]
        world.host.remove(did: V.me, collection: TrackerCollection.entry.nsid, rkey: day.rkey)
        world.host.remove(did: V.me, collection: TrackerCollection.timer.nsid, rkey: "self")
        entries.open()
        timer.open()
        await next.settle()
        #expect(next.store.loadedAt != nil && next.store.entries(for: water.uri) == [day] && next.store.runningTimer == clock)
        #expect(next.store.stepCounter(water).value == 6)
    }

    /// Signed out and in again while a write is on its way: nothing of the
    /// account is sent until that one is answered, or it could reach the host
    /// after the edit that replaced it.
    @Test func backWhileAWriteIsOnItsWay() async {
        put(.number, "run", ["name": "Run"])
        await world.signIn()
        let run = store.trackers[0], first = world.services.hold { $0.puts(.entry) }
        let rkey = world.log(run, 5).rkey
        Task { await store.flush() }
        await world.settle()
        for _ in 0 ..< 2 {
            store.reset()
            await world.signIn()
        }
        world.log(run, 6)
        world.timers.advance(ms: 200)
        await world.settle()
        #expect(first.isWaiting && world.services.writes.count == 1)
        first.open()
        await world.settle()
        #expect(world.services.writes.map { $0.record?["value"] } == [5, 6] && onHost(.entry, rkey)?["value"] == 6)
        #expect(world.queued.isEmpty && store.entries(for: run.uri).map { $0.value["value"] } == [6])
    }

    /// Another account doesn't wait for the one that left.
    @Test func anotherAccountMeanwhile() async {
        await world.signIn()
        let first = world.services.hold { $0.puts(.folder) }
        world.createFolder("body")
        Task { await store.flush() }
        await world.settle()
        await world.signIn("did:plc:other")
        world.createFolder("mind")
        await world.flush()
        #expect(first.isWaiting && world.services.writes.map(\.did) == [V.me, "did:plc:other"])
        first.open()
        await world.settle()
        #expect(world.queued.isEmpty && store.folders.map(\.rkey) == ["mind"])
    }

    // MARK: §5.24, `retrying`

    @Test func retrying() async {
        func facts() -> [String] {
            [store.status.rawValue, "\(store.retrying)", store.error ?? "-", store.loadedAt == nil ? "-" : "set",
             store.settledAt == nil ? "-" : "set"]
        }
        func failing(_ status: Int, _ message: String) {
            world.services.fail { $0.reads(.entry) ? StoreWorld.error(status, message) : nil }
        }
        #expect(facts() == ["idle", "false", "-", "-", "-"])
        let first = world.services.hold { $0.reads(.entry) }
        await world.signIn()
        #expect(facts() == ["loading", "false", "-", "-", "-"])
        first.open(StoreWorld.error(502, "Upstream failure"))
        await world.settle()
        #expect(facts() == ["error", "false", "Upstream failure", "-", "set"])

        let again = world.services.hold { $0.reads(.entry) }
        Task { await store.load() }
        await world.settle()
        #expect(facts() == ["error", "true", "Upstream failure", "-", "set"])
        again.open(StoreWorld.error(503, "Still failing"))
        await world.settle()
        #expect(facts() == ["error", "false", "Still failing", "-", "set"])

        let one = world.services.hold { $0.reads(.entry) }, two = world.services.hold { $0.reads(.entry) }
        Task { await store.load() }
        Task { await store.load() }
        await world.settle()
        #expect(facts() == ["error", "true", "Still failing", "-", "set"])
        one.open(StoreWorld.error(nil, "Down"))
        await world.settle()
        #expect(facts() == ["error", "true", "Down", "-", "set"])
        two.open(StoreWorld.error(nil, "Down"))
        await world.settle()
        #expect(facts() == ["error", "false", "Down", "-", "set"])

        let good = world.services.hold { $0.reads(.entry) }
        Task { await store.load() }
        await world.settle()
        #expect(facts() == ["error", "true", "Down", "-", "set"])
        good.open()
        await world.settle()
        #expect(facts() == ["ready", "false", "-", "set", "set"])

        let later = world.services.hold { $0.reads(.entry) }
        Task { await store.load() }
        await world.settle()
        #expect(facts() == ["ready", "false", "-", "set", "set"])
        later.open(StoreWorld.error(500, "No"))
        await world.settle()
        #expect(facts() == ["ready", "false", "-", "set", "set"])
    }

    /// A retry that a sign-out drops leaves nothing behind.
    @Test func retryingThenSignedOut() async {
        world.services.fail { $0.reads(.entry) ? StoreWorld.error(502) : nil }
        await world.signIn()
        let retry = world.services.hold { $0.reads(.entry) }
        Task { await store.load() }
        await world.settle()
        #expect(store.retrying && store.status == .error)
        store.reset()
        #expect(store.status == .idle && !store.retrying && store.error == nil && store.settledAt == nil)
        retry.open()
        await world.settle()
        #expect(store.status == .idle && !store.retrying && store.settledAt == nil && store.loadedAt == nil)
        // The next account's first failure counts from none.
        await world.signIn("did:plc:other")
        #expect(store.status == .error && !store.retrying)
    }

    // MARK: §5.26, the preferences early

    static let prefs: JSONObject = ["$type": "to.atpota.tracker.preferences", "onboardedAt": "2026-10-01T08:00:00.000Z", "theme": "dark"]

    @Test func theFirstToLand() async {
        put(.preferences, "self", Self.prefs)
        let entries = world.services.hold { $0.reads(.entry) }
        await world.signIn()
        let early = store.preferences
        #expect(store.status == .loading && early?.value == Self.prefs && early?.uri == V.uri("preferences", "self") && early?.cid != nil)
        entries.open()
        await world.settle()
        #expect(store.status == .ready && store.preferences == early)
    }

    @Test func noneToLand() async {
        let entries = world.services.hold { $0.reads(.entry) }
        await world.signIn()
        #expect(entries.isWaiting && store.status == .loading && store.preferences == nil)
        #expect(!store.known.contains(.preferences))
    }

    @Test func earlyThenFailed() async {
        put(.preferences, "self", Self.prefs)
        world.services.fail { $0.reads(.entry) ? StoreWorld.error(502) : nil }
        await world.signIn()
        #expect(store.status == .error && store.preferences?.value == Self.prefs)
        // A retry publishes nothing early.
        put(.preferences, "self", ["theme": "light"])
        world.services.answer()
        let entries = world.services.hold { $0.reads(.entry) }
        Task { await store.load() }
        await world.settle()
        #expect(store.status == .error && store.retrying && store.preferences?.value == Self.prefs)
        entries.open()
        await world.settle()
        #expect(store.status == .ready && store.preferences?.value["theme"] == "light")
    }

    // MARK: When it reads again

    /// Pull to refresh sends first, then reads.
    @Test func refreshing() async {
        await world.signIn()
        world.create(.number, "run")
        world.services.forgetCalls()
        await store.refresh()
        let kinds = world.services.calls.map(\.kind)
        #expect(kinds.first == .put && kinds.dropFirst().allSatisfy { $0 == .read } && kinds.count > 10)
    }

    /// Back on screen: read again, but not within half a minute of the last.
    @Test func backOnScreen() async {
        store.foregroundResync()
        await world.settle()
        #expect(world.services.calls.isEmpty)
        await world.signIn()
        world.services.forgetCalls()
        world.timers.advance(ms: 29_999)
        store.foregroundResync()
        await world.settle()
        #expect(world.services.calls.isEmpty)
        world.timers.advance(ms: 1)
        store.foregroundResync()
        store.foregroundResync()
        await world.settle()
        #expect(world.services.calls.filter { $0.reads(.entry) }.count == 1)
        world.services.forgetCalls()
        store.foregroundResync(minInterval: 0)
        await world.settle()
        #expect(world.services.calls.filter { $0.reads(.entry) }.count == 1)
        world.network.isOnline = false
        world.services.forgetCalls()
        world.timers.advance(ms: 60_000)
        store.foregroundResync()
        await world.settle()
        #expect(world.services.calls.isEmpty)
    }

    /// Offline with nothing painted, the store stays loading: an account never
    /// read is not an empty one.
    @Test func offlineFromTheStart() async {
        world.network.isOnline = false
        await world.signIn()
        #expect(store.status == .loading && world.services.calls.isEmpty && !sync.online)
    }
}
