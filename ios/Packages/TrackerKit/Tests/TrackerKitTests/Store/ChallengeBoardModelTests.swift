// 13-screens-social-you.md §7.3: a challenge's board, from the AppView for a
// public one, across the members for a group's, and this device's own figure
// where neither says.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", jonas = "did:plc:jonas"
private let standings = "trackerapp_challenge_leaderboard", blocks = "trackerapp_block_records"
private let group = StoreVectors.group

@MainActor struct ChallengeBoardModelTests {
    private let public1 = "at://did:plc:mira/to.atpota.tracker.challenge/3kc1"

    /// Reach 100 km, in km at scale 1.
    private func km(_ uri: String, space: String? = nil, _ more: JSONObject = [:]) -> RepoRecord {
        let goal: JSONValue = ["type": "reach", "aggregation": "sum", "targetValue": 1000]
        let value: JSONObject = ["name": "October km", "substrate": "number", "startDate": "2026-10-01T12:00:00.000Z",
                                 "endDate": "2026-10-31T12:00:00.000Z", "goal": goal,
                                 "template": ["inputMethod": "value", "unit": "km", "scale": 1]]
        return RepoRecord(uri: uri, rkey: SpaceURI.rkeyOf(uri) ?? "", collection: TrackerCollection.challenge.nsid, space: space,
                          value: value.merging(more) { $1 })
    }

    private func standing(_ did: String, _ total: Int, days: Int = 4) -> JSONValue {
        ["challenge_uri": .string(public1), "participant_did": .string(did), "participant_handle": .string("\(did.suffix(4)).test"),
         "total": .int(total), "days_logged": .int(days), "rank_by": "total"]
    }

    /// Signed in, with a tracker in km that joined `challenge`.
    @discardableResult private func join(_ social: SocialWorld, _ challenge: RepoRecord, logging value: Int = 476) async -> RepoRecord {
        await social.world.signIn()
        var run = social.world.create(.number, "run", name: "Run")
        run.value.merge(["inputMethod": "value", "unit": "km", "scale": 1]) { $1 }
        social.store.trackers = [run]
        social.store.joinChallenge(challengeUri: challenge.uri, trackerUri: run.uri, substrate: "number")
        social.world.log(run, value)
        return run
    }

    // MARK: Public

    @Test func everyoneWithYourOwnFigureFresh() async throws {
        let social = try await SocialWorld()
        social.net.rows(standings, [standing(jonas, 520), standing(me, 100), standing(mira, 90)])
        social.net.answer("app.bsky.actor.getProfiles") { _ in ["profiles": [["did": .string(jonas), "handle": "jonas.test", "displayName": "Jonas"]]] }
        let challenge = km(public1)
        await join(social, challenge)
        let model = ChallengeBoardModel(social.cx, challenge: challenge)
        #expect(model.board.kind == .own && model.board.loading)
        model.start()
        await social.until { model.board.kind == .public }
        let board = model.board
        #expect(board.ranked.map(\.did) == [jonas, me, mira] && board.ranked.map(\.current) == [52, 47.6, 9] && board.ranked.map(\.rank) == [1, 2, 3])
        #expect(board.ranked[0].name == "Jonas" && board.you?.did == me && board.measure == .total && social.appView.live)
        model.stop()
    }

    @Test func bothSidesOfABlockAreLeftOut() async throws {
        let social = try await SocialWorld()
        social.net.rows(standings, [standing(jonas, 520), standing(mira, 900), standing("did:plc:c", 10)])
        social.net.rows(blocks, [["did": .string(jonas), "subject_did": .string(me)]])
        let challenge = km(public1)
        await join(social, challenge)
        social.store.blockUser(mira)
        let model = ChallengeBoardModel(social.cx, challenge: challenge)
        model.start()
        await social.until { model.board.kind == .public && model.board.ranked.count == 2 }
        #expect(model.board.ranked.map(\.did) == [me, "did:plc:c"])
        model.stop()
    }

