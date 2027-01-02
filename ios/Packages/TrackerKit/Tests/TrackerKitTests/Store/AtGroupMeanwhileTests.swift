// What someone else changes in a group while this account changes it too
// (docs/ios/port/00-conventions.md C-297, C-299): a write stands on the group's
// own records as they are just before it, and leaves alone what it didn't mean
// to change.

import Foundation
import Testing
@testable import TrackerKit

@MainActor struct AtGroupMeanwhileTests {
    private typealias Deed = AtGroupDeed
    private nonisolated static let alex = Deed.alex, blair = Deed.blair, casey = Deed.casey, crew = Deed.crew
    private nonisolated static let put = "com.atproto.space.putRecord"

    private static func rule(_ title: String, _ order: Int) -> JSONObject {
        ["$type": .string(AtGrp.rule), "title": .string(title), "order": .int(order)]
    }

    // MARK: A member's host that takes its time

    /// A confirmation is on its member's host, which may take as long as a read
    /// may. No write waits for one, and who has confirmed is still known.
    @Test(arguments: [AtGroupDeed.admit, .setRoles, .saveARole, .removeARole, .saveARule, .orderTheRules, .setUpTracking])
    func notHeldUpByAMember(_ deed: AtGroupDeed) async {
        let rig = await Deed.open(), backend = rig.backend, gate = backend.hold(AtGrp.confirmation)
        async let done = deed.run(rig.store)
        await rig.settle()
        #expect(backend.calls.contains { $0.route == "act" }, "it was written without them")
        gate.open()
        #expect(await done)
        let roster = rig.store.groups[Self.crew]?.roster
        #expect(roster?.confirmedCount == 2 && roster?.isPartial == false)
        #expect(roster?.member(Self.blair)?.isConfirmed == true && roster?.members.first?.isConfirmed == true)
    }

    /// Another admin saves while the confirmations are still out: theirs stays.
    @Test(arguments: [AtGroupDeed.saveARole, .setRoles, .saveARule]) func anotherAdminMeanwhile(_ deed: AtGroupDeed) async throws {
        let rig = await Deed.open(), store = rig.store, backend = rig.backend, gate = backend.hold(AtGrp.confirmation)
        let captain = AtGroupAdmin.roleDraft(store.groups[Self.crew]?.roster?.role("captain")), rule = AtGroupRuleDraft(title: "Be kind")
        let save = Task { () -> Bool in
            switch deed {
            case .saveARole:
                var draft = captain
                draft.description = "Leads"
                return await store.saveRole(Self.crew, id: "captain", draft, from: captain)
            case .setRoles: return await store.setRoles(Self.crew, Self.blair, ["member", "captain"], from: ["member"])
            default: return await store.saveRule(Self.crew, AtGroupRuleDraft(title: "Be kind", text: "Always"), rkey: "3krule0", from: rule)
            }
        }
        await rig.settle()
        let may: JSONValue = ["space:org.atgrp.members?skey=self&collection=org.atgrp.rule"]
        backend.edit { state in
            state.put(["$type": .string(AtGrp.role), "displayName": "Captain", "permissions": may, "canAssign": []], Deed.members, Self.crew, AtGrp.role, "captain")
            state.put(AtGroups.membershipRecord(roles: ["member", "coach"], createdAt: GroupBackend.now), Deed.members, Self.crew, AtGrp.membership, Self.blair)
            state.put(Self.rule("Be kinder", 0), Deed.members, Self.crew, AtGrp.rule, "3krule0")
        }
        gate.open()
        #expect(await save.value)
        #expect(backend.record(Deed.members, Self.crew, AtGrp.role, "captain")?["permissions"] == may)
        #expect(backend.read { $0.roles(Self.blair, in: Self.crew) }.contains("coach"))
        #expect(backend.record(Deed.members, Self.crew, AtGrp.rule, "3krule0")?["title"] == "Be kinder")
    }

    /// Someone let in since the roster was read: whether they said yes is asked
    /// of their host after all, and until it answers they aren't taken for one
    /// who hasn't.
    @Test func someoneNewMeanwhile() async {
        let rig = await Deed.open(), store = rig.store, backend = rig.backend, gate = backend.hold(AtGrp.confirmation)
        backend.edit { state in
            state.put(AtGroups.membershipRecord(roles: [], createdAt: GroupBackend.now), Deed.members, Self.crew, AtGrp.membership, Self.casey)
            state.put(AtGroups.confirmationRecord(now: .now), Deed.members, Self.casey, AtGrp.confirmation, "self")
        }
        #expect(await store.saveRule(Self.crew, AtGroupRuleDraft(title: "Lights")))
        #expect(store.groups[Self.crew]?.roster?.member(Self.casey).map(\.isConfirmed) == .some(nil) && store.groups[Self.crew]?.roster?.isPartial == true)
        gate.open()
        await rig.settle()
        #expect(store.groups[Self.crew]?.roster?.confirmedCount == 3 && store.groups[Self.crew]?.roster?.isPartial == false)
        #expect(store.groups[Self.crew]?.roster?.rules.last?.title == "Lights")
    }

