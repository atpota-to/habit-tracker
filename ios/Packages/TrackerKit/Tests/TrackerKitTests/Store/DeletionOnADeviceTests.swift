// Deleting an account's data, on a device with two accounts and nothing
// stubbed between the presses and the wire (docs/design/account-deletion.md
// §4, §7, §8, §16): what begins it, what holds still meanwhile, what Stop gives
// back, what is gone when it says Done, and what a device hears that was
// elsewhere. Whatever happens to `a`, `b` keeps everything.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

@MainActor @Suite struct DeletionOnADeviceTests {
    private nonisolated static let a = "did:plc:a", b = "did:plc:b"
    private static let number = TrackerCollection.number.nsid, entry = TrackerCollection.entry.nsid

    /// Signed in as both, the app in `a`; each holds a tracker and three
    /// entries at its host, and values under its name here.
    private func world(on device: AccountsWorld.Device? = nil, cut: CutStore.Cut? = nil) async -> AccountsWorld {
        let world = AccountsWorld(on: device, cut: cut)
        for did in [Self.a, Self.b] {
            let host = world.backend.host(did)
            host.put(Self.number, "one", ["$type": .string(Self.number), "name": "One", "createdAt": "2026-10-01T10:00:00.000Z"])
            for n in 1 ... 3 { host.put(Self.entry, "e\(n)", ["$type": .string(Self.entry), "value": 1, "date": .string("2026-10-0\(n)")]) }
            // Another app's, which is nobody's to delete.
            host.put("app.bsky.feed.post", "p", ["text": "hello"])
            world.device.store.kv.setString("{}", forKey: "tracker-share-\(did)")
        }
        await world.start()
        await world.signIn(Self.b)
        world.device.clock.advance(seconds: 1)
        await world.signIn(Self.a)
        await world.settle { world.store.status == .ready }
        world.store.persistNow()
        #expect(world.store.did == Self.a && world.store.trackers.count == 1)
        return world
    }

    private static let flag = DeletionFlag(handle: "a.test", total: 4)

    private func keys(_ world: AccountsWorld, of did: String) -> [String] {
        world.device.store.kv.keys.filter { $0.contains(did) }
    }

    /// `b` is as it was: at its host, here, and signed in.
    private func isBWhole(_ world: AccountsWorld, _ sourceLocation: SourceLocation = #_sourceLocation) async {
        #expect(world.backend.host(Self.b).held == ["app.bsky.feed.post", Self.entry, Self.number], sourceLocation: sourceLocation)
        #expect(keys(world, of: Self.b).contains("tracker-share-\(Self.b)"), sourceLocation: sourceLocation)
        #expect(world.device.tokens.token(for: Self.b) != nil && !world.backend.isEmptied(Self.b), sourceLocation: sourceLocation)
        #expect(world.auth.accounts.contains { $0.entry.did == Self.b && $0.signedIn }, sourceLocation: sourceLocation)
        #expect(FileManager.default.fileExists(atPath: world.device.store.files.snapshot(did: Self.b).path), sourceLocation: sourceLocation)
    }

    private func isAGone(_ world: AccountsWorld, _ sourceLocation: SourceLocation = #_sourceLocation) async {
        #expect(keys(world, of: Self.a).isEmpty, sourceLocation: sourceLocation)
        #expect(world.queued(Self.a).isEmpty && world.device.tokens.token(for: Self.a) == nil, sourceLocation: sourceLocation)
        #expect(!world.auth.accounts.contains { $0.entry.did == Self.a }, sourceLocation: sourceLocation)
        #expect(!FileManager.default.fileExists(atPath: world.device.store.files.snapshot(did: Self.a).path), sourceLocation: sourceLocation)
    }

    // MARK: From the button to Done

