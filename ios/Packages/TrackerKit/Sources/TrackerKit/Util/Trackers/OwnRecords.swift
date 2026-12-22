// Your own lists, read whole or not (docs/ios/port/05-utils-trackers.md
// §2.36, §5.18; `src/utils/ownRecords.js`): how far the store's lists of your
// own social records (the challenges you made and joined, your follows, your
// blocks) can be read as the whole of them.
//
// An empty list proves nothing about an account the store never read. After a
// failed first load (a new device, a cleared one) it holds no participation,
// no follow and no block, and a screen that took that as fact would offer Join
// on a challenge you are in (and Join rewrites your place in it), Follow to
// someone you follow, or someone you blocked in full. This is
// `TrackerPage.missingState`'s rule, a failed load is never read as gone,
// applied to those lists.
//
// Only an absence needs it: a participation or a follow the store holds is
// yours whatever the load did.

/// How far one of your own lists can be read as the whole of it.
public enum OwnRecordsState: String, Sendable, CaseIterable {
    /// A load this session came back complete, or a snapshot this device
    /// painted offline with no load yet: all it has, and it stands.
    case known
    /// Still loading, or a snapshot whose load is on its way.
    case wait
    /// Nothing to go on until the device is back online.
    case offline
    /// The load came back with an error, or in part.
    case failed
}

public enum OwnRecords {
    /// `ownRecordsState(store, online)`: only `.known` may read an absence as
    /// none.
    public static func ownRecordsState(_ facts: LoadFacts, online: Bool) -> OwnRecordsState {
        switch TrackerPage.missingState(facts, online: online) {
        case .gone: .known
        case .offline: facts.status == .ready && facts.settledAt == nil ? .known : .offline
        case .wait: .wait
        case .failed: .failed
        }
    }
}
