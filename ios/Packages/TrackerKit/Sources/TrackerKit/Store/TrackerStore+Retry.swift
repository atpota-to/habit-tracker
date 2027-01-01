// Sending again what a pass couldn't send, with nothing pressed
// (docs/ios/port/02-store.md §2.3, "Trying again"; `src/state/trackerStore.js
// #retryLater`, `#stopRetrying`, `#writeLanded`).
//
// A pass that ends with writes left (the host away, a limit, a lost answer, a
// queue the host wasn't there to be asked about) sets one timer, and all the
// timer does is `flush`. It waits as long as a 429 asked, else three seconds,
// twice that after each try that ends the same way and two minutes at most. A
// write that lands starts it over. Only while the app is on screen and online,
// and never after a refusal that only signing in again mends.

import Foundation

extension TrackerStore {
    /// Is this answer one that no other try changes: the session is over, or
    /// its grant lacks the app's own records (`asksToSignIn`)?
    static func asksToSignIn(_ error: any Error) -> Bool {
        let error = XRPCError(error)
        return switch error.code {
        case "FRONTEND_SESSION_INVALID", "OAUTH_SESSION_MISSING": true
        case "SCOPE_MISSING": error.base
        default: false
        }
    }

    /// A pass left something behind.
    ///
    /// - Parameter error: what it ended on; nil when nothing was said.
    func retryLater(_ error: (any Error)?) {
        stopRetrying()
        signInFirst = error.map(Self.asksToSignIn) ?? false
        guard !signInFirst, isOnline, isOnScreen, let did, outbox.pending(for: did) > 0 else { return }
        let refusal = error.map(XRPCError.init)
        let asked = refusal?.status == 429 ? min(.seconds(max(0, refusal?.retryAfter ?? 0)), StoreLimits.retryAskedMost) : .zero
        let wait = asked > .zero ? asked : retryWait
        // A little over, and never the same: phones turned away together don't
        // come back together.
        retryTimer = timers.after(wait * (1 + timers.spread / 4)) { [weak self] in
            guard let self else { return }
            retryTimer = nil
            guard isOnline, isOnScreen else { return }
            retryWait = min(retryWait * 2, StoreLimits.retryMost)
            Task { await self.flush() }
        }
    }

    func stopRetrying() {
        retryTimer?.cancel()
        retryTimer = nil
    }

    /// The host takes writes again: the next wait is the shortest.
    func writeLanded() {
        retryWait = StoreLimits.retryFirst
        signInFirst = false
        saidUnstored = false
    }

    /// Whether the app is in view. Out of view nothing is tried again; back in
    /// view what waits goes at once.
    public func setOnScreen(_ isOnScreen: Bool) {
        guard isOnScreen != self.isOnScreen else { return }
        self.isOnScreen = isOnScreen
        guard isOnScreen, isOnline, !signInFirst, let did, outbox.pending(for: did) > 0 else { return }
        Task { await flush() }
    }
}
