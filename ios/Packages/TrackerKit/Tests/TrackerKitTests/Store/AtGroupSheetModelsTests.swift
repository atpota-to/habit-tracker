// 13-screens-social-you.md §6.10: the sheets over a group's page. Every one is
// put through the same things here (it lands, it is refused, a second press, no
// connection, the account gone in the middle, the ability gone), then what each
// of the smaller ones opens on and offers. The words are `AtGroupAdminTests`';
// roles, rules and invites have suites of their own.

import Foundation
import Testing
@testable import TrackerKit

private typealias Deed = AtGroupDeed
private let crew = Deed.crew, alex = Deed.alex, blair = Deed.blair
private let put = "com.atproto.space.putRecord", delete = "com.atproto.space.deleteRecord", updateSpace = "com.atproto.space.updateSpace"

/// Each sheet with something to save, and its button.
enum AtGroupPress: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case details, joinPolicy, visibility, listing, tracking, memberRoles, newRole, removeRole, newRule, ruleOrder, removeRule, invite, takeBack

    var testDescription: String { rawValue }

    /// The write it makes, what is said when that lands ("" for nothing), and when the host refuses without a word.
    var words: (call: String, lands: String, fails: String) {
        switch self {
        case .details: (put, "The group’s details are saved.", "Couldn’t save the group’s details.")
        case .joinPolicy: (put, "Anyone can join.", "Couldn’t change who can join.")
        case .visibility: (updateSpace, AtGroupAdmin.Visibility(publicRead: false).saved, "Couldn’t change who can see the group.")
        case .listing: ("com.atproto.repo.putRecord", AtGroupAdmin.Listing(isListed: true).saved, "Couldn’t change whether the group can be found.")
        case .tracking: (updateSpace, "Saved. Who takes part changes at once.", "Couldn’t change who takes part.")
        case .memberRoles: (put, "Blair’s roles are saved.", "Couldn’t change their roles.")
        case .newRole: (put, AtGroupAdmin.roleSaved("Coach", isNew: true), "Couldn’t save the role.")
        case .removeRole: (delete, "Captain is gone.", "Couldn’t remove the role.")
        case .newRule: (put, "", "Couldn’t save the rule.")
        case .ruleOrder: (put, "", "Couldn’t save the order.")
        case .removeRule: (delete, "Be kind is gone.", "Couldn’t remove the rule.")
        case .invite: ("com.atproto.space.createRecord", "Casey is invited.", "Couldn’t send an invite.")
        case .takeBack: (delete, "The invite to Casey is taken back.", "Couldn’t take the invite back.")
        }
    }

    /// Those whose button closes the sheet when it lands.
    var closes: Bool { ![.newRole, .removeRole, .newRule, .ruleOrder, .removeRule, .takeBack].contains(self) }

    /// The sheet open and ready, something changed in it, and what its button does.
    @MainActor func open(_ sheet: AtGroupSheetRig) async -> (model: any AtGroupSheetModel, press: @MainActor () async -> AtGroupSheetNext) {
        let cx = sheet.cx
        func ready(_ model: any AtGroupSheetModel) async {
            model.start()
            await sheet.settle()
        }
        switch self {
        case .details:
            let model = AtGroupDetailsModel(cx, group: AtGroupDeed.crew)
            await ready(model)
            model.draft.displayName = "Crew two"
            return (model, model.save)
        case .joinPolicy:
            let model = AtGroupJoinPolicyModel(cx, group: AtGroupDeed.crew)
            await ready(model)
            model.pick(.open)
            return (model, model.save)
        case .visibility:
            let model = AtGroupVisibilityModel(cx, group: AtGroupDeed.crew)
            await ready(model)
            model.pick(.init(publicRead: false))
            return (model, model.save)
        case .listing:
            let model = AtGroupListingModel(cx, group: AtGroupDeed.crew)
            await ready(model)
            model.pick(.init(isListed: true))
            return (model, model.save)
        case .tracking:
            let model = AtGroupTrackingModel(cx, group: AtGroupDeed.crew)
            await ready(model)
            model.set("member", on: false)
            model.set("captain", on: true)
            return (model, model.save)
        case .memberRoles:
            let model = AtGroupMemberRolesModel(cx, group: AtGroupDeed.crew, did: AtGroupDeed.blair, name: "Blair")
            await ready(model)
            model.set("captain", on: true)
            return (model, model.save)
        case .newRole:
            let model = AtGroupRolesModel(cx, group: AtGroupDeed.crew)
            await ready(model)
            model.open(nil)
            model.name = "Coach"
            return (model, model.save)
        case .removeRole:
            let model = AtGroupRolesModel(cx, group: AtGroupDeed.crew)
            await ready(model)
            model.open("captain")
            return (model, { await model.remove(); return .stay })
        case .newRule:
            let model = AtGroupRulesModel(cx, group: AtGroupDeed.crew)
            await ready(model)
            model.open(nil)
            model.title = "Have fun"
            return (model, model.save)
        case .ruleOrder:
            let model = AtGroupRulesModel(cx, group: AtGroupDeed.crew)
            await ready(model)
            model.openOrder()
            _ = model.move("3krule0", by: 1)
            return (model, { await model.saveOrder(); return .stay })
        case .removeRule:
            let model = AtGroupRulesModel(cx, group: AtGroupDeed.crew)
            await ready(model)
            model.open(model.rules[0])
            return (model, { await model.remove(); return .stay })
        case .invite:
            let model = AtGroupInvitesModel(cx, group: AtGroupDeed.crew)
            await ready(model)
            model.picker.hold([PickedPerson(did: AtGroupDeed.casey, handle: "casey.test", displayName: "Casey")])
            return (model, model.send)
        case .takeBack:
            let model = AtGroupInvitesOutModel(cx, group: AtGroupDeed.crew)
            await ready(model)
            return (model, {
                if case .rows(let rows) = model.body, let row = rows.first { await model.takeBack(row) }
                return .stay
            })
        }
    }
}

