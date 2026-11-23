// The errors a call to the backend or a public host fails with (00 §3.5,
// 03 §2.3, §3.3).
//
// For now this file holds only what Phase 2's utils read:
// `XRPCError` and `HTTPStatusError` with `isRecordNotFound` and
// `isTransientStatus`, which 05's `TrackerPage.remoteReadFailure` and
// `FirstRunProfile` tell a missing record from a failed read by (unit 2w).
// K3.1 adds the rest: `PostgRESTError`, `WebAuthError` and
// `ReadErrorHandler`.

/// A failed call through the backend: oauth-client-backend.js's `_failure`
/// error, with its `status` and `code`.
///
/// `status` is the HTTP status, nil when there was no response (offline, a
/// timeout) and for "Not authenticated". `code` is the backend's or the
/// PDS's error name as it was sent. The store decides what to do with a
/// queued write from these two, so neither is ever rewritten.
public struct XRPCError: Error, Sendable, Hashable, CustomStringConvertible {
    public var status: Int?
    public var code: String?
    public var message: String

    public init(status: Int?, code: String?, message: String) {
        self.status = status
        self.code = code
        self.message = message
    }

    /// A call made with no session token: thrown before anything is sent.
    public static let notAuthenticated = XRPCError(status: nil, code: nil, message: "Not authenticated")

    /// trackerService.js#isRecordNotFound: the record is not there. A PDS
    /// says so with a 400 named `RecordNotFound` and the message "Could not
    /// locate record: at://…"; a 404 means the same.
    public var isRecordNotFound: Bool {
        if let code, JSText.utf8Equal(code, "RecordNotFound") { return true }
        return status == 404 || saysNoSuchRecord(message)
    }

    public var description: String { message }
}

/// A failed read of a public host (the Bluesky AppView, a PDS, the PLC
/// directory): the JS `Error` with a `status`, or with only `HTTP <status>`
/// in its message.
public struct HTTPStatusError: Error, Sendable, Hashable {
    public var status: Int?
    public var message: String

    public init(status: Int?, message: String) {
        self.status = status
        self.message = message
    }
}

/// Whether an error says a record is not there: an `XRPCError` that
/// `isRecordNotFound`, or an `HTTPStatusError` of 404. Any other error is
/// a failed read, not an absence.
public func isRecordNotFound(_ error: any Error) -> Bool {
    if let error = error as? XRPCError { return error.isRecordNotFound }
    if let error = error as? HTTPStatusError { return error.status == 404 }
    return false
}

/// oauth-client-backend.js#isTransientStatus: a status that is no answer,
/// so the same request may succeed later. 500 and above, 408 and 429.
public func isTransientStatus(_ status: Int) -> Bool {
    status >= 500 || status == 408 || status == 429
}

/// JS `/could not locate record/i.test(message)`. No character outside
/// ASCII folds onto one of its letters (checked for every code unit), so
/// the search is over bytes with A to Z lowered.
private func saysNoSuchRecord(_ message: String) -> Bool {
    let needle = Array("could not locate record".utf8)
    let text = message.utf8.map { byte in byte >= 0x41 && byte <= 0x5A ? byte | 0x20 : byte }
    guard text.count >= needle.count else { return false }
    return (0...(text.count - needle.count)).contains { start in text[start..<(start + needle.count)].elementsEqual(needle) }
}