    /// Nobody there proves nothing: your own figure stands, and a failure says
    /// so and is read again when the connection is back.
    @Test func nobodyYetAndAFailure() async throws {
        let social = try await SocialWorld()
        let challenge = km(public1)
        await join(social, challenge)
        let model = ChallengeBoardModel(social.cx, challenge: challenge)
        model.start()
        await social.until { !model.board.loading }
        #expect(model.board.kind == .own && model.board.answered && !model.board.failed && model.board.status?.current == 47.6)
        #expect(!social.appView.live)
        social.net.fail(standings)
        model.retry()
        await social.until { model.board.failed }
        social.net.mend(standings)
        social.net.rows(standings, [standing(jonas, 520)])
        await social.set(online: false)
        await social.set(online: true)
        await social.until { model.board.kind == .public }
        // Your joining hasn't been counted yet, so your row is this device's.
        #expect(model.board.ranked.map(\.did) == [jonas, me])
        model.stop()
    }

    /// What Apple Health shows here moves your row as soon as it is read, with
    /// nothing logged (25 §9.5 step 3).
    @Test func yourRowMovesWithAppleHealth() async throws {
        let apple = FakeHealth()
        let social = try await SocialWorld(health: { _ in StoreHealth(source: apple, access: apple, flags: HealthCase.flags) })
        await social.world.signIn()
        var steps = social.world.create(.number, "steps", name: "Steps")
        steps.value.merge(["inputMethod": "value", "scale": 0, "health": .object(HealthCase.link("steps", .read, publish: true, from: "2026-10-01").raw)]) { $1 }
        social.store.trackers = [steps]
        social.store.healthDevice.update(steps.uri) {
            $0.syncHere = true
            $0.metric = "steps"
        }
        let challenge = km(public1, ["goal": ["type": "reach", "aggregation": "sum", "targetValue": 100_000],
                                     "template": ["inputMethod": "value", "scale": 0]])
        social.store.joinChallenge(challengeUri: challenge.uri, trackerUri: steps.uri, substrate: "number")
        social.net.rows(standings, [standing(jonas, 5000)])
        let model = ChallengeBoardModel(social.cx, challenge: challenge)
        model.start()
        await social.until { model.board.kind == .public }
        #expect(model.board.ranked.map(\.did) == [jonas, me] && model.board.you?.current == 0 && model.board.status?.current == 0)
        let walked = StoreVectors.row("entry", "walked", ["tracker": .string(steps.uri), "date": "2026-10-18", "value": 8200, "auto": true])
        social.store.healthOverlay.replace(trackerURI: steps.uri, entries: [walked], knownFrom: nil)
        #expect(social.store.entries(for: steps.uri).isEmpty && social.store.readEntries(for: steps.uri).count == 1)
        #expect(model.board.ranked.map(\.did) == [me, jonas] && model.board.you?.current == 8200 && model.board.status?.current == 8200)
        model.stop()
    }

    @Test func aBoardNobodyAsksFor() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let model = ChallengeBoardModel(social.cx, challenge: km(public1), isActive: false)
        model.start()
        await social.settle()
        #expect(social.net.asked(standings).isEmpty && model.board.kind == .own && !model.board.loading)
        // A range isn't ranked on the AppView's board.
        model.challenge = km(public1, ["goal": ["type": "range", "minValue": 1, "maxValue": 2]])
        model.isActive = true
        await social.settle()
        #expect(social.net.asked(standings).isEmpty)
        model.stop()