@MainActor struct AtGroupSheetModelsTests {
    private func open(_ press: AtGroupPress) async throws -> AtGroupSheetRig {
        press == .tracking ? try await .tracking() : try await .open()
    }

    // MARK: Every sheet's button

    /// It says so and closes, or goes back to its list.
    @Test(arguments: AtGroupPress.allCases) func lands(_ press: AtGroupPress) async throws {
        let sheet = try await open(press), (model, go) = await press.open(sheet)
        #expect(model.phase == .ready && !model.isOver && !model.isSaving && !model.waits)
        sheet.clear()
        #expect(await go() == (press.closes ? .close : .stay))
        #expect(sheet.said == (press.words.lands.isEmpty ? [] : ["success \(press.words.lands)"]) && sheet.refusals.isEmpty && !model.isSaving)
        #expect(sheet.backend.takeCalls().contains { $0.hasSuffix(press.words.call) })
        model.stop()
    }

    /// The store says why; the sheet stays as it was, and can be sent again.
    @Test(arguments: AtGroupPress.allCases) func refused(_ press: AtGroupPress) async throws {
        let sheet = try await open(press), (model, go) = await press.open(sheet)
        sheet.clear()
        sheet.backend.refuse(press.words.call, 502)
        #expect(await go() == .stay)
        #expect(sheet.said.isEmpty && sheet.refusals == ["error \(press.words.fails)"] && !model.isSaving && !model.isOver)
        sheet.backend.accept(press.words.call)
        #expect(await go() == (press.closes ? .close : .stay))
        #expect(sheet.said == (press.words.lands.isEmpty ? [] : ["success \(press.words.lands)"]))
        model.stop()
    }

    /// While one is out the button is busy, and another press sends nothing.
    @Test(arguments: AtGroupPress.allCases) func pressedTwice(_ press: AtGroupPress) async throws {
        let sheet = try await open(press), (model, go) = await press.open(sheet)
        sheet.clear()
        let gate = sheet.backend.hold(press.words.call)
        async let first = go()
        await sheet.rig.settle { gate.isWaiting }
        #expect(model.isSaving)
        let asked = sheet.backend.calls.count
        #expect(await go() == .stay)
        #expect(sheet.backend.calls.count == asked && model.isSaving)
        gate.open()
        #expect(await first == (press.closes ? .close : .stay))
        #expect(!model.isSaving && sheet.said.count == (press.words.lands.isEmpty ? 0 : 1))
        model.stop()
    }

