// Who confirmed in a group, and who is asked for it (docs/ios/port/
// 02-store.md §2.23a; the web's `check-atgroups.mjs`, `membersRead`,
// `memberCount`, `joinState`): a launch asks the group and yourself, a screen
// that shows the members asks everyone, and nobody is said not to have
// confirmed who wasn't heard.

import Foundation
import Testing
@testable import TrackerKit

@MainActor struct AtGroupMembersTests {
    private nonisolated static let alex = GroupBackend.alex, blair = GroupBackend.blair, casey = GroupBackend.casey
    private nonisolated static let crew = GroupBackend.crew
    private nonisolated static let members = AtGroups.membersSpace(of: crew)!

    /// The store opened as alex, with the calls it made on the way.
    private static func launch(_ backend: GroupBackend, on rig: GroupRig? = nil) async -> GroupStoreRig {
        let signedIn: GroupRig = if let rig { rig } else { await GroupRig.signedIn(backend) }
        let rig = GroupStoreRig(signedIn)
        _ = backend.takeCalls()
        rig.start(alex)
        await rig.settle { rig.store.status == .ready }
        await rig.settle()
        return rig
    }

    /// Whose repos each read of the members space asked since last time,
    /// "everyone" for all of them.
    private static func takeAsked(_ backend: GroupBackend) -> [[String]] {
        defer { _ = backend.takeCalls() }
        return backend.calls.filter { $0.route == "read" && $0.body["space"] == .string(members) }
            .map { $0.body["dids"]?.arrayValue?.compactMap(\.stringValue) ?? ["everyone"] }
    }

    // MARK: A launch

    @Test func aLaunchAsksTheGroupAndYou() async throws {
        let backend = GroupBackend(), rig = await Self.launch(backend), store = rig.store
        #expect(Self.takeAsked(backend) == [[Self.crew, Self.alex]])
        let roster = try #require(store.groups[Self.crew]?.roster)
        #expect(roster.member(Self.alex)?.isConfirmed == true && roster.members.count == 2)
        #expect(roster.member(Self.blair).map(\.isConfirmed) == .some(nil) && !roster.hasAskedAll)
        #expect(AtGroupAbilities(roster: roster, did: Self.alex, group: Self.crew).admit, "and what alex may do there")
        #expect(store.groups[Self.crew]?.memberCount == nil, "nobody has counted them yet")

        await store.loadMemberCounts()
        #expect(Self.takeAsked(backend).contains(["everyone"]))
        #expect(store.groups[Self.crew]?.memberCount == 2 && store.groups[Self.crew]?.roster?.hasAskedAll == true)
        await store.loadMemberCounts()
        #expect(Self.takeAsked(backend).isEmpty, "counted already")
    }

    /// How many there were is kept, and stands until they are counted again.
    @Test func theNextLaunchHasTheCount() async {
        let backend = GroupBackend(), rig = await Self.launch(backend)
        await rig.store.loadMemberCounts()
        backend.edit { $0.put(AtGroups.membershipRecord(roles: ["member"], createdAt: GroupBackend.now), Self.members, Self.crew, AtGrp.membership, Self.casey) }
        rig.store.reset()
        let next = await Self.launch(backend, on: rig.rig)
        #expect(next.store.groups[Self.crew]?.memberCount == 2 && next.store.groups[Self.crew]?.roster?.members.count == 3)
        #expect(next.store.groups[Self.crew]?.roster?.hasAskedAll == false)
        #expect(next.kept()?.contains(Self.blair) == false, "never who they are")
    }

    /// Your own host says nothing: you are in it as far as anyone knows, and
    /// aren't asked to confirm what you may have.
    @Test func yourHostAway() async {
        let backend = GroupBackend()
        let rig = await GroupRig.signedIn(backend)
        backend.edit { $0.silent = [Self.alex] }
        let roster = try? await rig.service().rosterForYou(Self.crew)
        #expect(roster?.member(Self.alex).map(\.isConfirmed) == .some(nil) && roster?.members.count == 2)
        #expect(AtGroupPage.Standing(mine: true, roster: roster, did: Self.alex, pending: false, invited: false, joinPolicy: nil).isMember)
        // The group's is another matter.
        backend.edit { $0.silent = [Self.crew] }
        await #expect(throws: XRPCError.self) { try await rig.service().rosterForYou(Self.crew) }
    }

    @Test func letInButNotConfirmed() async {
        let backend = GroupBackend()
        backend.add("did:plc:hall", "hall.groups.test", "The Hall", .approval, members: [Self.alex: ["member"]], unconfirmed: [Self.alex])
        let rig = await GroupRig.signedIn(backend)
        let roster = try? await rig.service().rosterForYou("did:plc:hall")
        #expect(roster?.member(Self.alex)?.isConfirmed == false)
        #expect(AtGroupPage.Standing(mine: true, roster: roster, did: Self.alex, pending: false, invited: false, joinPolicy: nil).press == .confirm)
    }

