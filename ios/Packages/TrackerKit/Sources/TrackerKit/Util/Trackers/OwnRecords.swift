// utils/ownRecords.js (05 §1.36, §2.36): how far the store's lists of your
// own social records (the challenges you made and joined, your follows,
// your blocks) can be read as the whole of them.
//
// An empty list proves nothing about an account the store never read:
// after a failed first load (a new device, cleared storage) it holds no
// participation, no follow and no block, and a screen that took that as
// fact would offer Join on a challenge you are in (Join rewrites your place
// in it), Follow to someone you follow, or show someone you blocked in
// full. `TrackerPage.missingState`'s rule (a failed load is never read as
// gone) applied to those lists. Only an absence needs this: a participation
// or a follow the store holds is yours whatever the load did.

/// Whether the store's lists of your own social records are the whole of
/// them (ownRecords.js#ownRecordsState).
public enum OwnRecordsState: String, Sendable, CaseIterable {
    /// A load this session came back complete, or a snapshot this device
    /// painted while offline with no load yet (all it has, and it stands:
    /// offline first). A screen offers Join, Follow or "No challenges yet"
    /// on an absence only now.
    case known
    /// Still loading, or a snapshot whose load is on its way.
    case wait
    /// Nothing to go on until the device is back online (a failed first
    /// load, or a partial load, while offline).
    case offline
    /// The load came back with an error, or partial.
    case failed
}

public enum OwnRecords {
    /// ownRecords.js#ownRecordsState: `missingState`'s `gone` (a whole load
    /// came back) is `known`, and so is its `offline` for a snapshot with
    /// no load settled yet; everything else is the `missingState` it is.
    public static func ownRecordsState(_ facts: LoadFacts, online: Bool) -> OwnRecordsState {
        switch TrackerPage.missingState(facts, online: online) {
        case .gone: return .known
        case .offline where facts.status == .ready && facts.settledAt == nil: return .known
        case .offline: return .offline
        case .wait: return .wait
        case .failed: return .failed
        }
    }
}
