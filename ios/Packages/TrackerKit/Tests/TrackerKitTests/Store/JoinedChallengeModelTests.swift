// 11-screens-home-checkin.md §3.8: the challenge on Home's rail, yours from the
// store and the rest read once a session (`useJoinedChallenge.js`).

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira"

@MainActor struct JoinedChallengeModelTests {
    private static func uri(_ did: String, _ rkey: String) -> String { "at://\(did)/app.ethogram.challenge/\(rkey)" }
    private static func value(_ name: String, ends: String) -> JSONObject {
        ["name": .string(name), "substrate": "number", "startDate": "2026-10-01T12:00:00.000Z", "endDate": .string("\(ends)T12:00:00.000Z"),
         "goal": ["type": "reach", "aggregation": "sum", "targetValue": 1000]]
    }

    /// Signed in, with Run counting in each of `joined`.
    private func signIn(_ social: SocialWorld, joined: [String]) async -> RepoRecord {
        await social.world.signIn()
        let run = social.world.create(.number, "run", name: "Run")
        social.store.trackers = [run]
        for uri in joined { social.store.joinChallenge(challengeUri: uri, trackerUri: run.uri, substrate: "number") }
        return run
    }

    @Test func theOneThatEndsSoonest() async throws {
        let social = try await SocialWorld(), clock = social.world.clock
        let theirs = Self.uri(mira, "3kc1"), over = Self.uri(mira, "3kc2"), own = Self.uri(me, "3kc3")
        social.net.put(mira, .challenge, "3kc1", Self.value("October km", ends: "2026-10-25"))
        social.net.put(mira, .challenge, "3kc2", Self.value("Last week", ends: "2026-10-10"))
        _ = await signIn(social, joined: [theirs, over, own])
        social.store.challenges = [RepoRecord(uri: own, rkey: "3kc3", collection: TrackerCollection.challenge.nsid,
                                              value: Self.value("Mine", ends: "2026-10-31"))]
        let model = JoinedChallengeModel(social.cx)
        #expect(model.picked(now: clock.now())?.challenge.uri == own, "yours needs no read")
        model.start()
        await social.until { model.picked(now: clock.now())?.challenge.uri == theirs }
        #expect(model.picked(now: clock.now())?.participation.value["challenge"]?.stringValue == theirs)
        #expect(!social.net.asked("com.atproto.repo.getRecord").contains { $0.contains("rkey=3kc3") })
        model.stop()
    }

    /// Asked for once, whoever asks again; an account you left has no say.
    @Test func eachIsReadOnceASession() async throws {
        let social = try await SocialWorld()
        social.net.put(mira, .challenge, "3kc1", Self.value("October km", ends: "2026-10-25"))
        _ = await signIn(social, joined: [Self.uri(mira, "3kc1")])
        let first = JoinedChallengeModel(social.cx), second = JoinedChallengeModel(social.cx)
        first.start()
        second.start()
        await social.until { second.picked(now: social.world.clock.now()) != nil }
        first.stop()
        first.start()
        await social.settle()
        #expect(social.net.asked("com.atproto.repo.getRecord").count == 1)
        first.stop()
        second.stop()
        await social.change(to: "did:plc:other")
        #expect(first.picked(now: social.world.clock.now()) == nil)
    }

    /// One a moderator hid is never the one on Home's rail or the check-in's
    /// summary, however soon it ends (web D-66, `useJoinedChallenge`).
    @Test func oneAModeratorTookDownIsNeverPicked() async throws {
        let social = try await SocialWorld(), clock = social.world.clock
        let hidden = Self.uri(mira, "3kc1"), later = Self.uri(mira, "3kc2")
        social.net.put(mira, .challenge, "3kc1", Self.value("Hidden", ends: "2026-10-20"))
        social.net.put(mira, .challenge, "3kc2", Self.value("October km", ends: "2026-10-25"))
        social.net.answer(ModerationService.probe) { _ in ["dids": [], "uris": [.string(hidden)]] }
        _ = await signIn(social, joined: [hidden, later])
        let model = JoinedChallengeModel(social.cx)
        model.start()
        await social.until { !model.awaits(hidden) && !model.awaits(later) && model.picked(now: clock.now())?.challenge.uri == later }
        await social.settle()
        #expect(model.picked(now: clock.now())?.challenge.uri == later)
        model.stop()

        // Shown, it is the one: it ends first.
        let open = try await SocialWorld()
        open.net.put(mira, .challenge, "3kc1", Self.value("Hidden", ends: "2026-10-20"))
        open.net.put(mira, .challenge, "3kc2", Self.value("October km", ends: "2026-10-25"))
        open.net.answer(ModerationService.probe) { _ in ["dids": [], "uris": []] }
        _ = await signIn(open, joined: [hidden, later])
        let plain = JoinedChallengeModel(open.cx)
        plain.start()
        await open.until { !plain.awaits(hidden) && !plain.awaits(later) }
        await open.settle()
        #expect(plain.picked(now: open.world.clock.now())?.challenge.uri == hidden)
        plain.stop()
    }

    /// The check-in's summary asks only about what it answered.
    @Test func onlyTheseTrackers() async throws {
        let social = try await SocialWorld(), clock = social.world.clock
        let own = Self.uri(me, "3kc3")
        let run = await signIn(social, joined: [own])
        social.store.challenges = [RepoRecord(uri: own, rkey: "3kc3", collection: TrackerCollection.challenge.nsid,
                                              value: Self.value("Mine", ends: "2026-10-31"))]
        #expect(JoinedChallengeModel(social.cx, trackers: []).picked(now: clock.now()) == nil)
        #expect(JoinedChallengeModel(social.cx, trackers: [run.uri]).picked(now: clock.now())?.challenge.uri == own)
    }

    /// One in a group is read again each session: until it is, nothing can be
    /// said of it, not that it's gone.
    @Test func oneThatIsNotKnownYet() async throws {
        let social = try await SocialWorld(), theirs = Self.uri(mira, "3kc1"), gone = Self.uri(mira, "3kc2"), own = Self.uri(me, "3kc3")
        social.net.put(mira, .challenge, "3kc1", Self.value("October km", ends: "2026-10-25"))
        _ = await signIn(social, joined: [theirs, gone, own])
        social.store.challenges = [RepoRecord(uri: own, rkey: "3kc3", collection: TrackerCollection.challenge.nsid,
                                              value: Self.value("Mine", ends: "2026-10-31"))]
        let model = JoinedChallengeModel(social.cx)
        #expect(model.awaits(theirs) && model.awaits(gone) && !model.awaits(own))
        #expect(!model.awaits(Self.uri(mira, "3kc9")), "you aren't in it")
        model.start()
        await social.until { !model.awaits(theirs) && !model.awaits(gone) }
        #expect(model.picked(now: social.world.clock.now())?.challenge.uri == theirs)
        model.stop()
    }
}
