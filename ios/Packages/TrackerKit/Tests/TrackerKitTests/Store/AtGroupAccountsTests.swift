// The groups of several accounts on one device, end to end (docs/ios/port/
// 02-store.md §3.7, §3.8, §3.10; docs/design/account-deletion.md §8.2): what
// this device keeps of them through a switch, a sign-out, an account forgotten
// or deleted, and a launch with no signal, over `AccountsWorld`.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct AtGroupAccountsTests {
    private static let alex = GroupBackend.alex, blair = GroupBackend.blair
    private static let crew = GroupBackend.crew, walkers = GroupBackend.walkers

    private func kept(_ world: AccountsWorld, _ did: String) -> String? {
        world.device.store.kv.string(forKey: AtGroupStore.cacheKey(did))
    }

    private func rows(_ world: AccountsWorld) -> [String] {
        world.notifications.items.map { "\($0["type"]?.stringValue ?? "") \($0["actor_did"]?.stringValue ?? "")" }
    }

    /// Blair signed in, then Alex, whom the Walkers invite.
    private func world(_ groups: GroupBackend = GroupBackend()) async -> AccountsWorld {
        let world = AccountsWorld(AccountsWorld.Backend(groups: groups)), preferences = TrackerCollection.preferences.nsid
        for did in [Self.alex, Self.blair] {
            world.backend.allowSpaces(did)
            world.backend.host(did).put(preferences, "self", ["$type": .string(preferences), "onboardedAt": "2026-10-01T10:00:00.000Z"])
        }
        world.backend.groups?.invite(Self.alex, to: Self.walkers)
        await world.start()
        await world.signIn(Self.blair)
        await world.settle { world.groups.status == .ready && world.groups.groups[Self.crew]?.rosterState == .ready }
        #expect(world.groups.mine == [Self.crew] && rows(world).isEmpty)
        world.device.clock.advance(seconds: 1)
        await world.signIn(Self.alex)
        await world.settle { world.groups.status == .ready && world.groups.groups[Self.crew]?.rosterState == .ready && world.store.status == .ready }
        #expect(world.groups.invites.map(\.group) == [Self.walkers] && rows(world) == ["group_invite did:plc:walkers"])
        return world
    }

    /// A switch keeps what was kept, shows nothing of it to the next account,
    /// and has it in place the moment the first one is back.
    @Test func throughASwitch() async throws {
        let world = await world(), before = try #require(kept(world, Self.alex))
        #expect(await world.auth.switchAccount(Self.blair).ok)
        #expect(world.groups.invites.isEmpty && rows(world).isEmpty)
        await world.follow()
        await world.settle { world.groups.status == .ready }
        #expect(world.groups.invites.isEmpty && kept(world, Self.alex) == before && kept(world, Self.blair) != nil)
        #expect(world.backend.groups?.calls.allSatisfy { $0.did == Self.alex || $0.did == Self.blair } == true)

        _ = world.backend.groups?.takeCalls()
        let gate = world.backend.holdRequest(1, as: Self.alex)
        async let back = world.auth.switchAccount(Self.alex)
        await world.settle { gate.isWaiting }
        #expect(world.backend.groups?.calls.isEmpty == true)
        gate.open()
        #expect(await back.ok)
        #expect(world.groups.mine == [Self.crew] && world.groups.groups[Self.crew]?.profile?.about?.displayName == "The Crew")
        await world.follow()
        await world.settle { world.groups.status == .ready && !world.groups.invites.isEmpty }
        #expect(rows(world) == ["group_invite did:plc:walkers"])
    }

    /// Signed out, nothing of them stays, and the app goes on as the other one.
    @Test func throughASignOut() async {
        let world = await world()
        #expect(await world.auth.logout() == SignOutResult(ok: true, next: Self.blair))
        await world.follow()
        await world.settle { world.groups.status == .ready }
        #expect(kept(world, Self.alex) == nil && kept(world, Self.blair) != nil && rows(world).isEmpty)
        #expect(world.groups.groups[Self.crew]?.roster?.member(Self.blair) != nil)
        #expect(await world.auth.logout().ok)
        await world.follow()
        #expect(world.groups.status == .idle && world.groups.mine.isEmpty && kept(world, Self.blair) == nil)
        #expect(world.device.store.kv.keys.filter { $0.hasPrefix("tracker-groups-") } == [])
    }

    @Test func oneForgotten() async {
        let world = await world()
        #expect(await world.auth.signOutAccount(Self.blair).ok)
        #expect(await world.auth.forgetAccount(Self.blair) == .forgotten)
        await world.settle()
        #expect(kept(world, Self.blair) == nil && kept(world, Self.alex) != nil)
        #expect(world.groups.mine == [Self.crew] && world.groups.status == .ready && rows(world) == ["group_invite did:plc:walkers"])
    }

    /// The server ended the session: the groups go with what else is shown, and
    /// what was kept waits for the account to sign in again.
    @Test func aSessionThatEnded() async {
        let world = await world(), before = kept(world, Self.alex)
        await world.signOut.sessionEnded()
        #expect(world.groups.status == .idle && world.groups.mine.isEmpty && rows(world).isEmpty && kept(world, Self.alex) == before)
    }

    /// Delete account, from its button to Done: nothing of a group is asked for
    /// or kept once it begins, and the groups are still there for the other.
    @Test func oneDeleted() async throws {
        let world = await world(), groups = try #require(world.backend.groups)
        let gate = groups.hold("read", as: Self.alex)
        async let late = world.groups.loadRoster(Self.crew)
        await world.settle { gate.isWaiting }
        _ = groups.takeCalls()
        #expect(await world.deletion.begin(Self.alex, DeletionFlag(handle: "alex.test", total: 1)) == nil)
        gate.open()
        #expect(await late == nil)
        await world.settle { world.auth.marks.note != nil && world.auth.session?.did == Self.blair }
        await world.follow()
        await world.settle { world.groups.status == .ready }
        #expect(kept(world, Self.alex) == nil && kept(world, Self.blair) != nil && world.groups.invites.isEmpty && rows(world).isEmpty)
        #expect(world.device.store.kv.keys.filter { $0.contains(Self.alex) } == [])
    }

    // MARK: What the sign-in holds

    /// A sign-in from before groups were on, made again as the page asks, with
    /// the network there all along: what it holds now counts at once.
    @Test func signedInAgainForThem() async throws {
        let backend = GroupBackend()
        backend.edit { $0.capabilities["groupGrant"] = false }
        let world = await world(backend)
        #expect(!world.groups.hasGrant)
        backend.edit { $0.capabilities["groupGrant"] = true }
        await world.signIn(Self.alex)
        await world.settle { world.groups.hasGrant }
        await world.settle { world.groups.status == .ready }
        #expect(world.groups.mine == [Self.crew])
        // The same answer again begins nothing.
        await world.settle()
        _ = backend.takeCalls()
        await world.auth.revalidate()
        await world.settle()
        #expect(backend.calls.isEmpty)
    }

    /// The server says it while the app is open: a check of the session is enough.
    @Test func theServerLearnsThem() async throws {
        let backend = GroupBackend(), world = await world(backend)
        for hasGroups in [false, true] {
            backend.edit { $0.capabilities["groups"] = .bool(hasGroups) }
            await world.auth.revalidate()
            await world.settle { world.groups.status == (hasGroups ? .ready : .off) }
        }
        #expect(world.groups.mine == [Self.crew])
    }

    // MARK: With no signal

    /// The app opened on a train: the groups of last time are there, nothing
    /// says they are off or that there are none, and what is new comes with the
    /// signal, once.
    @Test func openedWithNoSignal() async throws {
        let first = await world(), groups = try #require(first.backend.groups)
        #expect(await first.groups.setListed(Self.crew, true) == false, "not signed in as it")
        let device = first.device
        device.reach.set(false)
        let world = AccountsWorld(on: device, first.backend, launch: 1)
        _ = groups.takeCalls()
        await world.start()
        #expect(world.auth.session?.did == Self.alex && world.store.did == Self.alex)
        await world.settle { world.groups.invitesState == .error }
        #expect(world.groups.mine == [Self.crew] && world.groups.status == .ready && world.groups.reason == nil)
        #expect(world.groups.groups[Self.crew]?.profile?.about?.displayName == "The Crew" && groups.calls.isEmpty)
        #expect(await world.groups.loadRoster(Self.crew) == nil)
        #expect(world.groups.groups[Self.crew]?.rosterState == .error)
        #expect(await !world.groups.leave(Self.crew))
        #expect(world.toasts.toasts.last?.message == "Couldn’t leave the group." && world.groups.mine == [Self.crew])

        await world.setOnline(true)
        await world.settle { !world.groups.invites.isEmpty && world.groups.groups[Self.crew]?.rosterState == .ready }
        #expect(world.groups.status == .ready && world.groups.invitesState == .ready && rows(world) == ["group_invite did:plc:walkers"])
        await world.settle()
        let lists = groups.takeCalls().filter { $0 == "alex proxy com.atproto.space.listSpaces" }
        #expect(lists.count == 1, "one read, whoever noticed the signal")
    }

    /// The same with nothing kept: not known isn't none.
    @Test func openedWithNoSignalAndNothingKept() async {
        let first = await world()
        first.device.reach.set(false)
        first.device.store.kv.setString(nil, forKey: AtGroupStore.cacheKey(Self.alex))
        let world = AccountsWorld(on: first.device, first.backend, launch: 1)
        await world.start()
        await world.settle { world.groups.status == .error }
        #expect(world.groups.mine.isEmpty && world.groups.reason == nil)
        await world.setOnline(true)
        await world.settle { world.groups.status == .ready && world.groups.mine == [Self.crew] }
    }
}