    @Test(arguments: AtGroupPress.allCases) func offline(_ press: AtGroupPress) async throws {
        let sheet = try await open(press), (model, go) = await press.open(sheet)
        await sheet.social.set(online: false)
        sheet.clear()
        #expect(model.waits && model.phase == .ready)
        #expect(await go() == .stay)
        #expect(sheet.said == ["info \(AtGroupPage.needsConnection)"] && sheet.backend.takeCalls().isEmpty && !model.isSaving)
        model.stop()
    }

    /// Its answer comes to another account: nothing closes, and nothing is said.
    @Test(arguments: AtGroupPress.allCases, [false, true]) func theAccountGoes(_ press: AtGroupPress, halfway: Bool) async throws {
        let sheet = try await open(press), (model, go) = await press.open(sheet)
        sheet.clear()
        let gate = sheet.backend.hold(press.words.call)
        async let next = go()
        await sheet.rig.settle { gate.isWaiting }
        await sheet.change(halfway: halfway)
        #expect(model.isOver)
        sheet.clear()
        gate.open()
        #expect(await next == .stay)
        await sheet.settle()
        #expect(sheet.said.isEmpty && sheet.refusals.isEmpty)
        _ = sheet.backend.takeCalls()
        #expect(await go() == .stay)
        #expect(sheet.backend.takeCalls().isEmpty)
        model.stop()
    }

    /// Alex isn't an admin any more: it closes, and its button does nothing.
    @Test(arguments: AtGroupPress.allCases) func theAbilityGoes(_ press: AtGroupPress) async throws {
        let sheet = try await open(press), (model, go) = await press.open(sheet)
        sheet.clear()
        sheet.set { entry in
            for at in entry.roster?.members.indices ?? 0 ..< 0 where entry.roster?.members[at].did == alex { entry.roster?.members[at].roles = ["member"] }
        }
        #expect(model.isOver)
        #expect(await go() == .stay)
        #expect(sheet.backend.takeCalls().isEmpty && sheet.said.isEmpty)
        model.stop()
    }

    // MARK: What each opens on

    /// Read as it opens, where the page hasn't: until then nothing is chosen
    /// and nothing saves. What couldn't be read is asked for again by Try
    /// again, and once the device is back online.
    @Test(arguments: [AtGroupPress.details, .joinPolicy, .visibility, .listing, .tracking]) func readsWhatItOpensOn(_ press: AtGroupPress) async throws {
        let sheet = try await open(press), cx = sheet.cx, read = press == .listing ? "com.atproto.repo.getRecord" : Self.reads[press]!
        sheet.set { entry in
            entry.profile = nil
            entry.policies = [:]
            entry.isListed = nil
        }
        let model: any AtGroupSheetModel, canSave: () -> Bool, isBlank: () -> Bool, save: () async -> AtGroupSheetNext
        switch press {
        case .details:
            let its = AtGroupDetailsModel(cx, group: crew)
            (model, canSave, isBlank, save) = (its, { its.canSave }, { its.draft.displayName.isEmpty }, its.save)
        case .joinPolicy:
            let its = AtGroupJoinPolicyModel(cx, group: crew)
            (model, canSave, isBlank, save) = (its, { its.canSave }, { its.chosen == nil }, its.save)
            its.pick(.open)
        case .visibility:
            let its = AtGroupVisibilityModel(cx, group: crew)
            (model, canSave, isBlank, save) = (its, { its.canSave }, { its.chosen == nil }, its.save)
            its.pick(.members)
        case .listing:
            let its = AtGroupListingModel(cx, group: crew)
            (model, canSave, isBlank, save) = (its, { its.canSave }, { its.chosen == nil }, its.save)
            its.pick(.listed)
        default:
            let its = AtGroupTrackingModel(cx, group: crew)
            (model, canSave, isBlank, save) = (its, { its.canSave }, { its.boxes.isEmpty }, its.save)
            its.set("captain", on: true)
        }
        let blank: @MainActor () async -> Void = {
            #expect(!canSave() && isBlank())
            #expect(await save() == .stay)
        }

        #expect(model.phase == .reading)
        await blank()
        sheet.clear()
        sheet.backend.refuse(read, 502)
        model.start()
        #expect(model.phase == .reading && !model.isOver)
        await sheet.rig.settle { model.phase != .reading }
        #expect(model.phase == .failed(busy: false) && !model.isOver)
        await blank()

        // Try again, held on its way, then failed again.
        let gate = sheet.backend.hold(read)
        model.retry()
        model.retry()
        await sheet.rig.settle { gate.isWaiting }
        #expect(model.phase == .failed(busy: true))
        gate.open()
        await sheet.rig.settle { model.phase == .failed(busy: false) }

        // Back online asks again by itself.
        await sheet.social.set(online: false)
        sheet.backend.accept(read)
        await sheet.social.set(online: true)
        await sheet.rig.settle { model.phase == .ready }
        #expect(!isBlank() && sheet.said.isEmpty && sheet.refusals.isEmpty, "the sheet's own line says it couldn't")
        model.stop()
    }

