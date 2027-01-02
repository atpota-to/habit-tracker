// 13-screens-social-you.md §6.10: Groups and challenges' Groups, its invites,
// Find a group and Join a group.

import Foundation
import Testing
@testable import TrackerKit

private typealias Rig = AtGroupPageRig
private let me = Rig.me, crew = Rig.crew, walkers = Rig.walkers

@MainActor struct AtGroupsListModelTests {
    private func open(_ at: AtGroupPageRig) async -> AtGroupsListModel {
        let list = AtGroupsListModel(at.cx)
        list.start()
        await at.settle()
        return list
    }

    private func rows(_ list: AtGroupsListModel) -> [AtGroupsListModel.Row] {
        if case .rows(let rows) = list.body { rows } else { [] }
    }

    @Test func yoursAndWhatYouAreInvitedTo() async throws {
        let backend = Rig.crew()
        backend.invite(me, to: walkers, message: "Come and walk")
        let at = try await Rig.open(backend)
        let list = AtGroupsListModel(at.cx)
        #expect(list.isShown && !list.needsGrant)
        // How many are in it is read as the page opens.
        #expect(rows(list).map(\.line) == ["Admin"])
        list.start()
        await at.settle()
        at.set { $0.profile?.about?.avatar = ["ref": ["$link": "bafkpic"]] }
        #expect(rows(list) == [.init(did: crew, ref: "crew.groups.test", name: "The Crew", avatarCid: "bafkpic", line: "Admin · 2 members")])
        let invite = try #require(list.invites.first)
        #expect(list.invites.count == 1 && invite.did == walkers && invite.name == "Walkers" && invite.line == "Invited you: Come and walk")

        // Before its profile is in, a row says what it can.
        at.set { ($0.handle, $0.profile) = (nil, nil) }
        #expect(rows(list).first?.name == "A group" && rows(list).first?.ref == crew)
        at.groups.update { $0.hasGrant = false }
        #expect(list.needsGrant)
        list.stop()
    }

    @Test func oneYouHaventConfirmed() async throws {
        let at = try await Rig.open(Rig.crew(["member"], unconfirmed: true))
        at.groups.update { $0.mine = [crew] }
        await at.groups.loadRoster(crew)
        #expect(rows(AtGroupsListModel(at.cx)).first?.line == "Let you in: confirm it")
    }

    /// What you had in it is deleted, and your host may list its space as
    /// before: the group isn't one of yours again for that.
    @Test func notOneYouLeft() async throws {
        let backend = Rig.crew()
        backend.edit { $0.listsEmptied = true }
        let at = try await Rig.open(backend)
        let list = await open(at)
        #expect(rows(list).map(\.did) == [crew])
        #expect(await at.groups.leave(crew))
        #expect(rows(list).isEmpty)
        await at.settle()
        await list.refresh()
        await at.settle()
        #expect(at.groups.mine == [crew] && list.body == .none)
        // Back in it, from another device.
        at.backend.edit {
            $0.put(AtGroups.membershipRecord(roles: ["member"], createdAt: GroupBackend.now), AtGroups.membersSpace(of: crew)!, crew, AtGrp.membership, me)
        }
        await list.refresh()
        await at.settle()
        #expect(rows(list).map(\.did) == [crew])
    }

    /// It was read at sign-in, and is read again as the page opens.
    @Test func readsAgainAsItOpens() async throws {
        let at = try await Rig.open(Rig.crew([]))
        let list = AtGroupsListModel(at.cx)
        #expect(list.body == .none && list.invites.isEmpty)
        at.backend.invite(me, to: walkers)
        _ = at.backend.takeCalls()
        list.start()
        list.start()
        await at.settle()
        #expect(list.invites.map(\.did) == [walkers])
        list.stop()
        at.backend.invite(me, to: crew)
        await list.refresh()
        #expect(Set(list.invites.map(\.did)) == [walkers, crew])
    }

