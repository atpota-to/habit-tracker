// Someone you block only on Bluesky, in the groups' pages (docs/ios/port/
// 27-bluesky-graph.md §4.5), with the switch pressed while they are open. As
// on the web: nobody blocked is offered or suggested and their notes go, while
// who is in a group, who asks to join, who asks you in and a group's standings
// stay whole.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", jonas = "did:plc:jonas"
private let crew = AtGroupPageRig.crew, walkers = AtGroupPageRig.walkers, blair = AtGroupPageRig.blair, casey = AtGroupPageRig.casey

@MainActor struct BskyBlocksInGroupsTests {
    /// Settings' switch, with `blocked` on Bluesky, none of whom this app is
    /// known to have.
    private func count(_ isOn: Bool, _ blocked: [String], in social: SocialWorld) async {
        social.world.bluesky(blocks: blocked, here: [])
        #expect(await social.store.setBskyGraph(follows: false, blocks: isOn, read: .init(follows: [], blocks: blocked, here: [])))
        #expect(social.store.blocks.isEmpty && social.store.isBlocked(blocked[0]) == isOn)
        await social.settle()
    }

    @Test func atmosphereGroups() async throws {
        let backend = AtGroupPageRig.crew()
        backend.edit { state in
            for did in state.groups.keys { state.groups[did]?.isListed = true }
            state.groups[crew]?.requests = [["member": .string(casey), "createdAt": .string(GroupBackend.now)]]
        }
        let at = try await AtGroupPageRig.open(backend, signedIn: true), social = at.social
        let list = AtGroupsListModel(at.cx), page = await at.page()
        list.start()
        await at.settle()
        func waiting() -> [String] { if case .list(let rows) = page.requests { rows.map(\.id) } else { [] } }
        let people = page.members.map(\.id), notices = at.groups.noticeRows
        #expect(list.found.map(\.did) == [walkers] && Set(people) == [me, blair] && waiting() == [casey] && !notices.isEmpty)

        // A group is an account, and can be blocked as one.
        await count(true, [walkers, blair, casey], in: social)
        #expect(list.found.isEmpty)
        #expect(page.members.map(\.id) == people && waiting() == [casey] && at.groups.noticeRows == notices)
        await count(false, [walkers, blair, casey], in: social)
        #expect(list.found.map(\.did) == [walkers])
        // One that asks you in still does.
        backend.invite(me, to: walkers)
        await count(true, [walkers], in: social)
        await list.refresh()
        #expect(list.invites.map(\.did) == [walkers] && list.found.isEmpty)
        page.stop()
        list.stop()
    }

    @Test func aPrivateGroup() async throws {
        let group = StoreVectors.group, uri = StoreVectors.uri(in: StoreVectors.group, "challenge", "crew")
        let social = try await SocialWorld()
        await social.world.signIn()
        social.world.openSpaces()
        await social.settle()
        let value: JSONObject = ["name": "October km", "substrate": "number", "startDate": "2026-10-01T12:00:00.000Z", "endDate": "2026-10-31T12:00:00.000Z",
                                 "goal": ["type": "reach", "aggregation": "sum", "targetValue": 100], "template": ["inputMethod": "value", "unit": "km", "scale": 0]]
        let challenge = RepoRecord(uri: uri, rkey: "crew", collection: TrackerCollection.challenge.nsid, space: group, value: value)
        social.store.challenges = [challenge]
        social.net.space([mira, jonas].flatMap { did -> [JSONValue] in
            let tracker = "\(group)/\(did)/\(TrackerCollection.number.nsid)/run"
            return [
                SocialWorld.Net.row(group, did, .comment, "a", ["subject": .string(uri), "text": .string("From \(did)"), "createdAt": "2026-10-18T08:00:00.000Z"]),
                SocialWorld.Net.row(group, did, .challengeParticipant, "p", ["challenge": .string(uri), "tracker": .string(tracker)]),
                SocialWorld.Net.row(group, did, .number, "run", ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 0]),
                SocialWorld.Net.row(group, did, .entry, "e", ["tracker": .string(tracker), "trackerKind": "number", "date": "2026-10-12",
                                                              "value": .int(did == mira ? 60 : 10), "createdAt": "2026-10-12T08:00:00.000Z"]),
            ]
        })
        let notes = ChallengeNotesModel(social.cx, uri: uri), board = ChallengeBoardModel(social.cx, challenge: challenge)
        notes.start()
        board.start()
        await social.until { notes.notes.count == 2 && board.board.ranked.count == 2 }

        await count(true, [mira], in: social)
        #expect(notes.notes.map(\.text) == ["From \(jonas)"])
        #expect(board.board.ranked.map(\.did) == [mira, jonas], "whose figures the group shares")
        await count(false, [mira], in: social)
        #expect(notes.notes.count == 2)

        // Read again while they count, and once more when the page is back.
        await count(true, [mira], in: social)
        notes.retry()
        await social.settle()
        #expect(notes.notes.map(\.text) == ["From \(jonas)"])
        notes.stop()
        await count(false, [mira], in: social)
        notes.start()
        await social.until { notes.notes.count == 2 }
        notes.stop()
        board.stop()
    }

    @Test func whomToAdd() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        social.net.answer("app.bsky.actor.searchActorsTypeahead") { _ in
            ["actors": [["did": .string(mira), "handle": "mira.test"], ["did": .string(jonas), "handle": "jonas.test"]]]
        }
        let picker = PeoplePickerModel(social.cx, verb: .add)
        picker.start()
        picker.type("test")
        social.world.timers.advance(ms: 220)
        await social.until { picker.matches.count == 2 }
        await count(true, [mira], in: social)
        #expect(picker.matches.map(\.did) == [jonas])
        await count(false, [mira], in: social)
        #expect(picker.matches.map(\.did) == [mira, jonas])
        picker.stop()
    }
}