    @Test func fromConfirmToDone() async {
        let world = await world()
        #expect(await world.deletion.begin(Self.a, Self.flag) == nil)
        await world.settle { world.auth.marks.note != nil }
        #expect(world.backend.host(Self.a).held == ["app.bsky.feed.post"])
        #expect(world.backend.isEmptied(Self.a))
        let note = world.auth.marks.note
        #expect(note?.handle == "a.test" && note?.host == "pds.test" && note?.left.isNothing == true)
        await isAGone(world)
        // The app goes on as the other one behind the done page.
        #expect(world.auth.session?.did == Self.b && world.store.did == Self.b)
        await isBWhole(world)
        #expect(world.heard.suffix(2) == ["leaving \(Self.a) erased(inUse: true)", "arrived \(Self.b)"])
        // The note is there at the next launch, until it is read.
        let again = AccountsWorld(on: world.device, world.backend, launch: 1)
        #expect(again.auth.marks.note == note)
        again.deletion.finish()
        #expect(again.auth.marks.note == nil && AccountsWorld(on: world.device, world.backend, launch: 2).auth.marks.note == nil)
    }

    /// The done page is up while the next account's session is still being
    /// checked. By then nothing here names the one that went, so the page
    /// doesn't say that the app carries on as it.
    @Test func theNextAccountIsSlow() async {
        let world = await world()
        let gate = world.backend.holdRequest(1, as: Self.b)
        #expect(await world.deletion.begin(Self.a, Self.flag) == nil)
        await world.settle { world.auth.marks.note != nil && gate.isWaiting }
        await world.settle()
        #expect(gate.isWaiting && world.store.did == nil)
        #expect(world.auth.accounts.map(\.entry.did) == [Self.b])
        await isAGone(world)
        gate.open()
        await world.settle { world.store.did == Self.b && world.auth.session?.did == Self.b }
        #expect(world.auth.accounts.first(where: \.active)?.entry.did == Self.b)
        await isBWhole(world)
    }

    /// Nothing outside the device changes before the backend has said that it
    /// can finish (R2), and nothing begins on a word from before.
    @Test func nothingBeginsWithoutTheBackend() async {
        let world = await world()
        _ = world.backend.takeWrites()
        world.backend.setDeletes(false)
        #expect(await world.deletion.begin(Self.a, Self.flag) == .noAnswer)
        world.backend.setDeletes(true)
        world.backend.setDown(true)
        #expect(await world.deletion.begin(Self.a, Self.flag) == .noAnswer)
        world.backend.setDown(false)
        await world.settle()
        #expect(!world.auth.marks.isFlagged(Self.a) && world.store.did == Self.a && !world.deletion.isChecking)
        #expect(world.backend.takeWrites().isEmpty && world.backend.host(Self.a).held.count == 3)
    }

    /// Asked about `a`, and pressed when the app had gone on as `b`: nothing of
    /// either's goes.
    @Test func askedOfAnotherAccount() async {
        let world = await world()
        #expect(await world.auth.switchAccount(Self.b).ok)
        _ = world.backend.takeWrites()
        #expect(await world.deletion.begin(Self.a, Self.flag) == .dropped)
        await world.settle()
        #expect(world.auth.marks.flags.dids().isEmpty && world.auth.session?.did == Self.b && world.backend.takeWrites().isEmpty)
        #expect(world.backend.host(Self.a).held.count == 3)
        await isBWhole(world)
    }

    /// Keep it, pressed while the backend was still being asked.
    @Test func keptWhileItWasAsked() async {
        let world = await world(), deletion = world.deletion
        async let answer = deletion.begin(Self.a, Self.flag)
        while !deletion.isChecking { await Task.yield() }
        deletion.keep()
        #expect(await answer == .dropped)
        await world.settle()
        #expect(!world.auth.marks.isFlagged(Self.a) && world.store.did == Self.a && world.backend.host(Self.a).held.count == 3)
    }

