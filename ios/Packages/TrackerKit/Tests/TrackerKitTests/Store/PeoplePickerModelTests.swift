// 13-screens-social-you.md §6.8: finding people to invite or to add, with its
// waiting, its asking and whom it never offers. The rules and the words are
// `PeoplePickerStateTests`'.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", rowan = "did:plc:rowan", jonas = "did:plc:jonas"
private let method = "app.bsky.actor.searchActorsTypeahead"

@MainActor struct PeoplePickerModelTests {
    private func people(_ social: SocialWorld, _ dids: [String]) {
        let actors = dids.map { did -> JSONValue in
            ["did": .string(did), "handle": .string("\(did.split(separator: ":").last ?? "").test"), "displayName": .string(did == mira ? "Mira Okafor" : "")]
        }
        social.net.answer(method) { _ in ["actors": .array(actors)] }
    }

    private func typed(_ text: String, _ model: PeoplePickerModel, _ social: SocialWorld) async {
        model.type(text)
        social.world.timers.advance(ms: 220)
        await social.until { model.state.search.settled }
    }

    @Test func findingAndChoosing() async throws {
        let social = try await SocialWorld()
        social.net.rows("trackerapp_block_records", [["did": .string(jonas), "subject_did": .string(me)]])
        await social.world.signIn()
        people(social, [me, mira, jonas, rowan, "did:plc:in"])
        let model = PeoplePickerModel(social.cx, verb: .add, exclude: ["did:plc:in"])
        model.start()
        await social.settle()
        model.type("m")
        #expect(model.heard == "Searching" && model.matches.isEmpty)
        social.world.timers.advance(ms: 219)
        await social.settle()
        #expect(social.net.asked(method).isEmpty)
        social.world.timers.advance(ms: 1)
        // Not you, not someone either side of a block, and nobody who is in it.
        await social.until { model.matches.map(\.did) == [mira, rowan] }
        #expect(model.heard == "2 people found" && model.status.isEmpty && social.net.asked(method).count == 1)

        #expect(model.addTopMatch() && model.state.chosen.map(\.did) == [mira] && model.state.text.isEmpty && model.matches.isEmpty)
        #expect(model.heard == "Mira Okafor added, 1 to add")
        await typed("ro", model, social)
        #expect(model.matches.map(\.did) == [rowan] && model.add(model.matches[0]) && !model.addTopMatch())
        #expect(model.remove(mira) == rowan && model.heard == "Mira Okafor removed" && model.remove(mira) == nil)
        #expect(model.remove(rowan) == nil && model.state.chosen.isEmpty)
        model.stop()
    }

    /// The field cleared before its search was asked: nothing goes out.
    @Test func whatIsNoLongerTypedIsNeverAsked() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let model = PeoplePickerModel(social.cx, verb: .invite)
        model.start()
        model.type("mi")
        model.type("")
        social.world.timers.advance(ms: 500)
        await social.settle()
        #expect(social.net.asked(method).isEmpty && !model.state.search.loading)
        // The page takes the picks back itself when its sheet closes.
        model.hold([PickedPerson(did: mira, handle: "mira.test")])
        #expect(model.state.chosen.map(\.name) == ["@mira.test"] && model.heard.isEmpty)
        model.type("ro")
        model.stop()
        social.world.timers.advance(ms: 500)
        await social.settle()
        #expect(social.net.asked(method).isEmpty)
    }

    @Test func offlineAndAFailedSearch() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        people(social, [mira])
        let model = PeoplePickerModel(social.cx, verb: .invite)
        model.start()
        await social.set(online: false)
        model.type("mi")
        social.world.timers.advance(ms: 500)
        await social.settle()
        #expect(model.status == "Finding people needs a connection." && model.matches.isEmpty && !model.searchFailed)
        #expect(social.net.asked(method).isEmpty)

        // Back: what was typed is asked.
        social.net.fail(method)
        await social.set(online: true)
        social.world.timers.advance(ms: 220)
        await social.until { model.searchFailed }
        #expect(model.status == "Couldn’t search just now." && model.heard.isEmpty)
        social.net.mend(method)
        model.retry()
        #expect(model.searchFailed && model.state.search.loading)
        social.world.timers.advance(ms: 220)
        await social.until { model.matches.map(\.did) == [mira] }
        #expect(!model.searchFailed && model.heard == "1 person found")
        model.stop()
    }
}
