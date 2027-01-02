// 13-screens-social-you.md §6.6: what a group's page does over the network, and
// what each press says when it can't. The words are `GroupPageTests`'.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", rowan = "did:plc:rowan"
private let crew = StoreVectors.group
private let theirs = "at:space/did:plc:mira/app.ethogram.group/3kswim"
private let putMember = "com.atproto.memberspace.putMembers", removeMember = "com.atproto.memberspace.removeMembers"
private let deleteSpace = "com.atproto.space.deleteSpace", putRecord = "com.atproto.space.putRecord"
private let down = XRPCError(status: 503, code: nil, message: "down")

@MainActor struct GroupPageModelTests {
    private func open(_ uri: String = crew, named name: String? = "Crew") async throws -> (SocialWorld, GroupPageModel) {
        let row = name.map { SocialWorld.Net.row(crew, me, .folder, "self", ["name": .string($0), "members": []]) }
        let social = try await SocialWorld.inGroups(row.map { [$0] } ?? [])
        let model = GroupPageModel(social.cx, uri: uri)
        model.start()
        await social.until { model.group.hasReadMembers }
        await social.settle()
        model.membersChanged()
        return (social, model)
    }

    private func said(_ social: SocialWorld) -> [String] { social.cx.toasts.toasts.map(\.message) }
    private func called(_ social: SocialWorld, _ nsid: String) -> [String] {
        social.repo.calls.filter { $0.nsid == nsid }.map { $0.people.first ?? "" }
    }

    @Test func whoseItIs() async throws {
        let (social, model) = try await open()
        #expect(model.isOwner && !model.isWaiting && model.title == "Crew" && !model.isUnnamed && model.picker.exclude == [me, mira])
        #expect(model.addTitle == "Add people to Crew")
        let hers = GroupPageModel(social.cx, uri: theirs)
        hers.start()
        #expect(!hers.isOwner && hers.authority == mira)
        // What New group left waiting is for the one who made it.
        hers.take(waiting: [PickedPerson(did: rowan)], name: nil)
        #expect(hers.sheet == nil && hers.picker.state.chosen.isEmpty)
        hers.stop()
        model.stop()
    }

    /// What the page shows of who is in it.
    private func members(_ model: GroupPageModel) -> GroupPage.Members {
        GroupPage.members(known: model.group.group?.memberList != nil, loaded: model.group.hasReadMembers,
                          failed: model.group.didMembersFail, owner: model.isOwner)
    }

    /// A read of its list that fails, or that its maker's host was missing
    /// from, is said as that, with Try again: never that the owner hides it.
    @Test(arguments: [true, false])
    func aListThatWasNotRead(refused: Bool) async throws {
        let name = SocialWorld.Net.row(theirs, mira, .folder, "self", ["name": "Swims", "members": []])
        let list = [mira, me].map { SocialWorld.Net.member(theirs, of: mira, $0) }
        let social = try await SocialWorld.inGroups([name])
        if refused { social.net.fail("read") } else { social.net.space([name], partial: true) }
        let model = GroupPageModel(social.cx, uri: theirs)
        model.start()
        await social.until { model.group.hasReadMembers }
        await social.settle()
        #expect(members(model) == .failed && social.cx.spaces.membersFailed == [theirs])

        social.net.mend("read")
        social.net.space([name] + list)
        model.group.retry()
        await social.until { members(model) == .list }
        #expect(model.people.rows.count == 2 && social.cx.spaces.membersFailed.isEmpty)
        // Failing again, it keeps the list it has.
        social.net.fail("read")
        model.group.retry()
        await social.until { social.cx.spaces.membersFailed == [theirs] }
        #expect(members(model) == .list && model.people.rows.count == 2)
        model.stop()
    }

    /// Someone else's group: those in it see who else is when it publishes its
    /// list, and one that doesn't says it is the owner's to see.
    @Test(arguments: [true, false])
    func whoIsInSomeoneElses(isPublished: Bool) async throws {
        let list = [mira, me, rowan].map { SocialWorld.Net.member(theirs, of: mira, $0) }
        let social = try await SocialWorld.inGroups([SocialWorld.Net.row(theirs, mira, .folder, "self", ["name": "Swims", "members": []])] + (isPublished ? list : []))
        let model = GroupPageModel(social.cx, uri: theirs)
        model.start()
        await social.until { model.group.hasReadMembers && !model.isWaiting }
        await social.settle()
        let row = try #require(model.group.group)
        #expect(!model.isOwner && row.name == "Swims" && row.memberList?.map(\.did) == (isPublished ? [mira, me, rowan] : nil))
        #expect(members(model) == (isPublished ? .list : .closed))
        #expect(model.people.rows.count == (isPublished ? 3 : 0))
        #expect(social.cx.spaces.membersUnread == (isPublished ? [] : [theirs]))
        #expect(!social.repo.calls.contains { $0.nsid.hasPrefix("com.atproto.memberspace.") && $0.input["space"] == .string(theirs) }, "only its own account may ask that")
        model.stop()
    }