    /// Someone let in from Notifications, before a screen that asks everyone:
    /// whether they wrote their side of it is as unknown as the others'.
    @Test func letInBeforeAnyoneWasAsked() async throws {
        let backend = AtGroupDeed.world(), rig = await Self.launch(backend), store = rig.store
        #expect(store.groups[Self.crew]?.roster?.hasAskedAll == false)
        #expect(await store.admit(Self.crew, Self.casey))
        let roster = try #require(store.groups[Self.crew]?.roster)
        #expect(roster.member(Self.casey).map(\.isConfirmed) == .some(nil))
        // Once everyone is, it is known that they haven't.
        await store.loadRoster(Self.crew)
        #expect(store.groups[Self.crew]?.roster?.member(Self.casey)?.isConfirmed == false)
    }

    /// The group's host hasn't heard that you confirmed, so it doesn't name you
    /// among those who wrote something. Your own repo has it.
    @Test func confirmedJustNow() async throws {
        let backend = GroupBackend(), rig = await GroupRig.signedIn(backend)
        backend.edit { $0.unheardOf = [Self.alex] }
        let roster = try await rig.service().roster(Self.crew)
        #expect(roster.member(Self.alex)?.isConfirmed == true && roster.confirmedCount == 2)
    }

    // MARK: Hosts that don't answer

    @Test func aMembersHostAway() async throws {
        let backend = GroupBackend(), rig = await Self.launch(backend), store = rig.store
        backend.edit { $0.silent = [Self.blair] }
        await store.loadRoster(Self.crew)
        var roster = try #require(store.groups[Self.crew]?.roster)
        #expect(roster.hasAskedAll && roster.isPartial && roster.member(Self.blair).map(\.isConfirmed) == .some(nil))
        #expect(store.groups[Self.crew]?.memberCount == 1)
        // Heard once, they stay confirmed through a silence.
        backend.edit { $0.silent = [] }
        await store.loadRoster(Self.crew)
        backend.edit { $0.silent = [Self.blair] }
        await store.loadRoster(Self.crew)
        roster = try #require(store.groups[Self.crew]?.roster)
        #expect(roster.member(Self.blair)?.isConfirmed == true && roster.isPartial && store.groups[Self.crew]?.memberCount == 2)
    }

    /// A smaller read that was out while everyone was asked is the older one.
    @Test func everyoneWasAskedMeanwhile() async {
        let backend = GroupBackend(), rig = await GroupStoreRig.open(backend), store = rig.store
        let gate = backend.hold(AtGrp.confirmation)
        let own = Task { await store.loadOwnRoster(Self.crew) }
        await rig.settle { gate.isWaiting }
        backend.edit { $0.put(AtGroups.membershipRecord(roles: ["member"], createdAt: GroupBackend.now), Self.members, Self.crew, AtGrp.membership, Self.casey) }
        await store.loadRoster(Self.crew)
        gate.open()
        #expect(await own.value?.members.count == 3)
        #expect(store.groups[Self.crew]?.roster?.members.count == 3 && store.groups[Self.crew]?.roster?.hasAskedAll == true)
    }

    // MARK: How many

    /// What the web's `memberCount` and `membersRead` answer for the same
    /// entries (`src/utils/atgroups.js`).
    @Test func memberCount() {
        func entry(_ confirmed: [Bool?]?, all: Bool = false, last: Int? = nil) -> Int? {
            var entry = AtGroupEntry(did: Self.crew)
            entry.lastCount = last
            if let confirmed {
                var roster = AtGroupRoster(members: confirmed.enumerated().map { AtGroupMember(did: "did:plc:\($0.offset)", isConfirmed: $0.element) })
                roster.hasAskedAll = all
                entry.roster = roster
            }
            return entry.memberCount
        }
        #expect(entry(nil) == nil && entry(nil, last: 12) == 12)
        #expect(entry([true, true, false], all: true, last: 9) == 2)
        #expect(entry([true, nil, false], all: true) == 1)
        #expect(entry([true, nil, false], all: true, last: 2) == 2 && entry([true, nil, false], all: true, last: 9) == 2)
        #expect(entry([true, nil, nil]) == nil)
        #expect(entry([true, nil, nil], last: 3) == 3 && entry([true, nil, nil], last: 12) == 3 && entry([true, nil, nil], last: 0) == 1)
        #expect(entry([true]) == 1 && entry([]) == 0)
    }
}
