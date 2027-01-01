// AtGroupStore, what it reads and keeps (docs/ios/port/02-store.md §1.17,
// §2.23a, §3.6, §3.8; 00-conventions.md C-292, C-296; `src/state/groupStore.js`).
// What it does in a group is `AtGroupActionsTests`', and what an account change
// does to it `AtGroupAccountsTests`'.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct AtGroupStoreTests {
    private static let alex = GroupBackend.alex, blair = GroupBackend.blair, casey = GroupBackend.casey
    private static let crew = GroupBackend.crew, walkers = GroupBackend.walkers, club = "did:plc:club"
    private static let read = "read", listSpaces = "com.atproto.space.listSpaces", hostInvites = "org.atgrp.internal.getActorInvites"

    /// The Crew, the Walkers and the Club, which decides who joins.
    private static func three(members: [String: [String]] = [:], unconfirmed: Set<String> = []) -> GroupBackend {
        let backend = GroupBackend()
        backend.add(club, "club.groups.test", "The Club", .approval, members: members, unconfirmed: unconfirmed)
        return backend
    }

    // MARK: Whether groups work here

    @Test func withNothingBehindIt() async {
        let store = AtGroupStore()
        await store.initialize(did: Self.alex)
        await store.refresh()
        await store.recheck()
        await store.cameToFront()
        #expect(store.status == .idle && store.mine.isEmpty && store.noticeRows.isEmpty)
        #expect(await store.join(Self.crew) == .failed)
        #expect(await store.loadProfile(Self.crew) == nil)
        await #expect(throws: XRPCError.self) { try await store.resolve("crew.groups.test") }
    }

    @Test func offWhereTheServerHasNone() async {
        for off: JSONObject in [["spaces": true], ["groups": true, "groupHost": "groups.test"]] {
            let backend = GroupBackend()
            backend.edit { $0.capabilities = off }
            let rig = await GroupStoreRig(GroupRig.signedIn(backend))
            rig.keep(#"{"mine":["did:plc:crew"]}"#)
            rig.start(Self.alex)
            #expect(rig.store.mine == [Self.crew], "what was kept shows until the server has said")
            await rig.settle { rig.store.status == .off }
            #expect(rig.store.reason == .backend && rig.store.mine.isEmpty)
            await rig.settle()
            #expect(backend.calls.isEmpty)
            #expect(rig.kept() != nil, "it may have them again")
        }
    }

    @Test func offWhereSpacesDont() async {
        let spaces = SpaceStore(), backend = GroupBackend()
        let rig = await GroupStoreRig(GroupRig.signedIn(backend), spaces: spaces)
        spaces.update { $0.status = .checking }
        rig.start(Self.alex)
        await rig.settle { rig.store.status == .waiting }
        await rig.settle()
        #expect(backend.calls.isEmpty, "it waits for the host's answer about them")
        // What an earlier launch heard is not this one's answer.
        spaces.update { $0.status = .unsupported }
        await rig.settle()
        #expect(rig.store.status == .waiting)
        spaces.update { $0.reason = .pds }
        await rig.settle { rig.store.status == .off }
        #expect(rig.store.reason == .pds && backend.calls.isEmpty)

        // The host learned them.
        spaces.update { $0.status = .ready; $0.supported = true; $0.reason = nil }
        await rig.settle { rig.store.status == .ready }
        #expect(rig.store.mine == [Self.crew] && rig.store.reason == nil)
    }

    /// Nobody said whether spaces work, which isn't a no.
    @Test func spacesNobodyAnsweredFor() async {
        for kept in [nil, #"{"mine":["did:plc:crew"]}"#] {
            let spaces = SpaceStore(), rig = await GroupStoreRig(GroupRig.signedIn(), spaces: spaces)
            if let kept { rig.keep(kept) }
            rig.start(Self.alex)
            spaces.update { $0.status = .unsupported; $0.error = "Offline"; $0.errorStatus = 502 }
            await rig.settle { rig.store.status == (kept == nil ? .error : .ready) }
            #expect(rig.store.reason == nil && rig.store.invitesState == .error && rig.store.mine == (kept == nil ? [] : [Self.crew]))
            spaces.update { $0.status = .ready; $0.supported = true; $0.error = nil; $0.errorStatus = nil }
            await rig.settle { rig.store.invitesState == .ready }
            #expect(rig.store.status == .ready && rig.store.mine == [Self.crew])
        }
    }

    @Test func theServerLearnsThem() async {
        let backend = GroupBackend()
        backend.edit { $0.capabilities = ["spaces": true] }
        let rig = await GroupStoreRig.open(backend)
        #expect(rig.store.status == .off)
        await rig.store.recheck()
        #expect(rig.store.status == .off && backend.calls.isEmpty)
        backend.edit { $0.capabilities = ["spaces": true, "groups": true, "groupGrant": false] }
        _ = await rig.rig.client.initialize()
        await rig.store.recheck()
        #expect(rig.store.status == .ready && rig.store.mine == [Self.crew])
        #expect(!rig.store.hasGrant, "a sign-in from before groups were on")
        #expect(rig.store.host == .absent, "nowhere to start one")
        #expect(!backend.calls.contains { $0.method == Self.hostInvites }, "and nobody to ask for its invites")
        // The same answer again reads nothing.
        _ = backend.takeCalls()
        await rig.store.recheck()
        #expect(backend.calls.isEmpty)
    }

    // MARK: What there is

    @Test func theGroupsAndTheirInvites() async throws {
        let backend = Self.three(members: [Self.alex: ["member"]]), old = "2026-10-01T09:00:00.000Z"
        let address = backend.invite(Self.alex, to: Self.walkers, message: "Come along", at: old)
        backend.invite(Self.alex, to: Self.crew)
        let rig = await GroupStoreRig.open(backend), store = rig.store
        #expect(store.status == .ready && store.hasGrant && store.host == .unread)
        #expect(store.mine == [Self.club, Self.crew])
        #expect(store.invites == [AtGroupInvite(group: Self.walkers, uri: address, message: "Come along", createdAt: old, handle: "walkers.groups.test", name: "")],
                "one of a group you're in is no news")
        #expect(store.invitesState == .ready)
        await rig.settle { store.groups[Self.walkers]?.profileState == .ready && store.groups[Self.club]?.rosterState == .ready }
        let crew = try #require(store.groups[Self.crew])
        #expect(crew.profile?.about?.displayName == "The Crew" && crew.profile?.config?.joinPolicy == "approval" && crew.profileState == .ready)
        #expect(crew.roster?.members.map(\.did).sorted() == [Self.alex, Self.blair] && crew.rosterState == .ready)
        #expect(store.groups[Self.walkers]?.handle == "walkers.groups.test", "the host said it")
        #expect(store.groups[Self.walkers]?.rosterState == .idle, "it isn't theirs to read")
        #expect(store.isKnown(Self.walkers) && !store.isKnown("did:plc:nobody"))
        #expect(rig.messages.isEmpty)
    }

    @Test func theInboxIsMadeOnce() async {
        let backend = GroupBackend(), inbox = AtGroups.inbox(of: Self.alex)!
        backend.edit { $0.spaces[inbox] = nil }
        backend.refuse("com.atproto.space.createSpace", 502, once: true)
        let rig = await GroupStoreRig.open(backend)
        #expect(rig.store.status == .ready, "without one the groups are read all the same")
        await rig.store.refresh()
        #expect(backend.read { $0.spaces[inbox] != nil }, "asked for again")
        _ = backend.takeCalls()
        await rig.store.refresh()
        #expect(!backend.takeCalls().contains("alex proxy com.atproto.space.createSpace"))
    }

    /// An invite is newest by its own time, whichever list it came from, and
    /// the inbox's words go over the host's.
    @Test func oneInviteOfEach() async {
        let backend = Self.three()
        backend.invite(Self.alex, to: Self.walkers, message: "First", at: "2026-10-01T09:00:00.000Z")
        backend.invite(Self.alex, to: Self.walkers, message: "Second", at: "2026-10-02T09:00:00.000Z")
        backend.invite(Self.alex, to: Self.club, at: "2026-10-03T09:00:00.000Z")
        let rig = await GroupStoreRig.open(backend), store = rig.store
        #expect(store.invites.map(\.group) == [Self.club, Self.walkers] && store.invites.last?.message == "Second")
        #expect(store.invites.allSatisfy { $0.uri != nil })

        // The inbox can't be read: what it held is kept, and what the host has is there too.
        let before = store.invites
        backend.refuse(Self.read, 502)
        await store.refresh()
        #expect(store.invites.map(\.group) == before.map(\.group) && store.invites.map(\.uri) == before.map(\.uri) && store.invitesState == .ready)
        // Nor the host's list.
        backend.refuse(Self.hostInvites, 502)
        await store.refresh()
        #expect(store.invites.map(\.uri) == before.map(\.uri) && store.invitesState == .error)
        backend.accept(Self.read)
        backend.accept(Self.hostInvites)
        // One host behind the inbox is silent: its invite may still stand.
        backend.edit { $0.silent = [Self.club] }
        backend.refuse(Self.hostInvites, 502)
        await store.refresh()
        #expect(store.invites.map(\.group) == [Self.club, Self.walkers] && store.invitesState == .ready)
        backend.edit { state in
            state.silent = []
            state.spaces[AtGroups.inbox(of: Self.alex)!] = [:]
        }
        await store.refresh()
        #expect(store.invites.isEmpty, "read whole, what isn't there is gone")
        #expect(rig.messages.isEmpty)
    }

    /// One the app's own host alone has, sent before there was an inbox, stays
    /// when that host doesn't answer once.
    @Test func anInviteOnlyTheHostHas() async {
        let backend = GroupBackend()
        backend.edit { $0.hostOnly = [["group": ["did": "did:plc:choir", "handle": "choir.groups.test"], "message": "Sing", "createdAt": .string(GroupBackend.now)]] }
        backend.invite(Self.alex, to: Self.walkers)
        let rig = await GroupStoreRig.open(backend), store = rig.store
        #expect(Set(store.invites.map(\.group)) == ["did:plc:choir", Self.walkers])
        backend.refuse(Self.hostInvites, 502, once: true)
        // Taken back meanwhile, one in the inbox goes all the same.
        backend.edit { $0.spaces[AtGroups.inbox(of: Self.alex)!] = [:] }
        await store.refresh()
        #expect(store.invites.map(\.group) == ["did:plc:choir"] && store.invitesState == .ready)
        backend.edit { $0.hostOnly = [] }
        await store.refresh()
        #expect(store.invites.isEmpty)
    }

    @Test func aListThatCantBeRead() async {
        // With none kept, that isn't "no groups".
        let backend = GroupBackend()
        backend.refuse(Self.listSpaces, 502)
        let rig = await GroupStoreRig.open(backend), store = rig.store
        #expect(store.status == .error && store.mine.isEmpty && store.invitesState == .ready)
        backend.accept(Self.listSpaces)
        await store.recheck()
        #expect(store.status == .ready && store.mine == [Self.crew], "what got no answer is asked again")
        _ = backend.takeCalls()
        await store.recheck()
        #expect(backend.calls.isEmpty, "and what got one isn't")

        backend.refuse(Self.listSpaces, 502)
        await store.refresh()
        #expect(store.status == .ready && store.mine == [Self.crew])
        #expect(rig.messages.isEmpty)
    }

    /// Joined while the list was out: that list doesn't know it yet.
    @Test func joinedWhileTheyWereRead() async {
        let rig = await GroupStoreRig.open(), store = rig.store
        let gate = rig.backend.hold(Self.listSpaces)
        async let reading: Void = store.refresh()
        await rig.settle { gate.isWaiting }
        #expect(await store.join(Self.walkers) == .admitted)
        #expect(await store.leave(Self.crew))
        gate.open()
        await reading
        #expect(store.mine == [Self.walkers])
        #expect(rig.keptJSON()?["mine"] == [.string(Self.walkers)])
    }

    @Test func oneReadAtATime() async {
        let rig = await GroupStoreRig.open()
        _ = rig.backend.takeCalls()
        let gate = rig.backend.hold(Self.listSpaces)
        async let first: Void = rig.store.refresh()
        async let second: Void = rig.store.refresh()
        await rig.settle { gate.isWaiting }
        await rig.settle()
        gate.open()
        _ = await (first, second)
        #expect(rig.backend.takeCalls().filter { $0.hasSuffix(Self.listSpaces) }.count == 1)
    }

    // MARK: Back in front (C-296)

    @Test func backInFront() async {
        let rig = await GroupStoreRig.open(), backend = rig.backend, store = rig.store
        await store.cameToFront()
        rig.device.pass(14 * 60 + 59)
        await store.cameToFront()
        #expect(backend.calls.isEmpty)
        backend.invite(Self.alex, to: Self.walkers)
        rig.device.pass(1)
        // Never while one is out.
        let gate = backend.hold(Self.listSpaces)
        async let reading: Void = store.cameToFront()
        await rig.settle { gate.isWaiting }
        rig.device.pass(3600)
        let asked = backend.calls.count
        await store.cameToFront()
        #expect(backend.calls.count == asked)
        gate.open()
        await reading
        #expect(store.invites.map(\.group) == [Self.walkers])
        _ = backend.takeCalls()
        // An hour since that one began.
        await store.cameToFront()
        #expect(!backend.calls.isEmpty)
        _ = backend.takeCalls()
        await store.cameToFront()
        #expect(backend.calls.isEmpty)
    }

    /// Open for days, it has the people, the names and the tracker space of
    /// today, not of the launch, and shows the old until the new is in.
    @Test func inFrontAfterDays() async {
        let backend = GroupBackend(), rig = await GroupStoreRig.open(backend), store = rig.store
        let members = AtGroups.membersSpace(of: Self.crew)!, space = "at:space/did:plc:crew/app.ethogram.group/3kcrew"
        backend.edit { state in
            state.put(AtGroups.membershipRecord(roles: [], createdAt: GroupBackend.now), members, Self.crew, AtGrp.membership, Self.casey)
            state.put(["$type": .string(AtGrp.space), "space": .string(space)], members, Self.crew, AtGrp.space, "3kone")
            state.put(["$type": .string(AtGrp.about), "displayName": "The Early Crew"], AtGroups.metaSpace(of: Self.crew)!, Self.crew, AtGrp.about, "self")
        }
        rig.device.pass(3 * 86400)
        let gate = backend.hold(Self.read)
        async let reading: Void = store.cameToFront()
        await rig.settle { gate.isWaiting }
        #expect(store.groups[Self.crew]?.roster?.members.count == 2 && store.groups[Self.crew]?.rosterState == .ready)
        gate.open()
        await reading
        await rig.settle { store.groups[Self.crew]?.profile?.about?.displayName == "The Early Crew" }
        #expect(store.groups[Self.crew]?.roster?.member(Self.casey) != nil && store.groups[Self.crew]?.trackerSpace == space)
        // A page's own refresh reads what isn't in yet, and no more.
        await rig.settle()
        _ = backend.takeCalls()
        await store.refresh()
        #expect(backend.takeCalls().filter { $0 == "alex read" }.count == 1, "the inbox")
    }

    /// Groups and challenges opened now and then asks who invites this account.
    /// It isn't the read that goes over what is held, so it puts that off by nothing.
    @Test func notPutOffByAPage() async {
        let rig = await GroupStoreRig.open(), backend = rig.backend, store = rig.store
        backend.edit { $0.put(AtGroups.membershipRecord(roles: [], createdAt: GroupBackend.now), AtGroups.membersSpace(of: Self.crew)!, Self.crew, AtGrp.membership, Self.casey) }
        for _ in 0 ..< 2 {
            rig.device.pass(10 * 60)
            await store.refresh()
            await store.cameToFront()
            await rig.settle()
        }
        #expect(store.groups[Self.crew]?.roster?.member(Self.casey) != nil, "twenty minutes on")
    }

    /// Someone in thirty groups: a few are read at a time, and what this device
    /// keeps is written once.
    @Test func manyGroupsAtOnce() async {
        let backend = GroupBackend()
        for n in 10 ..< 40 { backend.add("did:plc:g\(n)", "g\(n).groups.test", "Group \(n)", .open, members: [Self.alex: ["member"]]) }
        let rig = await GroupStoreRig.open(backend), store = rig.store
        #expect(store.mine.count == 31)
        backend.edit { state in
            for n in 10 ..< 40 { state.put(["$type": .string(AtGrp.about), "displayName": .string("New \(n)")], AtGroups.metaSpace(of: "did:plc:g\(n)")!, "did:plc:g\(n)", AtGrp.about, "self") }
        }
        rig.device.pass(3600)
        let gates = (0 ..< 200).map { _ in backend.hold(AtGrp.about) } + (0 ..< 200).map { _ in backend.hold(AtGrp.role) }
        let kept = rig.kept()
        let reading = Task { await store.cameToFront() }
        await rig.settle()
        let out = backend.calls.filter { $0.route == "read" && $0.group?.hasPrefix("did:plc:g") == true }
        #expect((1 ... 24).contains(out.count), "\(out.count) at once")
        for gate in gates.prefix(10) { gate.open() }
        await rig.settle()
        #expect(store.groups.values.contains { $0.profile?.about?.displayName.hasPrefix("New") == true } && rig.kept() == kept, "kept once they are all in")
        for gate in gates { gate.open() }
        await reading.value
        await rig.settle()
        #expect(store.mine.allSatisfy { store.groups[$0]?.rosterState == .ready })
        #expect((10 ..< 40).allSatisfy { rig.kept()?.contains("New \($0)") == true })
    }

    /// Put out of a group with the app open: its roster is for its members
    /// alone, so the one held isn't theirs to go by any more.
    @Test func putOutOfAGroup() async {
        let backend = GroupBackend(), space = "at:space/did:plc:crew/app.ethogram.group/3kcrew", members = AtGroups.membersSpace(of: Self.crew)!
        backend.edit { $0.put(["$type": .string(AtGrp.space), "space": .string(space)], members, Self.crew, AtGrp.space, "3kone") }
        let rig = await GroupStoreRig.open(backend), store = rig.store
        #expect(store.groups[Self.crew]?.trackerSpace == space && rig.kept()?.contains(space) == true)
        backend.edit { $0.delete(members, Self.crew, AtGrp.membership, Self.alex) }
        rig.device.pass(3600)
        await store.cameToFront()
        await rig.settle()
        let crew = store.groups[Self.crew]
        #expect(crew?.rosterState == .closed && crew?.roster == nil && crew?.trackerSpace == nil && crew?.profile != nil)
        #expect(rig.kept()?.contains(space) == false && rig.messages.isEmpty)
        // One that didn't answer says nothing of the kind.
        let other = await GroupStoreRig.open(GroupBackend())
        other.backend.edit { $0.silent = [Self.crew] }
        other.device.pass(3600)
        await other.store.cameToFront()
        await other.settle()
        #expect(other.store.groups[Self.crew]?.rosterState == .error && other.store.groups[Self.crew]?.roster != nil)
    }

    /// The server takes groups away while they are being read: off, with
    /// nothing in place, and what was kept is still what was kept.
    @Test func offWhileItReads() async {
        for isLaunch in [true, false] {
            let backend = Self.three(), rig = await GroupStoreRig(GroupRig.signedIn(backend)), store = rig.store
            rig.keep(#"{"mine":["did:plc:crew"],"asked":{"did:plc:club":"2026-10-01T09:00:00.000Z"},"declined":{"did:plc:zed":"2026-10-01T09:00:00.000Z"}}"#)
            let gate: FakeStoreServices.Gate
            if isLaunch {
                gate = backend.hold(Self.listSpaces)
                rig.start(Self.alex)
            } else {
                rig.start(Self.alex)
                await rig.settle { store.groups[Self.crew]?.rosterState == .ready }
                await rig.settle()
                gate = backend.hold(Self.listSpaces)
                Task { await store.refresh() }
            }
            await rig.settle { gate.isWaiting }
            let kept = rig.kept()
            backend.edit { $0.capabilities["groups"] = false }
            _ = await rig.rig.client.revalidate()
            async let off: Void = store.recheck()
            await rig.settle { store.status == .off }
            gate.open()
            await off
            await rig.settle()
            #expect(store.status == .off && store.reason == .backend && store.mine.isEmpty && store.invites.isEmpty)
            #expect(rig.kept() == kept)
        }
    }

    // MARK: Being let in

    @Test func letInSinceItAsked() async throws {
        let backend = Self.three(), at = "2026-10-01T09:00:00.000Z"
        let rig = await GroupStoreRig(GroupRig.signedIn(backend))
        rig.keep(#"{"mine":["did:plc:crew"],"asked":{"did:plc:club":"\#(at)"}}"#)
        rig.start(Self.alex)
        await rig.settle { rig.store.status == .ready }
        await rig.settle()
        #expect(rig.store.asked == [Self.club: at] && rig.store.events.isEmpty, "a roster it can't read yet is no answer")

        // An admin lets them in.
        backend.edit { $0.put(AtGroups.membershipRecord(roles: ["member"], createdAt: at), AtGroups.membersSpace(of: Self.club)!, Self.club, AtGrp.membership, Self.alex) }
        await rig.store.refresh()
        #expect(rig.store.mine == [Self.crew, Self.club] && rig.store.asked.isEmpty)
        #expect(rig.store.events == [AtGroupEvent(group: Self.club, at: GroupBackend.now)])
        #expect(backend.record(AtGroups.membersSpace(of: Self.club), Self.alex, AtGrp.confirmation) != nil, "its own side is written")
        await rig.settle { rig.store.groups[Self.club]?.roster?.member(Self.alex)?.isConfirmed == true }
        let kept = try #require(rig.keptJSON())
        #expect(kept["asked"] == [:] && kept["events"] == [["type": "group_admitted", "group": .string(Self.club), "at": .string(GroupBackend.now)]])
        #expect(rig.store.noticeRows.map { $0["type"] } == ["group_admitted"])

        rig.store.dismiss(rig.store.events[0])
        #expect(rig.store.events.isEmpty && rig.keptJSON()?["events"] == [] && rig.store.noticeRows.isEmpty)
        #expect(rig.messages.isEmpty)
    }

    /// A host without spaces leaves what was kept in place, so a line put away
    /// there stays away.
    @Test func dismissedWhereSpacesDont() async throws {
        let spaces = SpaceStore()
        let rig = await GroupStoreRig(GroupRig.signedIn(Self.three()), spaces: spaces)
        rig.keep(#"{"mine":["did:plc:crew"],"events":[{"type":"group_admitted","group":"did:plc:crew","at":"2026-10-01T09:00:00.000Z"}]}"#)
        spaces.update { $0.status = .unsupported; $0.reason = .pds }
        rig.start(Self.alex)
        await rig.settle { rig.store.status == .off }
        try #require(rig.store.reason == .pds && rig.store.events.count == 1)
        rig.store.dismiss(rig.store.events[0])
        #expect(rig.store.events.isEmpty && rig.keptJSON()?["events"] == [] && rig.keptJSON()?["mine"] == [.string(Self.crew)])
    }

    /// Its own side couldn't be written: still asked, and tried again.
    @Test func letInButNotConfirmed() async {
        let backend = Self.three(members: [Self.alex: ["member"]], unconfirmed: [Self.alex])
        backend.refuse("com.atproto.space.putRecord", 502, once: true)
        let rig = await GroupStoreRig(GroupRig.signedIn(backend))
        rig.keep(#"{"asked":{"did:plc:club":"2026-10-01T09:00:00.000Z"}}"#)
        rig.start(Self.alex)
        await rig.settle { rig.store.status == .ready }
        await rig.settle()
        #expect(rig.store.mine == [Self.crew] && rig.store.asked.keys.contains(Self.club) && rig.store.events.isEmpty && rig.messages.isEmpty)
        await rig.store.refresh()
        #expect(rig.store.mine == [Self.crew, Self.club] && rig.store.events.count == 1)
    }

    /// The app ended while the group's answer was on its way: it let them in,
    /// and the next launch writes their side of it.
    @Test func endedWhileAsking() async {
        let backend = Self.three(), rig = await GroupStoreRig.open(backend), gate = backend.hold("org.atgrp.requestJoin")
        let joining = Task { await rig.store.join(Self.walkers) }
        await rig.settle { gate.isWaiting }
        #expect(rig.store.asked.isEmpty, "its page doesn't offer to withdraw what isn't answered yet")
        let next = await GroupStoreRig(GroupRig.signedIn(backend))
        next.keep(rig.kept() ?? "")
        next.start(Self.alex)
        await next.settle { next.store.status == .ready }
        await next.settle()
        #expect(next.store.mine == [Self.crew, Self.walkers] && next.store.events.map(\.group) == [Self.walkers])
        #expect(backend.record(AtGroups.membersSpace(of: Self.walkers), Self.alex, AtGrp.confirmation) != nil)
        #expect(next.store.asked.isEmpty && next.keptJSON()?["asked"] == [:])
        gate.open()
        #expect(await joining.value == .admitted)
        #expect(rig.store.asked.isEmpty && rig.keptJSON()?["asked"] == [:])
    }

    /// Let in just after its roster was refused, and before the host was asked
    /// about the request, which is gone by then: that isn't one turned down.
    @Test func letInBetweenTwoReads() async {
        let backend = Self.three(), rig = await GroupStoreRig.open(backend), store = rig.store
        #expect(await store.join(Self.club) == .pending)
        for isFailing in [true, false] {
            let gate = backend.hold(AtGrp.role)
            let reading = Task { await store.loadGroup(Self.club, force: true) }
            await rig.settle { gate.isWaiting }
            backend.edit { state in
                state.put(AtGroups.membershipRecord(roles: [], createdAt: GroupBackend.now), AtGroups.membersSpace(of: Self.club)!, Self.club, AtGrp.membership, Self.alex)
                state.groups[Self.club]?.requests = []
                if isFailing { state.silent = [Self.club] }
            }
            gate.open()
            await reading.value
            guard isFailing else { break }
            #expect(store.asked.keys.contains(Self.club), "nobody said")
            backend.edit { state in
                state.silent = []
                state.delete(AtGroups.membersSpace(of: Self.club)!, Self.club, AtGrp.membership, Self.alex)
            }
        }
        await rig.settle()
        #expect(store.mine == [Self.crew, Self.club] && store.asked.isEmpty && store.events.map(\.group) == [Self.club])
        #expect(backend.record(AtGroups.membersSpace(of: Self.club), Self.alex, AtGrp.confirmation) != nil && rig.messages.isEmpty)
    }

    /// Two reads of the groups at once, or Confirm pressed during one: said once.
    @Test func letInIsSaidOnce() async {
        for isPressed in [false, true] {
            let backend = Self.three(members: [Self.alex: ["member"]], unconfirmed: [Self.alex]), rig = await GroupStoreRig(GroupRig.signedIn(backend))
            rig.keep(#"{"asked":{"did:plc:club":"2026-10-01T09:00:00.000Z"}}"#)
            let gate = backend.hold("com.atproto.space.putRecord")
            rig.start(Self.alex)
            await rig.settle { gate.isWaiting }
            if isPressed { #expect(await rig.store.confirm(Self.club)) } else {
                async let again: Void = rig.store.refresh()
                await rig.settle()
                gate.open()
                await again
            }
            gate.open()
            await rig.settle()
            #expect(rig.store.events.count == (isPressed ? 0 : 1) && rig.store.asked.isEmpty && rig.store.mine.sorted() == [Self.club, Self.crew])
        }
    }

    @Test func atMostTwentyEvents() async {
        let backend = Self.three(members: [Self.alex: ["member"]], unconfirmed: [Self.alex])
        let events = (0 ..< 20).map { #"{"type":"group_admitted","group":"did:plc:g\#($0)","at":"2026-10-01T09:00:00.000Z"}"# }
        let rig = await GroupStoreRig(GroupRig.signedIn(backend))
        rig.keep(#"{"asked":{"did:plc:club":"2026-10-01T09:00:00.000Z"},"events":[\#(events.joined(separator: ","))]}"#)
        rig.start(Self.alex)
        await rig.settle { rig.store.asked.isEmpty && rig.store.status == .ready }
        #expect(rig.store.events.count == 20 && rig.store.events.first?.group == Self.club && rig.store.events.last?.group == "did:plc:g18")
    }

    // MARK: Who waits

    @Test func whoWaitsAtTheGroupsYouRun() async {
        let backend = Self.three(members: [Self.alex: ["member"]])
        let more = (1 ... 6).map { "did:plc:run\($0)" }
        for did in more { backend.add(did, "\(did.dropFirst(8)).groups.test", "Run", .approval, members: [Self.alex: ["member", "admin"]]) }
        backend.edit { state in
            for did in state.groups.keys { state.groups[did]?.requests = [["member": .string(Self.casey), "createdAt": .string(GroupBackend.now)]] }
        }
        for did in [Self.crew, Self.club] + more where did != more[0] { backend.approve(did, as: Self.alex) }
        let rig = await GroupStoreRig(GroupRig.signedIn(backend))
        rig.start(Self.alex)
        await rig.settle { rig.store.groups[more[3]]?.requestsState == .ready }
        await rig.settle()
        let read = rig.store.groups.filter { $0.value.requests != nil }.keys.sorted()
        #expect(read == [Self.crew, more[1], more[2], more[3]], "five at most, and not where it isn't signed in or can't let anyone in")
        #expect(rig.store.groups[more[0]]?.session?.isSignedIn == false)
        #expect(rig.store.noticeRows.allSatisfy { $0["type"] == "group_requests" } && rig.store.noticeRows.count == 4)
        #expect(!backend.calls.contains { $0.route == "session" && $0.group == Self.club })
    }

    // MARK: One group

    @Test func aGroupBySomeName() async throws {
        let rig = await GroupStoreRig.open(), store = rig.store, backend = rig.backend
        for name in ["walkers.groups.test", " @walkers.groups.test ", "Walkers.groups.test"] {
            #expect(try await store.resolve(name) == Self.walkers)
        }
        #expect(backend.takeCalls() == ["alex resolve"], "asked once")
        #expect(store.groups[Self.walkers]?.handle == "walkers.groups.test")
        #expect(try await store.resolve(Self.club) == Self.club && backend.calls.isEmpty, "a DID is who it is")
        #expect(try await store.resolve(" ") == nil)
        #expect(try await store.resolve("nobody.groups.test") == nil)
        backend.refuse("resolve", 400, "InvalidGroup", once: true)
        #expect(try await store.resolve("not a name") == nil)
        // Nobody said, which isn't "no such group".
        backend.refuse("resolve", 502)
        await #expect(throws: XRPCError.self) { try await store.resolve("other.groups.test") }
        // One known here needs nobody.
        store.edit(Self.crew) { $0.handle = "crew.groups.test" }
        #expect(try await store.resolve("crew.groups.test") == Self.crew)
    }

    /// What a page opens with: both read again, with what is held kept through
    /// a read that fails, and said to be closed only when the host says so.
    @Test func aGroupsPage() async throws {
        let backend = Self.three(members: [Self.alex: ["member"]]), rig = await GroupStoreRig.open(backend), store = rig.store
        func entry(_ group: String) -> AtGroupEntry? { store.groups[group] }
        await store.loadGroup(Self.crew)
        #expect(backend.takeCalls() == ["alex read", "alex read"], "who confirmed, which the launch left")
        await store.loadGroup(Self.crew)
        #expect(backend.calls.isEmpty, "read already")
        backend.refuse(Self.read, 502)
        await store.loadGroup(Self.crew, force: true)
        #expect(entry(Self.crew)?.profileState == .error && entry(Self.crew)?.rosterState == .error)
        #expect(entry(Self.crew)?.profile != nil && entry(Self.crew)?.roster != nil)
        backend.accept(Self.read)
        await store.loadGroup(Self.crew)
        #expect(entry(Self.crew)?.profileState == .ready && entry(Self.crew)?.rosterState == .ready, "what failed is read again")

        // Someone else's: its profile is anyone's, its members its own.
        await store.loadGroup(Self.walkers)
        #expect(entry(Self.walkers)?.profileState == .ready && entry(Self.walkers)?.rosterState == .closed)
        backend.edit { $0.policies[AtGroups.metaSpace(of: Self.walkers)!]?["publicRead"] = false }
        await store.loadGroup(Self.walkers, force: true)
        #expect(entry(Self.walkers)?.profileState == .closed && entry(Self.walkers)?.profile != nil)
        for (status, code, profile, roster) in [(400, "SpaceNotFound", AtGroupStore.ReadState.closed, AtGroupStore.ReadState.closed),
                                                (400, "AccountNotAuthorized", .error, .closed), (403, "Whatever", .closed, .closed), (500, "Down", .error, .error)] {
            backend.refuse(Self.read, status, code)
            await store.loadGroup(Self.club, force: true)
            #expect(entry(Self.club)?.profileState == profile && entry(Self.club)?.rosterState == roster, "\(code)")
            backend.accept(Self.read)
        }
        #expect(rig.messages.isEmpty)
    }

    /// The group's own host said nothing: that is no group without members,
    /// and no reason to make it a second tracker space.
    @Test func aHostThatSaysNothing() async {
        let backend = GroupBackend(), space = "at:space/did:plc:crew/app.ethogram.group/3kcrew"
        backend.edit {
            $0.put(["$type": .string(AtGrp.space), "space": .string(space)], AtGroups.membersSpace(of: Self.crew)!, Self.crew, AtGrp.space, "3kone")
            $0.spaces[space] = [:]
        }
        let rig = await GroupStoreRig.open(backend), store = rig.store
        #expect(store.groups[Self.crew]?.trackerSpace == space)
        backend.edit { $0.silent = [Self.crew] }
        await store.loadGroup(Self.crew, force: true)
        #expect(store.groups[Self.crew]?.rosterState == .error && store.groups[Self.crew]?.profileState == .error)
        #expect(store.groups[Self.crew]?.roster?.members.count == 2 && store.groups[Self.crew]?.trackerSpace == space)
        #expect(store.groups[Self.crew]?.profile?.about?.displayName == "The Crew")
        // A member's host that is silent leaves the rest readable.
        backend.edit { $0.silent = [Self.blair] }
        await store.loadGroup(Self.crew, force: true)
        #expect(store.groups[Self.crew]?.rosterState == .ready && store.groups[Self.crew]?.roster?.isPartial == true)
    }

    @Test func aRequestThatIsGone() async {
        let backend = Self.three(), rig = await GroupStoreRig.open(backend), store = rig.store
        #expect(await store.join(Self.club) == .pending)
        await store.loadGroup(Self.club, force: true)
        #expect(store.asked.keys.contains(Self.club))
        // The host doesn't say.
        backend.refuse("org.atgrp.internal.getJoinRequest", 501, "MethodNotImplemented")
        await store.loadGroup(Self.club, force: true)
        #expect(store.asked.keys.contains(Self.club))
        backend.accept("org.atgrp.internal.getJoinRequest")
        backend.edit { $0.groups[Self.club]?.requests = [] }
        await store.loadGroup(Self.club, force: true)
        #expect(store.asked.isEmpty && rig.keptJSON()?["asked"] == [:])
    }

    /// The group let this account in, and the host has no request of its any
    /// more: with a roster that couldn't be read, that isn't a request gone.
    @Test func aRequestWhoseRosterFailed() async {
        let backend = Self.three(), rig = await GroupStoreRig.open(backend), store = rig.store
        #expect(await store.join(Self.club) == .pending)
        backend.edit { state in
            state.put(AtGroups.membershipRecord(roles: [], createdAt: GroupBackend.now), AtGroups.membersSpace(of: Self.club)!, Self.club, AtGrp.membership, Self.alex)
            state.groups[Self.club]?.requests = []
            state.silent = [Self.club]
        }
        await store.loadGroup(Self.club, force: true)
        #expect(store.groups[Self.club]?.rosterState == .error && store.asked.keys.contains(Self.club))
        backend.edit { $0.silent = [] }
        await store.refresh()
        #expect(store.mine.contains(Self.club) && store.events.map(\.group) == [Self.club] && store.asked.isEmpty)
    }

    /// A read that began before something was changed here says what was, so
    /// it doesn't get the last word.
    @Test func aReadOvertakenByAChange() async {
        let backend = GroupBackend()
        backend.approve(Self.crew, as: Self.alex)
        let rig = await GroupStoreRig.open(backend), store = rig.store
        let gate = backend.hold(Self.read)
        async let reading = store.loadRoster(Self.crew)
        await rig.settle { gate.isWaiting }
        #expect(await store.remove(Self.crew, Self.blair))
        gate.open()
        #expect(await reading?.members.map(\.did) == [Self.alex])
        #expect(store.groups[Self.crew]?.roster?.members.map(\.did) == [Self.alex])
    }

    @Test func aReadIsShared() async {
        let rig = await GroupStoreRig.open(), store = rig.store
        async let first = store.loadProfile(Self.walkers)
        async let second = store.loadProfile(Self.walkers)
        let both = await (first, second)
        #expect(both.0 != nil && both.0 == both.1 && rig.backend.takeCalls() == ["alex read"])
        // The view that asked first goes: the answer still comes.
        let gate = rig.backend.hold(Self.read)
        let view = Task { await store.loadProfile(Self.crew) }
        await rig.settle { gate.isWaiting }
        view.cancel()
        gate.open()
        _ = await view.value
        #expect(store.groups[Self.crew]?.profileState == .ready)
    }

    // MARK: Running one

    @Test func theSessionAsAGroup() async {
        let backend = GroupBackend(), rig = await GroupStoreRig.open(backend), store = rig.store
        #expect(store.groups[Self.crew]?.session == .signedOut && store.groups[Self.crew]?.sessionState == .ready)
        backend.refuse("session", 502)
        #expect(await store.loadSession(Self.crew) == nil)
        #expect(store.groups[Self.crew]?.session == .signedOut && store.groups[Self.crew]?.sessionState == .error, "whether there is one isn't known")
        backend.accept("session")
        backend.approve(Self.crew, as: Self.alex)
        #expect(await store.loadSession(Self.crew)?.isSignedIn == true)
        #expect(store.groups[Self.crew]?.sessionState == .ready)
    }

    @Test func whatOnlyTheGroupReads() async throws {
        let backend = GroupBackend(), meta = AtGroups.metaSpace(of: Self.crew)!
        backend.approve(Self.crew, as: Self.alex)
        backend.edit { $0.groups[Self.crew]?.requests = [["member": .string(Self.casey), "message": "Hello"]] }
        let sent = backend.invite(Self.casey, to: Self.crew)
        let rig = await GroupStoreRig.open(backend), store = rig.store
        var crew: AtGroupEntry { store.groups[Self.crew]! }
        await rig.settle { store.groups[Self.crew]?.requestsState == .ready }
        #expect(crew.requests?.map(\.member) == [Self.casey] && crew.sentState == .idle && crew.detail == .unread && crew.isListed == nil)
        #expect(await store.loadInvitesSent(Self.crew)?.map(\.uri) == [sent])
        await store.loadDetail(Self.crew)
        guard case .says(let detail) = crew.detail else { return #expect(Bool(false), "its host says what may be given") }
        #expect(detail.grantable?.isEmpty == false)
        #expect(await store.loadPolicy(Self.crew, space: meta)?.publicRead == true && crew.policies[meta] != nil)
        #expect(await store.loadListed(Self.crew) == false && crew.isListed == false)

        // A read that fails keeps what was read.
        for name in ["org.atgrp.listJoinRequests", "org.atgrp.internal.listInvites", "org.atgrp.internal.getGroup", "com.atproto.repo.getRecord"] {
            backend.refuse(name, 502)
        }
        #expect(await store.loadRequests(Self.crew) == nil && crew.requests?.count == 1 && crew.requestsState == .error)
        #expect(await store.loadInvitesSent(Self.crew) == nil && crew.sent?.count == 1 && crew.sentState == .error)
        await store.loadDetail(Self.crew)
        #expect(crew.detail == .says(detail))
        #expect(await store.loadListed(Self.crew) == nil && crew.isListed == false)
        #expect(rig.messages.isEmpty)
    }

    @Test func refusedByItsRoles() async {
        let backend = GroupBackend()
        backend.approve(Self.crew, as: Self.alex)
        let rig = await GroupStoreRig.open(backend), store = rig.store
        await rig.settle { store.groups[Self.crew]?.requestsState == .ready }
        let requests = "org.atgrp.listJoinRequests", invites = "org.atgrp.internal.listInvites"
        for code in ["Forbidden", "ScopeMissing", "ScopeMissingError", "NotAuthorized"] {
            _ = await store.loadRequests(Self.crew)
            backend.refuse(requests, 403, code, once: true)
            #expect(await store.loadRequests(Self.crew) == nil)
            #expect(store.groups[Self.crew]?.requestsState == .refused && store.groups[Self.crew]?.requests == nil, "\(code)")
        }
        for (status, code) in [(403, "Forbidden"), (403, "NotAuthorized"), (400, "MethodNotImplemented"), (501, "Whatever")] {
            _ = await store.loadInvitesSent(Self.crew)
            backend.refuse(invites, status, code, once: true)
            #expect(await store.loadInvitesSent(Self.crew) == nil && store.groups[Self.crew]?.sentState == .refused, "\(code)")
        }
        backend.refuse("org.atgrp.internal.getGroup", 501)
        await store.loadDetail(Self.crew)
        #expect(store.groups[Self.crew]?.detail == .silent)
        #expect(rig.messages.isEmpty)
    }

    /// The host ended the session as the group: every read of it says so, and
    /// only a policy asked for by name toasts.
    @Test func signedOutUnderneath() async {
        let backend = GroupBackend(), meta = AtGroups.metaSpace(of: Self.crew)!
        backend.approve(Self.crew, as: Self.alex)
        backend.edit { $0.groups[Self.crew]?.requests = [["member": .string(Self.casey)]] }
        let rig = await GroupStoreRig.open(backend), store = rig.store
        let reads: [@MainActor () async -> Void] = [
            { _ = await store.loadRequests(Self.crew) }, { _ = await store.loadListed(Self.crew) }, { _ = await store.loadPolicy(Self.crew, space: meta, quiet: true) },
        ]
        for read in reads {
            backend.approve(Self.crew, as: Self.alex)
            _ = await store.loadSession(Self.crew)
            _ = await store.loadRequests(Self.crew)
            #expect(store.noticeRows.count == 1)
            backend.edit { $0.sessions = [] }
            await read()
            #expect(store.groups[Self.crew]?.session == .signedOut && store.groups[Self.crew]?.requests == nil && store.noticeRows.isEmpty)
        }
        #expect(rig.messages.isEmpty)
        #expect(await store.loadPolicy(Self.crew, space: meta) == nil)
        #expect(rig.messages == ["info Sign in as the group first."])
    }

    // MARK: Finding and starting one

    @Test func theGroupsToFind() async {
        let backend = Self.three()
        backend.edit { state in for did in [Self.crew, Self.club] { state.groups[did]?.isListed = true } }
        backend.edit { $0.policies[AtGroups.metaSpace(of: Self.club)!]?["publicRead"] = false }
        let rig = await GroupStoreRig.open(backend), store = rig.store
        await store.loadDiscover()
        #expect(store.discover.state == .ready && store.discover.list == [Self.club, Self.crew, Self.walkers])
        await rig.settle { store.groups[Self.walkers]?.profileState == .ready && store.groups[Self.club]?.profileState == .closed }
        #expect(store.groups[Self.walkers]?.handle == "walkers.groups.test")
        #expect(backend.takeCalls().count == 2, "the Crew's was read")
        await store.loadDiscover()
        await rig.settle()
        #expect(backend.calls.isEmpty, "a closed one is left alone")
    }

    @Test func theHostToStartOneOn() async {
        let backend = GroupBackend(), rig = await GroupStoreRig.open(backend), store = rig.store
        backend.refuse("host", 502, once: true)
        #expect(await store.loadHost() == nil && store.host == .unread, "no answer isn't a no")
        #expect(await store.loadHost()?.domains == ["groups.test"])
        #expect(await store.loadHost()?.host == "groups.test" && backend.takeCalls() == ["alex host", "alex host"])
        guard case .at = store.host else { return #expect(Bool(false)) }
    }

    // MARK: What is kept on the device

    @Test func theJSONIsTheWebs() async {
        let backend = Self.three(), rig = await GroupStoreRig.open(backend), store = rig.store
        #expect(await store.join(Self.club) == .pending)
        backend.invite(Self.alex, to: Self.walkers)
        await store.refresh()
        #expect(await store.declineInvite(Self.walkers))
        store.update { $0.events = [AtGroupEvent(group: Self.crew, at: "2026-10-01T09:00:00.000Z")] }
        store.keep()
        #expect(rig.kept() == """
        {"mine":["did:plc:crew"],"groups":{"did:plc:crew":{"did":"did:plc:crew","handle":null,"profile":{"about":{"displayName":"The Crew",\
        "description":"","website":"","avatar":null},"config":{"joinPolicy":"approval"}},"trackerSpace":null,"lastCount":null}},\
        "asked":{"did:plc:club":"2026-10-18T19:20:00.000Z"},"events":[{"type":"group_admitted","group":"did:plc:crew","at":"2026-10-01T09:00:00.000Z"}],\
        "declined":{"did:plc:walkers":"2026-10-18T19:20:00.000Z"}}
        """)
    }

    @Test func paintedBeforeAnythingIsAsked() async throws {
        let backend = GroupBackend(), rig = await GroupStoreRig(GroupRig.signedIn(backend)), space = "at:space/did:plc:crew/app.ethogram.group/3kcrew"
        rig.keep(#"""
        {"mine":["did:plc:crew","did:plc:crew",7,"crew"],"groups":{"did:plc:crew":{"handle":"crew.groups.test","profile":{"about":{"displayName":"The Crew"}},
        "trackerSpace":"\#(space)"},"did:plc:walkers":{"handle":"","trackerSpace":"at://did:plc:x/y/z"},"nope":{},"did:plc:club":3},
        "asked":{"did:plc:walkers":"2026-10-01T09:00:00.000Z","did:plc:club":4,"x":"y"},
        "events":[{"type":"group_admitted","group":"did:plc:crew"},{"group":"did:plc:crew"},5],"declined":{"did:plc:club":"2026-10-02T09:00:00.000Z"}}
        """#)
        rig.store.start(did: Self.alex)
        let store = rig.store
        #expect(store.status == .waiting && store.mine == [Self.crew] && backend.calls.isEmpty && rig.rig.net.requests.count == 1)
        #expect(store.groups.keys.sorted() == [Self.crew, Self.walkers])
        #expect(store.groups[Self.crew]?.handle == "crew.groups.test" && store.groups[Self.crew]?.trackerSpace == space)
        #expect(store.groups[Self.crew]?.profile?.about?.displayName == "The Crew" && store.groups[Self.crew]?.profileState == .ready)
        #expect(store.groups[Self.crew]?.roster == nil && store.groups[Self.crew]?.rosterState == .idle)
        #expect(store.groups[Self.walkers]?.handle == nil && store.groups[Self.walkers]?.trackerSpace == nil && store.groups[Self.walkers]?.profileState == .idle)
        #expect(store.asked == [Self.walkers: "2026-10-01T09:00:00.000Z"] && store.declined == [Self.club: "2026-10-02T09:00:00.000Z"])
        #expect(store.events == [AtGroupEvent(group: Self.crew, at: "")])
    }

    @Test func aDamagedCacheIsNone() async {
        for text in ["", "{", "[]", "null", #""x""#] {
            let rig = await GroupStoreRig(GroupRig.signedIn())
            rig.keep(text)
            rig.store.start(did: Self.alex)
            #expect(rig.store.status == .idle && rig.store.mine.isEmpty, "\(text)")
            rig.spaces.start(did: Self.alex)
            await rig.settle { rig.store.mine == [Self.crew] }
        }
    }

    /// Only the groups this account is in are kept: what it looked at isn't.
    @Test func whatIsntKept() async throws {
        let rig = await GroupStoreRig.open(), store = rig.store
        await store.loadGroup(Self.walkers)
        _ = await store.loadHost()
        await store.loadDiscover()
        store.keep()
        let kept = try #require(rig.keptJSON())
        #expect(kept.keys.sorted() == ["asked", "declined", "events", "groups", "mine"])
        #expect(kept["groups"]?.objectValue?.keys.sorted() == [Self.crew])
        #expect(rig.kept()?.contains(Self.blair) == false, "never who else is in one")
    }

    @Test func whoListens() async {
        let rig = await GroupStoreRig.open()
        var heard = 0
        rig.store.onChange { heard += 1 }
        #expect(await rig.store.leave(Self.crew))
        #expect(heard > 0)
    }
}
