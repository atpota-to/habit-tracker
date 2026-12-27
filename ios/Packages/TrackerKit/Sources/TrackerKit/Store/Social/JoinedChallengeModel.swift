// The challenge you're in that ends soonest (docs/ios/port/
// 11-screens-home-checkin.md §3.8; `src/hooks/useJoinedChallenge.js`): on
// Home's rail, and after a check-in. Yours are the store's; the rest are read
// as a challenge's page reads them, once a session each: a public one off its
// owner's PDS, one in a group from the group's members.

import Foundation
import Observation

@MainActor @Observable public final class JoinedChallengeModel {
    /// Only the challenges these trackers count in, by URI; nil for every one.
    /// A check-in's summary asks for the trackers it answered, so one that has
    /// ended on another can't stand in the way.
    public var trackers: Set<String>?

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()

    public init(_ cx: SocialContext, trackers: Set<String>? = nil) {
        self.cx = cx
        self.trackers = trackers
    }

    private struct Wanted: Equatable { var did: String?, uris: [String] }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] () -> Wanted? in
            guard let self else { return nil }
            let joined = Set(participations.compactMap { Analytics.truthyString($0.value["challenge"]) })
            return Wanted(did: cx.store.did, uris: joined.filter { self.own($0) == nil }.sorted(by: Analytics.precedes))
        }) { [weak self] wanted in
            guard let self, let wanted else { return }
            let caches = cx.caches
            for uri in wanted.uris { Task { await caches.remoteChallenges.readChallenge(uri, did: wanted.did) } }
        }
    }

    public func stop() { watch.stop() }

    /// The one to show at `now`; nil when you are in none that is running.
    public func picked(now: Date) -> ChallengePick? {
        let did = cx.store.did, reads = cx.caches.remoteChallenges, cal = cx.clock.cal
        return HomeModel.pickChallenge(participations, cal: cal, challengeOf: { self.own($0) ?? reads.cachedChallenge($0, did: did) },
                                       lifecycleOf: { Groups.phaseOf($0, now: now, cal: cal) })
    }

    /// Are you in one that isn't known on this device yet, and may be the one?
    public func awaits(_ uri: String) -> Bool {
        let did = cx.store.did, reads = cx.caches.remoteChallenges
        return participations.contains { $0.value["challenge"]?.stringValue == uri } && own(uri) == nil
            && reads.cachedChallenge(uri, did: did) == nil && reads.readState(uri, did: did) != .gone
    }

    private var participations: [ParticipantRef] {
        guard let trackers else { return cx.store.participations }
        return cx.store.participations.filter { $0.value["tracker"]?.stringValue.map(trackers.contains) ?? false }
    }

    private func own(_ uri: String) -> ChallengeRef? { cx.store.challenges.first { $0.uri == uri } }
}