    /// What the store was sending when it began has ended before the first
    /// record goes, so nothing it saves lands behind the deletion's back. A
    /// request that never ends holds the deletion ten seconds and no longer.
    @Test(arguments: [true, false]) func whatWasBeingSent(_ isAnswered: Bool) async {
        let world = await world(), gate = world.backend.holdWrite()
        world.create(.number, "two")
        async let sent: Void = world.store.flush()
        await world.settle { gate.isWaiting }
        async let begun = world.deletion.begin(Self.a, Self.flag)
        await world.settle()
        #expect(world.auth.marks.isFlagged(Self.a) && world.store.did == nil)
        #expect(!world.backend.takeWrites().contains { $0.contains("batch") }, "nothing goes while it is out")
        if isAnswered { gate.open() } else { world.timers.advance(by: .seconds(10)) }
        #expect(await begun == nil)
        await world.settle { world.auth.marks.note != nil }
        #expect(AccountDeletion.ours(world.backend.host(Self.a).held).isEmpty)
        await isAGone(world)
        await isBWhole(world)
        gate.open()
        await sent
        await isAGone(world)
    }

    /// A launch and a change of account never begin it, nor go on with it: the
    /// person is asked, and only a press does anything (R6).
    @Test func aRelaunchAsks() async {
        let world = await world()
        #expect(world.auth.marks.begin(Self.a, Self.flag))
        let next = AccountsWorld(on: world.device, world.backend, launch: 1)
        _ = next.backend.takeWrites()
        await next.start()
        await next.settle()
        #expect(next.auth.session?.did == Self.a && next.store.did == nil && next.store.trackers.isEmpty)
        next.deletion.attend()
        await next.settle()
        #expect(next.deletion.stage == .question && next.backend.takeWrites().isEmpty && next.backend.host(Self.a).held.count == 3)
        // The other account opens as ever, and coming back asks again.
        #expect(await next.auth.switchAccount(Self.b).ok)
        await next.follow()
        #expect(next.store.did == Self.b)
        #expect(await next.auth.switchAccount(Self.a).ok)
        await next.follow()
        next.deletion.attend()
        await next.settle()
        #expect(next.store.did == nil && next.deletion.stage == .question && next.backend.takeWrites().isEmpty)
        next.deletion.press(.goOn)
        await next.settle { next.auth.marks.note != nil }
        await isAGone(next)
        await isBWhole(next)
    }

    // MARK: While it goes on (§7)

    /// With the flag there nothing here reads or writes that account but the
    /// deletion: not a write, not a pass, not a load, not another launch's.
    @Test func theStoreHoldsStill() async {
        let world = await world()
        world.backend.refuseWrites(503)
        world.create(.number, "two")
        #expect(world.queued(Self.a) == ["put number/two"])
        #expect(world.auth.marks.begin(Self.a, Self.flag))
        _ = world.backend.takeWrites()
        world.backend.refuseWrites(nil)
        let reads = world.backend.host(Self.a).calls.count
        world.create(.number, "three")
        await world.store.flush()
        await world.store.load()
        await world.settle()
        #expect(world.queued(Self.a) == ["put number/two"], "nothing is queued, and nothing that was is sent")
        #expect(world.backend.takeWrites().isEmpty && world.backend.host(Self.a).calls.count == reads)
        #expect(world.snapshots.snapshot(did: Self.a)?.trackers?.map(\.rkey).contains("three") == false, "nor is it kept in the copy here")
        // Nor is it bound again by anything that asks for it.
        await world.signOut.closeForDeletion(Self.a)
        world.store.initialize(did: Self.a, handle: nil)
        #expect(world.store.did == nil)
    }

    // MARK: Stop

