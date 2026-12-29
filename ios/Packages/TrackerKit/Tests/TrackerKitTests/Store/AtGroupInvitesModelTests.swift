// 13-screens-social-you.md §6.10: inviting people to a group, and the invites
// it has out. What every sheet does with its press is
// `AtGroupSheetModelsTests`'.

import Foundation
import Testing
@testable import TrackerKit

private typealias Deed = AtGroupDeed
private let crew = Deed.crew, alex = Deed.alex, blair = Deed.blair, casey = Deed.casey, dee = "did:plc:dee"
private let send = "com.atproto.space.createRecord", listed = "org.atgrp.internal.listInvites", delete = "com.atproto.space.deleteRecord"

@MainActor struct AtGroupInvitesModelTests {
    private func open() async throws -> AtGroupSheetRig {
        let backend = Deed.world()
        backend.edit { $0.spaces[AtGroups.inbox(of: dee)!] = [:] }
        return try await .open(backend)
    }

    private func person(_ did: String, _ name: String) -> PickedPerson { PickedPerson(did: did, handle: "\(name.lowercased()).test", displayName: name) }
    private func picked(_ model: AtGroupInvitesModel) -> [String] { model.picker.state.chosen.map(\.did) }

    // MARK: Inviting

    @Test func whoIsInvited() async throws {
        let sheet = try await open(), model = AtGroupInvitesModel(sheet.cx, group: crew)
        // Someone in it already doesn't stay picked, and isn't offered.
        model.picker.hold([person(blair, "Blair"), person(casey, "Casey")])
        model.start()
        await sheet.settle()
        #expect(picked(model) == [casey] && model.picker.exclude == [alex, blair] && model.canSend)
        #expect(model.words.title == "Invite people to The Crew" && model.words.go == "Invite")
        model.picker.hold(model.picker.state.chosen + [person(dee, "Dee")])
        #expect(model.words.go == "Invite 2 people")
        model.message = "Come along"
        #expect(await model.send() == .close)
        #expect(sheet.said == ["success 2 people are invited."] && picked(model).isEmpty && model.message.isEmpty && !model.canSend)
        let sent = sheet.backend.calls.filter { $0.method == send }
        #expect(sent.count == 2 && sent.allSatisfy { "\($0.body)".contains("Come along") })
        #expect(await model.send() == .stay)
        model.stop()
    }

    /// It stops at one that couldn't be sent, and stays with whoever is left.
    @Test func someAreNot() async throws {
        let sheet = try await open(), model = AtGroupInvitesModel(sheet.cx, group: crew)
        model.start()
        model.picker.hold([person(casey, "Casey"), person(dee, "Dee")])
        model.message = "Come along"
        let gate = sheet.backend.hold(send)
        async let next = model.send()
        await sheet.rig.settle { gate.isWaiting }
        sheet.backend.refuse(send, 502, once: true)
        gate.open()
        #expect(await next == .stay)
        #expect(sheet.said == ["success Casey is invited."] && sheet.refusals == ["error Couldn’t send an invite."])
        #expect(picked(model) == [dee] && model.message == "Come along")
        sheet.clear()
        #expect(await model.send() == .close)
        #expect(sheet.said == ["success Dee is invited."] && picked(model).isEmpty)
        model.stop()
    }

    /// Someone picked while it is sent wasn't sent one: it stays open with them.
    @Test func someoneMoreMeanwhile() async throws {
        let sheet = try await open(), model = AtGroupInvitesModel(sheet.cx, group: crew)
        model.start()
        model.picker.hold([person(casey, "Casey")])
        let gate = sheet.backend.hold(send)
        async let next = model.send()
        await sheet.rig.settle { gate.isWaiting }
        model.picker.hold(model.picker.state.chosen + [person(dee, "Dee")])
        gate.open()
        #expect(await next == .stay)
        #expect(picked(model) == [dee] && sheet.said == ["success Casey is invited."])
        model.stop()
    }

    // MARK: The ones it has out

    private func names(_ model: AtGroupInvitesOutModel) -> [String]? {
        if case .rows(let rows) = model.body { rows.map(\.name) } else { nil }
    }

    @Test func theInvitesOut() async throws {
        let sheet = try await open(), model = AtGroupInvitesOutModel(sheet.cx, group: crew)
        #expect(sheet.crew?.sent?.count == 1)
        // Held from before: shown while they're read again.
        let gate = sheet.backend.hold(listed)
        model.start()
        await sheet.rig.settle { gate.isWaiting }
        #expect(names(model)?.count == 1)
        gate.open()
        await sheet.settle()
        #expect(names(model) == ["Casey"] && model.words.title == "Invites waiting")

        guard case .rows(let rows) = model.body, let row = rows.first else { return }
        #expect(row.did == casey && row.subtitle == "@casey.test")
        let taking = sheet.backend.hold(delete)
        async let taken: Void = model.takeBack(row)
        await sheet.rig.settle { taking.isWaiting }
        #expect(model.takingBack == row.id && model.isSaving)
        taking.open()
        await taken
        #expect(model.takingBack == nil && model.body == .none && sheet.said == ["success The invite to Casey is taken back."])
        model.stop()
    }

    /// None is said by an answer of now, never by one that didn't come.
    @Test func noneAndCouldNotSay() async throws {
        let sheet = try await open(), model = AtGroupInvitesOutModel(sheet.cx, group: crew)
        sheet.set { ($0.sent, $0.sentState) = ([], .ready) }
        let gate = sheet.backend.hold(listed)
        sheet.backend.refuse(listed, 502)
        model.start()
        await sheet.rig.settle { gate.isWaiting }
        #expect(model.body == .reading)
        gate.open()
        await sheet.rig.settle { model.body != .reading }
        #expect(model.body == .failed(busy: false) && sheet.refusals.isEmpty && sheet.said.isEmpty)

        let again = sheet.backend.hold(listed)
        model.retry()
        await sheet.rig.settle { again.isWaiting }
        #expect(model.body == .failed(busy: true))
        sheet.backend.accept(listed)
        again.open()
        await sheet.settle()
        model.retry()
        await sheet.rig.settle { self.names(model) != nil }
        await sheet.settle()
        #expect(names(model) == ["Casey"])
        model.stop()

        // Never read before.
        sheet.set { ($0.sent, $0.sentState) = (nil, .idle) }
        let other = AtGroupInvitesOutModel(sheet.cx, group: crew)
        #expect(other.body == .reading)
        await sheet.social.set(online: false)
        sheet.backend.refuse(listed, 502)
        other.start()
        await sheet.rig.settle { other.body == .failed(busy: false) }
        sheet.backend.accept(listed)
        await sheet.social.set(online: true)
        await sheet.rig.settle { self.names(other) != nil }
        other.stop()
    }

    /// The host doesn't list them, or not to them: an answer, with no Try again.
    @Test func itsHostDoesNotListThem() async throws {
        for (status, code) in [(501, "MethodNotImplemented"), (403, "Forbidden")] {
            let sheet = try await open(), model = AtGroupInvitesOutModel(sheet.cx, group: crew)
            sheet.backend.refuse(listed, status, code)
            model.start()
            await sheet.settle()
            #expect(model.body == .refused && !model.isOver && sheet.refusals.isEmpty)
            model.stop()
        }
    }
}
