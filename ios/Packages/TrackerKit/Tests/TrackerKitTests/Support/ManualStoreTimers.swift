@testable import TrackerKit

/// The stores' timers with time that only a test moves (`advance(by:)`), so
/// a store's steps can be run beside the JS's, which
/// `ios/Tools/trackerkit-data/store-leaf.mjs` ran on a clock of the same
/// kind. Not a suite.
///
/// A timer runs when the clock reaches its time, the earliest first and, of
/// two for the same moment, the one set first; while it runs, `now` is the
/// timer's time. A delay below nothing is nothing, as in a browser.
@MainActor final class ManualStoreTimers: StoreTimers {
    private struct Pending {
        var id: Int
        var at: Duration
        var body: @MainActor () -> Void
    }

    private(set) var now: Duration = .zero
    private var made = 0
    private var pending: [Pending] = []

    /// How many timers are set and have neither run nor been cancelled.
    var waiting: Int {
        pending.count
    }

    func after(_ delay: Duration, _ body: @escaping @MainActor () -> Void) -> StoreTimer {
        made += 1
        let id = made
        pending.append(Pending(id: id, at: now + max(.zero, delay), body: body))
        return StoreTimer { [weak self] in
            self?.pending.removeAll { $0.id == id }
        }
    }

    func advance(by duration: Duration) {
        let end = now + duration
        while let due = pending.filter({ $0.at <= end }).min(by: { $0.at < $1.at }) {
            pending.removeAll { $0.id == due.id }
            now = max(now, due.at)
            due.body()
        }
        now = end
    }
}