    @Test func whereItStandsWithNone() async throws {
        let at = try await Rig.open(Rig.crew([]))
        let list = AtGroupsListModel(at.cx)
        func set(_ status: AtGroupStore.Status) { at.groups.update { $0.status = status } }
        set(.idle)
        #expect(!list.isShown)
        set(.off)
        #expect(!list.isShown)
        set(.waiting)
        #expect(list.isShown && list.body == .loading)
        set(.loading)
        #expect(list.body == .loading)
        set(.error)
        #expect(list.body == .failed)
        set(.ready)
        #expect(list.body == .none)
        // With no signal nothing is on its way, and "loading" would stay up.
        await at.social.set(online: false)
        set(.waiting)
        #expect(list.body == .failed)
        // Whatever is held shows, however the last read went.
        at.groups.update { ($0.mine, $0.status) = ([crew], .error) }
        #expect(rows(list).map(\.did) == [crew])
    }

    // MARK: Find a group

    @Test func groupsToFind() async throws {
        let backend = Rig.crew()
        backend.edit { state in
            for did in state.groups.keys { state.groups[did]?.isListed = true }
        }
        let at = try await Rig.open(backend)
        let gate = at.backend.hold("declared")
        let list = AtGroupsListModel(at.cx)
        list.start()
        await at.settle()
        #expect(list.found.isEmpty)
        gate.open()
        await at.settle()
        // Never one of yours.
        #expect(list.found == [.init(did: walkers, ref: "walkers.groups.test", name: "Walkers", avatarCid: nil, line: "Open to join")])
        // Reading them again leaves them up.
        let again = at.backend.hold("declared")
        let refresh = Task { await list.refresh() }
        await at.settle()
        #expect(at.groups.discover.state == .loading && list.found.count == 1)
        again.open()
        await refresh.value

        // Nor one you blocked, or that asked you in.
        at.social.store.blockUser(walkers)
        #expect(list.found.isEmpty)
        list.stop()
    }

    @Test func aFewAtMost() async throws {
        let backend = Rig.crew([])
        for i in 1 ... 10 { backend.add("did:plc:g\(i)", "g\(i).groups.test", "Group \(i)", .open, members: [:]) }
        backend.edit { state in
            for i in 1 ... 10 { state.groups["did:plc:g\(i)"]?.isListed = true }
        }
        let at = try await Rig.open(backend)
        let list = await open(at)
        #expect(at.groups.discover.list.count > 8 && list.found.count == 8)
        list.stop()
    }

    // MARK: Join a group

    @Test func opensAGroupByItsHandle() async throws {
        let at = try await Rig.open()
        let list = AtGroupsListModel(at.cx)
        list.isJoining = true
        #expect(list.problem == nil)
        #expect(list.openTyped() == nil && list.problem == "Type the group’s handle." && list.isJoining)
        // It is said for what is typed now, once it was tried.
        list.typed = "crew"
        #expect(list.problem == "A handle looks like crew.groups.example.com." && list.openTyped() == nil)
        list.typed = " @Walkers.Groups.test "
        #expect(list.problem == nil && list.openTyped() == "walkers.groups.test")
        #expect(!list.isJoining && list.typed.isEmpty && list.problem == nil)
    }

    // MARK: Another account

    @Test func anotherAccountHasItsOwn() async throws {
        let backend = Rig.crew()
        backend.invite(me, to: walkers)
        backend.edit { $0.groups[walkers]?.isListed = true }
        let at = try await Rig.open(backend)
        let gate = at.backend.hold("read", as: me)
        let list = AtGroupsListModel(at.cx)
        list.start()
        await at.settle()
        #expect(rows(list).count == 1 && list.invites.count == 1)
        await at.change()
        #expect(list.body == .none && list.invites.isEmpty)
        gate.open()
        await at.settle()
        #expect(list.body == .none && list.invites.isEmpty && list.found.map(\.did) == [walkers])
        list.stop()
    }
}
