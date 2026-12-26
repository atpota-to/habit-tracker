// Which failed writes stay queued (docs/ios/port/02-store.md §2.4, vectors
// §5.2; 03-services.md §5.3).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct RetryableTests {
    private func error(_ status: Int?, _ code: String? = nil, base: Bool = false) -> XRPCError {
        XRPCError(status: status, code: code, message: "x", base: base)
    }

    @Test func online() {
        #expect(retryable(nil, online: true))
        #expect(retryable(URLError(.notConnectedToInternet), online: true))
        #expect(retryable(CancellationError(), online: true))
        let rows: [(XRPCError, Bool)] = [
            (error(nil), true), (error(500), true), (error(503), true), (error(429), true), (error(408), true),
            (error(400), false), (error(413), false), (error(414), false), (error(415), false), (error(422), false), (error(431), false),
            // What stands in front of a host says while it is away.
            (error(401), true), (error(402), true), (error(403), true), (error(404), true), (error(405), true), (error(409), true),
            (error(410), true), (error(421), true),
            (error(404, "XRPCNotSupported"), true), (error(404, "Not Found"), true), (error(400, "HOST_UNCLEAR"), true),
            (error(404, "RepoNotFound"), false), (error(404, "RecordNotFound"), false), (error(404, "InvalidRequest"), false),
            (error(404, "InvalidSwap"), false), (error(404, "AccountTakedown"), false),
            (error(403, "Forbidden"), false), (error(405, "Method Not Allowed"), false), (error(410, "Gone"), false),
            (error(401, "AuthenticationRequired"), false), (error(409, "Conflict"), false),
            (error(401, "FRONTEND_SESSION_INVALID"), true), (error(401, "OAUTH_SESSION_MISSING"), true),
            (error(400, "VALIDATION_TRANSIENT_ERROR"), true), (error(503, "VALIDATION_TRANSIENT_ERROR"), true),
            (error(501), true),
            (error(403, "SCOPE_MISSING", base: true), true), (error(403, "SCOPE_MISSING"), false),
            (error(403, "SCOPE_PENDING"), false), (error(403, "SCOPE_PENDING", base: true), false),
            (error(400, "InvalidRequest"), false), (error(401, "SESSION_EXPIRED"), false),
            // C-128: the account went before the request did.
            (error(nil, "ACCOUNT_CHANGED"), true), (.notAuthenticated, true),
        ]
        for (error, kept) in rows {
            #expect(retryable(error, online: true) == kept, "\(error.status ?? 0) \(error.code ?? "")")
        }
        #expect(retryable(HTTPStatusError(status: 502, message: "x"), online: true))
        #expect(!retryable(HTTPStatusError(status: 413, message: "x"), online: true))
        #expect(retryable(HTTPStatusError(status: nil, message: "x"), online: true))
    }

    @Test func offline() {
        for error in [error(400), error(403, "SCOPE_MISSING"), error(403, "SCOPE_MISSING", base: true), error(404)] {
            #expect(retryable(error, online: false), "nothing is refused for good offline")
        }
        #expect(retryable(nil, online: false))
    }

    /// A write waits on its own answer: a read before it that got none doesn't
    /// hold it back.
    @Test func aReadBeforeAWrite() {
        for unclear in [error(404), error(403), error(401), error(402), error(404, "XRPCNotSupported"), error(410, "HOST_UNCLEAR")] {
            #expect(isUnclear(unclear) && !worthReading(unclear, online: true))
        }
        #expect(worthReading(error(503), online: true) && worthReading(URLError(.timedOut), online: true))
        #expect(!worthReading(error(404, "RecordNotFound"), online: true) && !isUnclear(error(404, "RecordNotFound")))
        #expect(!isUnclear(nil) && !isUnclear(error(nil)) && !isUnclear(URLError(.timedOut)))
    }

    /// §2.4: what makes the drain drop a space's write that `retryable` keeps.
    @Test func hostsWithoutTheMethod() {
        #expect(notImplemented(error(501)))
        #expect(notImplemented(error(400, "MethodNotImplemented")))
        #expect(notImplemented(HTTPStatusError(status: 501, message: "x")))
        #expect(!notImplemented(error(500)) && !notImplemented(error(nil)) && !notImplemented(nil))
        #expect(!notImplemented(URLError(.timedOut)))
    }
}