    /// Stop gives the account back with what is left of it, and what was never
    /// sent goes out after all.
    @Test func stopGivesItBack() async {
        let world = await world()
        world.backend.refuseWrites(503)
        world.create(.number, "two")
        await world.store.flush()
        world.backend.refuseWrites(nil)
        // The host answers nothing: the deletion halts, and the person stops it.
        world.backend.host(Self.a).fail("com.atproto.repo.applyWrites", with: XRPCError(status: 400, code: "RepoDeactivated", message: "no"))
        #expect(await world.deletion.begin(Self.a, Self.flag) == nil)
        await world.settle { world.deletion.stage == .halted(.deactivated) }
        #expect(world.store.did == nil && world.queued(Self.a) == ["put number/two"])
        #expect(await world.deletion.stop() == .stopped)
        await world.settle { world.store.status == .ready && world.queued(Self.a).isEmpty }
        #expect(world.store.did == Self.a && Set(world.store.trackers.map(\.rkey)) == ["one", "two"])
        #expect(!world.auth.marks.isFlagged(Self.a) && world.auth.marks.note == nil)
        #expect(world.backend.host(Self.a).record(Self.number, "two") != nil)
        await isBWhole(world)
    }

    /// Signed out of halfway and then taken off this device: that its deletion
    /// isn't finished is said first, and the second press takes the flag with
    /// the rest. Its host and our server hear nothing of it.
    @Test func anUnfinishedOneForgotten() async {
        let world = await world()
        world.backend.host(Self.a).fail("com.atproto.repo.applyWrites", with: XRPCError(status: 400, code: "RepoDeactivated", message: "no"))
        #expect(await world.deletion.begin(Self.a, Self.flag) == nil)
        await world.settle { world.deletion.stage == .halted(.deactivated) }
        #expect(await world.auth.logout() == SignOutResult(ok: true, next: Self.b))
        await world.follow()
        #expect(await world.auth.forgetAccount(Self.a) == .deleting && world.auth.marks.isFlagged(Self.a))
        _ = world.backend.takeWrites()
        #expect(await world.auth.forgetAccount(Self.a, losing: true) == .forgotten)
        await isAGone(world)
        await isBWhole(world)
        #expect(!world.auth.marks.isFlagged(Self.a) && world.auth.marks.note == nil && !world.backend.isEmptied(Self.a))
        #expect(world.backend.host(Self.a).held.count == 3 && world.backend.takeWrites().isEmpty)
    }

    /// The app moves to another account in the middle of it: the request under
    /// way ends, none follows, and nothing of `b` was touched.
    @Test func aSwitchStopsIt() async {
        let world = await world()
        let gate = world.backend.holdWrite()
        #expect(await world.deletion.begin(Self.a, Self.flag) == nil)
        await world.settle { gate.isWaiting }
        async let moved = world.auth.switchAccount(Self.b)
        await world.settle()
        #expect(world.auth.session?.did == Self.a, "it moves once the request that is out has ended")
        gate.open()
        #expect(await moved.ok)
        await world.follow()
        #expect(world.store.did == Self.b && world.auth.marks.isFlagged(Self.a) && !world.auth.marks.isFlagged(Self.b))
        #expect(world.backend.takeWrites().filter { $0.contains("batch") }.count == 1)
        #expect(!world.backend.isEmptied(Self.a) && world.backend.host(Self.b).held.count == 3)
        await world.settle()
        #expect(world.auth.marks.note == nil)
    }

    /// The same at every request a deletion makes, the server's call too:
    /// after the one that was out nothing more is asked for `a`, and `b`, whose
    /// stores the app is in by then, has lost nothing.
    @Test func aSwitchAtEachRequest() async {
        let whole = await world()
        let before = whole.backend.asked(as: Self.a)
        #expect(await whole.deletion.begin(Self.a, Self.flag) == nil)
        await whole.settle { whole.auth.marks.note != nil }
        let count = whole.backend.asked(as: Self.a) - before
        #expect(count > 5 && whole.auth.marks.note != nil)

        for n in 1 ... count {
            let world = await world()
            let gate = world.backend.holdRequest(n, as: Self.a)
            async let begun = world.deletion.begin(Self.a, Self.flag)
            await world.settle { gate.isWaiting }
            #expect(gate.isWaiting, "request \(n)")
            async let moved = world.auth.switchAccount(Self.b)
            await world.settle()
            let asked = world.backend.asked(as: Self.a)
            gate.open()
            #expect(await moved.ok, "request \(n)")
            _ = await begun
            await world.follow()
            await world.settle()
            #expect(world.store.did == Self.b && world.store.trackers.count == 1, "request \(n)")
            #expect(world.backend.asked(as: Self.a) == asked, "request \(n)")
            await isBWhole(world)
            if world.backend.isEmptied(Self.a) {
                // The server's call was the one that was out, and it worked.
                await isAGone(world)
                #expect(world.auth.marks.note != nil && !world.auth.marks.isFlagged(Self.a), "request \(n)")
            } else {
                #expect(world.auth.marks.note == nil && world.device.tokens.token(for: Self.a) != nil, "request \(n)")
            }
        }
    }

