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
            (error(400), false), (error(401), false), (error(403), false), (error(404), false), (error(409), false),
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

    /// §2.4: what makes the drain drop a space's write that `retryable` keeps.
    @Test func hostsWithoutTheMethod() {
        #expect(notImplemented(error(501)))
        #expect(notImplemented(error(400, "MethodNotImplemented")))
        #expect(notImplemented(HTTPStatusError(status: 501, message: "x")))
        #expect(!notImplemented(error(500)) && !notImplemented(error(nil)) && !notImplemented(nil))
        #expect(!notImplemented(URLError(.timedOut)))
    }
}
