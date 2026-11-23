import Foundation
import Testing
import TrackerKit

/// The backend's error values, which unit 2w declared ahead of the client
/// that throws them (00 §3.5, 03 §2.3): `XRPCError`, `HTTPStatusError`,
/// `isRecordNotFound` and `isTransientStatus`. The cases are 03 §5.2's two
/// about the value alone (16 and 19) and §5.3's list of what the store must
/// tell apart, read here by status.
///
/// K3.1 adds the rest of 03 §5.2 with `BFFClient`; `RetryableTests` (K3.3)
/// classifies §5.3's list.
@Suite struct BFFClientTests {
    // MARK: XRPCError

    /// 03 §5.2 case 16: a PDS's answer for a record that is not there, as
    /// the proxy forwards it.
    @Test func aMissingRecordIsNamedByItsCodeItsStatusOrItsMessage() {
        let forwarded = XRPCError(status: 400, code: "RecordNotFound",
                                  message: "Could not locate record: at://did:plc:x/to.atpota.tracker.profile/self")
        #expect(forwarded.isRecordNotFound)
        // Each of the three says it alone.
        #expect(XRPCError(status: 400, code: "RecordNotFound", message: "x").isRecordNotFound)
        #expect(XRPCError(status: 404, code: nil, message: "x").isRecordNotFound)
        #expect(XRPCError(status: 400, code: "InvalidRequest", message: "Could not locate record: at://did:plc:x/a.b/c").isRecordNotFound)
        #expect(XRPCError(status: nil, code: nil, message: "upstream said: COULD NOT LOCATE RECORD").isRecordNotFound)
        // And nothing else does.
        #expect(!XRPCError(status: 400, code: "InvalidRequest", message: "Bad request").isRecordNotFound)
        #expect(!XRPCError(status: 400, code: "recordnotfound", message: "x").isRecordNotFound)        // `===`: the code as sent
        #expect(!XRPCError(status: 400, code: "RecordNotFound ", message: "x").isRecordNotFound)
        #expect(!XRPCError(status: 400, code: nil, message: "Could not locate  record").isRecordNotFound)
        #expect(!XRPCError(status: 400, code: nil, message: "could not locate recor").isRecordNotFound)
        #expect(!XRPCError(status: 400, code: nil, message: "").isRecordNotFound)
        #expect(!XRPCError(status: 500, code: nil, message: "Upstream failure").isRecordNotFound)
        #expect(!XRPCError(status: nil, code: nil, message: "The network connection was lost.").isRecordNotFound)
    }

    /// JS `/could not locate record/i`: the letters in either case, found
    /// by code unit, so a mark after the last letter does not hide it.
    @Test func theMessageIsMatchedAsTheJSRegexMatchesIt() {
        #expect(XRPCError(status: 400, code: nil, message: "CoUlD NoT LoCaTe ReCoRd").isRecordNotFound)
        #expect(XRPCError(status: 400, code: nil, message: "é could not locate record é").isRecordNotFound)
        #expect(XRPCError(status: 400, code: nil, message: "Could not locate record\u{301}").isRecordNotFound)
        #expect(!XRPCError(status: 400, code: nil, message: "could not locate re\u{301}cord").isRecordNotFound)
        #expect(!XRPCError(status: 400, code: nil, message: "could not locate re\u{441}ord").isRecordNotFound)    // a Cyrillic es
        #expect(!XRPCError(status: 400, code: nil, message: "could not locate\u{A0}record").isRecordNotFound)
    }

    /// 03 §5.2 case 19: a call with no token, thrown before anything is sent.
    @Test func notAuthenticatedHasNoStatusAndNoCode() {
        let error = XRPCError.notAuthenticated
        #expect(error == XRPCError(status: nil, code: nil, message: "Not authenticated"))
        #expect(error.status == nil && error.code == nil)
        #expect(!error.isRecordNotFound)
        #expect(error.description == "Not authenticated" && "\(error)" == "Not authenticated")
    }

    /// The status and the code are kept as they were sent: the store reads
    /// both to decide what happens to a queued write (03 §2.3, §5.3).
    @Test func anErrorKeepsItsStatusAndItsCode() {
        let expired = XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "Session expired")
        #expect(expired.status == 401 && expired.code == "FRONTEND_SESSION_INVALID" && expired.message == "Session expired")
        #expect(expired != XRPCError(status: 401, code: "OAUTH_SESSION_MISSING", message: "Session expired"))
        #expect(expired != XRPCError(status: 403, code: "FRONTEND_SESSION_INVALID", message: "Session expired"))
        #expect(Set([expired, expired, .notAuthenticated]).count == 2)
        // It is thrown and caught as itself.
        #expect(throws: expired) { throw expired }
        let caught: any Error = expired
        #expect((caught as? XRPCError)?.code == "FRONTEND_SESSION_INVALID")
    }

    // MARK: isTransientStatus

    /// `status >= 500 || status === 408 || status === 429`. The statuses
    /// are 03 §5.3's: the ones the store retries by status, and the ones it
    /// drops a write for.
    @Test func aStatusThatIsNoAnswer() {
        for status in [500, 502, 503, 504, 599, 600, 408, 429] { #expect(isTransientStatus(status), "\(status)") }
        for status in [400, 401, 403, 404, 407, 409, 410, 428, 430, 499, 200, 204, 303, 0, -1] { #expect(!isTransientStatus(status), "\(status)") }
        #expect((0..<700).filter(isTransientStatus) == [408, 429] + Array(500..<700))
    }

    // MARK: HTTPStatusError, isRecordNotFound(_:)

    @Test func aPublicHostsErrorKeepsItsStatusAndItsMessage() {
        // 03 §5.13: a public PDS read of a record that is not there.
        let missing = HTTPStatusError(status: 400, message: "getRecord 400 for did:plc:x/to.atpota.tracker.number/3k")
        #expect(missing.status == 400 && missing.message == "getRecord 400 for did:plc:x/to.atpota.tracker.number/3k")
        // The resolver's own errors carry the status only in their words (05 §2.5.8).
        let lookup = HTTPStatusError(status: nil, message: "PLC directory lookup failed: HTTP 404")
        #expect(lookup.status == nil && lookup != missing)
        #expect(Set([missing, missing, lookup]).count == 2)
        #expect(throws: missing) { throw missing }
    }

    private struct Other: Error {}

    @Test func whetherAnyErrorSaysARecordIsNotThere() {
        #expect(isRecordNotFound(XRPCError(status: 400, code: "RecordNotFound", message: "x")))
        #expect(isRecordNotFound(XRPCError(status: 404, code: nil, message: "x")))
        #expect(!isRecordNotFound(XRPCError(status: 500, code: nil, message: "x")))
        #expect(!isRecordNotFound(XRPCError.notAuthenticated))
        #expect(isRecordNotFound(HTTPStatusError(status: 404, message: "HTTP 404")))
        // Only its status speaks for a public host's error.
        #expect(!isRecordNotFound(HTTPStatusError(status: 400, message: "Could not locate record: at://did:plc:x/a.b/c")))
        #expect(!isRecordNotFound(HTTPStatusError(status: nil, message: "PLC directory lookup failed: HTTP 404")))
        #expect(!isRecordNotFound(Other()))
        #expect(!isRecordNotFound(CancellationError()))
    }
}
