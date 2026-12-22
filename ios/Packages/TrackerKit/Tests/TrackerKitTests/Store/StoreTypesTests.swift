// StoreTypes (docs/ios/port/02-store.md §2.21, §3.2; 00-conventions.md
// §3.16): the refusals' words, the raw values the web writes, and what the
// Codable types read and write.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct StoreTypesTests {
    // MARK: 02 §2.21, verbatim

    @Test func refusalWords() {
        let rows: [(StoreRefusal, String)] = [
            (.archived, "This tracker is archived. Unarchive it to log."),
            (.connected, "It logs itself from another app, so there’s nothing to log by hand."),
            (.guardrail("Below the minimum of 2 km"), "Below the minimum of 2 km"),
            (.linkedMilestone, "This milestone completes automatically from its linked tracker."),
            (.clockOrphaned, "This clock’s tracker is gone, so its session wasn’t saved."),
            (.clockNotLoaded, "This clock’s tracker hasn’t loaded yet. Try again in a moment."),
            (.clockArchived, "Unarchive this tracker to save the running session"),
            (.leak(.folder), "A tracker in a group’s space can’t be in an area."),
            (.leak(.widget), "Trackers in a private space can’t be added to a dashboard yet."),
            (.leak(.milestone), "A project can only link to a private tracker kept in the same space."),
            (.leak(.challenge), "Only a tracker kept in the same place as the challenge can join it."),
            (.leak(.like), "Likes aren’t available in a private space yet."),
            (.leak(.comment), "Replies aren’t available in a private space yet."),
            (.notLoaded(.preferences), "Your settings haven’t loaded yet. Try again in a moment."),
            (.notLoaded(.profile), "Your profile hasn’t loaded yet. Try again in a moment."),
            (.notLoaded(.checkins), "Your check-ins haven’t loaded yet. Try again in a moment."),
            (.checkinSpaceTracker, "Trackers in a private space can’t be in a check-in."),
            (.checkinCap, "You can have up to 32 check-ins."),
            (.space("Couldn’t name the group."), "Couldn’t name the group."),
            (.privateLeak, "A change that would have made private space data public wasn’t saved."),
            (.unsavedPrivate("Heart rate wasn’t saved: it’s kept in your private space, which hasn’t loaded yet."),
             "Heart rate wasn’t saved: it’s kept in your private space, which hasn’t loaded yet."),
        ]
        for (refusal, words) in rows { #expect(refusal.message == words) }
        #expect(LeakRefusal.allCases.map(\.rawValue) == ["folder", "widget", "milestone", "challenge", "like", "comment"])
        #expect(NotLoadedRefusal.allCases.map(\.rawValue) == ["preferences", "profile", "checkins"])
    }

    // MARK: Raw values

    @Test func rawValues() {
        #expect([LoadStatus.idle, .loading, .ready, .error].map(\.rawValue) == ["idle", "loading", "ready", "error"])
        #expect(SingletonSlice.allCases.map(\.rawValue)
            == ["preferences", "progress", "referral", "profile", "checkins"])
        #expect([ReferralReason.attributed, .`self`, .unconfirmed, .signedOut, .noPending].map(\.rawValue)
            == ["attributed", "self", "unconfirmed", "signedOut", "none"])
        #expect(RouteWriteState.allCases.map(\.rawValue) == ["public", "private", "unavailable", "loading"])
        #expect([ImportRoutes.kept, .notKept, .unavailable, .loading].map(\.rawValue)
            == ["kept", "none", "unavailable", "loading"])
        #expect([ImportSkipReason.elsewhere, .invalid].map(\.rawValue) == ["elsewhere", "invalid"])
        #expect([CounterOp.set, .add].map(\.rawValue) == ["set", "add"])
    }

    // MARK: Defaults

    @Test func answers() {
        #expect(OkResult(ok: true) == OkResult(ok: true, rkey: nil, refusal: nil))
        #expect(OkResult(ok: false, refusal: .archived) != OkResult(ok: false, refusal: .connected))
        #expect(CounterResult(ok: false).value == nil)
        #expect(ConnectionSyncResult(ok: true, capped: false, changed: 3).changed == 3)
        #expect(ReferralResult(ok: false, reason: .noPending).reason?.rawValue == "none")
        #expect(ProfileImportResult(ok: false, empty: true) == ProfileImportResult(ok: false, empty: true, refused: false))
        #expect(LikeResult(ok: false, reason: "space").reason == "space")
        #expect(AreaWriteResult(ok: true).refused.isEmpty)
        #expect(ImportResult(ok: true) == ImportResult(ok: true, written: [], skipped: [], routes: .notKept))
        #expect(ImportWorkout(rkey: "3n4mg3a7fk222", startedAt: nil, endedAt: nil, fields: []).backfill == nil)
        let bundle = SpaceBundle(space: "at://did:plc:me/space/to.atpota.tracker.personal/self")
        #expect(bundle.failed.isEmpty && bundle.parts.isEmpty && bundle.folderParts.isEmpty)
        let step = MilestoneStatus(milestone: Milestone(raw: ["title": "Tune up"]), done: true, linked: false)
        #expect(step.milestone.title == "Tune up" && step.goalStatus == nil && !step.broken && !step.indeterminate)
    }

    // MARK: Codable

    private func encoded(_ value: some Encodable) throws -> JSONValue {
        try TrackerJSON.decode(TrackerJSON.encoder.encode(value))
    }

    /// The JS snapshot's shape: an absent category or note is left out, and
    /// one a JS snapshot wrote as null reads as absent.
    @Test func runningClock() throws {
        let clock = RunningClock(trackerUri: "at://did:plc:me/to.atpota.tracker.time/g", startedAt: "2026-10-18T19:00:00.000Z")
        #expect(try encoded(clock) == ["trackerUri": .string(clock.trackerUri), "startedAt": .string(clock.startedAt)])
        let full = RunningClock(trackerUri: "a", startedAt: "b", category: "Practice", note: "Scales")
        #expect(try encoded(full) == ["trackerUri": "a", "startedAt": "b", "category": "Practice", "note": "Scales"])
        #expect(try TrackerJSON.decoder.decode(RunningClock.self, from: TrackerJSON.encode(encoded(full))) == full)
        let nulls = #"{"trackerUri":"a","startedAt":"b","category":null,"note":null}"#
        #expect(try TrackerJSON.decoder.decode(RunningClock.self, from: Data(nulls.utf8))
            == RunningClock(trackerUri: "a", startedAt: "b"))
    }

    @Test func pendingReferrer() throws {
        let pending = PendingReferrer(did: "did:plc:mira", ref: "mira.test")
        #expect(try encoded(pending) == ["did": "did:plc:mira", "ref": "mira.test"])
    }

    @Test func mention() throws {
        #expect(try encoded(Mention(did: "did:plc:mira", handle: "mira.test")) == ["did": "did:plc:mira", "handle": "mira.test"])
    }
}
