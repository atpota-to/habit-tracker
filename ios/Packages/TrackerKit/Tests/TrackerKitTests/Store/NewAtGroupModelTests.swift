// 13-screens-social-you.md §6.7: which kinds of group New group offers, and
// starting one of its own on the app's group host. The form's words and what
// it sends are `NewAtGroupStateTests`'.

import Foundation
import Testing
@testable import TrackerKit

private let create = "org.atgrp.internal.createGroup"

@MainActor struct NewAtGroupModelTests {
    /// On its form, with a name.
    private func ready(_ sheet: AtGroupSheetRig, name: String = "Night Runs") async -> NewAtGroupModel {
        let model = NewAtGroupModel(sheet.cx, kind: .own)
        model.start()
        await sheet.rig.settle { model.page == .form(.own) }
        model.name = name
        sheet.clear()
        return model
    }

    // MARK: Which kinds there are

    /// The host decides whether there is a choice, asked as the page opens.
    @Test func theKinds() async throws {
        let sheet = try await AtGroupSheetRig.open(), gate = sheet.backend.hold("host"), model = NewAtGroupModel(sheet.cx)
        #expect(model.page == .form(.private) && !model.hasKinds)
        model.start()
        await sheet.rig.settle { gate.isWaiting }
        #expect(model.page == .form(.private) && !model.hasKinds, "the private form waits for nothing")
        gate.open()
        await sheet.rig.settle { model.hasKinds }
        #expect(model.page == .form(.private))
        model.name = "Night Runs"
        model.pick(.own)
        #expect(model.page == .form(.own) && model.addressHint == "Its handle: night-runs.groups.test")
        #expect(model.note == "It lives on groups.test. What’s in it is for its members." && model.why.isEmpty)
        // Its draft waits while the other kind is looked at.
        model.pick(.private)
        #expect(model.page == .form(.private))
        model.pick(.own)
        #expect(model.name == "Night Runs" && model.state.hasDraft)
        model.stop()
    }

    /// Asked for by a link or a button: nothing is shown in its place until
    /// the host answers, and a host that doesn't can be asked again.
    @Test func aGroupOfItsOwnWasAskedFor() async throws {
        let sheet = try await AtGroupSheetRig.open(), gate = sheet.backend.hold("host"), model = NewAtGroupModel(sheet.cx, kind: .own)
        sheet.backend.refuse("host", 502)
        #expect(model.page == .checking)
        model.start()
        await sheet.rig.settle { gate.isWaiting }
        #expect(model.page == .checking && !model.hasKinds)
        #expect(await model.create() == .stay)
        gate.open()
        await sheet.rig.settle { model.page != .checking }
        #expect(model.page == .failed(busy: false) && sheet.said.isEmpty && sheet.refusals.isEmpty)

        let again = sheet.backend.hold("host")
        model.retry()
        model.retry()
        await sheet.rig.settle { again.isWaiting }
        #expect(model.page == .failed(busy: true))
        again.open()
        await sheet.rig.settle { model.page == .failed(busy: false) }

        // The other kind can be made meanwhile.
        model.pick(.private)
        #expect(model.page == .form(.private))
        model.pick(.own)

        // Offline it can't be asked; back online it is.
        await sheet.social.set(online: false)
        #expect(model.page == .failed(busy: false))
        sheet.backend.accept("host")
        await sheet.social.set(online: true)
        await sheet.rig.settle { model.page == .form(.own) }
        #expect(model.hasKinds)
        model.stop()
    }

    /// No host, one with no domain, or groups off here: only the private kind.
    @Test func noneCanBeStarted() async throws {
        let backend = AtGroupDeed.world()
        backend.edit { $0.host = ["url": "", "host": "", "domains": []] }
        let sheet = try await AtGroupSheetRig.open(backend), model = NewAtGroupModel(sheet.cx, kind: .own)
        model.start()
        await sheet.rig.settle { sheet.rig.store.host == .absent }
        #expect(model.page == .form(.private) && !model.hasKinds)
        model.stop()

        let bare = AtGroupDeed.world()
        bare.edit { $0.host["domains"] = [] }
        let other = try await AtGroupSheetRig.open(bare), its = NewAtGroupModel(other.cx, kind: .own)
        its.start()
        await other.rig.settle { other.rig.store.host != .unread }
        #expect(its.page == .form(.private) && !its.hasKinds)
        its.stop()

        let off = AtGroupDeed.world()
        off.edit { $0.capabilities["groups"] = false }
        let rig = await GroupStoreRig(GroupRig.signedIn(off))
        rig.start(GroupBackend.alex)
        await rig.settle { rig.store.status == .off }
        let none = NewAtGroupModel(try await SocialWorld(groups: rig.store).cx, kind: .own)
        none.start()
        await rig.settle()
        #expect(none.page == .form(.private) && !none.hasKinds && !off.calls.contains { $0.route == "host" })
        none.stop()
    }

