// The free limits (decision D-43; docs/ios/port/00-conventions.md §7, C-304;
// `src/state/limitsStore.js`, `src/state/trackerStore.js#syncLimits`,
// `#refuseReadOnly`). `Limits` holds the rules and `LimitsWords` the words.
//
// The server says what the limits are and whether support counts, and this
// device keeps its last answer, so it holds offline and through a read that
// fails. With no answer kept nothing is limited. The marks and `room` are
// worked out again whenever what they are made of changes.

import Foundation

public extension TrackerStore {
    /// `keepSupportReading`: what the server said of `did`'s support. An
    /// answer to a purchase leaves the limits as they were.
    func keepSupport(_ answer: SupportAnswer, for did: String) {
        let supporter: SupporterInfo?, limits: FreeLimits?
        switch answer {
        case .status(let info): (supporter, limits) = (info.supporter, info.limits)
        case .supporter(let info): (supporter, limits) = (info, (did == self.did ? support : heldSupport(of: did))?.limits)
        }
        keep(
            SupportReading(
                limits: limits, active: supporter?.active ?? false, endedAt: supporter?.endedAt,
                via: supporter?.source.flatMap(SupportReading.Via.init(rawValue:))),
            for: did)
    }

    private func keep(_ reading: SupportReading, for did: String) {
        guard !did.isEmpty, mayWrite(did), let data = try? TrackerJSON.encode(reading.json) else { return }
        kv.setString(String(decoding: data, as: UTF8.self), forKey: Self.supportKey(did))
        if did == self.did, reading != support { support = reading }
    }

    /// This phone holds a subscription that counts for the account, whether or
    /// not the server has said so yet: what was paid for never waits.
    func keepSupportHere(_ supports: Bool) {
        if supports != supportsHere { supportsHere = supports }
    }

    /// `setChallengesOver`: the challenges known to be over, or gone, so a
    /// tracker made to join one counts again. Until one is looked up it is
    /// taken to be running, so they aren't kept on this device.
    func keepChallengesOver(_ uris: Set<String>) {
        guard did != nil, uris != challengesOver else { return }
        challengesOver = uris
    }

    /// `refuseFull`: no room for another active tracker; said, and refused. A
    /// screen that asks something before it makes one calls it first.
    func refuseFull() -> StoreRefusal? {
        room.isFull ? refuse(.trackersFull(room)) : nil
    }
}

extension TrackerStore {
    private static func supportKey(_ did: String) -> String { "tracker-support-\(did)" }

    func heldSupport(of did: String) -> SupportReading? {
        SupportReading(json: kv.string(forKey: Self.supportKey(did)).flatMap { try? TrackerJSON.decode(Data($0.utf8)) })
    }

    func forgetSupport(of did: String) { kv.setString(nil, forKey: Self.supportKey(did)) }

    /// `syncLimits`: marks each tracker and board, and says what room is left.
    /// Also asked for as the app comes back: 30 days after support ended may
    /// have run out meanwhile.
    func countLimits() {
        let limits = did == nil || supportsHere ? nil : support?.inForce(at: clock.now())
        let exempt = limits == nil ? [] : Limits.challengeTrackers(participations, did: did, over: challengesOver)
        if let marked = Limits.markTrackers(trackers, exempt: exempt, limits: limits, cal: clock.cal) { trackers = marked }
        if let marked = Limits.markBoards(dashboards, limits: limits, cal: clock.cal) { dashboards = marked }
        let next = Limits.room(trackers: trackers, boards: dashboards, exempt: exempt, limits: limits)
        if next != room { room = next }
    }

    // MARK: Refusing

    /// `refuseReadOnly`: an archived tracker takes nothing new, nor does one
    /// past the free limit, and it says so.
    func refuseReadOnly(_ tracker: RepoRecord) -> StoreRefusal? {
        let current = currentTracker(tracker.uri) ?? tracker
        if current.tracker.isArchived { return refuse(.archived) }
        return current.overLimit.map { refuse(.readOnly($0)) }
    }

    /// `refuseBoard`: a board past the limit is view only. It can be read,
    /// shared and deleted, and so can its charts, but not changed.
    func refusesBoard(_ uri: String?) -> Bool {
        guard let limit = uri.flatMap(dashboardByUri)?.overLimit else { return false }
        _ = refuse(.boardReadOnly(limit))
        return true
    }

    /// No room for another board: said, and refused.
    func refusesAnotherBoard() -> Bool {
        guard room.hasNoBoard else { return false }
        _ = refuse(.boardsFull(room.limits?.boards ?? 0))
        return true
    }

    private func refuse(_ refusal: StoreRefusal) -> StoreRefusal {
        // The limits' words are two sentences.
        toasts.push(refusal.message, ttl: refusal == .archived ? .milliseconds(3500) : .milliseconds(5000))
        return refusal
    }
}