    /// "Delete it all" pressed while the app was already on its way to another
    /// account: nothing begins, in either of them.
    @Test func pressedDuringASwitch() async {
        let world = await world()
        let gate = world.backend.holdRequest(1, as: Self.b)
        async let moved = world.auth.switchAccount(Self.b)
        await world.settle { gate.isWaiting }
        #expect(gate.isWaiting && world.auth.session?.did == Self.a)
        _ = world.backend.takeWrites()
        async let begun = world.deletion.begin(Self.a, Self.flag)
        await world.settle()
        gate.open()
        #expect(await moved.ok)
        #expect(await begun == .dropped)
        await world.follow()
        #expect(!world.auth.marks.isFlagged(Self.a) && !world.auth.marks.isFlagged(Self.b))
        #expect(world.store.did == Self.b && world.store.trackers.count == 1)
        #expect(world.backend.takeWrites().isEmpty && world.backend.host(Self.a).held.count == 3)
        await isBWhole(world)
    }

    /// Every request a deletion makes is made with its own account's session,
    /// whichever account the app is in when it goes out.
    @Test func everyRequestGoesAsItsAccount() async {
        let world = await world(), client = world.client, kv = world.device.store.kv, clock = world.device.clock
        #expect(world.auth.marks.begin(Self.a, Self.flag))
        #expect(await world.auth.switchAccount(Self.b).ok)
        await world.follow()
        let before = world.backend.asked(as: Self.b)
        let runner = AccountDeletionRunner(.live(
            did: Self.a, client: client, people: IdentityService(hosts: HostSettings(kv: kv), transport: world.net),
            spaces: SpaceService(agent: client.agent(as: Self.a), client: client, cache: SpaceSupportCache(kv: kv) { clock.now() },
                                 ids: SequenceIDSource(startMicros: 1_792_351_300_000_000, opPrefix: "op-x-"), clock: clock),
            flags: world.auth.marks.flags, isOnline: { true }, knownSpaces: { [] }, held: { await $0() }, now: { clock.now() },
            sleep: { _ in try await Task.sleep(for: .milliseconds(1)) })) { _, _ in }
        _ = await runner.run()
        #expect(world.backend.host(Self.a).held == ["app.bsky.feed.post"] && world.backend.asked(as: Self.b) == before)
        // Nobody could say whether it has private spaces, so its account isn't let go of.
        #expect(!world.backend.isEmptied(Self.a) && world.auth.marks.isFlagged(Self.a) && world.auth.marks.note == nil)
        await isBWhole(world)
    }

    // MARK: An answer that was lost (§4.6)

    private static let plan = DeletionPlan(host: "pds.test", left: .init(records: .refused, count: 2))

    /// The server let go of the account and the app closed before it heard:
    /// the next launch hears it from the session check, clears the device and
    /// says Done, with no press, and what the call was made with is on it.
    @Test func theAnswerWasLost() async {
        let world = await world()
        #expect(world.auth.marks.begin(Self.a, Self.flag))
        world.auth.marks.flags.update(Self.a) { $0.plan = Self.plan }
        world.backend.empty(Self.a)
        let next = AccountsWorld(on: world.device, world.backend, launch: 1)
        await next.start()
        await next.settle()
        #expect(next.auth.marks.note?.handle == "a.test" && next.auth.session?.did == Self.b && next.store.did == Self.b)
        #expect(next.auth.marks.note?.host == "pds.test" && next.auth.marks.note?.left == Self.plan.left)
        await isAGone(next)
        await isBWhole(next)
    }