    /// Two tracker spaces would split the group's challenges.
    @Test func trackingWhileAMemberIsSlow() async {
        let rig = await Deed.open(), store = rig.store, backend = rig.backend, gate = backend.hold(AtGrp.confirmation)
        let made = Task { await store.setUpTracking(Self.crew) }
        await rig.settle()
        // Another admin's app looks before it makes one, as this one does.
        let isThere = backend.read { !$0.rows(Deed.members, Self.crew, AtGrp.space).isEmpty }
        backend.edit { state in
            guard !isThere else { return }
            state.spaces[Deed.tracking] = [:]
            state.put(["$type": .string(AtGrp.space), "space": .string(Deed.tracking), "createdAt": .string(GroupBackend.now)], Deed.members, Self.crew, AtGrp.space, "3kone")
        }
        gate.open()
        #expect(await made.value != nil)
        #expect(backend.read { $0.rows(Deed.members, Self.crew, AtGrp.space).count } == 1)
    }

    // MARK: What another app wrote

    /// A field this app doesn't know, on every record it writes whole.
    @Test func whatItDoesntKnowStays() async {
        let backend = Deed.world()
        backend.edit { state in
            func mark(_ space: String, _ collection: String, _ rkey: String = "self") {
                var record = state.rows(space, Self.crew, collection)[rkey]?.objectValue ?? [:]
                record["later"] = ["by": "another app"]
                state.put(record, space, Self.crew, collection, rkey)
            }
            mark(Deed.meta, AtGrp.about)
            mark(Deed.meta, AtGrp.config)
            mark(Deed.members, AtGrp.role, "captain")
            mark(Deed.members, AtGrp.membership, Self.blair)
            for rule in 0 ..< 3 { mark(Deed.members, AtGrp.rule, "3krule\(rule)") }
        }
        let rig = await Deed.open(backend), store = rig.store
        func isKept(_ space: String, _ collection: String, _ rkey: String = "self") -> Bool {
            backend.record(space, Self.crew, collection, rkey)?["later"] == ["by": "another app"]
        }
        #expect(await store.saveProfile(Self.crew, AtGroupAboutPatch(description: "Runs")))
        #expect(isKept(Deed.meta, AtGrp.about) && backend.record(Deed.meta, Self.crew, AtGrp.about)?["description"] == "Runs")
        #expect(await store.saveProfile(Self.crew, AtGroupAboutPatch(description: "")))
        #expect(isKept(Deed.meta, AtGrp.about) && backend.record(Deed.meta, Self.crew, AtGrp.about)?["description"] == nil, "a blank one goes")
        #expect(await store.setJoinPolicy(Self.crew, .open))
        #expect(isKept(Deed.meta, AtGrp.config) && backend.record(Deed.meta, Self.crew, AtGrp.config)?["joinPolicy"] == "open")
        let captain = AtGroupAdmin.roleDraft(store.groups[Self.crew]?.roster?.role("captain"))
        #expect(await store.saveRole(Self.crew, id: "captain", AtGroupRoleDraft(displayName: "Skipper"), from: captain))
        #expect(isKept(Deed.members, AtGrp.role, "captain"))
        #expect(await store.setRoles(Self.crew, Self.blair, ["member", "captain"], from: ["member"]))
        #expect(await store.admit(Self.crew, Self.blair))
        #expect(isKept(Deed.members, AtGrp.membership, Self.blair) && backend.read { $0.roles(Self.blair, in: Self.crew) } == ["member", "captain"])
        #expect(await store.setRuleOrder(Self.crew, ["3krule1", "3krule2", "3krule0"]))
        #expect(await store.saveRule(Self.crew, AtGroupRuleDraft(title: "Be kinder"), rkey: "3krule0"))
        #expect((0 ..< 3).allSatisfy { isKept(Deed.members, AtGrp.rule, "3krule\($0)") })
        #expect(rig.messages.isEmpty)
    }

    // MARK: The details

    /// The picture may take a while to go up. What is saved stands on the
    /// details as they are after that.
    @Test func whileAPictureGoesUp() async throws {
        let rig = await Deed.open(), store = rig.store, backend = rig.backend, gate = backend.hold("upload")
        async let saved = store.saveProfile(Self.crew, AtGroupAboutPatch(description: "Runs"), picture: Deed.Picture())
        await rig.settle { gate.isWaiting }
        backend.edit { $0.put(["$type": .string(AtGrp.about), "displayName": "The Early Crew", "website": "https://crew.test"], Deed.meta, Self.crew, AtGrp.about, "self") }
        gate.open()
        #expect(await saved)
        let now = try #require(backend.record(Deed.meta, Self.crew, AtGrp.about))
        #expect(now["displayName"] == "The Early Crew" && now["website"] == "https://crew.test" && now["description"] == "Runs" && now["avatar"] != nil)
    }

