// Which failed writes stay queued (docs/ios/port/02-store.md §2.4, §5.2;
// 03-services.md §5.3; C-128; `src/state/trackerStore.js#retryable`,
// `#notImplemented`).
//
// Offline, no answer at all, a busy server and an answer about the session
// (sign in again and the queue drains) are worth trying again, and so is one
// that isn't the host's word (`isUnclear`). Every other answer is about the
// record: the drain drops the op, since it would only be refused again.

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
    return isTransientStatus(status) || isUnclear(error)
}

/// An answer that isn't the host's word on a write: what a server in front of
/// it, or in front of the backend, says while it is away. A 404 is its word
/// only by a name a host gives one, or in words (`isRecordNotFound`);
/// `XRPCNotSupported` isn't one, since the backend's SDK calls a bare 404 that.
/// Any other refusal is its word by any name (`isNameless`): the backend gives
/// those that came without one its own (`backend/lib/unclear-answer.js`).
public func isUnclear(_ error: (any Error)?) -> Bool {
    guard let error else { return false }
    let answer = XRPCError(error), name = answer.code ?? ""
    if name == "HOST_UNCLEAR" { return true }
    if answer.status == 404 { return !hostSays404.contains(name) && !answer.isRecordNotFound }
    return name.isEmpty && isNameless(answer.status)
}

/// `src/utils/unclearAnswer.js`: a 4xx that says nothing when it comes without
/// a name, as from the page that asks for a sign-in of its own (401) or a
/// deployment that is switched off (402). One about the request itself is
/// taken at its word whoever answers, and 408 and 429 ask to wait.
private func isNameless(_ status: Int?) -> Bool {
    guard let status, 400 ..< 500 ~= status, !isTransientStatus(status) else { return false }
    return ![400, 413, 414, 415, 422, 431].contains(status)
}

private let hostSays404: Set<String> = [
    "RepoNotFound", "SpaceNotFound", "AccountNotFound", "RepoTakendown", "RepoSuspended", "RepoDeactivated",
    "AccountTakedown", "AccountDeactivated", "InvalidRequest", "InvalidSwap",
]

/// Is a read before a write worth waiting for? One without a clear answer
/// isn't: the write asks the same host, and waits on its own answer.
public func worthReading(_ error: (any Error)?, online: Bool) -> Bool {
    retryable(error, online: online) && !isUnclear(error)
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