    /// Begun here and finished from another device, before this one had made
    /// the call: cleared here too, and said as what another device did. There
    /// is no done page, since what is left at the host isn't known.
    @Test(arguments: [false, true])
    func anotherDeviceFinishedFirst(_ isReadable: Bool) async {
        let world = await world()
        #expect(world.auth.marks.begin(Self.a, Self.flag))
        if !isReadable { world.device.store.kv.setString("{", forKey: DeletionFlags.key(did: Self.a)) }
        world.backend.empty(Self.a)
        let next = AccountsWorld(on: world.device, world.backend, launch: 1)
        await next.start()
        await next.settle { !next.toasts.toasts.isEmpty }
        #expect(next.auth.marks.note == nil && !next.auth.marks.isFlagged(Self.a) && next.auth.marks.stuck == nil)
        #expect(next.toasts.toasts.contains { $0.message.contains("a.test") } && next.store.did == Self.b)
        await isAGone(next)
        await isBWhole(next)
    }

    /// The account's place on the list goes before its session: closed between
    /// the two, the next launch asks about it again. A place alone nothing clears.
    @Test func theSessionGoesLast() async {
        let tokens = InMemorySessionTokenStore(), kept = MemoryKeyValueStore()
        tokens.setToken("t", for: Self.a)
        AccountList.writeAccounts(kept, [AccountEntry(did: Self.a, handle: "a.test")])
        let held = Mutex<[Bool]>([])
        let kv = WatchedStore(kv: kept) { key in
            if key == AccountList.key { held.withLock { $0.append(tokens.token(for: Self.a) != nil) } }
        }
        let client = BFFClient(config: BFFRig.config(), transport: MockTransport(), tokens: tokens, kv: kv, isKnownOffline: { false })
        #expect(await client.eraseAccount(Self.a))
        #expect(held.withLock { $0 } == [true] && tokens.token(for: Self.a) == nil && AccountList.readAccounts(kept).isEmpty)
    }

    /// The app closed anywhere in the Device state: the launch finishes it
    /// before anything else, without a network, and only then says Done.
    @Test func closedWhileItCleared() async {
        let world = await world(), flags = world.auth.marks.flags
        #expect(world.auth.marks.begin(Self.a, Self.flag))
        flags.update(Self.a) { $0.device = DeletionNote($0, plan: .init(host: "pds.test"), answer: nil) }
        world.device.reach.set(false)
        #expect(flags.note() == nil, "it isn't said before the device is clear")
        let next = AccountsWorld(on: world.device, world.backend, launch: 1)
        await next.start()
        await next.settle()
        #expect(next.auth.marks.note?.host == "pds.test" && !next.auth.marks.isFlagged(Self.a))
        await isAGone(next)
        #expect(keys(next, of: Self.b).contains("tracker-share-\(Self.b)") && next.device.tokens.token(for: Self.b) != nil)
    }

    /// A value this device won't let go of: it isn't Done, and the session and
    /// the account's place on the list stay, so it is met again. Once the value
    /// goes, the same press finishes it.
    @Test func aDeviceThatWontLetGo() async {
        let cut = CutStore.Cut(), world = await world(cut: cut)
        #expect(world.auth.marks.begin(Self.a, Self.flag))
        world.auth.marks.flags.update(Self.a) { $0.device = DeletionNote($0, plan: .init(host: "pds.test"), answer: nil) }
        let stuck = "tracker-share-\(Self.a)"
        cut.stick(stuck)
        for _ in 0 ..< 2 {
            #expect(await !world.auth.clearDevice(of: Self.a))
            #expect(world.auth.marks.note == nil && world.auth.marks.isFlagged(Self.a) && world.auth.marks.stuck == Self.a)
            #expect(keys(world, of: Self.a).contains(stuck) && world.device.tokens.token(for: Self.a) != nil)
            #expect(world.auth.accounts.contains { $0.entry.did == Self.a })
            await isBWhole(world)
        }
        cut.stick(nil)
        #expect(await world.auth.clearDevice(of: Self.a))
        #expect(world.auth.marks.note?.host == "pds.test" && world.auth.marks.stuck == nil && !world.auth.marks.isFlagged(Self.a))
        await isAGone(world)
        await isBWhole(world)
    }