    private static let reads: [AtGroupPress: String] = [.details: "read", .joinPolicy: "read", .visibility: "com.atproto.space.getSpace",
                                                        .tracking: "com.atproto.space.getSpace"]

    /// Its settings can only be read as the group: with that session gone the
    /// sheet has nothing to show, says so, and closes.
    @Test func signedOutOfTheGroup() async throws {
        let sheet = try await AtGroupSheetRig.open()
        sheet.set { $0.policies = [:] }
        sheet.backend.edit { $0.sessions = [] }
        let model = AtGroupVisibilityModel(sheet.cx, group: crew)
        model.start()
        await sheet.rig.settle { model.isOver }
        await sheet.settle()
        #expect(sheet.said == ["info Sign in as the group first."] && sheet.refusals.isEmpty)
        model.stop()

        // One that is open keeps what was picked: the press says why.
        let other = try await AtGroupSheetRig.open(), policy = AtGroupJoinPolicyModel(other.cx, group: crew)
        policy.start()
        policy.pick(.open)
        other.backend.edit { $0.sessions = [] }
        #expect(await policy.save() == .stay)
        #expect(other.refusals == ["info Sign in as the group first."] && other.said.isEmpty && !policy.isOver && policy.chosen == .open)
        policy.stop()
    }

    // MARK: Its details

    /// Someone deleted them while the sheet was open. Saving again writes all
    /// it shows, not only what was changed: the name was never typed.
    @Test func detailsThatAreGone() async throws {
        let sheet = try await AtGroupSheetRig.open(), model = AtGroupDetailsModel(sheet.cx, group: crew)
        model.start()
        model.draft.description = "Runs"
        sheet.backend.edit { $0.delete(Deed.meta, crew, AtGrp.about, "self") }
        #expect(await model.save() == .stay)
        #expect(sheet.backend.record(Deed.meta, crew, AtGrp.about) == nil && model.draft.displayName == "The Crew")
        #expect(await model.save() == .close)
        #expect(sheet.backend.record(Deed.meta, crew, AtGrp.about) == ["$type": .string(AtGrp.about), "displayName": "The Crew", "description": "Runs"])
        model.stop()
    }

    @Test func itsDetails() async throws {
        let sheet = try await AtGroupSheetRig.open(), model = AtGroupDetailsModel(sheet.cx, group: crew)
        model.start()
        #expect(model.draft.displayName == "The Crew" && model.canSave && model.pictureLabel == "Add a picture" && model.avatarCid == nil)

        // What is wrong shows once Save was pressed.
        model.draft.displayName = " "
        model.draft.website = "not a site"
        #expect(model.nameError == nil && model.websiteError == nil)
        #expect(await model.save() == .fix("name"))
        #expect(model.nameError != nil && model.websiteError != nil && sheet.backend.takeCalls().isEmpty)
        model.draft.displayName = "Crew"
        #expect(await model.save() == .fix("website"))
        model.draft.website = "https://crew.example"

        // The same read again never undoes what was typed.
        _ = await sheet.rig.store.loadProfile(crew)
        #expect(model.draft.displayName == "Crew" && model.nameError == nil && model.websiteError == nil)
        #expect(await model.save() == .close)
        let about = sheet.backend.record(Deed.meta, crew, AtGrp.about)
        #expect(about?["displayName"] == "Crew" && about?["website"] == "https://crew.example")
        model.stop()
    }

