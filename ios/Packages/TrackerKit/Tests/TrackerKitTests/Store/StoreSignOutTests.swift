// Several accounts on one device: what a sign-out, a switch and a removal do
// to the stores (docs/ios/port/02-store.md §2.30, §3.10, vectors §5.37;
// 00-conventions.md C-103, C-127, C-129).

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct StoreSignOutTests {
    private static let me = StoreWorld.me, b = "did:plc:b", c = "did:plc:c"
    private static let bPersonal = "at:space/did:plc:b/app.ethogram.personal/self"
    /// What is left of an account's keys once it is signed out of; its
    /// spaces' cache is `theSpacesOfEachAccount`'s, its groups'
    /// `AtGroupAccountsTests`'.
    private static let kept = ["tracker-spaces-", "tracker-spaces-support-", "tracker-groups-", "tracker-share-", "tracker-notif-seen-"]
    private static let minePrivately = StoreVectors.uri(in: StoreVectors.personal, "time", "x")

    /// The coordinator over a store's world, and the changes it announced.
    @MainActor private final class Rig {
        let world: StoreWorld
        let stores: StoreSignOut
        let notifications: NotificationStore
        let compose = ComposeRequests()
        let celebrations = CelebrationCenter()
        let onboarding = OnboardingState()
        let groups: AtGroupStore
        let shelf = Shelf()
        let libraries: LibraryStore
        private(set) var heard: [String] = []
        /// The store's account and its toasts, each time one was heard.
        private(set) var seen: [String] = []

        /// `spaces`: a space store with a host behind it, in place of the world's.
        /// `groups`: the same, where without one they say nothing.
        init(_ world: StoreWorld = StoreWorld(), spaces: SpaceStore? = nil, groups: AtGroupStore = AtGroupStore()) {
            self.world = world
            self.groups = groups
            let store = world.store
            notifications = NotificationStore(kv: world.device.kv, connectivity: world.network) { _ in (true, []) }
            libraries = LibraryStore(environment: shelf.environment(store))
            stores = StoreSignOut(store: store, spaces: spaces ?? world.spaces, groups: groups, device: store.device, notifications: notifications,
                                  toasts: world.toasts, compose: compose, celebrations: celebrations, onboarding: onboarding,
                                  libraries: libraries)
            stores.leaving = { [weak self] did, why in self?.hear("leaving \(did) \(why)") }
            stores.arrived = { [weak self] did in self?.hear("arrived \(did)") }
        }

        private func hear(_ what: String) {
            heard.append(what)
            seen.append("\(world.store.did ?? "nobody"), \(world.messages.count) toasts, \(world.store.trackers.count) trackers")
        }
    }

    /// Bookhive's records, one book finished, each read held until the test
    /// says, and the trackers counted from them.
    @MainActor private final class Shelf {
        /// The next read waits for it.
        var holding: FakeStoreServices.Gate?
        private(set) var readers: [String] = []
        private(set) var counted: [String] = []

        func environment(_ store: TrackerStore) -> LibraryStoreEnvironment {
            LibraryStoreEnvironment(
                account: { store.did.map { LibraryAccount(did: $0, agent: ScriptedRepoAgent { _ in .null }) } },
                online: { store.connectivity.isOnline },
                list: { try await self.read($0.did, $1) },
                run: { _, _ in .ok(written: []) },
                trackers: { store.trackers },
                count: { tracker, count in
                    self.counted.append(tracker.uri)
                    await store.syncLibraryCount(tracker, records: count.records, capped: count.capped, before: count.before, began: count.began)
                },
                now: { LibraryStoreTests.readAt })
        }

        private func read(_ did: String, _ collections: [String]) async throws -> [String: LibraryList] {
            readers.append(did)
            let gate = holding
            holding = nil
            try await gate?.wait()
            return Dictionary(uniqueKeysWithValues: collections.map { ($0, LibraryList(records: [LibraryStoreTests.a], capped: false)) })
        }
    }

    /// On `did`'s host, a tracker that counts their books.
    private static func countsBooks(_ did: String, _ world: StoreWorld) {
        world.host.put(LibraryTests.books.value, did: did, collection: Substrate.number.collection.nsid, rkey: "books")
    }

    // MARK: Before leaving

    /// The questions a switch and a sign-out ask first are the store's own
    /// (`AccountsStoreTests`), and the wait is 4 s.
    @Test func whatIsAskedFirst() async throws {
        let rig = Rig(), world = rig.world
        #expect(await rig.stores.flushPending() == ChangesLeft() && !rig.stores.deviceClock(of: Self.b) && !rig.stores.deviceClock(of: ""))
        try world.writeSnapshot(#"{"runningTimer":{"trackerUri":"\#(Self.bPersonal)/\#(Self.b)/app.ethogram.time/x"}}"#, for: Self.b)
        #expect(rig.stores.deviceClock(of: Self.b))
        await world.signIn()
        world.create(.number, "a")
        let gate = world.services.hold { $0.kind == .put }
        var left: Int?
        Task { left = await rig.stores.flushPending().pending }
        await world.settle()
        world.timers.advance(ms: 3999)
        await world.settle()
        #expect(gate.isWaiting && left == nil)
        world.timers.advance(ms: 1)
        await world.settle()
        #expect(left == 1)
        gate.open()
        await world.settle()
        #expect(await rig.stores.flushPending() == ChangesLeft() && rig.heard.isEmpty, "nothing has been left")
        world.services.fail { $0.writes ? StoreWorld.error(503) : nil }
        world.device.log.failsWrites = true
        world.create(.number, "b")
        #expect(await rig.stores.unkeptChanges() == 1)
        #expect(await rig.stores.flushPending() == ChangesLeft(pending: 1, unkept: 1))
    }

    /// Two accounts deleted elsewhere, heard of at once: each is said, for as
    /// long as two sentences take.
    @Test func whatWasDeletedElsewhereIsSaidForEach() {
        let rig = Rig(), toasts = rig.world.toasts
        rig.stores.sayErased("mira.test", unsent: 3)
        rig.stores.sayErased("jonas.test", unsent: 0)
        toasts.push("Logged 2 glasses of Water")
        #expect(toasts.toasts.count { !$0.leaving } == 3)
        rig.world.timers.advance(ms: 7999)
        #expect(toasts.toasts.map(\.message).filter { $0.contains("deleted") }.count == 2)
        rig.world.timers.advance(ms: 200)
        #expect(toasts.toasts.isEmpty)
    }

    // MARK: A switch

    @Test func aSwitch() async throws {
        let rig = Rig()
        let store = rig.world.store
        try rig.world.writeSnapshot(#"{"trackers":[{"uri":"at://did:plc:b/app.ethogram.number/n","rkey":"n","cid":"1","value":{"name":"Theirs"}}],"entriesByTracker":{}}"#, for: Self.b)
        await rig.world.signIn()
        rig.world.create(.number, "a")
        store.runningTimer = RunningClock(trackerUri: Self.minePrivately, startedAt: "2026-10-18T10:00:00.000Z")
        store.persist()
        rig.world.toasts.push("Removed", action: ToastAction(label: "Undo") {})
        rig.compose.open(SharePayload(kind: .log, message: "Ran 10 km", link: "", ogImageUrl: ""))
        rig.onboarding.show()
        rig.world.spaces.update { $0.status = .ready; $0.supported = true; $0.groups = [] }
        for (did, seen) in [(Self.me, "7"), (Self.b, "5")] { rig.world.device.kv.setString(seen, forKey: "tracker-notif-seen-\(did)") }
        rig.notifications.initialize(did: Self.me)
        #expect(rig.notifications.lastSeen == 7)

        await rig.stores.switchStores(to: Self.b)
        #expect(rig.notifications.lastSeen == 5, "what is new is the next account's")
        #expect(rig.heard == ["leaving \(Self.me) switched", "arrived \(Self.b)"])
        #expect(rig.seen == ["\(Self.me), 1 toasts, 1 trackers", "\(Self.b), 0 toasts, 1 trackers"],
                "still bound to the one left, then painted with the next one's")
        #expect(rig.world.messages.isEmpty && rig.compose.pendingCount == 0 && !rig.onboarding.open)
        #expect(rig.world.spaces.status == .idle && !rig.world.spaces.supported)
        #expect(rig.stores.deviceClock(of: Self.me), "its clock waits in its snapshot")
        #expect(store.did == Self.b && store.runningTimer == nil && store.trackers.map(\.rkey) == ["n"])
        #expect(store.device.did == Self.b)
        #expect(rig.world.outbox.count(for: Self.me) == 1 && rig.world.sync.pending == 0, "the next account's own are counted")

        await rig.stores.switchStores(to: Self.b)
        await rig.stores.switchStores(to: "")
        #expect(rig.heard.count == 2 && store.did == Self.b)
    }

    /// Nothing bound, nothing left: a sign-in's switch only arrives.
    @Test func aSwitchFromNobody() async {
        let rig = Rig()
        await rig.stores.switchStores(to: Self.b)
        #expect(rig.heard == ["arrived \(Self.b)"] && rig.world.store.did == Self.b)
    }

    @Test func aCelebrationHeldAcrossASwitch() async {
        let rig = Rig()
        await rig.world.signIn()
        let release = rig.celebrations.hold()
        _ = rig.celebrations.celebrate(["name": "Run"])
        #expect(rig.celebrations.pending == nil)
        await rig.stores.switchStores(to: Self.b)
        #expect(rig.celebrations.pending == nil)
        release()
        #expect(rig.celebrations.pending == nil, "it was the account left's")
    }

    /// A put the pass had already sent lands as its own account's, whatever is
    /// bound by then, and nothing of it is read as the next one's.
    @Test func aPutHeldAcrossASwitch() async {
        let rig = Rig()
        await rig.world.signIn()
        rig.world.create(.number, "a")
        rig.world.create(.number, "b")
        let gate = rig.world.services.hold { $0.kind == .put }
        let pass = Task { await rig.world.store.flush() }
        await rig.world.settle()
        #expect(gate.isWaiting)
        await rig.stores.switchStores(to: Self.b)
        rig.world.services.forgetCalls()
        gate.open()
        await pass.value
        await rig.world.settle()
        let left = rig.world.outbox.ops(for: Self.me)
        #expect(left.map(\.rkey) == ["b"], "the one sent landed, the other stays queued")
        #expect(rig.world.host.record(did: Self.me, collection: Substrate.number.collection.nsid, rkey: "a") != nil)
        #expect(!rig.world.services.calls.contains { $0.did == Self.me }, "no other request as the account left")
        #expect(rig.world.store.refused.isEmpty && rig.world.sync.pending == 0 && rig.world.store.trackers.isEmpty)
    }

    /// The session gone from under a queued write: it stays, for when they sign
    /// in again.
    @Test func aWriteWithNoSession() async {
        let rig = Rig()
        await rig.world.signIn()
        rig.world.create(.number, "a")
        rig.world.services.fail { $0.kind == .put ? StoreWorld.error(nil, "Signed out of that account.", code: "ACCOUNT_CHANGED") : nil }
        #expect(await rig.stores.flushPending() == ChangesLeft(pending: 1))
        #expect(rig.world.queuedKeys == ["put number/a"] && rig.world.store.refused.isEmpty)
    }

    // MARK: Signing out

    @Test func aSignOutThatCarriesOn() async throws {
        let rig = Rig()
        let store = rig.world.store
        var removals = 0
        store.device.removeReminders = { removals += 1 }
        try rig.world.writeSnapshot(#"{"trackers":[],"entriesByTracker":{},"runningTimer":{"trackerUri":"\#(Self.minePrivately)","startedAt":"2026-10-18T10:00:00.000Z"}}"#, for: Self.me)
        rig.world.spaces.update { $0.status = .ready; $0.supported = true }
        await rig.world.signIn(Self.b)
        rig.world.create(.number, "b")
        store.snapshots.persistNow()
        rig.world.seedAccount(Self.b)
        #expect(rig.world.hasSnapshot(Self.b))

        await rig.stores.resetAfterSignOut(carryOn: true)
        #expect(rig.heard == ["leaving \(Self.b) signedOut"] && rig.seen == ["\(Self.b), 0 toasts, 1 trackers"])
        #expect(!rig.world.hasSnapshot(Self.b) && store.did == nil && removals == 1, "waited for its reminders")
        #expect(rig.world.accountKeys(Self.b) == Self.kept)
        #expect(rig.world.outbox.count(for: Self.b) == 1, "what it never sent is kept")
        #expect(rig.world.spaces.status == .idle)

        await rig.stores.switchStores(to: Self.me)
        #expect(rig.heard.dropFirst() == ["arrived \(Self.me)"], "nothing was bound to leave")
        #expect(store.runningTimer?.trackerUri == Self.minePrivately, "its clock is back")
    }

    @Test func aSignOutWithNobodyIn() async {
        let rig = Rig()
        var removals = 0
        rig.world.store.device.removeReminders = { removals += 1 }
        rig.world.seedAccount(Self.me)
        await rig.stores.resetAfterSignOut(carryOn: false)
        #expect(rig.heard.isEmpty && removals == 0 && rig.world.accountKeys(Self.me) == StoreWorld.accountKeys)
        #expect(!rig.stores.deviceClock(of: Self.me))
    }

    /// The host ended the session: nobody asked this device to forget anything.
    @Test func aSessionTheHostEnded() async throws {
        let rig = Rig()
        await rig.world.signIn()
        rig.world.create(.number, "a")
        rig.world.seedAccount(Self.me)
        await rig.stores.sessionEnded()
        #expect(rig.heard == ["leaving \(Self.me) switched"] && rig.world.store.did == nil && rig.world.store.trackers.isEmpty)
        #expect(rig.world.hasSnapshot(Self.me) && rig.world.accountKeys(Self.me) == StoreWorld.accountKeys && rig.world.outbox.count(for: Self.me) == 1)
        await rig.stores.sessionEnded()
        #expect(rig.heard.count == 1)
        await rig.world.signIn()
        #expect(rig.world.store.trackers.map(\.rkey) == ["a"], "signed in again, all of it is there")
    }

    // MARK: Taking an account off this device

    @Test func forgettingAnAccount() async throws {
        let rig = Rig()
        var removals = 0
        rig.world.store.device.removeReminders = { removals += 1 }
        try rig.world.writeSnapshot(#"{"trackers":[],"entriesByTracker":{},"runningTimer":{"trackerUri":"\#(Self.bPersonal)/\#(Self.b)/app.ethogram.time/x"}}"#, for: Self.b)
        await rig.world.signIn(Self.b)
        rig.world.create(.number, "b")
        await rig.stores.switchStores(to: Self.me)
        rig.world.create(.number, "a")
        rig.world.store.snapshots.persistNow()
        for did in [Self.b, Self.c, Self.me] { rig.world.seedAccount(did) }
        #expect(rig.world.hasSnapshot(Self.b))

        await rig.stores.forgetAccountOnDevice(Self.b)
        #expect(rig.heard.last == "leaving \(Self.b) forgotten" && rig.world.store.did == Self.me)
        #expect(!rig.world.hasSnapshot(Self.b) && !rig.stores.deviceClock(of: Self.b))
        #expect(rig.world.accountKeys(Self.b) == Self.kept)
        #expect(rig.world.outbox.count(for: Self.b) == 1 && removals == 0, "the reminders are the account you're in's")
        #expect(rig.world.hasSnapshot(Self.me) && rig.world.accountKeys(Self.me) == StoreWorld.accountKeys && rig.world.store.trackers.count == 1)

        let before = rig.heard.count
        await rig.stores.forgetAccountOnDevice(Self.me)
        await rig.stores.forgetAccountOnDevice("")
        #expect(rig.heard.count == before && rig.world.hasSnapshot(Self.me) && rig.world.accountKeys(Self.me) == StoreWorld.accountKeys)
        await rig.stores.forgetAccountOnDevice(Self.c)
        #expect(rig.world.accountKeys(Self.c) == Self.kept)
    }

    // MARK: Erasing one (docs/design/account-deletion.md §8)

    /// Everything this device keeps under an account's name goes, what a
    /// sign-out leaves too, and nothing of another's or the device's own.
    @Test(arguments: [true, false])
    func erasingAnAccount(inUse: Bool) async throws {
        let rig = Rig(), kv = rig.world.device.kv
        var removals = 0
        rig.world.store.device.removeReminders = { removals += 1 }
        await rig.world.signIn(Self.b)
        rig.world.create(.number, "b")
        await rig.stores.switchStores(to: Self.me)
        rig.world.create(.number, "a")
        rig.world.create(.number, "a2")
        rig.world.store.snapshots.persistNow()
        for did in [Self.b, Self.me] { rig.world.seedAccount(did) }
        // Their groups, one no version of the app has written yet, and the flag.
        for did in [Self.b, Self.me] {
            for key in ["tracker-groups-", "tracker-something-new-"] { kv.setString("x", forKey: key + did) }
        }
        #expect(DeletionFlags(kv: kv).begin(Self.me, DeletionFlag()))
        ClockMemory(store: kv).writeLastClock(did: Self.b, uri: "at://\(Self.b)/app.ethogram.time/x")
        ClockMemory(store: kv).writeLastClock(did: Self.me, uri: "at://\(Self.me)/app.ethogram.time/x")
        for key in ["ui-theme", "tracker-keyboard-shortcuts", "tracker-accounts"] { kv.setString("x", forKey: key) }
        if !inUse { await rig.stores.switchStores(to: Self.b) }
        let before = rig.heard.count

        #expect(await rig.stores.eraseAccountOnDevice(Self.me, inUse: inUse))
        #expect(rig.heard.dropFirst(before).first == "leaving \(Self.me) erased(inUse: \(inUse))")
        #expect(rig.world.store.did == (inUse ? nil : Self.b) && removals == (inUse ? 1 : 0))
        #expect(kv.keys.filter { $0.contains(Self.me) } == [DeletionFlags.key(did: Self.me)], "the flag goes last, by whoever asked")
        #expect(!rig.world.hasSnapshot(Self.me) && rig.world.outbox.count(for: Self.me) == 0)
        #expect(ClockMemory(store: kv).readLastClock(did: Self.me) == nil)

        #expect(rig.world.hasSnapshot(Self.b) && rig.world.outbox.count(for: Self.b) == 1)
        #expect(rig.world.accountKeys(Self.b) == StoreWorld.accountKeys && kv.string(forKey: "tracker-something-new-\(Self.b)") != nil && kv.string(forKey: "tracker-groups-\(Self.b)") != nil)
        #expect(ClockMemory(store: kv).readLastClock(did: Self.b) != nil)
        #expect(["ui-theme", "tracker-keyboard-shortcuts", "tracker-accounts"].allSatisfy { kv.string(forKey: $0) == "x" })
        // The queue's log keeps nothing of it for the next launch either.
        #expect(try rig.world.device.log.open().ops(for: Self.me).isEmpty)
        #expect(!rig.world.device.log.text.contains(Self.me) && rig.world.device.log.text.contains(Self.b), "nor what was sent of it")
    }

    /// A switch to an account whose deletion had begun: the one left has its
    /// goodbye, and nothing is bound, read or told that anyone arrived.
    @Test func aSwitchToOneBeingDeleted() async {
        let rig = Rig()
        await rig.world.signIn(Self.me)
        #expect(DeletionFlags(kv: rig.world.device.kv).begin(Self.b, DeletionFlag()))
        let before = rig.heard.count
        await rig.stores.switchStores(to: Self.b)
        #expect(Array(rig.heard.dropFirst(before)) == ["leaving \(Self.me) switched"] && rig.world.store.did == nil)
        #expect(rig.world.spaces.allSpaceUris.isEmpty && rig.world.accountKeys(Self.b).isEmpty)
        // Leaving it again says goodbye to it, and the first one is back whole.
        await rig.stores.switchStores(to: Self.me)
        #expect(Array(rig.heard.dropFirst(before + 1)) == ["leaving \(Self.b) switched", "arrived \(Self.me)"])
        #expect(rig.world.store.did == Self.me)
    }

    /// One thing that won't go, or a module that says it still holds something:
    /// it isn't said to be gone, and the rest went all the same.
    @Test func somethingThatStays() async throws {
        let rig = Rig()
        await rig.world.signIn(Self.me)
        rig.world.create(.number, "a")
        rig.world.seedAccount(Self.me)
        rig.stores.stillHolds = { _ in true }
        #expect(!(await rig.stores.eraseAccountOnDevice(Self.me, inUse: true)))
        #expect(rig.world.outbox.count(for: Self.me) == 0 && rig.world.device.kv.keys.filter { $0.contains(Self.me) }.isEmpty)
        rig.stores.stillHolds = { _ in false }
        #expect(await rig.stores.eraseAccountOnDevice(Self.me, inUse: false))
        #expect(!(await rig.stores.eraseAccountOnDevice("", inUse: false)))

        // A disk that takes nothing: the queue is gone here, and still in the file a launch would send from.
        await rig.world.signIn(Self.b)
        rig.world.create(.number, "b")
        rig.world.device.log.failsWrites = true
        #expect(!(await rig.stores.eraseAccountOnDevice(Self.b, inUse: true)))
        #expect(try rig.world.outbox.count(for: Self.b) == 0 && !rig.world.device.log.open().ops(for: Self.b).isEmpty)
        rig.world.device.log.failsWrites = false
        #expect(await rig.stores.eraseAccountOnDevice(Self.b, inUse: false))
        #expect(!rig.world.device.log.text.contains(Self.b))
    }

    // MARK: Its spaces

    /// What this device keeps of an account's spaces waits for it through a
    /// switch and goes when it does; the next one's are asked for as it arrives.
    @Test func theSpacesOfEachAccount() async throws {
        let theirs = "did:plc:other", device = await SpaceStoreTests.Rig(), spaces = device.store
        device.host.has(StoreVectors.personal)
        device.other.has("at:space/\(theirs)/\(SpaceStoreTests.groupType)/3kcrew")
        let rig = Rig(spaces: spaces)
        func kept(_ did: String) -> Bool { device.kv.string(forKey: "tracker-spaces-\(did)") != nil }
        await rig.world.signIn()
        spaces.start(did: Self.me)
        await rig.world.settle { spaces.status == .ready }
        #expect(spaces.personal == StoreVectors.personal && kept(Self.me))

        await rig.stores.switchStores(to: theirs)
        #expect(spaces.status == .checking && spaces.personal == nil && kept(Self.me))
        await rig.world.settle { spaces.status == .ready }
        #expect(spaces.personal == nil && spaces.groups.map(\.skey) == ["3kcrew"] && kept(theirs))

        #expect(device.keys.contains(SpaceStoreTests.support))
        await rig.stores.forgetAccountOnDevice(Self.me)
        #expect(device.keys == ["tracker-spaces-\(theirs)", "tracker-spaces-support-\(theirs)"], "nor what its host was heard to serve")
        await rig.stores.sessionEnded()
        #expect(spaces.status == .idle && spaces.groups.isEmpty && kept(theirs), "never signed out of here")

        await rig.stores.switchStores(to: theirs)
        #expect(spaces.status == .ready && spaces.groups.map(\.skey) == ["3kcrew"], "what was kept, at once")
        await rig.stores.resetAfterSignOut(carryOn: false)
        #expect(spaces.status == .idle && device.keys.isEmpty)
    }

    /// The app opened while nothing could be reached: the spaces are asked
    /// about again once the session is confirmed.
    @Test func theSpacesAskedAgain() async throws {
        let device = await SpaceStoreTests.Rig(), spaces = device.store
        device.host.has(StoreVectors.personal)
        device.host.fail(SpaceStoreTests.listSpaces)
        let rig = Rig(spaces: spaces)
        rig.stores.spacesNeedRefresh()
        await rig.world.settle()
        #expect(spaces.status == .idle, "nobody is signed in")
        spaces.start(did: Self.me)
        await rig.world.settle { spaces.status == .unsupported }
        #expect(spaces.reason == nil && spaces.errorStatus == 502)
        device.host.recover()
        rig.stores.spacesNeedRefresh()
        await rig.world.settle { spaces.status == .ready }
        #expect(spaces.personal == StoreVectors.personal)
    }

    // MARK: Its books and films

    /// Signed out of, what was read goes with the account: once its spaces are
    /// let go of, and before the reminders are waited for.
    @Test func theLibrariesOfASignOut() async {
        let rig = Rig(StoreWorld(now: "2026-12-17T12:00:00.000Z")), world = rig.world
        let removing = FakeStoreServices.Gate()
        world.store.device.removeReminders = { try? await removing.wait() }
        Self.countsBooks(Self.me, world)
        await world.signIn()
        #expect(await rig.libraries.load(.books)?.status == .ready)
        #expect(world.store.trackers.map { world.store.entries(for: $0.uri).map { $0.value["value"] } } == [[1]], "one book finished")
        var atSpaces: [Int] = []
        world.spaces.onChange { atSpaces.append(rig.libraries.entries.count) }

        let leaving = Task { await rig.stores.resetAfterSignOut(carryOn: false) }
        await world.settle()
        #expect(removing.isWaiting && atSpaces == [1] && rig.libraries.entries.isEmpty)
        removing.open()
        await leaving.value
        #expect(rig.libraries.entry(.books) == .empty)
        await world.signIn()
        #expect(rig.libraries.entry(.books) == .empty, "signed in again, it is read again")
    }

    /// A read still under way as the app moves on is the account left's: it
    /// shows nothing, and never counts the next one's books from its records.
    @Test func aLibraryReadHeldAcrossASwitch() async {
        let rig = Rig(StoreWorld(now: "2026-12-17T12:00:00.000Z")), world = rig.world
        for did in [Self.me, Self.b] { Self.countsBooks(did, world) }
        await world.signIn()
        let gate = FakeStoreServices.Gate()
        rig.shelf.holding = gate
        let read = Task { await rig.libraries.load(.books) }
        await world.settle()
        #expect(gate.isWaiting && rig.libraries.entry(.books).status == .loading)

        await rig.stores.switchStores(to: Self.b)
        await world.settle()
        #expect(rig.libraries.entries.isEmpty && world.store.trackers.map(\.uri) == ["at://\(Self.b)/app.ethogram.number/books"])
        gate.open()
        _ = await read.value
        await world.settle()
        #expect(rig.libraries.entries.isEmpty && rig.shelf.counted.isEmpty && world.outbox.count(for: Self.b) == 0)
        #expect(world.store.entriesByTracker.values.joined().isEmpty)

        #expect(await rig.libraries.load(.books)?.status == .ready)
        #expect(rig.shelf.readers == [Self.me, Self.b] && rig.shelf.counted == ["at://\(Self.b)/app.ethogram.number/books"])
    }

    /// Another account taken off this device: what is read is still yours.
    /// The host ending your session is a switch to nobody.
    @Test func theLibrariesOfTheAccountYoureIn() async {
        let rig = Rig(), world = rig.world
        await world.signIn()
        await rig.libraries.load(.books)
        let read = rig.libraries.entry(.books)
        await rig.stores.forgetAccountOnDevice(Self.b)
        #expect(read.status == .ready && rig.libraries.entry(.books) == read)
        await rig.stores.sessionEnded()
        #expect(rig.libraries.entries.isEmpty)
    }

    // MARK: A session that ends as something else happens

    /// The parts are told one after another, and each may take a while.
    @Test(arguments: ["nobody", "another account", "a sign-out"])
    func whileASessionEnds(_ meanwhile: String) async {
        let rig = Rig(), world = rig.world
        await world.signIn()
        world.create(.number, "a")
        world.store.persistNow()
        world.seedAccount(Self.me)
        let telling = FakeStoreServices.Gate()
        var told = 0
        rig.stores.leaving = { _, _ in
            told += 1
            if told == 1 { try? await telling.wait() }
        }
        let ending = Task { await rig.stores.sessionEnded() }
        await world.settle()
        #expect(telling.isWaiting && world.store.did == Self.me)
        switch meanwhile {
        case "another account":
            await rig.stores.switchStores(to: Self.b)
            telling.open()
            await ending.value
            #expect(world.store.did == Self.b && world.store.device.did == Self.b, "the one that took its place stays")
            #expect(world.hasSnapshot(Self.me) && world.accountKeys(Self.me) == StoreWorld.accountKeys)
        case "a sign-out":
            let second = FakeStoreServices.Gate()
            rig.stores.leaving = { _, _ in try? await second.wait() }
            let leaving = Task { await rig.stores.resetAfterSignOut(carryOn: false) }
            await world.settle()
            telling.open()
            await ending.value
            #expect(world.store.did == nil && world.hasSnapshot(Self.me))
            second.open()
            await leaving.value
            #expect(!world.hasSnapshot(Self.me) && world.accountKeys(Self.me) == Self.kept, "signed out of all the same")
            #expect(world.outbox.count(for: Self.me) == 1)
        default:
            telling.open()
            await ending.value
            #expect(world.store.did == nil && world.hasSnapshot(Self.me))
        }
    }
}