    /// The same after each value of the Device state that was written or
    /// removed: Done is never there before all of it is gone, and the launch
    /// after goes on from wherever it was.
    @Test func closedAfterEachOfItsKeys() async {
        var changes = 0, isWhole = false
        while !isWhole, changes < 60 {
            let cut = CutStore.Cut(), world = await world(cut: cut)
            #expect(world.auth.marks.begin(Self.a, Self.flag))
            world.auth.marks.flags.update(Self.a) { $0.device = DeletionNote($0, plan: .init(host: "pds.test"), answer: nil) }
            world.device.reach.set(false)
            cut.after(changes)
            _ = await world.auth.clearDevice(of: Self.a)
            isWhole = !cut.isClosed
            let isSaid = DeletionFlags(kv: world.device.store.kv).note() != nil, left = keys(world, of: Self.a).filter { $0 != DeletionFlags.key(did: Self.a) }
            #expect(!isSaid || left.isEmpty, "Done is there after \(changes) with \(left)")
            #expect(isSaid || DeletionFlags(kv: world.device.store.kv).isFlagged(Self.a), "nobody would finish it after \(changes)")

            let next = AccountsWorld(on: world.device, world.backend, launch: 1)
            await next.start()
            await next.settle()
            #expect(next.auth.marks.note?.host == "pds.test" && !next.auth.marks.isFlagged(Self.a), "after \(changes)")
            await isAGone(next)
            #expect(keys(next, of: Self.b).contains("tracker-share-\(Self.b)") && next.device.tokens.token(for: Self.b) != nil)
            changes += 1
        }
        #expect(isWhole && changes > 5)
    }

    // MARK: Deleted from another device (§4.6)

    /// With no flag here: said once, and everything of it goes from this device
    /// too, wherever the word comes: at a launch, from a call that was refused,
    /// at a change of account, and in the check of the accounts not in use.
    enum Place: CaseIterable { case launch, refusedCall, change, otherAccounts }

    @Test(arguments: Place.allCases)
    func deletedElsewhere(_ place: Place) async {
        var world = await world()
        if place == .change || place == .otherAccounts {
            #expect(await world.auth.switchAccount(Self.b).ok)
            await world.follow()
            await world.settle { world.store.status == .ready }
        }
        world.backend.empty(Self.a)
        switch place {
        case .launch:
            world = AccountsWorld(on: world.device, world.backend, launch: 1)
            await world.start()
        case .refusedCall:
            world.create(.number, "two")
            await world.store.flush()
        case .change: #expect(await world.auth.switchAccount(Self.a).ok == false)
        case .otherAccounts: await world.auth.checkAccounts()
        }
        await world.follow()
        await world.settle { world.toasts.toasts.contains { $0.message.contains("a.test") } }
        #expect(world.auth.session?.did == Self.b && world.store.did == Self.b && !world.auth.needsSignIn)
        #expect(world.auth.marks.note == nil && !world.auth.marks.isFlagged(Self.a), "this device deleted nothing")
        await isAGone(world)
        await isBWhole(world)
    }

    /// The same words from anywhere else mean nothing: a host's own error comes
    /// through the proxy, and could say anything.
    @Test func onlyTheSessionCheckIsBelieved() async {
        let world = await world()
        world.create(.number, "two")
        world.backend.host(Self.a).fail("com.atproto.repo.putRecord", with: XRPCError(status: 401, code: "DATA_DELETED", message: "deleted"))
        await world.store.flush()
        await world.settle()
        #expect(world.auth.session?.did == Self.a && world.store.did == Self.a && world.device.tokens.token(for: Self.a) != nil)
        #expect(keys(world, of: Self.a).contains("tracker-share-\(Self.a)"))
    }