        let dark = try await SocialWorld(dark: true)
        await dark.world.signIn()
        let own = ChallengeBoardModel(dark.cx, challenge: km(public1))
        own.start()
        await dark.settle()
        #expect(own.board.kind == .own && !own.board.loading && dark.net.count == 0)
        own.stop()
    }

    @Test func aBoardForAnotherChallengeOrAccountStartsEmpty() async throws {
        let social = try await SocialWorld()
        social.net.rows(standings, [standing(jonas, 520)])
        await join(social, km(public1))
        let model = ChallengeBoardModel(social.cx, challenge: km(public1))
        model.start()
        await social.until { model.board.kind == .public }
        let gate = social.net.hold(standings)
        model.challenge = km("at://did:plc:mira/to.atpota.tracker.challenge/3kc2")
        #expect(model.board.kind == .own && model.board.loading)
        model.challenge = km(public1)
        await social.change(to: "did:plc:two")
        #expect(model.board.kind == .own && model.board.ranked.isEmpty && !social.appView.live)
        gate.open()
        await social.until { model.board.kind == .public }
        #expect(model.board.you == nil)
        model.stop()
    }

    // MARK: How many are in it

    @Test func howManyAreInIt() async throws {
        let table = "trackerapp_challenge_participant_records"
        let social = try await SocialWorld()
        await social.world.signIn()
        let people = ChallengePeopleModel(social.cx, challenge: km(public1))
        #expect(people.count == .init())
        people.start()
        await social.until { people.count.answered }
        // A 0 from an AppView not yet seen answering is nobody's word.
        #expect(people.count.count == 0 && !social.appView.live)
        social.net.rows(table, [["challenge_uri": .string(public1), "did": .string(mira)], ["challenge_uri": .string(public1), "did": .string(jonas)]])
        people.retry()
        await social.until { people.count.count == 2 }
        #expect(social.appView.live)
        people.challenge = km("at://did:plc:mira/to.atpota.tracker.challenge/3kc2")
        #expect(people.count == .init())
        social.net.fail(table)
        people.retry()
        await social.until { people.count.failed }
        #expect(people.count.count == nil)
        people.isEnabled = false
        #expect(people.count == .init())
        people.stop()
    }

    // MARK: A group's

    private func field(_ rows: [(did: String, name: String, total: Int)], in uri: String) -> [JSONValue] {
        rows.flatMap { row -> [JSONValue] in
            let tracker = "\(group)/\(row.did)/\(TrackerCollection.number.nsid)/run"
            return [
                SocialWorld.Net.row(group, row.did, .challengeParticipant, "p", ["challenge": .string(uri), "tracker": .string(tracker),
                                                                                "displayName": .string(row.name)]),
                SocialWorld.Net.row(group, row.did, .number, "run", ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1]),
                SocialWorld.Net.row(group, row.did, .entry, "e", ["tracker": .string(tracker), "trackerKind": "number", "date": "2026-10-12",
                                                                 "value": .int(row.total), "createdAt": "2026-10-12T08:00:00.000Z"]),
            ]
        }
    }

    private func crew(_ social: SocialWorld) async -> (challenge: RepoRecord, run: RepoRecord) {
        await social.world.signIn()
        // Finding the spaces reads the account again.
        social.world.openSpaces()
        await social.settle()
        let challenge = km(StoreVectors.uri(in: group, "challenge", "crew"), space: group)
        let uri = StoreVectors.uri(in: group, "number", "run")
        let run = StoreVectors.row("number", "run", uri: uri, space: group, ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1])
        social.store.trackers = [run]
        social.store.challenges = [challenge]
        social.store.joinChallenge(challengeUri: challenge.uri, trackerUri: uri, substrate: "number", displayName: "Sam")
        return (challenge, run)
    }

    /// Works with no AppView: off its members' own hosts, your row this
    /// device's.
    @Test func aGroupsBoard() async throws {
        let social = try await SocialWorld(dark: true)
        let (challenge, run) = await crew(social)
        social.net.space(field([(mira, "Mira", 600), (me, "Old", 10), (jonas, "Jonas", 100)], in: challenge.uri), partial: true)
        social.store.entriesByTracker[run.uri] = [StoreVectors.row("entry", "e1", space: group, ["tracker": .string(run.uri), "date": "2026-10-18", "value": 250])]
        let model = ChallengeBoardModel(social.cx, challenge: challenge)
        #expect(model.board.kind == .group && model.board.ranked.isEmpty)
        model.start()
        await social.until { model.board.ranked.count == 3 }
        #expect(model.board.ranked.map(\.did) == [mira, me, jonas] && model.board.ranked.map(\.name) == ["Mira", "Sam", "Jonas"])
        #expect(model.board.ranked.map(\.current) == [60, 25, 10] && model.board.you?.rank == 2 && model.board.partial)
        #expect(model.board.status?.current == 25)
        // What you log moves your row at once.
        social.store.entriesByTracker[run.uri]?.append(StoreVectors.row("entry", "e2", space: group, ["tracker": .string(run.uri), "date": "2026-10-17", "value": 400]))
        #expect(model.board.ranked.map(\.did) == [me, mira, jonas])
        model.stop()
    }

    /// Your own progress moves with Apple Health's figures; the group's board
    /// ranks what is in the group.
    @Test func yourProgressInAGroupMovesWithAppleHealth() async throws {
        let apple = FakeHealth()
        let social = try await SocialWorld(dark: true, health: { _ in StoreHealth(source: apple, access: apple, flags: HealthCase.flags) })
        let (challenge, joined) = await crew(social)
        var run = joined
        run.value["health"] = .object(HealthCase.link("steps", .read).raw)
        social.store.trackers = [run]
        social.store.healthDevice.update(run.uri) {
            $0.syncHere = true
            $0.metric = "steps"
        }
        let model = ChallengeBoardModel(social.cx, challenge: challenge)
        #expect(model.board.status?.current == 0)
        let walked = StoreVectors.row("entry", "walked", space: group, ["tracker": .string(run.uri), "date": "2026-10-18", "value": 82, "auto": true])
        social.store.healthOverlay.replace(trackerURI: run.uri, entries: [walked], knownFrom: nil)
        #expect(model.board.status?.current == 8.2)
    }

    /// The others' figures are read again once your writes are up and have
    /// stayed up for 700 ms.
    @Test func aGroupsBoardIsReadAgainOnceYoursSettle() async throws {
        let social = try await SocialWorld()
        let (challenge, run) = await crew(social)
        social.net.space(field([(mira, "Mira", 600)], in: challenge.uri))
        await social.world.flush()
        let model = ChallengeBoardModel(social.cx, challenge: challenge)
        model.start()
        await social.until { !model.board.loading && model.board.ranked.count == 2 }
        #expect(social.net.asked("read").count == 1)
        social.world.sync.set(pending: 1)
        social.store.entriesByTracker[run.uri] = [StoreVectors.row("entry", "e1", space: group, ["tracker": .string(run.uri), "date": "2026-10-18", "value": 1])]
        await social.settle()
        social.world.timers.advance(ms: 5000)
        await social.settle()
        #expect(social.net.asked("read").count == 1)
        social.world.sync.set(pending: 0)
        await social.settle()
        social.world.timers.advance(ms: 699)
        await social.settle()
        #expect(social.net.asked("read").count == 1)
        social.world.timers.advance(ms: 1)
        await social.until { social.net.asked("read").count == 2 }
        await social.settle()
        social.world.timers.advance(ms: 5000)
        await social.settle()
        #expect(social.net.asked("read").count == 2)
        model.stop()
    }

    @Test func aGroupReadThatFailed() async throws {
        let social = try await SocialWorld()
        let (challenge, _) = await crew(social)
        social.net.fail("read")
        let model = ChallengeBoardModel(social.cx, challenge: challenge)
        model.start()
        await social.until { model.board.failed }
        #expect(model.board.ranked.isEmpty)
        social.net.mend("read")
        social.net.space(field([(mira, "Mira", 600)], in: challenge.uri))
        model.retry()
        await social.until { model.board.ranked.count == 2 }
        #expect(!model.board.failed)
        // Another account isn't in the group: nothing of it stays.
        social.net.space([])
        await social.change(to: "did:plc:two")
        #expect(model.board.ranked.isEmpty)
        model.stop()
    }
}
