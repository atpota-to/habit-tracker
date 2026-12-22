// Whether changes are saved yet (docs/ios/port/02-store.md §1.17, §2.24, §3.8;
// `src/state/syncStore.js`): online, how many writes wait in the outbox,
// whether a drain is running, and whether they have waited long enough to
// say so. The app's `NetworkMonitor` sets `online`, signed in or out (§3.9);
// the store sets the rest.

import Foundation
import Observation

@MainActor @Observable public final class SyncStatus {
    /// `WAIT_MS`.
    public static let waitInterval: Duration = .milliseconds(3000)

    /// true until the device says otherwise.
    public private(set) var online = true
    /// Writes queued in the outbox for this account.
    public private(set) var pending = 0
    /// A drain is running.
    public private(set) var syncing = false
    /// Busy for `waitInterval` without a break. A page's sync words wait for
    /// it, so a write that lands in a moment says nothing.
    public private(set) var waited = false

    @ObservationIgnored private let timers: any StoreTimers
    @ObservationIgnored private var wait: StoreTimer?

    public convenience init() {
        self.init(timers: SystemStoreTimers())
    }

    init(timers: any StoreTimers) {
        self.timers = timers
    }

    /// `setSync(patch)`: what is left out stays as it is. A busy spell is
    /// timed from its first busy moment: more writes, or going offline, don't
    /// start the wait again; the moment nothing is pending ends it.
    public func set(online: Bool? = nil, pending: Int? = nil, syncing: Bool? = nil) {
        if let online, online != self.online { self.online = online }
        if let pending, pending != self.pending { self.pending = pending }
        if let syncing, syncing != self.syncing { self.syncing = syncing }
        let busy = self.pending > 0 || self.syncing
        if !busy {
            wait?.cancel()
            wait = nil
            if waited { waited = false }
        } else if !waited && wait == nil {
            wait = timers.after(Self.waitInterval) { [weak self] in
                self?.wait = nil
                self?.waited = true
            }
        }
    }
}