    // MARK: Signed in again (§4.6)

    /// A device that was signed out when the account was emptied kept its queue.
    /// The first pass after a sign-in asks the host first, and sends nothing to
    /// an account that holds nothing of the app's.
    @Test func aQueueForAnEmptiedAccount() async {
        let world = await world()
        await queueAndSignOut(world)
        for (collection, rkey) in [(Self.number, "one"), (Self.entry, "e1"), (Self.entry, "e2"), (Self.entry, "e3")] {
            world.backend.host(Self.a).remove(collection, rkey)
        }
        await world.signIn(Self.a)
        await world.settle { world.queued(Self.a).isEmpty }
        #expect(world.backend.host(Self.a).held == ["app.bsky.feed.post"] && world.backend.takeWrites().isEmpty)
        #expect(world.toasts.toasts.contains { $0.message == AccountDeletionWords.emptied(1, locale: world.device.clock.locale) })
        await world.settle { world.store.trackers.isEmpty }
    }

    /// An account that holds something, or whose first run is what waits, is
    /// sent what waited.
    @Test(arguments: [false, true])
    func aQueueForAnAccountThatIsThere(isFirstRun: Bool) async {
        let world = await world()
        await queueAndSignOut(world, firstRun: isFirstRun)
        if isFirstRun {
            for (collection, rkey) in [(Self.number, "one"), (Self.entry, "e1"), (Self.entry, "e2"), (Self.entry, "e3")] {
                world.backend.host(Self.a).remove(collection, rkey)
            }
        }
        await world.signIn(Self.a)
        await world.settle { world.queued(Self.a).isEmpty }
        #expect(world.backend.host(Self.a).record(Self.number, "two") != nil)
    }

    /// No answer from the host: the queue waits, as being offline does, and the
    /// question is still there at the next launch.
    @Test func aQueueWithNoAnswer() async {
        let world = await world()
        await queueAndSignOut(world)
        for _ in 0 ..< 20 { world.backend.host(Self.a).fail("com.atproto.repo.describeRepo", with: XRPCError(status: 502, code: nil, message: "down")) }
        await world.signIn(Self.a)
        await world.settle()
        #expect(world.queued(Self.a) == ["put number/two"] && world.backend.takeWrites().isEmpty)
        let next = AccountsWorld(on: world.device, world.backend, launch: 1)
        await next.start()
        await next.follow()
        await next.settle()
        #expect(next.queued(Self.a) == ["put number/two"] && next.backend.takeWrites().isEmpty)
    }

    private func queueAndSignOut(_ world: AccountsWorld, firstRun: Bool = false) async {
        world.backend.refuseWrites(503)
        world.create(.number, "two")
        if firstRun { world.store.enqueuePut(.preferences, "self", ["$type": .string(TrackerCollection.preferences.nsid)]) }
        #expect(await world.auth.logout().ok)
        await world.follow()
        world.backend.refuseWrites(nil)
        _ = world.backend.takeWrites()
        #expect(world.store.did == Self.b)
    }
}

/// Says which value is being written, before it is.
private struct WatchedStore: KeyValueStore {
    let kv: MemoryKeyValueStore
    let writing: @Sendable (_ key: String) -> Void

    func string(forKey key: String) -> String? { kv.string(forKey: key) }
    func data(forKey key: String) -> Data? { kv.data(forKey: key) }
    func setString(_ value: String?, forKey key: String) {
        writing(key)
        kv.setString(value, forKey: key)
    }
    func setData(_ value: Data?, forKey key: String) {
        writing(key)
        kv.setData(value, forKey: key)
    }
    func removeAll(withPrefix prefix: String) { for key in keys(withPrefix: prefix) { setString(nil, forKey: key) } }
    func keys(withPrefix prefix: String) -> [String] { kv.keys(withPrefix: prefix) }
}
