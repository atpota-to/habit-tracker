import Observation

// state/syncStore.js (02 §1.17, §2.24, §3.8): connectivity and how the queue
// of writes stands, for the sync words (11's `SyncWords`).
//
// The app's `NetworkMonitor` owns `online`, signed in or out: it sets the
// flag first and only then tells the tracker store, so the flag is already
// true when a reconnect's resync reads it (02 §3.9). The tracker store sets
// `pending` and `syncing`.

/// `{ online, pending, syncing, waited }`.
@MainActor @Observable public final class SyncStatus {
    /// `WAIT_MS`: how long changes wait, without a break, before `waited`.
    public nonisolated static let waitInterval: Duration = .milliseconds(3000)

    /// `navigator.onLine`: true until known otherwise.
    public private(set) var online = true
    /// How many writes are queued for this account.
    public private(set) var pending = 0
    /// A flush is running.
    public private(set) var syncing = false
    /// Changes have been waiting to sync, or a flush running, for
    /// `waitInterval` without a break. A page's sync pill says so only
    /// then, so a write that lands in a moment draws nothing.
    public private(set) var waited = false

    @ObservationIgnored private var waitTimer: StoreTimer?
    @ObservationIgnored private let timers: any StoreTimers

    public init() {
        timers = SystemStoreTimers()
    }

    /// With timers of the caller's own: a test that moves time by hand.
    init(timers: any StoreTimers) {
        self.timers = timers
    }

    /// `setSync(patch)`: an argument left out is a key the patch does not
    /// have.
    ///
    /// Busy is `pending > 0 || syncing`. Not busy cancels the wait and
    /// clears `waited` at once. Busy, not yet `waited` and no wait running
    /// starts one, so a busy spell is timed from its first busy `set`.
    public func set(online: Bool? = nil, pending: Int? = nil, syncing: Bool? = nil) {
        merge(online: online, pending: pending, syncing: syncing, waited: nil)
    }

    private func merge(online: Bool?, pending: Int?, syncing: Bool?, waited: Bool?) {
        let online = online ?? self.online
        let pending = pending ?? self.pending
        let syncing = syncing ?? self.syncing
        var waited = waited ?? self.waited
        if !(pending > 0 || syncing) {
            waitTimer?.cancel()
            waitTimer = nil
            waited = false
        } else if !waited, waitTimer == nil {
            waitTimer = timers.after(Self.waitInterval) { [weak self] in
                self?.waitTimer = nil
                self?.merge(online: nil, pending: nil, syncing: nil, waited: true)
            }
        }
        // Only what changed is written, so a `set` that changes nothing
        // (the store sets `pending` after every write) redraws nothing.
        if online != self.online { self.online = online }
        if pending != self.pending { self.pending = pending }
        if syncing != self.syncing { self.syncing = syncing }
        if waited != self.waited { self.waited = waited }
    }
}
