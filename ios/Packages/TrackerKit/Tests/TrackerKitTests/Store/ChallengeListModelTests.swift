// 13-screens-social-you.md §6.2, §7.2: the challenges you are in or made, one
// read by its address, the public ones you could join, and the one Friends
// features.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", jonas = "did:plc:jonas"
private let cal = StoreVectors.london
private let table = "trackerapp_challenge_records", blocks = "trackerapp_block_edges", getRecord = "com.atproto.repo.getRecord"

private func uri(_ did: String, _ rkey: String) -> String { "at://\(did)/\(TrackerCollection.challenge.nsid)/\(rkey)" }

private func challenge(_ name: String, from start: String = "2026-10-01T12:00:00.000Z", to end: String? = "2026-10-31T12:00:00.000Z",
                       _ more: JSONObject = [:]) -> JSONObject {
    var value: JSONObject = ["name": .string(name), "substrate": "number", "startDate": .string(start), "visibility": "public",
                             "goal": ["type": "reach", "aggregation": "sum", "targetValue": 100], "template": ["inputMethod": "value"]]
    if let end { value["endDate"] = .string(end) }
    return value.merging(more) { $1 }
}

@MainActor struct ChallengeListModelTests {
    // MARK: The order

    /// `sortChallengeItems`: running, soonest to end; to come, soonest to
    /// start; finished, the latest first; then those not read.
    @Test func theOrder() throws {
        func item(_ name: String, _ start: String, _ end: String?) -> ChallengeListItem {
            let row = RepoRecord(uri: uri(mira, name), rkey: name, collection: TrackerCollection.challenge.nsid,
                                 value: challenge(name, from: "\(start)T12:00:00.000Z", to: end.map { "\($0)T12:00:00.000Z" }))
            return ChallengeListItem(uri: row.uri, challenge: row, state: .ready)
        }
        let items = [
            ChallengeListItem(uri: "at://unread", state: .loading), item("old", "2026-08-01", "2026-08-31"), item("soon", "2026-10-25", "2026-11-01"),
            item("open", "2026-10-01", nil), item("recent", "2026-09-01", "2026-09-30"), item("later", "2026-11-01", nil),
            item("ending", "2026-10-01", "2026-10-20"), item("month", "2026-10-01", "2026-10-31"),
        ]
        let now = try #require(JSDate.parse("2026-10-18T19:20:00.000Z", cal: cal))
        let sorted = ChallengeListModel.sorted(items, now: now, cal: cal)
        #expect(sorted.map { $0.challenge?.value["name"]?.stringValue ?? "" } == ["ending", "month", "open", "soon", "later", "recent", "old", ""])
    }

    @Test func aTieGoesByWhenItWasMadeThenItsName() throws {
        func item(_ name: String, made: String?) -> ChallengeListItem {
            var value = challenge(name)
            if let made { value["createdAt"] = .string(made) }
            let row = RepoRecord(uri: uri(mira, name), rkey: name, collection: TrackerCollection.challenge.nsid, value: value)
            return ChallengeListItem(uri: row.uri, challenge: row, state: .ready)
        }
        let items = [item("b", made: "2026-09-02"), item("Z", made: nil), item("a", made: "2026-09-02"), item("c", made: "2026-09-01"), item("y", made: nil)]
        let sorted = ChallengeListModel.sorted(items, now: Date(timeIntervalSince1970: 1_792_351_200), cal: cal)
        #expect(sorted.map { $0.challenge?.value["name"]?.stringValue } == ["y", "Z", "c", "a", "b"])
    }

    // MARK: Yours

    @Test func theOnesYouAreInAndTheOnesYouMade() async throws {
        let social = try await SocialWorld()
        social.net.put(mira, .challenge, "3kc1", challenge("October"))
        await social.world.signIn()
        let run = social.world.create(.number, "run")
        let mine = try #require(social.store.createChallenge(["name": "Easy rides", "substrate": "number"]))
        social.store.joinChallenge(challengeUri: uri(mira, "3kc1"), trackerUri: run.uri, substrate: "number")
        social.store.joinChallenge(challengeUri: uri(mira, "gone"), trackerUri: run.uri, substrate: "number")
        let list = ChallengeListModel(social.cx)
        #expect(list.items.count == 3 && list.isLoading)
        list.start()
        await social.until { !list.isLoading }
        let byUri = Dictionary(uniqueKeysWithValues: list.items.map { ($0.uri, $0) })
        #expect(byUri[uri(mira, "3kc1")]?.state == .ready && byUri[uri(mira, "3kc1")]?.challenge?.value["name"] == "October")
        #expect(byUri[uri(mira, "3kc1")]?.tracker?.uri == run.uri && byUri[uri(mira, "3kc1")]?.mine == false)
        #expect(byUri[uri(mira, "gone")]?.state == .missing && byUri[uri(mira, "gone")]?.challenge == nil)
        #expect(byUri[mine.uri]?.mine == true && byUri[mine.uri]?.participation == nil && byUri[mine.uri]?.state == .ready)
        // Each once a session.
        let asked = social.net.asked(getRecord).count
        list.stop()
        list.start()
        await social.settle()
        #expect(social.net.asked(getRecord).count == asked)
        list.stop()
    }