    // MARK: Making it

    @Test func making() async throws {
        let sheet = try await AtGroupSheetRig.open(), model = await ready(sheet, name: " ")
        #expect(await model.create() == .fix(.name))
        #expect(model.why == "Give the circle a name." && sheet.backend.takeCalls().isEmpty)
        model.name = "Night Runs"
        model.address = "x"
        #expect(await model.create() == .fix(.address))
        #expect(model.why == "At least 3 letters or numbers.")
        model.address = "Night"
        model.about = "After dark."
        model.pick(.open)
        model.isPublic = false

        let gate = sheet.backend.hold(create)
        async let next = model.create()
        await sheet.rig.settle { gate.isWaiting }
        #expect(model.state.busy)
        let asked = sheet.backend.calls.count
        #expect(await model.create() == .stay && sheet.backend.calls.count == asked)
        model.pick(.private)
        #expect(model.page == .form(.own), "what is being made stays in view")
        gate.open()
        guard case .open(let did) = await next else { Issue.record("it wasn’t made"); return }
        #expect(sheet.said == ["success Night Runs is made."] && !model.state.busy && !model.state.hasDraft)
        #expect(sheet.rig.store.mine.first == did && sheet.rig.store.groups[did]?.handle == "night.groups.test")
        let sent = sheet.backend.calls.first { $0.method == create }?.input
        #expect(sent?["description"] == "After dark." && sent?["joinPolicy"] == "open")
        model.stop()
    }

    @Test func itsAddressIsTaken() async throws {
        let sheet = try await AtGroupSheetRig.open(), model = await ready(sheet)
        model.address = "crew"
        #expect(await model.create() == .fix(.address))
        #expect(model.why == "That address is taken. Try another." && sheet.said.isEmpty && sheet.refusals.isEmpty && !model.state.busy)
        model.address = "crew-two"
        #expect(model.why.isEmpty)
        guard case .open = await model.create() else { Issue.record("it wasn’t made"); return }
        model.stop()
    }

    @Test func itCouldNotBeMade() async throws {
        let sheet = try await AtGroupSheetRig.open(), model = await ready(sheet)
        sheet.backend.refuse(create, 502, once: true)
        #expect(await model.create() == .stay)
        #expect(model.why == "Couldn’t start the group." && sheet.said.isEmpty && sheet.refusals.isEmpty)
        sheet.backend.refuse(create, 403, "NotAllowed", once: true)
        #expect(await model.create() == .stay)
        #expect(model.why == "This group host doesn’t let you start groups." && model.name == "Night Runs")

        await sheet.social.set(online: false)
        #expect(model.page == .form(.own) && model.why == "You’re offline. Making a circle needs a connection.")
        sheet.clear()
        #expect(await model.create() == .stay && sheet.backend.takeCalls().isEmpty)
        model.stop()
    }

    /// The answer comes to another account: it opens nothing, and says nothing.
    @Test func theAccountGoes() async throws {
        for (isRefused, halfway) in [(false, false), (true, false), (false, true), (true, true)] {
            let sheet = try await AtGroupSheetRig.open(), model = await ready(sheet), gate = sheet.backend.hold(create)
            if isRefused { sheet.backend.refuse(create, 502) }
            async let next = model.create()
            await sheet.rig.settle { gate.isWaiting }
            await sheet.change(halfway: halfway)
            sheet.clear()
            gate.open()
            #expect(await next == .stay)
            await sheet.settle()
            #expect(sheet.said.isEmpty && sheet.refusals.isEmpty && model.why.isEmpty && !model.state.busy)
            model.stop()
        }
    }
}
