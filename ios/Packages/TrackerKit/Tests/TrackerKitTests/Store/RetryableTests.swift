import Foundation
import Testing
import TrackerKit

/// `retryable(_:online:)` (02 §2.4): which failed writes stay queued. 02
/// §5.2's table, 03 §5.3's (the store contract it absorbs), then every row of
/// `js-store-outbox-store.json`'s `retryable`, which ran trackerStore.js's
/// own function.
@Suite struct RetryableTests {
    private static func error(_ status: Int?, _ code: String? = nil) -> XRPCError {
        XRPCError(status: status, code: code, message: "x")
    }

    // MARK: 02 §5.2

    @Test func theSpecsTable() {
        #expect(retryable(nil, online: true))
        #expect(retryable(Self.error(nil), online: true))
        for status in [500, 503, 429, 408] { #expect(retryable(Self.error(status), online: true), "\(status)") }
        for status in [400, 401, 403, 404, 409] { #expect(!retryable(Self.error(status), online: true), "\(status)") }
        #expect(retryable(Self.error(401, "FRONTEND_SESSION_INVALID"), online: true))
        #expect(retryable(Self.error(401, "OAUTH_SESSION_MISSING"), online: true))
        #expect(retryable(Self.error(400, "VALIDATION_TRANSIENT_ERROR"), online: true))
        for status in [nil, 400, 401, 403, 404, 409, 500] { #expect(retryable(Self.error(status), online: false)) }
        #expect(retryable(nil, online: false))
    }

    // MARK: 03 §5.3

    @Test func theStoreContract() {
        #expect(retryable(Self.error(nil), online: true))
        for (status, code) in [(401, "FRONTEND_SESSION_INVALID"), (401, "OAUTH_SESSION_MISSING"), (503, "VALIDATION_TRANSIENT_ERROR")] {
            #expect(retryable(Self.error(status, code), online: true), "\(status) \(code)")
        }
        for status in [500, 429, 408] { #expect(retryable(Self.error(status), online: true), "\(status)") }
        for (status, code) in [(400, "InvalidRequest"), (401, "SESSION_EXPIRED"), (403, nil), (404, nil)] as [(Int, String?)] {
            #expect(!retryable(Self.error(status, code), online: true), "\(status) \(code ?? "")")
        }
        #expect(retryable(XRPCError.notAuthenticated, online: true))
    }

    /// The JS reads `e.status` of whatever was thrown: a public host's
    /// status counts, and an error with none (a fetch that threw) stays.
    @Test func otherErrors() {
        #expect(retryable(HTTPStatusError(status: 503, message: "x"), online: true))
        #expect(!retryable(HTTPStatusError(status: 404, message: "x"), online: true))
        #expect(retryable(HTTPStatusError(status: nil, message: "x"), online: true))
        #expect(retryable(CancellationError(), online: true))
        struct Thrown: Error {}
        #expect(retryable(Thrown(), online: true))
        // A code is the backend's, read as it was sent.
        #expect(!retryable(Self.error(401, "frontend_session_invalid"), online: true))
        #expect(!retryable(Self.error(401, "FRONTEND_SESSION_INVALID "), online: true))
    }

    // MARK: trackerStore.js

    @Test func everyRowAnswersAsTheJSAnswers() throws {
        let fixture: JSStoreOutboxFixture.Store = try JSStoreOutboxFixture.load("js-store-outbox-store")
        var rows = Mismatches()
        for row in fixture.retryable {
            let error = row.error.map { Self.error($0["status"]?.intValue, $0["code"]?.stringValue) }
            rows.check(retryable(error, online: row.online), row.retry, "online \(row.online), \(row.error.map { "\($0)" } ?? "no error")")
        }
        rows.report("retryable")
        #expect(fixture.retryable.count > 600)
        #expect(fixture.retryable.contains { $0.retry } && fixture.retryable.contains { !$0.retry })
    }
}