    /// Another admin changed the rest of it since it was read here: only what
    /// was changed in the sheet is written.
    @Test func detailsOverAnothersChange() async throws {
        let sheet = try await AtGroupSheetRig.open(), model = AtGroupDetailsModel(sheet.cx, group: crew)
        let face: JSONValue = ["$type": "blob", "ref": ["$link": "bafyface"], "mimeType": "image/png", "size": 4]
        model.start()
        model.draft.displayName = "Crew"
        sheet.backend.edit { state in
            state.put(["$type": .string(AtGrp.about), "displayName": "Our Crew", "description": "Early miles.", "website": "https://crew.example", "avatar": face],
                      Deed.meta, crew, AtGrp.about, "self")
        }
        #expect(await model.save() == .close)
        #expect(sheet.backend.record(Deed.meta, crew, AtGrp.about) == [
            "$type": .string(AtGrp.about), "displayName": "Crew", "description": "Early miles.", "website": "https://crew.example", "avatar": face,
        ])
        #expect(sheet.crew?.profile?.about?.description == "Early miles." && sheet.crew?.profile?.avatarCid == "bafyface")
        model.stop()
    }

    /// A website the app shows nothing of, since it isn't a web address, isn't
    /// blanked by a save that had nothing to do with it.
    @Test func aWebsiteItDoesntShow() async throws {
        let sheet = try await AtGroupSheetRig.open()
        sheet.backend.edit { $0.put(["$type": .string(AtGrp.about), "displayName": "The Crew", "website": "crew.example"], Deed.meta, crew, AtGrp.about, "self") }
        _ = await sheet.rig.store.loadProfile(crew)
        let model = AtGroupDetailsModel(sheet.cx, group: crew)
        model.start()
        #expect(model.draft.website.isEmpty)
        model.draft.description = "Early miles."
        #expect(await model.save() == .close)
        #expect(sheet.backend.record(Deed.meta, crew, AtGrp.about)?["website"] == "crew.example")
        // One of their own goes over it.
        let other = AtGroupDetailsModel(sheet.cx, group: crew)
        other.draft.website = "https://crew.example"
        #expect(await other.save() == .close)
        #expect(sheet.backend.record(Deed.meta, crew, AtGrp.about)?["website"] == "https://crew.example")
        model.stop()
    }

    private struct Unreadable: Error {}

    /// Save waits for a picture; the last one picked counts.
    @Test func itsPicture() async throws {
        let sheet = try await AtGroupSheetRig.open(), model = AtGroupDetailsModel(sheet.cx, group: crew)
        model.start()
        let slow = FakeStoreServices.Gate()
        async let first: Void = model.pick {
            try await slow.wait()
            return Deed.Picture(data: Data([9]))
        }
        await sheet.rig.settle { slow.isWaiting }
        #expect(model.isPreparing && !model.canSave)
        #expect(await model.save() == .stay)
        try await model.pick { Deed.Picture(data: Data([1])) }
        #expect(!model.isPreparing && model.picture?.data == Data([1]))
        slow.open()
        try await first
        #expect(model.picture?.data == Data([1]) && model.pictureLabel == "Change the picture")

        // One that can't be read leaves the one there was.
        await #expect(throws: Unreadable.self) { try await model.pick { throw Unreadable() } }
        #expect(!model.isPreparing && model.picture?.data == Data([1]) && model.canSave)
        #expect(await model.save() == .close)
        #expect(sheet.backend.calls.contains { $0.route == "upload" } && sheet.crew?.profile?.avatarCid != nil)
        model.stop()
    }

    // MARK: Who can join, see it and find it

    @Test func whoCanJoin() async throws {
        let sheet = try await AtGroupSheetRig.open(), model = AtGroupJoinPolicyModel(sheet.cx, group: crew)
        model.start()
        #expect(model.chosen == .approval && !model.canSave)
        #expect(await model.save() == .stay)
        #expect(sheet.backend.takeCalls().isEmpty)
        model.pick(.open)
        #expect(model.canSave)
        #expect(await model.save() == .close)
        #expect(sheet.crew?.profile?.config?.joinPolicy == "open")

        // A way this app doesn't know: none is chosen for them.
        sheet.set { $0.profile?.config?.joinPolicy = "org.example.lottery" }
        let other = AtGroupJoinPolicyModel(sheet.cx, group: crew)
        other.start()
        #expect(other.phase == .ready && other.chosen == nil && !other.canSave)
        other.pick(.approval)
        #expect(other.canSave)
    }

    @Test func whoSeesAndFindsIt() async throws {
        let sheet = try await AtGroupSheetRig.open()
        let sees = AtGroupVisibilityModel(sheet.cx, group: crew), finds = AtGroupListingModel(sheet.cx, group: crew)
        sees.start()
        finds.start()
        await sheet.settle()
        #expect(sees.chosen == .anyone && !sees.canSave && finds.chosen == .unlisted && !finds.canSave && finds.note == nil)
        finds.pick(.listed)
        #expect(finds.canSave && finds.note == nil)

        sees.pick(.members)
        #expect(await sees.save() == .close)
        #expect(finds.note?.hasPrefix("Only its members can see") == true)
        #expect(await finds.save() == .close)
        #expect(sheet.crew?.isListed == true && sheet.said == ["success \(AtGroupAdmin.Visibility.members.saved)", "success \(AtGroupAdmin.Listing.listed.saved)"])
        #expect(!finds.canSave)
    }

    // MARK: Who takes part

    @Test func whoTakesPart() async throws {
        let sheet = try await AtGroupSheetRig.tracking(), model = AtGroupTrackingModel(sheet.cx, group: crew)
        model.start()
        await sheet.settle()
        #expect(model.boxes.map(\.id) == ["admin", "captain", "member"] && model.boxes.allSatisfy(\.isOpen) && !model.canSave)
        let first = model.boxes.filter(\.isOn).map(\.id)
        #expect(!first.isEmpty)
        for id in first { model.set(id, on: false) }
        #expect(model.canSave)
        #expect(await model.save() == .stay)
        #expect(sheet.said == ["info Pick at least one role, or nobody can take part."])
        model.set("captain", on: true)
        #expect(await model.save() == .close)
        let space = try #require(sheet.crew?.trackerSpace)
        #expect(sheet.crew?.policies[space]?.rolesTakingPart == ["captain"])

        // A role since gone may still be in the group's list, where no box shows it.
        sheet.clear()
        sheet.set { $0.roster?.roles.removeAll { $0.id == "captain" } }
        let after = AtGroupTrackingModel(sheet.cx, group: crew)
        after.start()
        after.set("member", on: true)
        after.set("member", on: false)
        after.set("admin", on: true)
        after.set("admin", on: false)
        #expect(await after.save() == .stay && sheet.backend.takeCalls().isEmpty)
    }

    /// A role another app let only read, and what changed since the policy was
    /// read here: neither was ticked, so both stay as they are.
    @Test func whoTakesPartOverAnothersChange() async throws {
        let sheet = try await AtGroupSheetRig.tracking(), space = try #require(sheet.crew?.trackerSpace)
        let reads: JSONValue = ["role": "captain", "read": true, "write": false]
        sheet.backend.edit { $0.policies[space]?["grants"] = [["role": "member", "read": true, "write": true], reads] }
        let model = AtGroupTrackingModel(sheet.cx, group: crew)
        model.start()
        await sheet.settle()
        #expect(model.boxes.filter(\.isOn).map(\.id) == ["member"])
        model.set("admin", on: true)
        // Elsewhere, meanwhile: members out, coaches in.
        let coach: JSONValue = ["role": "coach", "read": true, "write": true]
        sheet.backend.edit { $0.policies[space]?["grants"] = [reads, coach] }
        #expect(await model.save() == .close)
        #expect(sheet.backend.read { $0.policies[space]?["grants"] } == [reads, coach, ["role": "admin", "read": true, "write": true]])
        model.stop()
    }

    /// Without a tracker space there is nothing to take part in.
    @Test func noTrackerSpace() async throws {
        let sheet = try await AtGroupSheetRig.tracking()
        sheet.set { $0.trackerSpace = nil }
        let model = AtGroupTrackingModel(sheet.cx, group: crew)
        #expect(model.isOver && model.boxes.isEmpty)
    }

    // MARK: A member's roles

    @Test func aMembersRoles() async throws {
        let sheet = try await AtGroupSheetRig.open(), model = AtGroupMemberRolesModel(sheet.cx, group: crew, did: blair, name: "Blair")
        model.start()
        #expect(model.boxes.map(\.id) == ["admin", "captain"] && model.boxes.allSatisfy { $0.isOpen && !$0.isOn } && model.note == nil)
        model.set("captain", on: true)
        #expect(model.boxes.last?.isOn == true && model.canSave)
        #expect(await model.save() == .close)
        #expect(sheet.crew?.roster?.member(blair)?.roles.contains("captain") == true)

        // They leave: there is nobody to change.
        sheet.set { $0.roster?.members.removeAll { $0.did == blair } }
        #expect(model.isOver)
    }

    /// Another admin changed their roles since they were read here: only the
    /// box ticked here is changed, or what was taken off them comes back.
    @Test func rolesOverAnothersChange() async throws {
        let backend = Deed.world()
        backend.edit { $0.put(AtGroups.membershipRecord(roles: ["admin"], createdAt: GroupBackend.now), Deed.members, crew, AtGrp.membership, blair) }
        let sheet = try await AtGroupSheetRig.open(backend), model = AtGroupMemberRolesModel(sheet.cx, group: crew, did: blair, name: "Blair")
        model.start()
        #expect(model.boxes.filter(\.isOn).map(\.id) == ["admin"])
        model.set("captain", on: true)
        let since = "2026-10-10T09:00:00.000Z"
        backend.edit { state in
            state.put(["$type": .string(AtGrp.role), "displayName": "Coach", "permissions": [], "canAssign": []], Deed.members, crew, AtGrp.role, "coach")
            state.put(AtGroups.membershipRecord(roles: ["coach"], createdAt: since), Deed.members, crew, AtGrp.membership, blair)
        }
        #expect(await model.save() == .close)
        let written = backend.record(Deed.members, crew, AtGrp.membership, blair)
        #expect(written == AtGroups.membershipRecord(roles: ["coach", "captain"], createdAt: since))
        #expect(Set(sheet.crew?.roster?.member(blair)?.roles ?? []) == ["member", "coach", "captain"])
        model.stop()
    }

    /// Out of the group since: they aren't put back in by it.
    @Test func rolesOfSomeoneWhoLeft() async throws {
        let sheet = try await AtGroupSheetRig.open(), model = AtGroupMemberRolesModel(sheet.cx, group: crew, did: blair, name: "Blair")
        model.start()
        model.set("captain", on: true)
        sheet.backend.edit { $0.delete(Deed.members, crew, AtGrp.membership, blair) }
        #expect(await model.save() == .stay)
        #expect(sheet.backend.record(Deed.members, crew, AtGrp.membership, blair) == nil)
        #expect(sheet.refusals == ["error They aren’t in the group any more."] && sheet.said.isEmpty && model.isOver)
    }

    /// Someone whose roles give only some of the others.
    @Test func onlyTheRolesTheyMayGive() async throws {
        let sheet = try await AtGroupSheetRig.open()
        sheet.set { entry in
            entry.roster?.roles = [AtGroupRole(id: "admin"), AtGroupRole(id: "lead", permissions: [AtGrp.PermissionSet.members], canAssign: ["captain"]), AtGroupRole(id: "captain"), AtGroupRole(id: "member")]
            for at in entry.roster?.members.indices ?? 0 ..< 0 where entry.roster?.members[at].did == alex { entry.roster?.members[at].roles = ["member", "lead"] }
        }
        let model = AtGroupMemberRolesModel(sheet.cx, group: crew, did: blair, name: "Blair")
        #expect(!model.isOver && model.boxes.filter(\.isOpen).map(\.id) == ["captain"])
        #expect(model.note == "Your roles let you give or take only some of these.")
        model.set("admin", on: true)
        #expect(model.boxes.allSatisfy { !$0.isOn })
        model.set("captain", on: true)
        #expect(model.canSave)
    }
}
