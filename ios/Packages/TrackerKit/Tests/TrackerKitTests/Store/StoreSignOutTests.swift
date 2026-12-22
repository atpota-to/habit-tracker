// Several accounts on one device: what a sign-out, a switch and a removal do
// to the stores (docs/ios/port/02-store.md §2.30, §3.10, vectors §5.37;
// 00-conventions.md C-103, C-127, C-129).

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct StoreSignOutTests {
    private static let me = StoreWorld.me, b = "did:plc:b", c = "did:plc:c"
    private static let bPersonal = "at://did:plc:b/space/to.atpota.tracker.personal/self"
    private static let minePrivately = StoreVectors.uri(in: StoreVectors.personal, "time", "x")

    /// The coordinator over a store's world, and the changes it announced.
    @MainActor private final class Rig {
        let world: StoreWorld
        let stores: StoreSignOut
        let notifications: NotificationStore
        let compose = ComposeRequests()
        let celebrations = CelebrationCenter()
        let onboarding = OnboardingState()
        private(set) var heard: [String] = []
        /// The store's account and its toasts, each time one was heard.
        private(set) var seen: [String] = []

        /// `spaces`: a space store with a host behind it, in place of the world's.
        init(_ world: StoreWorld = StoreWorld(), spaces: SpaceStore? = nil) {
            self.world = world
            let store = world.store
            notifications = NotificationStore(kv: world.device.kv, connectivity: world.network) { _ in (true, []) }
            stores = StoreSignOut(store: store, spaces: spaces ?? world.spaces, device: store.device, notifications: notifications,
                                  toasts: world.toasts, compose: compose, celebrations: celebrations, onboarding: onboarding)
            stores.leaving = { [weak self] did, why in self?.hear("leaving \(did) \(why)") }
            stores.arrived = { [weak self] did in self?.hear("arrived \(did)") }
        }

        private func hear(_ what: String) {
            heard.append(what)
            seen.append("\(world.store.did ?? "nobody"), \(world.messages.count) toasts, \(world.store.trackers.count) trackers")
        }

        func write(_ json: String, for did: String) throws {
            let url = world.device.files.snapshot(did: did)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(json.utf8).write(to: url)
        }

        func hasFile(_ did: String) -> Bool { FileManager.default.fileExists(atPath: world.device.files.snapshot(did: did).path) }

        /// The device's keys of an account, by their store.
        func keys(_ did: String) -> [String] {
            ["tracker-checkin-device-\(did)", "tracker-checkin-later-\(did)", "tracker-home-letgo-\(did)", "tracker-share-\(did)",
             "tracker-notif-seen-\(did)"].filter { world.device.kv.string(forKey: $0) != nil }
        }

        func seedKeys(_ did: String) {
            for key in ["tracker-checkin-device-\(did)", "tracker-checkin-later-\(did)", "tracker-home-letgo-\(did)",
                        "tracker-share-\(did)", "tracker-notif-seen-\(did)"] {
                world.device.kv.setString("{}", forKey: key)
            }
        }
    }

    // MARK: Another account's clock

    @Test(arguments: [
        (#"{"trackers":[],"entriesByTracker":{},"runningTimer":SPACE}"#, true),
        (#"{"trackers":[],"entriesByTracker":{},"runningTimer":PUBLIC}"#, false),
        (#"{"trackers":[],"entriesByTracker":{},"runningTimer":null}"#, false),
        (nil, false),
        ("{not json", false),
        (#"{"trackers":[]}"#, false),
        (#"{"runningTimer":{"trackerUri":"not-a-uri","startedAt":"2026-10-18T10:00:00.000Z"}}"#, false),
        (#"{"runningTimer":{"trackerUri":"at://did:plc:b/space/to.atpota.tracker.personal/self/did:plc:b/to.atpota.tracker.time/x"}}"#, true),
        (#"{"trackers":"nope","runningTimer":{"trackerUri":"at://did:plc:b/space/to.atpota.tracker.personal/self/did:plc:b/to.atpota.tracker.time/x","startedAt":5}}"#, true),
        (#"{"runningTimer":{"trackerUri":"at://did:plc:b/space/to.atpota.tracker.group/3kabc/did:plc:b/to.atpota.tracker.time/x"}}"#, true),
        ("null", false)
    ] as [(String?, Bool)])
    func theClockOfAnAccountNotBound(json: String?, expected: Bool) throws {
        let rig = Rig()
        func clock(_ uri: String) -> String { #"{"trackerUri":"\#(uri)","startedAt":"2026-10-18T10:00:00.000Z","category":null,"note":null}"# }
        if let json {
            try rig.write(json.replacingOccurrences(of: "SPACE", with: clock("\(Self.bPersonal)/\(Self.b)/to.atpota.tracker.time/x"))
                .replacingOccurrences(of: "PUBLIC", with: clock("at://\(Self.b)/to.atpota.tracker.time/x")), for: Self.b)
        }
        #expect(rig.stores.deviceClock(of: Self.b) == expected)
        #expect(!rig.stores.deviceClock(of: ""))
    }

    /// The account you're in is read from what the store holds.
    @Test func theClockOfTheAccountYoureIn() throws {
        let rig = Rig()
        func snapshot(_ uri: String) -> String { #"{"trackers":[],"entriesByTracker":{},"runningTimer":{"trackerUri":"\#(uri)","startedAt":"2026-10-18T10:00:00.000Z"}}"# }
        try rig.write(snapshot(Self.minePrivately), for: Self.me)
        rig.world.store.initialize(did: Self.me, handle: nil)
        #expect(rig.world.store.runningTimer?.trackerUri == Self.minePrivately)
        #expect(rig.stores.deviceClock(of: Self.me))
        try rig.write(snapshot(StoreVectors.uri("time", "x")), for: Self.me)
        #expect(rig.stores.deviceClock(of: Self.me), "the state is read, not the file")
    }

    // MARK: What is still queued

    @Test func whatIsQueuedIsSent() async {
        let rig = Rig()
        #expect(await rig.stores.flushPending() == 0, "nobody is signed in")
        #expect(rig.world.services.calls.isEmpty)
        await rig.world.signIn()
        rig.world.create(.number, "a")
        rig.world.create(.number, "b")
        #expect(rig.world.queued.count == 2)
        #expect(await rig.stores.flushPending() == 0)
    }

    /// A host that doesn't answer holds a sign-out up for no longer than the
    /// limit, and the pass goes on behind it.
    @Test func aSlowHostIsWaitedForSoLong() async {
        let rig = Rig()
        await rig.world.signIn()
        rig.world.create(.number, "a")
        rig.world.create(.number, "b")
        let gate = rig.world.services.hold { $0.kind == .put }
        let waiting = Task { await rig.stores.flushPending(limit: .milliseconds(50)) }
        await rig.world.settle()
        #expect(gate.isWaiting && rig.world.queued.count == 2)
        rig.world.timers.advance(ms: 49)
        await rig.world.settle()
        rig.world.timers.advance(ms: 1)
        #expect(await waiting.value == 2)
        gate.open()
        await rig.world.settle()
        #expect(rig.world.queued.isEmpty, "its puts landed later")
    }

    // MARK: A switch

    @Test func aSwitch() async throws {
        let rig = Rig()
        let store = rig.world.store
        try rig.write(#"{"trackers":[{"uri":"at://did:plc:b/to.atpota.tracker.number/n","rkey":"n","cid":"1","value":{"name":"Theirs"}}],"entriesByTracker":{}}"#, for: Self.b)
        await rig.world.signIn()
        rig.world.create(.number, "a")
        store.runningTimer = RunningClock(trackerUri: Self.minePrivately, startedAt: "2026-10-18T10:00:00.000Z")
        store.persist()
        rig.world.toasts.push("Removed", action: ToastAction(label: "Undo") {})
        rig.compose.open(SharePayload(kind: .log, message: "Ran 10 km", link: "", ogImageUrl: ""))
        rig.onboarding.show()
        rig.world.spaces.update { $0.status = .ready; $0.supported = true; $0.groups = [] }

        await rig.stores.switchStores(to: Self.b)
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
        #expect(await rig.stores.flushPending() == 1)
        #expect(rig.world.queuedKeys == ["put number/a"] && rig.world.store.refused.isEmpty)
    }

    // MARK: Signing out

    @Test func aSignOutThatCarriesOn() async throws {
        let rig = Rig()
        let store = rig.world.store
        var removals = 0
        store.device.removeReminders = { removals += 1 }
        try rig.write(#"{"trackers":[],"entriesByTracker":{},"runningTimer":{"trackerUri":"\#(Self.minePrivately)","startedAt":"2026-10-18T10:00:00.000Z"}}"#, for: Self.me)
        rig.world.spaces.update { $0.status = .ready; $0.supported = true }
        await rig.world.signIn(Self.b)
        rig.world.create(.number, "b")
        store.snapshots.persistNow()
        rig.seedKeys(Self.b)
        #expect(rig.hasFile(Self.b))

        await rig.stores.resetAfterSignOut(carryOn: true)
        #expect(rig.heard == ["leaving \(Self.b) signedOut"] && rig.seen == ["\(Self.b), 0 toasts, 1 trackers"])
        #expect(!rig.hasFile(Self.b) && store.did == nil && removals == 1, "waited for its reminders")
        #expect(rig.keys(Self.b) == ["tracker-share-\(Self.b)", "tracker-notif-seen-\(Self.b)"])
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
        rig.seedKeys(Self.me)
        await rig.stores.resetAfterSignOut(carryOn: false)
        #expect(rig.heard.isEmpty && removals == 0 && rig.keys(Self.me).count == 5)
        #expect(!rig.stores.deviceClock(of: Self.me))
    }

    /// The host ended the session: nobody asked this device to forget anything.
    @Test func aSessionTheHostEnded() async throws {
        let rig = Rig()
        await rig.world.signIn()
        rig.world.create(.number, "a")
        rig.seedKeys(Self.me)
        await rig.stores.sessionEnded()
        #expect(rig.heard == ["leaving \(Self.me) switched"] && rig.world.store.did == nil && rig.world.store.trackers.isEmpty)
        #expect(rig.hasFile(Self.me) && rig.keys(Self.me).count == 5 && rig.world.outbox.count(for: Self.me) == 1)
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
        try rig.write(#"{"trackers":[],"entriesByTracker":{},"runningTimer":{"trackerUri":"\#(Self.bPersonal)/\#(Self.b)/to.atpota.tracker.time/x"}}"#, for: Self.b)
        await rig.world.signIn(Self.b)
        rig.world.create(.number, "b")
        await rig.stores.switchStores(to: Self.me)
        rig.world.create(.number, "a")
        rig.world.store.snapshots.persistNow()
        for did in [Self.b, Self.c, Self.me] { rig.seedKeys(did) }
        #expect(rig.hasFile(Self.b))

        await rig.stores.forgetAccountOnDevice(Self.b)
        #expect(rig.heard.last == "leaving \(Self.b) forgotten" && rig.world.store.did == Self.me)
        #expect(!rig.hasFile(Self.b) && !rig.stores.deviceClock(of: Self.b))
        #expect(rig.keys(Self.b) == ["tracker-share-\(Self.b)", "tracker-notif-seen-\(Self.b)"])
        #expect(rig.world.outbox.count(for: Self.b) == 1 && removals == 0, "the reminders are the account you're in's")
        #expect(rig.hasFile(Self.me) && rig.keys(Self.me).count == 5 && rig.world.store.trackers.count == 1)

        let before = rig.heard.count
        await rig.stores.forgetAccountOnDevice(Self.me)
        await rig.stores.forgetAccountOnDevice("")
        #expect(rig.heard.count == before && rig.hasFile(Self.me) && rig.keys(Self.me).count == 5)
        await rig.stores.forgetAccountOnDevice(Self.c)
        #expect(rig.keys(Self.c) == ["tracker-share-\(Self.c)", "tracker-notif-seen-\(Self.c)"])
    }

    // MARK: Its spaces

    /// What this device keeps of an account's spaces waits for it through a
    /// switch and goes when it does; the next one's are asked for as it arrives.
    @Test func theSpacesOfEachAccount() async throws {
        let theirs = "did:plc:other", device = await SpaceStoreTests.Rig(), spaces = device.store
        try await device.host.has(SpaceStoreTests.personalType, "self")
        try await device.other.has(SpaceStoreTests.groupType, "3kcrew")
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

        await rig.stores.forgetAccountOnDevice(Self.me)
        #expect(!kept(Self.me) && kept(theirs))
        await rig.stores.sessionEnded()
        #expect(spaces.status == .idle && spaces.groups.isEmpty && kept(theirs), "never signed out of here")

        await rig.stores.switchStores(to: theirs)
        #expect(spaces.status == .ready && spaces.groups.map(\.skey) == ["3kcrew"], "what was kept, at once")
        await rig.stores.resetAfterSignOut(carryOn: false)
        #expect(spaces.status == .idle && !kept(theirs))
    }

    /// The app opened while nothing could be reached: the spaces are asked
    /// about again once the session is confirmed.
    @Test func theSpacesAskedAgain() async throws {
        let device = await SpaceStoreTests.Rig(), spaces = device.store
        try await device.host.has(SpaceStoreTests.personalType, "self")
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
}