    @Test func addingPeople() async throws {
        let (social, model) = try await open()
        model.take(waiting: [PickedPerson(did: rowan, handle: "rowan.test", displayName: "Rowan Bell"), PickedPerson(did: "")], name: nil)
        #expect(model.sheet == .add && model.picker.state.chosen.map(\.did) == [rowan])
        await model.sendPeople()
        #expect(model.sheet == nil && called(social, putMember) == [rowan] && said(social) == ["Rowan Bell is in Crew now."])
        #expect(model.row?.members == 3)

        // The picks go with the sheet, however it closed.
        model.openAdd()
        model.picker.hold([PickedPerson(did: "did:plc:jonas")])
        model.forgetPeople()
        #expect(model.picker.state.chosen.isEmpty)
        await model.sendPeople()
        #expect(model.sheet == .add && called(social, putMember) == [rowan])
        model.stop()
    }

    /// Another account is in while the first is still on its way: the rest
    /// aren't asked for in its name.
    @Test func whoIsLeftIsNotAddedAsSomeoneElse() async throws {
        let (social, model) = try await open()
        model.take(waiting: [PickedPerson(did: rowan), PickedPerson(did: "did:plc:jonas")], name: nil)
        let gate = social.repo.hold(putMember)
        let sending = Task { await model.sendPeople() }
        await social.until { gate.isWaiting }
        await social.change(to: "did:plc:other")
        await social.world.spaces.initialize(did: "did:plc:other")
        gate.open()
        await sending.value
        #expect(called(social, putMember) == [rowan] && said(social).isEmpty)
        model.stop()
    }

    @Test func namingIt() async throws {
        let (social, model) = try await open(named: nil)
        model.take(waiting: [], name: "Crew")
        #expect(model.sheet == nil && model.typedName == "Crew")
        model.openName()
        model.typedName = " "
        #expect(await !model.saveName() && model.name.error == "Give the circle a name." && model.sheet == .name)
        model.typedName = "Night runs "
        social.repo.fail(putRecord, with: down)
        #expect(await model.saveName() && model.sheet == .name && said(social) == ["Couldn’t name the circle."])
        #expect(await model.saveName() && model.sheet == nil && said(social).last == NameGroupState.savedToast("Night runs"))
        #expect(model.title == "Night runs" && !model.isUnnamed)
        model.stop()
    }

    @Test func takingSomeoneOut() async throws {
        let (social, model) = try await open()
        model.openRemove(mira, name: "Mira Okafor")
        let confirm = GroupPage.Confirm.remove(did: mira, name: "Mira Okafor")
        #expect(model.sheet == .confirm(confirm))
        #expect(await !model.carryOut(confirm))
        #expect(model.sheet == nil && called(social, removeMember) == [mira] && said(social) == ["Mira Okafor is out of Crew."])
        #expect(model.row?.members == 1 && !model.isConfirming)
        model.stop()
    }

    /// One the host keeps leaves the question up; one that goes takes the page.
    @Test func deletingIt() async throws {
        let (social, model) = try await open()
        model.openDelete()
        guard case .confirm(let confirm) = model.sheet else {
            Issue.record("it didn't ask")
            return
        }
        social.repo.fail(deleteSpace, with: down)
        #expect(await !model.carryOut(confirm))
        #expect(model.sheet == .confirm(confirm) && model.row != nil)
        #expect(await model.carryOut(confirm))
        #expect(model.sheet == nil && said(social).last == "Crew is deleted." && !social.cx.spaces.groups.contains { $0.uri == crew })
        // The page goes as it was.
        #expect(model.title == "Crew")
        model.stop()
    }

    @Test func offlineEachPressSaysWhy() async throws {
        let (social, model) = try await open()
        await social.set(online: false)
        model.openAdd()
        model.openRemove(mira, name: "Mira")
        model.openDelete()
        model.openName()
        #expect(model.sheet == nil && Set(said(social)).isSubset(of: [GroupPage.changeOffline, GroupPage.deleteOffline, NameGroupState.offline]))
        #expect(!said(social).isEmpty && !model.addWaits)
        model.picker.hold([PickedPerson(did: rowan)])
        #expect(model.addWaits && model.confirmWaits && model.nameWaits)
        await model.sendPeople()
        #expect(await !model.carryOut(.remove(did: mira, name: "Mira")))
        #expect(called(social, putMember).isEmpty && called(social, removeMember).isEmpty)
        model.stop()
    }
}