    /// With its details gone, a description alone would leave a group with no name.
    @Test func detailsThatAreGone() async {
        let rig = await Deed.open(), store = rig.store, backend = rig.backend
        backend.edit { $0.delete(Deed.meta, Self.crew, AtGrp.about, "self") }
        #expect(await !store.saveProfile(Self.crew, AtGroupAboutPatch(description: "Runs")))
        #expect(rig.messages == ["error \(AtGroupAdmin.detailsGone)"])
        #expect(backend.record(Deed.meta, Self.crew, AtGrp.about) == nil && !backend.calls.contains { $0.method == Self.put })
        #expect(await store.saveProfile(Self.crew, AtGroupAboutPatch(displayName: "Crew", description: "Runs")))
        #expect(backend.record(Deed.meta, Self.crew, AtGrp.about)?["displayName"] == "Crew")
    }

    // MARK: A role given, a rule changed, a request gone

    /// Someone was given the role since its sheet opened: they would be left
    /// with one that is gone, and get back whatever is made under its name.
    @Test func aRoleSomeoneHasNow() async {
        let rig = await Deed.open(), store = rig.store, backend = rig.backend
        backend.edit { $0.put(AtGroups.membershipRecord(roles: ["member", "captain"], createdAt: GroupBackend.now), Deed.members, Self.crew, AtGrp.membership, Self.blair) }
        #expect(await !store.removeRole(Self.crew, id: "captain"))
        #expect(rig.messages == ["error One person has this role. Take it off them first."])
        #expect(backend.record(Deed.members, Self.crew, AtGrp.role, "captain") != nil)
        #expect(store.groups[Self.crew]?.roster?.member(Self.blair)?.roles == ["member", "captain"], "the sheet has them now")
        #expect(await store.setRoles(Self.crew, Self.blair, ["member"], from: ["member", "captain"]))
        #expect(await store.removeRole(Self.crew, id: "captain"))
        #expect(backend.record(Deed.members, Self.crew, AtGrp.role, "captain") == nil)
    }

    /// An order writes each rule whose place changes, one at a time, so another
    /// admin may change one, take it away or add one before its turn comes.
    @Test func rulesChangedWhileTheirOrderIsSaved() async {
        let rig = await Deed.open(), store = rig.store, backend = rig.backend, gate = backend.hold(Self.put)
        async let saved = store.setRuleOrder(Self.crew, ["3krule1", "3krule2", "3krule0"])
        await rig.settle { gate.isWaiting }
        // The first one written is "Be on time"; these two are still to come.
        backend.edit { state in
            state.put(["$type": .string(AtGrp.rule), "title": "Be kinder", "text": "Always", "order": 0], Deed.members, Self.crew, AtGrp.rule, "3krule0")
            state.delete(Deed.members, Self.crew, AtGrp.rule, "3krule2")
            state.put(Self.rule("Lights", 3), Deed.members, Self.crew, AtGrp.rule, "3krule3")
        }
        gate.open()
        #expect(await saved)
        #expect(backend.record(Deed.members, Self.crew, AtGrp.rule, "3krule2") == nil, "one that went isn't put back")
        let kinder = backend.record(Deed.members, Self.crew, AtGrp.rule, "3krule0")
        #expect(kinder?["title"] == "Be kinder" && kinder?["text"] == "Always" && kinder?["order"] == 2)
        let shown = store.groups[Self.crew]?.roster?.rules
        #expect(shown?.map(\.title) == ["Be on time", "Be kinder", "Lights"] && rig.messages.isEmpty)
    }

    /// They took their request back, or another admin turned it down.
    @Test func aRequestThatWent() async {
        let rig = await Deed.open(), store = rig.store, backend = rig.backend
        backend.edit { $0.groups[Self.crew]?.requests = [] }
        #expect(await !store.admit(Self.crew, Self.casey))
        #expect(rig.messages == ["error That request is gone."] && backend.read { $0.roles(Self.casey, in: Self.crew) }.isEmpty)
        #expect(store.groups[Self.crew]?.requests == [] && !store.noticeRows.contains { $0["type"] == "group_requests" })
    }

    // MARK: Who takes part

    /// Each of two admins takes a role out, from the same two: neither meant
    /// that nobody takes part.
    @Test func nobodyLeftToTakePart() async {
        let rig = await Deed.open(), store = rig.store, backend = rig.backend, both = ["member", "captain"]
        #expect(await store.setTrackingRoles(Self.crew, space: Deed.members, both, from: ["member"]))
        #expect(await store.setTrackingRoles(Self.crew, space: Deed.members, ["captain"], from: both))
        let policy = backend.read { $0.policies[Deed.members] }
        #expect(await !store.setTrackingRoles(Self.crew, space: Deed.members, ["member"], from: both))
        #expect(rig.messages == ["error \(AtGroupAdmin.trackingNobody)"])
        #expect(backend.read { $0.policies[Deed.members] } == policy)
        #expect(store.groups[Self.crew]?.policies[Deed.members]?.rolesTakingPart == ["captain"], "the sheet shows who does now")
    }
}
