// trackerStore.js#retryable (02 §2.4, 03 §2.3 "What the store depends on").

/// Whether a failed outbox write should stay queued (true) or be dropped as
/// refused for good (false).
///
/// It stays queued while the device is offline, when there is no error, on
/// the two session codes the backend tags a lapsed session with
/// (`FRONTEND_SESSION_INVALID`, `OAUTH_SESSION_MISSING`: the drain resumes
/// once the same account signs in again), on `VALIDATION_TRANSIENT_ERROR`,
/// when there was no HTTP response (`status` nil), and on 5xx, 408 and 429.
/// Any other status is about the record (400, a 401 without a session code,
/// 403, 404, 409, 413, …), and retrying it would hold every op queued behind
/// it forever.
///
/// The JS reads `e.code` and `e.status` of whatever was thrown. Here an
/// `XRPCError` gives both, an `HTTPStatusError` (a public host's failure)
/// its status, and any other error has neither, as a JS error with no
/// `status` (a `fetch` that threw): it stays queued.
public func retryable(_ error: (any Error)?, online: Bool) -> Bool {
    if !online { return true }
    guard let error else { return true }
    let status: Int?
    switch error {
    case let error as XRPCError:
        if let code = error.code,
           ["FRONTEND_SESSION_INVALID", "OAUTH_SESSION_MISSING", "VALIDATION_TRANSIENT_ERROR"].contains(where: { JSText.utf8Equal(code, $0) }) {
            return true
        }
        status = error.status
    case let error as HTTPStatusError:
        status = error.status
    default:
        status = nil
    }
    guard let status else { return true }
    return status >= 500 || status == 429 || status == 408
}
