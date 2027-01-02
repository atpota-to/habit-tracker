// 13-screens-social-you.md §6.7: making a private group over the network, and
// where it goes when that stops part way or its answer is lost. The rules and
// the words are `NewGroupStateTests`'.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", rowan = "did:plc:rowan"
private let createSpace = "com.atproto.space.createSpace", putMember = "com.atproto.memberspace.putMembers"
private let listSpaces = "com.atproto.space.listSpaces:\(SpaceType.group.nsid)", putRecord = "com.atproto.space.putRecord"
private let down = XRPCError(status: 503, code: nil, message: "down")

@MainActor struct NewGroupModelTests {
    private func world() async throws -> SocialWorld {
        let social = try await SocialWorld()
        await social.world.signIn()
        await social.startSpaces()
        return social
    }

    private func model(_ social: SocialWorld, name: String = "Crew", people: [String] = [mira, rowan]) -> NewGroupModel {
        let model = NewGroupModel(social.cx)
        model.name = name
        model.picker.hold(people.map { PickedPerson(did: $0, handle: "\($0.split(separator: ":").last ?? "").test") })
        model.peopleChanged()
        return model
    }

    private func said(_ social: SocialWorld) -> [String] { social.cx.toasts.toasts.map(\.message) }
    private func called(_ social: SocialWorld, _ nsid: String) -> [String] {
        social.repo.calls.filter { $0.nsid == nsid }.map { $0.people.first ?? "" }
    }

    @Test func makingOne() async throws {
        let social = try await world(), model = model(social, name: "")
        #expect(model.page == .form && model.nameError == nil && model.state.hasDraft)
        #expect(await model.create() == .name)
        #expect(model.nameError == "Give the circle a name." && called(social, createSpace).isEmpty)
        model.name = "  Crew  "
        guard case .open(let uri, let waiting, let name) = await model.create() else {
            Issue.record("it isn't open")
            return
        }
        #expect(waiting.isEmpty && name == nil && SpaceURI.parse(uri)?.type == SpaceType.group.nsid)
        #expect(called(social, putMember).suffix(2) == [mira, rowan] && said(social) == ["Crew is ready."])
        #expect(social.cx.spaces.groups.map(\.uri) == [uri] && social.cx.spaces.labelsBySpace[uri] == "Crew")
        // Nothing is left to lose.
        #expect(!model.state.hasDraft)
    }

    /// Its fields stay open while it is made: who is picked by then waits in
    /// the group's Add people, and isn't dropped without a word.
    @Test func pickedWhileItWasMade() async throws {
        let social = try await world(), model = model(social)
        let gate = social.repo.hold(putRecord)
        let making = Task { await model.create() }
        await social.until { gate.isWaiting }
        let ana = PickedPerson(did: "did:plc:ana", handle: "ana.test")
        model.picker.hold([PickedPerson(did: rowan), ana])
        gate.open()
        #expect(await making.value == .open(try #require(social.cx.spaces.groups.first?.uri), waiting: [ana], name: nil))
        #expect(called(social, putMember).suffix(2) == [mira, rowan] && said(social) == ["Crew is ready."])
    }

    /// It stopped at the people: finished from there, or opened as it is.
    @Test func finishingOne() async throws {
        let social = try await world(), model = model(social)
        social.repo.fail(putMember, with: down)
        #expect(await model.create() == .stay)
        guard case .half(let words) = model.page else {
            Issue.record("it isn't half made")
            return
        }
        #expect(words.title == "The circle is made, but not finished" && words.status.isEmpty && said(social).isEmpty)
        guard case .open(let uri, let waiting, let name) = model.openAsIs() else {
            Issue.record("it can't be opened")
            return
        }
        #expect(waiting.map(\.did) == [mira, rowan] && name == "Crew")

        social.repo.fail(putRecord, with: down)
        #expect(await model.finish() == .stay && model.state.retried)
        // They are in, and only the name is missing.
        guard case .open(_, let left, "Crew") = model.openAsIs() else {
            Issue.record("it can't be opened")
            return
        }
        #expect(left.isEmpty)
        #expect(await model.finish() == .open(uri, waiting: [], name: nil))
        #expect(said(social) == ["Crew is ready."] && social.repo.calls.count { $0.nsid == createSpace } == 1)
    }

    /// The answer was lost. A group that turns up is that one; none, and it can
    /// be tried again; and where even that isn't told, it is asked again first.
    @Test func whenTheAnswerIsLost() async throws {
        let social = try await world(), model = model(social)
        social.repo.fail(createSpace, with: down)
        #expect(await model.create() == .stay)
        #expect(model.page == .form && model.why == "Nothing was made. Try again." && !model.state.busy)

        social.repo.fail(createSpace, with: down)
        social.repo.fail(listSpaces, with: down)
        #expect(await model.create() == .stay)
        guard case .unsure = model.page else {
            Issue.record("it was told")
            return
        }
        // Made after all.
        social.repo.has(space: StoreVectors.group, members: [me])
        social.repo.fail(listSpaces, with: down)
        await model.checkMade()
        await model.checkMade()
        guard case .half = model.page else {
            Issue.record("it wasn't found")
            return
        }
        #expect(await model.finish() == .open(StoreVectors.group, waiting: [], name: nil))
        #expect(Set(called(social, putMember)).isSuperset(of: [mira, rowan]) && said(social) == ["Crew is ready."])
    }

    @Test func offlineAndUnsupported() async throws {
        let social = try await world(), model = model(social)
        await social.set(online: false)
        #expect(model.why == "You’re offline. Making a circle needs a connection.")
        #expect(await model.create() == .stay)
        #expect(called(social, createSpace).isEmpty)

        // Not known here yet, and the check has no answer; then it has.
        let other = try await SocialWorld()
        other.repo.fail(listSpaces, with: down)
        await other.world.signIn()
        other.cx.spaces.reset()
        let cold = NewGroupModel(other.cx)
        #expect(cold.page == .checking)
        await other.startSpaces()
        guard case .noAnswer(let words) = cold.page else {
            Issue.record("it had an answer")
            return
        }
        #expect(words.status.isEmpty)
        other.repo.fail(listSpaces, with: down)
        await cold.checkSupport()
        guard case .noAnswer(let again) = cold.page else {
            Issue.record("it had an answer")
            return
        }
        #expect(again.status == "Still no answer. Try again in a moment.")
        await cold.checkSupport()
        #expect(cold.page == .form)
    }
}
