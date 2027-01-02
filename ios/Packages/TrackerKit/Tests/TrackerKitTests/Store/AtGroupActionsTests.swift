// What `AtGroupStore` does about a group and in one (docs/ios/port/02-store.md
// §2.23a; `src/state/groupStore.js`): what each success changes here and on the
// device, and what each refusal says. `AtGroupLeavingTests` does all of them
// again with the account gone in the middle.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct AtGroupActionsTests {
    private typealias Deed = AtGroupDeed
    private static let crew = Deed.crew, walkers = Deed.walkers, club = Deed.club, hall = Deed.hall, lido = Deed.lido
    private static let alex = Deed.alex, blair = Deed.blair, casey = Deed.casey
    private static let requestJoin = "org.atgrp.requestJoin", put = "com.atproto.space.putRecord", delete = "com.atproto.space.deleteRecord"

    // MARK: What a refusal says

    /// The write each one makes, and its own words for when the host has none.
    private static let refusals: [AtGroupDeed: (call: String, words: String)] = [
        .joinAnOpenGroup: (requestJoin, "Couldn’t ask to join."), .askToJoin: (requestJoin, "Couldn’t ask to join."),
        .takeUpAnInvite: (requestJoin, "Couldn’t ask to join."),
        .withdrawTheRequest: ("org.atgrp.cancelJoinRequest", "Couldn’t withdraw the request."), .confirm: (put, "Couldn’t confirm it."),
        .leave: ("org.atgrp.leaveGroup", "Couldn’t leave the group."),
        .declineAnInvite: ("org.atgrp.internal.declineInvite", "Couldn’t turn the invite down."),
        .deleteAGroup: ("org.atgrp.internal.deleteGroup", "Couldn’t delete the group."),
        .signOut: ("logout", "Couldn’t sign out of the group."), .saveTheProfile: (put, "Couldn’t save the group’s details."),
        .saveAPicture: ("upload", "Couldn’t save the group’s details."), .changeWhoCanJoin: (put, "Couldn’t change who can join."),
        .admit: (put, "Couldn’t let them in."), .deny: ("org.atgrp.denyJoinRequest", "Couldn’t turn the request down."),
        .setRoles: (put, "Couldn’t change their roles."), .remove: (delete, "Couldn’t remove them."),
        .invite: ("com.atproto.space.createRecord", "Couldn’t send an invite."), .revokeAnInvite: (delete, "Couldn’t take the invite back."),
        .setUpTracking: ("com.atproto.space.createSpace", "Couldn’t set up tracking in the group."), .saveARole: (put, "Couldn’t save the role."),
        .removeARole: (delete, "Couldn’t remove the role."), .saveARule: (put, "Couldn’t save the rule."),
        .removeARule: (delete, "Couldn’t remove the rule."), .orderTheRules: (put, "Couldn’t save the order."),
        .hideTheProfile: ("com.atproto.space.updateSpace", "Couldn’t change who can see the group."),
        .changeWhoTakesPart: ("com.atproto.space.updateSpace", "Couldn’t change who takes part."),
        .list: ("com.atproto.repo.putRecord", "Couldn’t change whether the group can be found."),
    ]
    private nonisolated static let asTheGroup: [AtGroupDeed] = [.saveTheProfile, .saveAPicture, .changeWhoCanJoin, .admit, .deny, .setRoles, .remove, .invite, .revokeAnInvite,
                                                    .setUpTracking, .saveARole, .removeARole, .saveARule, .removeARule, .orderTheRules, .hideTheProfile,
                                                    .changeWhoTakesPart, .list]

    @Test func everyWriteHasItsWords() {
        #expect(Set(Self.refusals.keys) == Set(AtGroupDeed.writes).subtracting([.startAGroup]), "New group's form says its own")
    }

    /// Refused, nothing changes and nothing new is kept; the words are the
    /// host's where its code has some.
    @Test(arguments: AtGroupDeed.writes) func refused(_ deed: AtGroupDeed) async {
        guard let refusal = Self.refusals[deed] else { return }
        for (status, code, words) in [(502, nil, refusal.words), (400, "SomethingElse", refusal.words),
                                      (403, "Forbidden", "Your roles in the group don’t allow that.")] as [(Int, String?, String)] {
            let rig = await Deed.open(), before = rig.shown, kept = rig.kept()
            rig.backend.refuse(refusal.call, status, code)
            #expect(await !deed.run(rig.store))
            await rig.settle()
            #expect(rig.messages == ["error \(words)"])
            #expect(rig.shown == before && rig.kept() == kept)
        }
    }

    /// The session as the group ended: that is said plainly, and the group is
    /// marked signed out of, so that its page offers to sign in.
    @Test(arguments: asTheGroup) func signedOutUnderneath(_ deed: AtGroupDeed) async {
        let rig = await Deed.open(), kept = rig.kept()
        rig.backend.edit { $0.sessions = [] }
        #expect(await !deed.run(rig.store))
        #expect(rig.messages == ["info Sign in as the group first."] && rig.kept() == kept)
        let crew = rig.store.groups[Self.crew]
        #expect(crew?.session == .signedOut && crew?.sessionState == .ready && crew?.requests == nil && crew?.requestsState == .idle)
        #expect(!rig.store.noticeRows.contains { $0["type"] == "group_requests" })
    }

    /// Done, nothing is toasted: each page says what it did.
    @Test(arguments: AtGroupDeed.writes) func done(_ deed: AtGroupDeed) async {
        let rig = await Deed.open(), before = rig.shown
        #expect(await deed.run(rig.store))
        await rig.settle()
        // The invites sent are read when their sheet opens.
        #expect(rig.messages.isEmpty && (rig.shown != before || deed == .invite))
    }

    @Test func whatIsNoGroup() async {
        let rig = await Deed.open()
        for name in ["", "crew.groups.test", "did:x"] {
            #expect(await rig.store.join(name) == .failed)
            #expect(await !rig.store.leave(name))
            #expect(await !rig.store.setProfilePublic(name, true))
            #expect(await rig.store.setUpTracking(name) == nil)
            #expect(await rig.store.signIn(asGroup: name) == .cancelled)
        }
        #expect(rig.backend.calls.isEmpty && rig.messages.isEmpty)
    }

    // MARK: Coming in and leaving

    @Test func letInAtOnce() async throws {
        let rig = await Deed.open(), store = rig.store, spaces = rig.rig.net.requests.count
        #expect(await store.join(Self.walkers, invite: store.invites.first?.uri) == .admitted)
        #expect(rig.backend.takeCalls().prefix(2) == ["alex rpc \(Self.requestJoin)", "alex proxy \(Self.put)"])
        #expect(store.mine == [Self.crew, Self.walkers] && store.invites.isEmpty && store.asked[Self.walkers] == nil)
        #expect(rig.backend.record(AtGroups.membersSpace(of: Self.walkers), Self.alex, AtGrp.confirmation) != nil)
        await rig.settle { store.groups[Self.walkers]?.roster?.member(Self.alex)?.isConfirmed == true }
        await rig.settle()
        #expect(rig.keptJSON()?["mine"] == [.string(Self.crew), .string(Self.walkers)])
        // The group's space for trackers may be one it can read now.
        let after = rig.rig.net.requests.dropFirst(spaces).filter { $0.url.query()?.contains("spaceType=app.ethogram.group") == true }
        #expect(after.count == 1)
    }

    @Test func askingFirst() async {
        let rig = await Deed.open(), store = rig.store
        #expect(await store.join(Self.club, message: "  Hello  ") == .pending)
        let call = rig.backend.calls.first
        #expect(call?.input == ["group": .string(Self.club), "message": "Hello"])
        #expect(store.asked[Self.club] == GroupBackend.now && store.mine == [Self.crew])
        #expect(rig.keptJSON()?["asked"] == [Self.club: .string(GroupBackend.now), Self.lido: "2026-10-01T09:00:00.000Z"])
        #expect(await store.withdrawRequest(Self.club))
        #expect(store.asked.keys.sorted() == [Self.lido] && rig.backend.read { $0.groups[Self.club]?.requests.isEmpty == true })
    }

    @Test func notLetIn() async {
        let backend = Deed.world()
        backend.add("did:plc:shut", "shut.groups.test", "Shut", .invite, members: [:])
        let rig = await Deed.open(backend), store = rig.store
        #expect(await store.join("did:plc:shut") == .failed)
        #expect(rig.messages == ["error Only people it invites can join this group."] && store.asked["did:plc:shut"] == nil)
    }

    /// The host said neither: nothing is claimed.
    @Test func whoKnows() async {
        let bff = await BFFRig.signedIn(Self.alex), spaces = SpaceStore(), toasts = ToastCenter(timers: ManualStoreTimers())
        let service = SpaceService(agent: bff.client.agent, client: bff.client, cache: SpaceSupportCache(kv: bff.kv) { BFFRig.now }, ids: SequenceIDSource(), clock: bff.device)
        let store = AtGroupStore(kv: bff.kv, toasts: toasts, clock: bff.device, spaces: spaces, mayWrite: { _ in true }) {
            AtGroupService(did: $0, client: bff.client, spaces: service, db: nil, ids: SequenceIDSource(), clock: bff.device)
        }
        await store.initialize(did: Self.alex)
        #expect(store.status == .off)
        bff.net.enqueue(.json(["success": true, "data": ["status": "thinking"]]))
        #expect(await store.join(Self.club) == .unknown)
        #expect(toasts.toasts.map(\.message) == ["Couldn’t ask to join."] && store.asked.isEmpty && store.mine.isEmpty)
    }

    /// Let in, but its own side couldn't be written: said, and written by the
    /// next read of the groups, as for any request sent.
    @Test func letInButNotConfirmed() async {
        let rig = await Deed.open(), store = rig.store
        rig.backend.refuse(Self.put, 502, once: true)
        #expect(await store.join(Self.walkers) == .failed)
        #expect(rig.messages == ["error Couldn’t confirm it."] && store.asked[Self.walkers] != nil && store.mine == [Self.crew])
        #expect(store.groups[Self.walkers]?.roster?.member(Self.alex)?.isConfirmed == false, "its page offers Confirm")
        await store.refresh()
        #expect(store.mine.contains(Self.walkers) && store.asked[Self.walkers] == nil)
    }

    @Test func confirming() async {
        let rig = await Deed.open(), store = rig.store
        await store.loadGroup(Self.hall)
        #expect(store.groups[Self.hall]?.roster?.member(Self.alex)?.isConfirmed == false)
        #expect(await store.confirm(Self.hall))
        #expect(store.groups[Self.hall]?.roster?.member(Self.alex)?.isConfirmed == true && store.mine == [Self.crew, Self.hall])
    }

    /// A request the host doesn't have: withdrawn as far as this account goes,
    /// unless the group let it in, which its roster then says.
    @Test func aRequestThatIsGone() async {
        let rig = await Deed.open(), store = rig.store
        rig.backend.edit { $0.groups[Self.lido]?.requests = [] }
        #expect(await store.withdrawRequest(Self.lido))
        #expect(store.asked.isEmpty && rig.messages.isEmpty)
        await rig.settle { store.groups[Self.lido]?.rosterState == .closed }
    }

    @Test func leaving() async throws {
        let rig = await Deed.open(), store = rig.store
        #expect(store.noticeRows.contains { $0["type"] == "group_requests" })
        rig.backend.refuse(Self.delete, 502, once: true)
        #expect(await store.leave(Self.crew), "its confirmation names nobody's member")
        #expect(store.mine.isEmpty && store.groups[Self.crew]?.roster?.member(Self.alex) == nil && rig.keptJSON()?["mine"] == [])
        #expect(!store.noticeRows.contains { $0["type"] == "group_requests" })
        await rig.settle { store.groups[Self.crew]?.rosterState == .closed }
        #expect(store.groups[Self.crew]?.profile != nil && rig.messages.isEmpty)
    }

    @Test func turningAnInviteDown() async {
        // Its host can't take it back, or never had it: it stays gone here all the same.
        for (status, code) in [(404, "InviteNotFound"), (501, "MethodNotImplemented"), (501, nil)] as [(Int, String?)] {
            let rig = await Deed.open(), store = rig.store
            rig.backend.refuse("org.atgrp.internal.declineInvite", status, code)
            #expect(await store.declineInvite(Self.walkers))
            #expect(store.invites.isEmpty && store.declined == [Self.walkers: GroupBackend.now] && rig.messages.isEmpty)
            #expect(rig.keptJSON()?["declined"] == [Self.walkers: .string(GroupBackend.now)])
            await store.refresh()
            #expect(store.invites.isEmpty)
        }
    }

    // MARK: Starting and ending one

    @Test func startingAGroup() async throws {
        let rig = await Deed.open(), store = rig.store
        let end = await store.startGroup(address: "long-run", domain: "groups.test", name: "Long Run", description: "Sundays", joinPolicy: .invite, isProfilePublic: false)
        guard case .made(let did) = end else { return #expect(Bool(false), "\(end)") }
        #expect(rig.backend.calls.first?.input == ["handle": "long-run.groups.test", "displayName": "Long Run", "description": "Sundays", "joinPolicy": "invite",
                                                   "metaPublicRead": false])
        #expect(store.mine == [did, Self.crew] && rig.keptJSON()?["mine"] == [.string(did), .string(Self.crew)], "first in the list")
        let made = try #require(store.groups[did])
        #expect(made.handle == "long-run.groups.test" && made.profile?.about?.displayName == "Long Run" && made.profile?.about?.description == "Sundays")
        #expect(made.profile?.config?.joinPolicy == "invite" && made.profileState == .ready)
        #expect(rig.backend.record(AtGroups.membersSpace(of: did), Self.alex, AtGrp.confirmation) != nil)
        _ = rig.backend.takeCalls()
        #expect(try await store.resolve("long-run.groups.test") == did && rig.backend.calls.isEmpty)
        #expect(rig.messages.isEmpty)

        // Its founder's place is written later where it couldn't be now.
        rig.backend.refuse(Self.put, 502, once: true)
        guard case .made = await store.startGroup(address: "other", domain: "groups.test", name: "Other", description: "", joinPolicy: .open, isProfilePublic: true) else {
            return #expect(Bool(false))
        }
        #expect(rig.messages.isEmpty)
    }

    @Test func aGroupNotStarted() async {
        let rig = await Deed.open(), store = rig.store, before = rig.shown
        func start(_ address: String = "new") async -> AtGroupStore.StartResult {
            await store.startGroup(address: address, domain: "groups.test", name: "New", description: "", joinPolicy: .open, isProfilePublic: true)
        }
        #expect(await start("crew") == .failed(words: "That address is taken. Try another.", code: "HandleTaken"))
        rig.backend.refuse("org.atgrp.internal.createGroup", 502, once: true)
        #expect(await start() == .failed(words: "Couldn’t start the group.", code: nil))
        #expect(rig.shown == before && rig.messages.isEmpty, "the form says it")
        await rig.leave(.signedOut)
        #expect(await start() == .failed(words: "Not signed in.", code: nil))
    }

    @Test func endingAGroup() async {
        let rig = await Deed.open(), store = rig.store
        store.update { $0.events = [AtGroupEvent(group: Self.crew, at: GroupBackend.now), AtGroupEvent(group: Self.club, at: GroupBackend.now)] }
        store.handles["crew.groups.test"] = Self.crew
        #expect(await store.deleteGroup(Self.crew))
        #expect(store.mine.isEmpty && store.groups[Self.crew] == nil && store.events.map(\.group) == [Self.club] && store.handles.isEmpty)
        #expect(rig.keptJSON()?["mine"] == [] && rig.keptJSON()?["groups"] == [:])
        await rig.settle()
        #expect(store.groups[Self.crew] == nil, "nothing reads it again")
    }

    // MARK: The session as a group

    @Test func signingInAsAGroup() async {
        let rig = await Deed.open(), store = rig.store
        #expect(await store.signIn(asGroup: Self.crew) == .cancelled, "nothing to sign in with yet")
        rig.backend.edit { $0.sessions = [] }
        _ = await store.loadSession(Self.crew)
        store.signIn = { group, did in
            rig.backend.approve(group, as: did)
            return .signedIn
        }
        #expect(await store.signIn(asGroup: Self.crew) == .signedIn)
        #expect(store.groups[Self.crew]?.session?.isSignedIn == true && store.groups[Self.crew]?.sessionState == .ready)
        store.signIn = { _, _ in .cancelled }
        #expect(await store.signIn(asGroup: Self.crew) == .cancelled && store.groups[Self.crew]?.session?.isSignedIn == true)
        store.signIn = { _, _ in .failed(XRPCError(status: 502, code: nil, message: "Down")) }
        _ = await store.signIn(asGroup: Self.crew)
        #expect(rig.messages == ["error Couldn’t reach the group’s host."] && store.groups[Self.crew]?.session?.isSignedIn == true)
        store.signIn = { _, _ in .refused("They said no.") }
        #expect(await store.signIn(asGroup: Self.crew) == .refused("They said no."))
        #expect(store.groups[Self.crew]?.session == .signedOut && rig.messages.count == 1, "its page says the host's words")
        _ = await store.signIn(asGroup: Self.hall)
        #expect(await store.signOut(ofGroup: Self.crew))
        #expect(rig.backend.read(\.sessions).isEmpty && store.groups[Self.crew]?.session == .signedOut)
    }

    // MARK: Its details

    @Test func savingItsDetails() async throws {
        let backend = Deed.world()
        backend.edit { $0.spaces[Deed.meta]?[Self.crew]?[AtGrp.about]?["self"] = ["$type": .string(AtGrp.about), "displayName": "The Crew", "description": "Runs", "pinned": 3] }
        let rig = await Deed.open(backend), store = rig.store
        #expect(await store.saveProfile(Self.crew, AtGroupAboutPatch(displayName: "Crew"), picture: Deed.Picture()))
        let saved = try #require(backend.record(Deed.meta, Self.crew, AtGrp.about)), cid = try #require(AtGroupProfile.cid(of: saved["avatar"]))
        #expect(saved["displayName"] == "Crew" && saved["description"] == "Runs", "what it leaves out stays")
        #expect(backend.read { $0.blobs[cid]?.type } == "image/png")
        #expect(store.groups[Self.crew]?.profile?.about?.displayName == "Crew" && store.groups[Self.crew]?.profile?.config?.joinPolicy == "approval")
        #expect(rig.kept()?.contains(#""displayName":"Crew""#) == true)

        // A new picture isn't written over the old where it didn't go up.
        backend.refuse("upload", 413)
        #expect(await !store.saveProfile(Self.crew, AtGroupAboutPatch(displayName: "Late"), picture: Deed.Picture()))
        #expect(backend.record(Deed.meta, Self.crew, AtGrp.about) == saved && !backend.takeCalls().suffix(1).contains("alex act \(Self.put)"))

        #expect(await store.setJoinPolicy(Self.crew, .invite))
        #expect(backend.record(Deed.meta, Self.crew, AtGrp.config)?["joinPolicy"] == "invite" && store.groups[Self.crew]?.profile?.config?.joinPolicy == "invite")
        #expect(rig.kept()?.contains(#""joinPolicy":"invite""#) == true)
    }

    /// Saved from a page that never read it: read first, or everything the
    /// patch leaves out would go.
    @Test func savingDetailsNotRead() async {
        let rig = await Deed.open(), store = rig.store
        store.edit(Self.crew) { $0.profile = nil }
        #expect(await store.saveProfile(Self.crew, AtGroupAboutPatch(description: "Runs")))
        #expect(rig.backend.record(Deed.meta, Self.crew, AtGrp.about)?["displayName"] == "The Crew")
        #expect(store.groups[Self.crew]?.profile?.about?.displayName == "The Crew" && store.groups[Self.crew]?.profile?.config?.joinPolicy == "approval")
        store.edit(Self.crew) { $0.profile = nil }
        rig.backend.refuse("read", 502)
        _ = rig.backend.takeCalls()
        #expect(await !store.saveProfile(Self.crew, AtGroupAboutPatch(description: "")))
        #expect(rig.backend.takeCalls() == ["alex read"])
    }

    // MARK: Who is in it

    @Test func lettingPeopleIn() async throws {
        let rig = await Deed.open(), store = rig.store
        #expect(await store.admit(Self.crew, Self.casey, roles: ["member", "captain"]))
        let casey = try #require(store.groups[Self.crew]?.roster?.member(Self.casey))
        #expect(Set(casey.roles) == ["member", "captain"] && casey.isConfirmed == false && casey.createdAt == GroupBackend.now)
        #expect(store.groups[Self.crew]?.requests == [] && !store.noticeRows.contains { $0["type"] == "group_requests" })
        let other = await Deed.open()
        #expect(await other.store.deny(Self.crew, Self.casey))
        #expect(other.store.groups[Self.crew]?.requests == [] && other.store.groups[Self.crew]?.roster?.member(Self.casey) == nil)
    }

    /// Someone else let them in meanwhile, and gave them a role: they keep it.
    @Test func lettingInWhoIsIn() async {
        let rig = await Deed.open(), since = "2026-10-10T09:00:00.000Z"
        rig.backend.edit { $0.put(AtGroups.membershipRecord(roles: ["captain"], createdAt: since), Deed.members, Self.crew, AtGrp.membership, Self.casey) }
        #expect(await rig.store.admit(Self.crew, Self.casey))
        #expect(rig.backend.record(Deed.members, Self.crew, AtGrp.membership, Self.casey) == AtGroups.membershipRecord(roles: ["captain"], createdAt: since))
        #expect(rig.store.groups[Self.crew]?.requests == [] && rig.messages.isEmpty)
    }

    @Test func changingRoles() async throws {
        let rig = await Deed.open(), store = rig.store
        #expect(await store.setRoles(Self.crew, Self.blair, ["member", "captain"], from: ["member"]))
        let written = try #require(rig.backend.record(Deed.members, Self.crew, AtGrp.membership, Self.blair))
        #expect(written["createdAt"] == "2026-09-01T00:00:00.000Z", "when they came in stays")
        #expect(Set(store.groups[Self.crew]?.roster?.member(Self.blair)?.roles ?? []) == ["member", "captain"])
        #expect(await store.remove(Self.crew, Self.blair))
        #expect(store.groups[Self.crew]?.roster?.members.map(\.did) == [Self.alex])
    }

    @Test func invitingPeople() async {
        let rig = await Deed.open(), store = rig.store, dana = "did:plc:dana"
        // Dana has nowhere to leave one, so nobody after is asked.
        #expect(await store.invite(Self.crew, [Self.blair, dana, Self.casey], message: " Come ") == 1)
        #expect(rig.backend.takeCalls().count == 2 && rig.messages == ["error Couldn’t send an invite."])
        let sent = await store.loadInvitesSent(Self.crew) ?? []
        #expect(sent.map(\.invitee) == [Self.blair, Self.casey] && sent.first?.message == "Come")
        #expect(await store.invite(Self.crew, [], message: nil) == 0)
        #expect(await store.revokeInvite(Self.crew, uri: sent[0].uri))
        #expect(store.groups[Self.crew]?.sent?.map(\.uri) == [sent[1].uri])
        #expect(await store.loadInvitesSent(Self.crew)?.count == 1)
    }

    // MARK: Tracking

    @Test func settingUpTracking() async throws {
        let rig = await Deed.open(), store = rig.store
        let made = try #require(await store.setUpTracking(Self.crew))
        #expect(SpaceURI.parse(made)?.type == AtGrp.trackerSpaceType && rig.backend.read { $0.policies[made] } == AtGroupPolicy.trackerSpace.json)
        #expect(store.groups[Self.crew]?.trackerSpace == made && store.groups[Self.crew]?.roster?.trackerSpace == made)
        #expect(rig.kept()?.contains(made) == true)
        await rig.settle { rig.spaces.groups.contains { $0.uri == made } }
        _ = rig.backend.takeCalls()
        #expect(await store.setUpTracking(Self.crew) == made && rig.backend.calls.isEmpty, "it has one")
        #expect(rig.messages.isEmpty)
    }

    /// Another admin made one since the roster was read: that is the one, or the
    /// group's challenges would be split between two.
    @Test func trackingSetUpByAnother() async {
        let rig = await Deed.open(), store = rig.store
        rig.backend.edit { state in
            state.put(["$type": .string(AtGrp.space), "space": .string(Deed.tracking), "createdAt": .string(GroupBackend.now)], Deed.members, Self.crew, AtGrp.space, "3kone")
            state.spaces[Deed.tracking] = [:]
        }
        #expect(await store.setUpTracking(Self.crew) == Deed.tracking)
        #expect(!rig.backend.takeCalls().contains { $0.hasSuffix("createSpace") } && store.groups[Self.crew]?.trackerSpace == Deed.tracking)
        await rig.settle { rig.spaces.groups.contains { $0.uri == Deed.tracking } }

        // Nor is one made where the roster can't be read.
        let blind = await Deed.open()
        blind.backend.edit { $0.silent = [Self.crew] }
        #expect(await blind.store.setUpTracking(Self.crew) == nil)
        #expect(blind.messages == ["error Couldn’t set up tracking in the group."] && !blind.backend.takeCalls().contains { $0.hasSuffix("createSpace") })
    }

    /// Pressed twice, as from two pages over it: one space.
    @Test func trackingSetUpTwice() async {
        let rig = await Deed.open(), store = rig.store
        async let first = store.setUpTracking(Self.crew)
        async let second = store.setUpTracking(Self.crew)
        let both = await (first, second)
        #expect(both.0 != nil && both.0 == both.1)
        #expect(rig.backend.takeCalls().filter { $0.hasSuffix("createSpace") }.count == 1)
        #expect(store.groups[Self.crew]?.roster?.spaces.count == 1 && store.groups[Self.crew]?.trackerSpace == both.0)
    }

    /// The roster it reads first may be from before something else that was
    /// done meanwhile, and doesn't put that back.
    @Test(arguments: [AtGroupDeed.admit, .setRoles, .remove, .saveARole, .removeARule]) func trackingOverAnotherChange(_ deed: AtGroupDeed) async {
        let rig = await Deed.open(), store = rig.store, gate = rig.backend.hold(nth: 1)
        async let made = store.setUpTracking(Self.crew)
        await rig.settle { gate.isWaiting }
        #expect(await deed.run(store))
        let after = store.groups[Self.crew]?.roster
        gate.open()
        #expect(await made != nil)
        let now = store.groups[Self.crew]?.roster
        #expect(now?.members.map(\.did).sorted() == after?.members.map(\.did).sorted() && now?.rules == after?.rules)
        #expect(now?.roles.map(\.id).sorted() == after?.roles.map(\.id).sorted())
        #expect(now?.member(Self.blair)?.roles == after?.member(Self.blair)?.roles)
    }

    // MARK: Roles and rules

    @Test func roles() async throws {
        let rig = await Deed.open(), store = rig.store
        var ids: [String] { store.groups[Self.crew]?.roster?.roles.map(\.id) ?? [] }
        let draft = AtGroupRoleDraft(displayName: "Coach", description: "Plans the runs", isDefault: true, canAssign: ["member"])
        #expect(await store.saveRole(Self.crew, id: "coach", draft, from: nil))
        #expect(ids == ["admin", "captain", "member", "coach"])
        let held = store.groups[Self.crew]?.roster?.roles.last
        #expect(held?.name == "Coach" && held?.description == "Plans the runs" && held?.isDefault == true && held?.canAssign == ["member"])
        await store.loadGroup(Self.crew, force: true)
        #expect(store.groups[Self.crew]?.roster?.roles.first { $0.id == "coach" } == held, "as it reads back")
        let captain = AtGroupAdmin.roleDraft(store.groups[Self.crew]?.roster?.role("captain"))
        #expect(await store.saveRole(Self.crew, id: "captain", AtGroupRoleDraft(displayName: "Skipper"), from: captain))
        #expect(store.groups[Self.crew]?.roster?.roles.first { $0.id == "captain" }?.name == "Skipper" && ids.count == 4)
        #expect(await store.removeRole(Self.crew, id: "coach"))
        #expect(ids == ["admin", "captain", "member"])
    }

    @Test func rules() async throws {
        let rig = await Deed.open(), store = rig.store
        var titles: [String] { store.groups[Self.crew]?.roster?.rules.map(\.title) ?? [] }
        func order(_ rkey: String) -> JSONValue? { rig.backend.record(Deed.members, Self.crew, AtGrp.rule, rkey)?["order"] }
        #expect(titles == ["Be kind", "Be on time", "Bring water"])
        #expect(await store.saveRule(Self.crew, AtGroupRuleDraft(title: "Have fun", text: "Always")))
        let new = try #require(store.groups[Self.crew]?.roster?.rules.last)
        #expect(new.title == "Have fun" && new.order == 3 && order(new.rkey) == 3, "a new one goes last")
        #expect(await store.saveRule(Self.crew, AtGroupRuleDraft(title: "Be early"), rkey: "3krule1"))
        #expect(titles == ["Be kind", "Be early", "Bring water", "Have fun"] && order("3krule1") == 1, "a changed one stays where it is")
        #expect(await store.removeRule(Self.crew, rkey: "3krule2"))
        #expect(titles == ["Be kind", "Be early", "Have fun"])

        // The first two change places, so those two are written.
        _ = rig.backend.takeCalls()
        #expect(await store.setRuleOrder(Self.crew, ["3krule1", "3krule0", new.rkey]))
        #expect(rig.backend.calls.compactMap { $0.input?["rkey"]?.stringValue } == ["3krule1", "3krule0", new.rkey], "and the last, whose number had a gap before it")
        #expect(titles == ["Be early", "Be kind", "Have fun"])
        _ = rig.backend.takeCalls()
        #expect(await store.setRuleOrder(Self.crew, ["3krule0"]), "those it doesn’t name follow")
        #expect(titles == ["Be kind", "Be early", "Have fun"] && rig.backend.takeCalls().filter { $0.hasSuffix(Self.put) }.count == 2)
        // So already, though the last one's number has a gap before it again.
        #expect(await store.removeRule(Self.crew, rkey: "3krule1"))
        _ = rig.backend.takeCalls()
        #expect(await store.setRuleOrder(Self.crew, ["3krule0", "3krule1", new.rkey]))
        #expect(titles == ["Be kind", "Have fun"] && !rig.backend.takeCalls().contains { $0.hasSuffix(Self.put) })
        let held = store.groups[Self.crew]?.roster?.rules
        await store.loadGroup(Self.crew, force: true)
        #expect(store.groups[Self.crew]?.roster?.rules == held)
    }

    /// Stopped between two of its writes: what is there now is read again.
    @Test func anOrderHalfDone() async {
        let rig = await Deed.open(), store = rig.store, gate = rig.backend.hold(Self.put)
        async let saved = store.setRuleOrder(Self.crew, ["3krule1", "3krule2", "3krule0"])
        await rig.settle { gate.isWaiting }
        rig.backend.refuse(Self.put, 502, once: true)
        gate.open()
        #expect(await !saved)
        #expect(rig.messages == ["error Couldn’t save the order."])
        #expect(rig.backend.takeCalls() == ["alex read", "alex act \(Self.put)", "alex read", "alex act \(Self.put)", "alex read", "alex read"])
        #expect(store.groups[Self.crew]?.roster?.rules.first { $0.rkey == "3krule1" }?.order == 0, "the one that was written")
    }

    // MARK: Who sees it, finds it and takes part

    /// Read again before it is written whole: another app may have changed it,
    /// and what this one doesn't know of it stays.
    @Test func policies() async throws {
        let rig = await Deed.open(), store = rig.store
        _ = await store.loadPolicy(Self.crew, space: Deed.meta)
        rig.backend.edit { $0.policies[Deed.meta]?["later"] = ["a": 1] }
        #expect(await store.setProfilePublic(Self.crew, false))
        let written = try #require(rig.backend.read { $0.policies[Deed.meta] })
        #expect(written["publicRead"] == false && written["later"] == ["a": 1] && written["grants"] == [["role": "member", "read": true]])
        #expect(store.groups[Self.crew]?.policies[Deed.meta]?.json == written)
        #expect(await store.setTrackingRoles(Self.crew, space: Deed.members, ["captain"], from: ["member"]))
        #expect(store.groups[Self.crew]?.policies[Deed.members]?.rolesTakingPart == ["captain"])
        rig.backend.refuse("com.atproto.space.getSpace", 502)
        _ = rig.backend.takeCalls()
        #expect(await !store.setProfilePublic(Self.crew, true))
        #expect(rig.backend.takeCalls().count == 1, "nothing is written over a policy it couldn't read")
        #expect(rig.messages == ["error Couldn’t change who can see the group."])
        #expect(await store.loadPolicy(Self.crew, space: Deed.meta) == nil)
        #expect(rig.messages.last == "error Couldn’t read the space’s settings.")
    }

    @Test func beingFound() async {
        let rig = await Deed.open(), store = rig.store
        #expect(await store.setListed(Self.crew, true))
        #expect(store.groups[Self.crew]?.isListed == true && rig.backend.read { $0.groups[Self.crew]?.isListed } == true)
        #expect(await store.setListed(Self.crew, false))
        #expect(store.groups[Self.crew]?.isListed == false && rig.backend.takeCalls().last == "alex act com.atproto.repo.deleteRecord")
    }
}
