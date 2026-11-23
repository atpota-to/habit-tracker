// The store's small value types (02 §3.2, 00 §3.16).
//
// For now this file holds only the three that Phase 2's utils take and
// return: `LoadStatus`, `RunningClock` and `CounterOp` (unit 2w). K3.3 adds
// the rest of what 00 §4.1 lists for it: `SingletonSlice`,
// `PendingReferrer`, the result structs, `OkResult`, `StoreRefusal`,
// `SpaceBundle`, `ReferralReason`, `MilestoneStatus` and `ProjectPercent`.

/// trackerStore.js `state.status`: where the store's first load stands.
///
/// `idle` before an account is bound, `loading` with nothing to paint yet,
/// `ready` once a snapshot or a load has painted, `error` when the first
/// load failed with nothing painted.
public enum LoadStatus: String, Codable, Sendable {
    case idle, loading, ready, error
}

/// trackerStore.js `state.runningTimer`: the one running clock, as the
/// store and its snapshot hold it. The keys are the JS's.
///
/// `trackerUri` is the time tracker's URI (the timer record calls it
/// `tracker`, `TimerValue`). `startedAt` is the ISO instant the clock
/// started, kept as written: two stops of one clock are matched by it.
/// The JS holds `null` for no category and no note; here that is nil, and
/// a nil is left out when the clock is written.
public struct RunningClock: Codable, Sendable, Hashable {
    public var trackerUri: String
    public var startedAt: String
    public var category: String?
    public var note: String?

    public init(trackerUri: String, startedAt: String, category: String? = nil, note: String? = nil) {
        self.trackerUri = trackerUri
        self.startedAt = startedAt
        self.category = category
        self.note = note
    }
}

/// `logNumber`'s `opts.op`: whether a logged value replaces the day's
/// datapoint (`set`, the default) or is added to it (`add`).
public enum CounterOp: String, Sendable {
    case set, add
}
