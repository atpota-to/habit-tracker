// Challenges made, joined and left (docs/ios/port/02-store.md §2.16, §3.4;
// `src/state/trackerStore.js#createChallenge`, `#joinChallenge`,
// `#joinChallengeByClone`, `#leaveChallenge`). What a clone's tracker is made
// of is `TrackerWritesTests`'.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct ChallengeStoreTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }

    static let theirs = "at://did:plc:mira/to.atpota.tracker.challenge/easy"
    static let run = V.uri("number", "run"), swim = V.uri("number", "swim")
    static let crew = V.uri(in: V.group, "number", "crew"), pulse = V.uri(in: V.personal, "number", "pulse")

    private func challenge(_ uri: String, space: String? = nil, _ value: JSONObject) -> RepoRecord {
        RepoRecord(uri: uri, rkey: SpaceURI.rkeyOf(uri) ?? "", collection: TrackerCollection.challenge.nsid, space: space, value: value)
    }

    @Test func made() async throws {
        await world.signInThenOffline()
        world.openSpaces()
        let easy = try #require(store.createChallenge(["name": "Easy rides", "substrate": "dataset", "template": [
            "inputMethod": "form", "fields": [["key": "hr", "type": "number", "visibility": "private"]],
        ]]))
        #expect(easy.value == ["$type": .string(TrackerCollection.challenge.nsid), "visibility": "public", "name": "Easy rides", "substrate": "dataset",
                               "template": ["inputMethod": "form", "fields": [["key": "hr", "type": "number"]]],
                               "createdAt": "2026-10-18T19:20:00.000Z", "updatedAt": "2026-10-18T19:20:00.000Z"])
        #expect(store.challenges == [easy] && world.sent(easy) == easy.value)

        // In a group's space no feed can see it, whatever it asked for.
        let link = JSONValue.string(Self.crew), hidden = JSONValue.string(Self.pulse)
        let ours = try #require(store.createChallenge(["name": "Crew", "substrate": "project", "visibility": "public", "template": [
            "milestones": [["id": "a", "trackerUri": link], ["id": "b", "trackerUri": hidden, "title": "B"]],
        ]], space: V.group))
        #expect(ours.space == V.group && ours.uri == V.uri(in: V.group, "challenge", ours.rkey) && ours.value["visibility"] == "unlisted")
        #expect(ours.value["template"] == ["milestones": [["id": "a", "trackerUri": link], ["id": "b", "title": "B", "done": false]]])
        #expect(world.sent(ours) == ours.value)

        world.clock.advance(seconds: 1)
        store.updateChallenge(ours, ["name": .set("Crew trip"), "icon": .remove])
        #expect(store.challenges.first?.value["name"] == "Crew trip" && store.challenges.first?.value["updatedAt"] == "2026-10-18T19:20:01.000Z")
        #expect(world.sent(ours) == store.challenges.first?.value && world.queued.count == 2)
    }

    /// Deleting one takes it out of your areas; who joined keeps their record.
    @Test func deleted() async throws {
        await world.signInThenOffline()
        let easy = try #require(store.createChallenge(["name": "Easy rides", "substrate": "number"]))
        let body = try #require(store.createFolder(["name": "Body", "members": [.string(Self.run), .string(easy.uri)]]))
        store.joinChallenge(challengeUri: easy.uri, trackerUri: Self.run, substrate: "number")
        store.deleteChallenge(easy)
        #expect(store.challenges.isEmpty && store.participation(forChallenge: easy.uri) != nil)
        #expect(store.currentFolder(body.uri)?.value["members"] == [.string(Self.run)])
        #expect(world.queued.contains { $0.type == .delete && $0.rkey == easy.rkey })
    }

    @Test func joined() async throws {
        await world.signInThenOffline()
        let first = try #require(store.joinChallenge(challengeUri: Self.theirs, trackerUri: Self.run, substrate: "number", joinedVia: "bind", displayName: "Alex"))
        #expect(first.rkey == participantRkey(myDid: V.me, challengeUri: Self.theirs))
        #expect(first.value == ["$type": .string(TrackerCollection.challengeParticipant.nsid), "challenge": .string(Self.theirs), "tracker": .string(Self.run),
                                "trackerKind": "number", "joinedVia": "bind", "displayName": "Alex", "createdAt": "2026-10-18T19:20:00.000Z"])
        // Another tracker of yours, instead: the same record.
        let second = try #require(store.joinChallenge(challengeUri: Self.theirs, trackerUri: Self.swim, substrate: "number", displayName: ""))
        #expect(second.uri == first.uri && store.participations == [second] && second.value["displayName"] == nil && second.value["joinedVia"] == nil)
        #expect(store.participation(forChallenge: Self.theirs) == second && world.queued.count == 1 && world.sent(second) == second.value)
    }

    /// The tracker is kept where the challenge is, or nothing is written.
    @Test func onlyWhereItIs() async throws {
        await world.signInThenOffline()
        world.openSpaces()
        let ours = V.uri(in: V.group, "challenge", "crew")
        #expect(store.joinChallenge(challengeUri: Self.theirs, trackerUri: Self.pulse, substrate: "number") == nil)
        #expect(store.joinChallenge(challengeUri: ours, trackerUri: Self.run, substrate: "number") == nil)
        #expect(store.joinChallenge(challengeUri: ours, trackerUri: Self.pulse, substrate: "number") == nil)
        #expect(world.messages == Array(repeating: LeakRefusal.challenge.message, count: 3) && world.queued.isEmpty && store.participations.isEmpty)
        let mine = try #require(store.joinChallenge(challengeUri: ours, trackerUri: Self.crew, substrate: "number"))
        #expect(mine.space == V.group && world.queued.map(\.space) == [V.group])
    }

    /// Leaving someone else's takes it out of your areas; one of your own stays.
    @Test func left() async throws {
        await world.signInThenOffline()
        let own = try #require(store.createChallenge(["name": "Mine", "substrate": "number"]))
        let body = try #require(store.createFolder(["name": "Body", "members": [.string(Self.theirs), .string(own.uri), .string(Self.run)]]))
        for uri in [Self.theirs, own.uri] { store.joinChallenge(challengeUri: uri, trackerUri: Self.run, substrate: "number") }
        store.leaveChallenge(own.uri)
        #expect(store.currentFolder(body.uri)?.value["members"]?.arrayValue?.count == 3)
        store.leaveChallenge(Self.theirs)
        #expect(store.participations.isEmpty && store.currentFolder(body.uri)?.value["members"] == [.string(own.uri), .string(Self.run)])
        let queued = world.queued
        #expect(queued.count { $0.type == .delete && $0.collection == TrackerCollection.challengeParticipant.nsid } == 2)
        store.leaveChallenge(Self.theirs)
        #expect(world.queued == queued)
    }

    /// Yours joins with a new tracker, in a group's space as in public.
    @Test func joinedByAClone() async throws {
        await world.signInThenOffline()
        world.openSpaces()
        let ours = challenge(V.uri(in: V.group, "challenge", "crew"), space: V.group, [
            "name": "Crew trip", "substrate": "project", "icon": "🚲",
            "template": ["icon": "🏔️", "milestones": [["id": "a", "title": "A", "done": true, "doneAt": "x"], ["id": "b", "title": "B", "trackerUri": .string(Self.crew)]]],
        ])
        let made = try #require(store.joinChallengeByClone(ours))
        #expect(made.space == V.group && made.substrate == .project)
        #expect(made.value == ["$type": .string(TrackerCollection.project.nsid), "name": "Crew trip", "icon": "🚲", "visibility": "unlisted",
                               "startDate": "2026-10-18T19:20:00.000Z", "createdAt": "2026-10-18T19:20:00.000Z", "updatedAt": "2026-10-18T19:20:00.000Z",
                               "milestones": [["id": "a", "title": "A", "done": false], ["id": "b", "title": "B", "trackerUri": .string(Self.crew), "done": false]]])
        #expect(store.trackers.first?.value["source"] == ["uri": .string(ours.uri)])
        #expect(world.queued.allSatisfy { $0.space == V.group } && store.participation(forChallenge: ours.uri)?.value["displayName"] == nil)
        // The linked step's `done` goes the next time the project is written.
        store.addMilestone(made, title: "C")
        #expect(store.trackers.first?.value["milestones"]?.arrayValue?[1] == ["id": "b", "title": "B", "trackerUri": .string(Self.crew)])
    }

    /// One that doesn't say what it counts can't be joined this way.
    @Test func nothingToCount() async {
        await world.signInThenOffline()
        #expect(store.joinChallengeByClone(challenge(Self.theirs, ["name": "Old", "metric": "sum"])) == nil)
        #expect(store.trackers.isEmpty && store.participations.isEmpty && world.queued.isEmpty)
    }

    /// Your progress reads the challenge's goal over your own tracker's
    /// entries, not the goal you set yourself.
    @Test func yourProgress() async {
        await world.signInThenOffline()
        let easy = challenge(Self.theirs, ["name": "Easy", "substrate": "number", "goal": ["type": "reach", "aggregation": "sum", "targetValue": 10],
                                           "startDate": "2026-10-10T12:00:00.000Z"])
        #expect(store.challengeSelfProgress(easy) == nil)
        store.trackers = [V.row("number", "run", ["name": "Run", "goal": ["type": "reach", "aggregation": "sum", "targetValue": 1000]])]
        store.entriesByTracker = [Self.run: ["2026-10-01", "2026-10-12", "2026-10-13"].map {
            V.row("entry", $0, ["tracker": .string(Self.run), "trackerKind": "number", "date": .string($0), "value": 4])
        }]
        store.joinChallenge(challengeUri: Self.theirs, trackerUri: Self.run, substrate: "number")
        let progress = store.challengeSelfProgress(easy)
        #expect(progress?.current == 8 && progress?.target == 10 && progress?.met == false)
        store.trackers = []
        #expect(store.challengeSelfProgress(easy) == nil)
    }
}