    @Test func oneThatCouldNotBeReadIsNotGone() async throws {
        let social = try await SocialWorld()
        social.net.fail(getRecord)
        await social.world.signIn()
        social.store.joinChallenge(challengeUri: uri(mira, "3kc1"), trackerUri: social.world.create(.number, "run").uri, substrate: "number")
        let list = ChallengeListModel(social.cx)
        list.start()
        await social.until { !list.isLoading }
        #expect(list.items.map(\.state) == [.unreachable])
        list.stop()
    }

    /// One a moderator hid, or whose maker isn't shown (web D-64,
    /// `useChallengeList`'s `down`): the row says so and carries nothing of
    /// the challenge, whose name may be what was reported.
    @Test func oneAModeratorTookDownCarriesNoChallenge() async throws {
        let social = try await SocialWorld()
        let hidden = uri(mira, "3kc1"), stopped = uri(jonas, "3kc2"), shown = uri(mira, "3kc3")
        social.net.put(mira, .challenge, "3kc1", challenge("Hidden"))
        social.net.put(jonas, .challenge, "3kc2", challenge("Of someone not shown"))
        social.net.put(mira, .challenge, "3kc3", challenge("October"))
        social.net.answer(ModerationService.probe) { _ in ["dids": [.string(jonas)], "uris": [.string(hidden)]] }
        await social.world.signIn()
        let run = social.world.create(.number, "run")
        for joined in [hidden, stopped, shown] { social.store.joinChallenge(challengeUri: joined, trackerUri: run.uri, substrate: "number") }
        let list = ChallengeListModel(social.cx)
        list.start()
        await social.until { !list.isLoading && list.items.filter { $0.state == .down }.count == 2 }
        await social.settle()
        let byUri = Dictionary(uniqueKeysWithValues: list.items.map { ($0.uri, $0) })
        #expect(byUri[hidden]?.state == .down && byUri[hidden]?.challenge == nil)
        #expect(byUri[stopped]?.state == .down && byUri[stopped]?.challenge == nil)
        #expect(byUri[shown]?.state == .ready && byUri[shown]?.challenge?.value["name"] == "October")
        // The index is asked by address and by maker, never about you.
        let asked = try #require(social.net.asked(ModerationService.probe).last)
        #expect(asked.contains(mira) && asked.contains(jonas) && !asked.contains(me))
        list.stop()

        // An index that doesn't answer keeps the row: its page asks again.
        let dark = try await SocialWorld()
        dark.net.put(mira, .challenge, "3kc1", challenge("Hidden"))
        dark.net.fail(ModerationService.probe)
        await dark.world.signIn()
        dark.store.joinChallenge(challengeUri: hidden, trackerUri: dark.world.create(.number, "run").uri, substrate: "number")
        let kept = ChallengeListModel(dark.cx)
        kept.start()
        await dark.until { !kept.isLoading }
        await dark.settle()
        #expect(kept.items.map(\.state) == [.ready])
        kept.stop()
    }

    // MARK: One by its address

    @Test func aChallengeByItsAddress() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let page = ChallengeRecordModel(social.cx, uri: uri(mira, "3kc1"), initial: ["name": "As it was"])
        #expect(page.challenge?.value["name"] == "As it was" && page.isLoading)
        social.net.fail(getRecord)
        page.start()
        await social.until { page.isUnreachable }
        // What it was opened with stays while it can't be read.
        #expect(page.challenge?.value["name"] == "As it was" && !page.isMissing && !page.isLoading)
        social.net.mend(getRecord)
        social.net.put(mira, .challenge, "3kc1", challenge("October"))
        page.retry()
        await social.until { page.challenge?.value["name"] == "October" }
        #expect(!page.isUnreachable && !page.isLocal)
        social.net.put(mira, .challenge, "3kc1", nil)
        page.retry()
        await social.until { page.isMissing }
        #expect(page.challenge == nil)
        page.stop()

