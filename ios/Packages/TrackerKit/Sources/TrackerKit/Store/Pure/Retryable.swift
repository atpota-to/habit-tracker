// Which failed writes stay queued (docs/ios/port/02-store.md §2.4, §5.2;
// 03-services.md §5.3; C-128; `src/state/trackerStore.js#retryable`,
// `#notImplemented`).
//
// Offline, no answer at all, a busy server and an answer about the session
// (sign in again and the queue drains) are worth trying again. Every other
// answer is about the record: the drain drops the op, since holding it would
// hold everything queued behind it forever.

import Foundation

/// Should the drain keep the op this error answered and stop there?
public func retryable(_ error: (any Error)?, online: Bool) -> Bool {
    guard online, let error else { return true }
    let status: Int?
    switch error {
    case let e as XRPCError:
        switch e.code {
        case "FRONTEND_SESSION_INVALID", "OAUTH_SESSION_MISSING", "VALIDATION_TRANSIENT_ERROR": return true
        // The session's grant is from before one of the app's own collections:
        // signing in again covers it.
        case "SCOPE_MISSING" where e.base: return true
        default: status = e.status
        }
    case let e as HTTPStatusError: status = e.status
    // No answer: the request threw (offline, the network, a cancelled task).
    default: status = nil
    }
    guard let status else { return true }
    return isTransientStatus(status)
}

/// The host doesn't serve the method. `retryable` keeps such an op (a 501 is
/// a 5xx); the drain drops one bound for a space, whose host may never serve
/// spaces again (§2.4).
public func notImplemented(_ error: (any Error)?) -> Bool {
    switch error {
    case let e as XRPCError: e.status == 501 || e.code == "MethodNotImplemented"
    case let e as HTTPStatusError: e.status == 501
    default: false
    }
}
