// state/uiStore.js (02 §1.17, §2.24, §3.8): the hand-off to the Bluesky
// composer.
//
// The tracker store asks for the composer from inside a write (a tracker's
// first auto-share opens as a preview), and the store does not know the app
// layer. So this is a small registry: the app root registers the handler
// that opens the composer (11's `composeHandler`), and until it has, each
// payload waits in a queue and is handed over in order once one is set. The
// queue keeps the last five, so a store left running with no root (a test, a
// launch that failed) does not grow without end.

/// The composer's registry: `openBskyCompose`, `setBskyComposeHandler` and
/// `pendingBskyCompose`.
@MainActor public final class ComposeRequests {
    /// `MAX_QUEUED`: how many payloads wait for a handler; the oldest go
    /// first.
    public nonisolated static let maxQueued = 5

    private var handler: (@MainActor (SharePayload) -> Void)?
    private var queue: [SharePayload] = []

    public init() {}

    /// `openBskyCompose(payload)`: with a handler set it has the payload at
    /// once, before this returns; else the payload waits, and past five
    /// waiting the oldest is dropped.
    public func open(_ payload: SharePayload) {
        if let handler {
            handler(payload)
            return
        }
        queue.append(payload)
        if queue.count > Self.maxQueued { queue.removeFirst(queue.count - Self.maxQueued) }
    }

    /// `setBskyComposeHandler(fn)`: sets the handler, or clears it with nil.
    /// A handler that is set has every waiting payload at once, oldest
    /// first.
    ///
    /// The handler is read again before each payload, so one that is
    /// cleared while the queue is handed over leaves the rest waiting (the
    /// JS would call the null it was cleared to and throw, losing the
    /// payload in hand), and a payload opened meanwhile goes straight to it,
    /// ahead of the rest, as in the JS.
    public func setHandler(_ fn: (@MainActor (SharePayload) -> Void)?) {
        handler = fn
        while let handler, !queue.isEmpty {
            handler(queue.removeFirst())
        }
    }

    /// `pendingBskyCompose()`: how many payloads wait for a handler.
    public var pendingCount: Int {
        queue.count
    }
}
