// Timers a test moves by hand, for the small stores (docs/ios/port/
// 02-store.md §5.22). A helper, not a suite.

import Foundation
@testable import TrackerKit

/// `advance(by:)` fires what falls due, in due order (in the order set, for
/// the same moment), as a page's event loop would.
@MainActor final class ManualStoreTimers: StoreTimers {
    private struct Pending { let id: Int; let due: Duration; let fire: @MainActor () -> Void }

    private(set) var now: Duration = .zero
    /// None: a wait ends on its time.
    let spread = 0.0
    private var pending: [Pending] = []
    private var lastId = 0

    /// Timers set and neither fired nor cancelled.
    var count: Int { pending.count }

    func after(_ delay: Duration, _ fire: @escaping @MainActor () -> Void) -> StoreTimer {
        lastId += 1
        let id = lastId
        pending.append(Pending(id: id, due: now + max(.zero, delay), fire: fire))
        return StoreTimer { [weak self] in self?.pending.removeAll { $0.id == id } }
    }

    func advance(by interval: Duration) {
        let end = now + interval
        while let next = pending.filter({ $0.due <= end }).min(by: { ($0.due, $0.id) < ($1.due, $1.id) }) {
            pending.removeAll { $0.id == next.id }
            now = max(now, next.due)
            next.fire()
        }
        now = end
    }

    func advance(ms: Int) { advance(by: .milliseconds(ms)) }
}
