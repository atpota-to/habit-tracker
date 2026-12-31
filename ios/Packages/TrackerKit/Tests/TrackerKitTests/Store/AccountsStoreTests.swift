// What the store says and forgets of an account it doesn't hold
// (docs/ios/port/02-store.md §2.30, §3.4, vectors §5.37; `src/state/
// trackerStore.js#deviceClockOf`, `#forgetAccountOnDevice`,
// `#resetTrackers`; `src/hooks/useAuth.js#changesLeft`). The order a
// switch and a sign-out go in is `StoreSignOutTests`'.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct AccountsStoreTests {
    private typealias V = StoreVectors
    private static let me = StoreWorld.me, b = "did:plc:b", c = "did:plc:c"
    private static let inSpace = "at:space/did:plc:b/app.ethogram.personal/self/did:plc:b/app.ethogram.time/x"
    /// What a sign-out leaves of the keys.
    private static let kept = ["tracker-spaces-", "tracker-spaces-support-", "tracker-groups-", "tracker-share-", "tracker-notif-seen-"]

    private static func clock(_ uri: String) -> String {
        #"{"trackerUri":"\#(uri)","startedAt":"2026-10-18T10:00:00.000Z","category":null,"note":null}"#
    }

    private static func snapshot(_ runningTimer: String) -> String {
        #"{"trackers":[],"entriesByTracker":{},"runningTimer":\#(runningTimer)}"#
    }

    // MARK: Another account's clock

    nonisolated static let clocks: [(String?, Bool)] = [
        (#"{"trackers":[],"entriesByTracker":{},"runningTimer":SPACE}"#, true),
        (#"{"trackers":[],"entriesByTracker":{},"runningTimer":PUBLIC}"#, false),
        (#"{"trackers":[],"entriesByTracker":{},"runningTimer":null}"#, false),
        (nil, false),
        ("{not json", false),
        (#"{"trackers":[]}"#, false),
        (#"{"trackers":[],"entriesByTracker":{},"runningTimer":{"trackerUri":"not-a-uri","startedAt":"2026-10-18T10:00:00.000Z"}}"#, false),
        // One field is read, whatever the rest of the file says.
        (#"{"runningTimer":{"trackerUri":"at:space/did:plc:b/app.ethogram.personal/self/did:plc:b/app.ethogram.time/x"}}"#, true),
        (#"{"trackers":"nope","runningTimer":{"trackerUri":"at:space/did:plc:b/app.ethogram.personal/self/did:plc:b/app.ethogram.time/x","startedAt":5}}"#, true),
        (#"{"runningTimer":{"trackerUri":"at:space/did:plc:b/app.ethogram.group/3kabc/did:plc:b/app.ethogram.time/x"}}"#, true),
        ("null", false),
        // The field of another type.
        (#"{"runningTimer":[]}"#, false),
        (#"{"runningTimer":"at:space/did:plc:b/app.ethogram.personal/self/did:plc:b/app.ethogram.time/x"}"#, false),
        (#"{"runningTimer":{"trackerUri":5}}"#, false),
    ]

    /// The same whoever is signed in, and with nobody.
    @Test(arguments: clocks, [nil, StoreVectors.me])
    func theClockOfAnotherAccount(row: (json: String?, expected: Bool), bound: String?) async throws {
        let world = StoreWorld()
        if let json = row.json {
            try world.writeSnapshot(json.replacingOccurrences(of: "SPACE", with: Self.clock(Self.inSpace))
                .replacingOccurrences(of: "PUBLIC", with: Self.clock("at://did:plc:b/app.ethogram.time/x")), for: Self.b)
        }
        if let bound { await world.signIn(bound) }
        #expect(world.store.deviceClock(of: Self.b) == row.expected)
        #expect(!world.store.deviceClock(of: ""))
    }

    /// The account you're in is read from what the store holds, never its file.
    @Test func theClockOfTheAccountYoureIn() throws {
        let world = StoreWorld(), store = world.store, mine = V.uri(in: V.personal, "time", "x")
        try world.writeSnapshot(Self.snapshot(Self.clock(mine)), for: Self.me)
        store.initialize(did: Self.me, handle: nil)
        #expect(store.runningTimer?.trackerUri == mine && store.deviceClock(of: Self.me))
        try world.writeSnapshot(Self.snapshot(Self.clock(V.uri("time", "x"))), for: Self.me)
        #expect(store.deviceClock(of: Self.me))
        store.runningTimer = nil
        try world.writeSnapshot(Self.snapshot(Self.clock(mine)), for: Self.me)
        #expect(!store.deviceClock(of: Self.me))
    }

    // MARK: The spaces a deletion looks for

    /// `spacesKnownOf` and what the account's copy here names: a space with no
    /// more in it than an area or an entry is one to delete too, and what an
    /// earlier build kept in the alpha's form is none.
    @Test func theSpacesKnownOfAnAccount() throws {
        let world = StoreWorld(), store = world.store, spaces = SpaceStore()
        func space(_ key: String) -> String { "at:space/\(Self.b)/app.ethogram.group/3k\(key)" }
        func row(_ space: String, _ name: String) -> String { #"{"uri":"\#(space)/\#(Self.b)/app.ethogram.\#(name)/x","value":{}}"# }
        let alpha = "at://\(Self.b)/space/app.ethogram.group/3kold/\(Self.b)/app.ethogram.number/x"
        let tracker = row(space("tracker"), "number"), entry = row(space("entry"), "entry")
        try world.writeSnapshot("""
        {"trackers":[\(tracker),{"uri":"\(alpha)","value":{}}],"entriesByTracker":{"\(space("tracker"))/\(Self.b)/app.ethogram.number/x":[\(entry)]},
         "folders":[\(row(space("folder"), "folder")),\(row(space("tracker"), "folder"))],"challenges":[\(row(space("challenge"), "challenge"))]}
        """, for: Self.b)
        let expected = ["tracker", "entry", "folder", "challenge"].map(space)
        #expect(store.spacesKnown(of: Self.b, spaces).sorted() == expected.sorted())
        #expect(store.spacesKnown(of: Self.c, spaces).isEmpty)
        // And while it is the one you're in.
        store.initialize(did: Self.b, handle: nil)
        #expect(store.spacesKnown(of: Self.b, spaces).sorted() == expected.sorted())
    }

    // MARK: Forgetting an account

    @Test func forgettingAnAccount() async throws {
        let world = StoreWorld(), store = world.store
        var removals = 0
        store.device.removeReminders = { removals += 1 }
        try world.writeSnapshot(Self.snapshot(Self.clock(Self.inSpace)), for: Self.b)
        world.store.initialize(did: Self.b, handle: nil)
        world.create(.number, "theirs")
        store.reset()
        await world.signIn()
        world.create(.number, "mine")
        store.persistNow()
        for did in [Self.me, Self.b, Self.c] { world.seedAccount(did) }
        #expect(world.hasSnapshot(Self.b) && world.hasSnapshot(Self.me))

        store.forgetAccountOnDevice(Self.b)
        #expect(!world.hasSnapshot(Self.b) && !store.deviceClock(of: Self.b))
        #expect(world.accountKeys(Self.b) == Self.kept, "its spaces' and groups' caches are their stores' to forget")
        #expect(world.outbox.count(for: Self.b) == 1, "what it never sent waits for it")
        store.forgetAccountOnDevice(Self.c)
        #expect(world.accountKeys(Self.c) == Self.kept)

        // The one you're in, and nobody: nothing.
        store.forgetAccountOnDevice(Self.me)
        store.forgetAccountOnDevice("")
        await world.settle()
        #expect(world.hasSnapshot(Self.me) && world.accountKeys(Self.me) == StoreWorld.accountKeys)
        #expect(store.did == Self.me && store.trackers.map(\.rkey) == ["mine"] && removals == 0, "the reminders are yours")
    }

    /// Nobody signed in: any account can go.
    @Test func forgettingAnAccountSignedOut() throws {
        let world = StoreWorld()
        try world.writeSnapshot(Self.snapshot("null"), for: Self.me)
        world.seedAccount(Self.me)
        world.store.forgetAccountOnDevice(Self.me)
        #expect(!world.hasSnapshot(Self.me) && world.accountKeys(Self.me) == Self.kept)
    }

    /// `forgetCheckinDeviceAccount`: another account's keys, no reminder.
    @Test func theDevicesPart() async {
        let world = StoreWorld(), device = world.store.device
        var removals = 0
        device.removeReminders = { removals += 1 }
        await world.signIn()
        world.seedAccount(Self.b)
        device.forgetAccount(Self.b)
        await world.settle()
        #expect(world.accountKeys(Self.b) == Self.kept + ["tracker-bsky-graph-", "tracker-support-"] && removals == 0, "its Bluesky lists and what its support allows are the store’s to forget")
    }

    // MARK: Letting go of the account you're in

    @Test func signingOutForgetsIt() async throws {
        let world = StoreWorld(), store = world.store
        var removals = 0
        store.device.removeReminders = { removals += 1 }
        try world.writeSnapshot(Self.snapshot(Self.clock(V.uri(in: V.personal, "time", "x"))), for: Self.me)
        store.initialize(did: Self.me, handle: nil)
        world.create(.number, "a")
        store.persistNow()
        world.seedAccount(Self.me)
        store.reset(forgetSnapshot: true)
        await store.device.settleSignOut()
        #expect(removals == 1 && world.accountKeys(Self.me) == Self.kept)
        #expect(!world.hasSnapshot(Self.me) && !store.deviceClock(of: Self.me))
        #expect(world.outbox.count(for: Self.me) == 1)
        // What was scheduled to be saved doesn't bring the file back.
        world.timers.advance(ms: 60_000)
        await world.settle()
        #expect(!world.hasSnapshot(Self.me))
    }

    /// Another account takes its place: all of it stays, its clock too.
    @Test func leavingItKeepsIt() async {
        let world = StoreWorld(), store = world.store, mine = V.uri(in: V.personal, "time", "x")
        var removals = 0
        store.device.removeReminders = { removals += 1 }
        await world.signIn()
        world.seedAccount(Self.me)
        store.runningTimer = RunningClock(trackerUri: mine, startedAt: "2026-10-18T10:00:00.000Z")
        store.persist()
        store.reset()
        await world.settle()
        #expect(world.accountKeys(Self.me) == StoreWorld.accountKeys && removals == 0)
        #expect(store.did == nil && store.runningTimer == nil && store.deviceClock(of: Self.me))
    }

    @Test func nobodyToForget() async throws {
        let world = StoreWorld()
        var removals = 0
        world.store.device.removeReminders = { removals += 1 }
        try world.writeSnapshot(Self.snapshot("null"), for: Self.me)
        world.seedAccount(Self.me)
        world.store.reset()
        world.store.reset(forgetSnapshot: true)
        await world.settle()
        #expect(world.hasSnapshot(Self.me) && world.accountKeys(Self.me) == StoreWorld.accountKeys && removals == 0)
    }

    // MARK: What is still queued

    @Test func whatIsQueuedIsSent() async {
        let world = StoreWorld()
        #expect(await world.store.changesLeft() == ChangesLeft(), "nobody is signed in")
        #expect(world.services.calls.isEmpty)
        await world.signIn()
        #expect(await world.store.changesLeft() == ChangesLeft(), "nothing is queued")
        world.create(.number, "a")
        world.create(.number, "b")
        #expect(world.queued.count == 2)
        #expect(await world.store.changesLeft() == ChangesLeft())
    }

    /// Offline nothing is sent and nothing is waited for.
    @Test func offlineItIsCountedAtOnce() async {
        let world = StoreWorld()
        await world.signInThenOffline()
        world.create(.number, "a")
        world.services.forgetCalls()
        #expect(await world.store.changesLeft() == ChangesLeft(pending: 1) && world.services.calls.isEmpty)
    }

    /// What the phone's storage wouldn't take is only in memory, and is said
    /// apart: signing out loses it.
    @Test func whatThisPhoneCantKeep() async {
        let world = StoreWorld()
        await world.signIn()
        world.create(.number, "a")
        world.services.fail { $0.writes ? StoreWorld.error(503) : nil }
        #expect(await world.store.changesLeft() == ChangesLeft(pending: 1))
        world.device.log.failsWrites = true
        world.create(.number, "b")
        world.create(.number, "c")
        #expect(await world.store.changesLeft() == ChangesLeft(pending: 3, unkept: 2))
        #expect(await world.store.unkeptChanges() == 2)
        // Kept once there is room, without asking the host.
        world.device.log.failsWrites = false
        #expect(await world.store.unkeptChanges() == 0)
        world.services.forgetCalls()
        #expect(await world.store.unkeptChanges() == 0 && world.services.calls.isEmpty)
        // Or once it is sent.
        world.device.log.failsWrites = true
        world.create(.number, "d")
        world.services.answer()
        #expect(await world.store.unkeptChanges() == 0 && world.queued.isEmpty)
    }

    /// The question about leaving says it in its own words, so no pass says it
    /// beside the question. Another change is said again.
    @Test func whatTheQuestionSaysIsntSaidBesideIt() async {
        let world = StoreWorld()
        await world.signIn()
        world.services.fail { $0.writes ? StoreWorld.error(503) : nil }
        world.device.log.failsWrites = true
        world.create(.number, "a")
        #expect(await world.store.unkeptChanges() == 1)
        await world.flush()
        #expect(world.messages.isEmpty)
        world.create(.number, "b")
        await world.flush()
        #expect(world.messages == ["Couldn’t queue an offline change."])
    }

    /// A host that doesn't answer is waited for so long, and the pass goes on
    /// behind it.
    @Test(arguments: [nil, 50] as [Int?])
    func aSlowHostIsWaitedForSoLong(limitMs: Int?) async {
        let world = StoreWorld()
        await world.signIn()
        world.create(.number, "a")
        world.create(.number, "b")
        let gate = world.services.hold { $0.kind == .put }
        var left: Int?
        Task {
            left = if let limitMs { await world.store.changesLeft(limit: .milliseconds(limitMs)).pending } else { await world.store.changesLeft().pending }
        }
        await world.settle()
        #expect(gate.isWaiting && world.queued.count == 2)
        world.timers.advance(ms: (limitMs ?? 4000) - 1)
        await world.settle()
        #expect(left == nil)
        world.timers.advance(ms: 1)
        await world.settle()
        #expect(left == 2 && world.sync.syncing, "the pass is still under way")
        gate.open()
        await world.settle()
        #expect(world.queued.isEmpty && !world.sync.syncing, "its puts landed later")
    }

    /// The account is left while it waits: the count is still the one asked
    /// about, never the next one's.
    @Test func leftWhileItIsWaitedFor() async {
        let world = StoreWorld()
        await world.signIn()
        world.create(.number, "a")
        world.create(.number, "b")
        let gate = world.services.hold { $0.kind == .put }
        var left: Int?
        Task { left = await world.store.changesLeft().pending }
        await world.settle()
        #expect(gate.isWaiting)
        world.store.reset()
        await world.signIn(Self.b)
        gate.open()
        await world.settle()
        #expect(left == 1 && world.outbox.count(for: Self.b) == 0, "one had been sent; the other waits for it")
    }
}