        let mine = try #require(social.store.createChallenge(["name": "Easy rides", "substrate": "number"]))
        let own = ChallengeRecordModel(social.cx, uri: mine.uri)
        let asked = social.net.count
        own.start()
        await social.settle()
        #expect(own.isLocal && own.challenge == mine && !own.isLoading && !own.isMissing && social.net.count == asked)
        own.stop()
    }

    /// Signed out, one in a group is its members' alone: nothing is asked.
    @Test func aGroupsChallengeSignedOut() async throws {
        let social = try await SocialWorld()
        let page = ChallengeRecordModel(social.cx, uri: StoreVectors.uri(in: StoreVectors.group, "challenge", "3kc1"), initial: ["name": "Crew"])
        page.start()
        await social.settle()
        #expect(page.isMembersOnly && page.challenge == nil && !page.isLoading && !page.isMissing && !page.isUnreachable)
        #expect(social.net.count == 0)
        page.stop()
    }

    // MARK: Ones you could join

    private func open(_ did: String, _ rkey: String, _ name: String, start: String) -> JSONValue {
        ["uri": .string(uri(did, rkey)), "did": .string(did), "handle": "h.test", "name": .string(name), "substrate": "number", "visibility": "public",
         "start_date": .string("\(start)T12:00:00+00:00"), "end_date": "2026-11-30T12:00:00+00:00", "created_at": .string("\(start)T12:00:00+00:00"),
         "indexed_at": .string("\(start)T12:00:00+00:00"),
         "record": .object(challenge(name, from: "\(start)T12:00:00.000Z", to: "2026-11-30T12:00:00.000Z"))]
    }

    @Test func startingSoonLeavesOutYoursAndBothSidesOfABlock() async throws {
        let social = try await SocialWorld()
        social.net.rows(table, [open(mira, "a", "Swim", start: "2026-10-20"), open(jonas, "b", "Row", start: "2026-10-21"),
                                open("did:plc:c", "c", "Run", start: "2026-10-22"), open("did:plc:d", "d", "Ride", start: "2026-10-23")])
        social.net.rows(blocks, [["did": .string(jonas), "subject_did": .string(me)]])
        await social.world.signIn()
        social.store.blockUser("did:plc:c")
        let discovery = ChallengeDiscoveryModel(social.cx, exclude: [uri("did:plc:d", "d")], isEnabled: false)
        discovery.start()
        await social.settle()
        #expect(discovery.items.isEmpty && !discovery.isLoading && social.net.asked(table).isEmpty)
        discovery.isEnabled = true
        #expect(discovery.isLoading)
        await social.until { discovery.hasAnswered && discovery.items.count == 1 }
        #expect(discovery.items.map(\.uri) == [uri(mira, "a")] && !discovery.isLoading)
        // A failure isn't nobody having one.
        social.net.fail(table)
        discovery.exclude = []
        await social.until { discovery.hasFailed }
        #expect(!discovery.hasAnswered && !discovery.isLoading)
        await social.change(to: "did:plc:two")
        await social.until { !discovery.isLoading }
        #expect(discovery.items.isEmpty)
        discovery.stop()
    }

    @Test func theOneFriendsFeatures() async throws {
        let social = try await SocialWorld()
        social.net.rows(table, [open(mira, "a", "Swim", start: "2026-10-20")])
        social.net.rows("trackerapp_challenge_participant_records", [["did": .string(jonas), "challenge_uri": .string(uri(mira, "a"))]])
        social.net.answer("app.bsky.actor.getProfiles") { _ in
            ["profiles": [["did": .string(jonas), "handle": "jonas.test", "displayName": "Jonas Berg"]]]
        }
        await social.world.signIn()
        social.store.followUser(jonas)
        let featured = FeaturedChallengeModel(social.cx) { [] }
        featured.start()
        await social.until { featured.featured?.including != nil }
        #expect(featured.featured?.uri == uri(mira, "a") && featured.featured?.including == "Jonas")
        // The next account follows nobody who is in it.
        await social.change(to: "did:plc:two")
        await social.until { featured.featured != nil }
        #expect(featured.featured?.including == nil || featured.featured?.including == "")
        featured.stop()
    }
}
