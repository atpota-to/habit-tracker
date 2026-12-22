// Asking for the Bluesky composer (docs/ios/port/02-store.md §1.17, §2.24,
// §3.8; `src/state/uiStore.js`): the store asks from inside a write (a
// tracker's first auto-share), screens ask from a button, and the app's
// overlay host registers what opens it. Until it has, requests wait here and
// are handed over in order.

import Foundation

@MainActor public final class ComposeRequests {
    /// `MAX_QUEUED`: a store running with no app on screen keeps only the
    /// newest few.
    public static let maxQueued = 5

    private var handler: (@MainActor (SharePayload) -> Void)?
    private var queue: [SharePayload] = []

    public init() {}

    /// `openBskyCompose(payload)`: handed over at once, or queued (the oldest
    /// dropped past `maxQueued`).
    public func open(_ payload: SharePayload) {
        if let handler {
            handler(payload)
            return
        }
        queue.append(payload)
        if queue.count > Self.maxQueued { queue.removeFirst(queue.count - Self.maxQueued) }
    }

    /// `setBskyComposeHandler(fn)`: hands over what waits, in order; nil takes
    /// the handler away. A handler that takes itself away while draining
    /// leaves the rest queued (the JS would throw there).
    public func setHandler(_ fn: (@MainActor (SharePayload) -> Void)?) {
        handler = fn
        while let handler, !queue.isEmpty { handler(queue.removeFirst()) }
    }

    /// `pendingBskyCompose()`.
    public var pendingCount: Int { queue.count }

    /// An account change (P9.1): what the account left asked for is dropped;
    /// the handler stays.
    public func clear() {
        queue.removeAll()
    }
}
