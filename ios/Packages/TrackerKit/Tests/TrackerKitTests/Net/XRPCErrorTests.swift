// 00-conventions.md §3.5's errors: `isRecordNotFound`, `isTransientStatus`.

import Foundation
import Testing
@testable import TrackerKit

struct XRPCErrorTests {
    @Test func recordNotFound() {
        func missing(_ status: Int?, _ code: String?, _ message: String) -> Bool {
            XRPCError(status: status, code: code, message: message).isRecordNotFound
        }
        #expect(missing(400, "RecordNotFound", "x"))
        #expect(missing(404, "RecordNotFound", "x"))
        #expect(missing(404, "NotFound", "Record not found"))
        #expect(missing(404, nil, "record not found"))
        // What a server in front of the host says.
        #expect(!missing(404, nil, "x"))
        #expect(!missing(404, "XRPCNotSupported", "XRPCNotSupported"))
        #expect(!missing(404, nil, "404 page not found"))
        #expect(missing(400, "InvalidRequest", "Could not locate record: at://did:plc:a/c/r"))
        #expect(missing(nil, nil, "error: COULD NOT LOCATE RECORD"))
        #expect(!missing(400, "InvalidRequest", "Could not find record"))
        #expect(!missing(400, "recordnotfound", ""))
        #expect(!missing(500, nil, "x"))
        #expect(!missing(400, nil, "could not locate\u{00A0}record"))
        #expect(!missing(400, nil, ""))
    }

    @Test func recordNotFoundOverAnyError() {
        #expect(isRecordNotFound(XRPCError(status: 404, code: "RecordNotFound", message: "")))
        #expect(!isRecordNotFound(XRPCError(status: 404, code: nil, message: "")))
        #expect(!isRecordNotFound(HTTPStatusError(status: 404, message: "PLC directory lookup failed: HTTP 404")))
        #expect(!isRecordNotFound(HTTPStatusError(status: 400, message: "Could not locate record")))
        #expect(!isRecordNotFound(HTTPStatusError(status: nil, message: "")))
        #expect(!isRecordNotFound(CancellationError()))
    }

    @Test(arguments: [(200, false), (400, false), (404, false), (407, false), (408, true), (409, false), (428, false),
                      (429, true), (430, false), (499, false), (500, true), (503, true), (599, true), (0, false)])
    func transientStatuses(_ status: Int, _ transient: Bool) {
        #expect(isTransientStatus(status) == transient)
    }

    @Test func equalityCoversTheScopeTags() {
        let plain = XRPCError(status: 403, code: "SCOPE_MISSING", message: "m")
        var ours = plain
        ours.base = true
        #expect(plain != ours)
        #expect(plain.actions.isEmpty && plain.collection == nil && !plain.base && plain.retryAfter == nil)
        #expect(String(describing: XRPCError.notAuthenticated) == "Not authenticated")
        #expect(XRPCError.notAuthenticated.status == nil && XRPCError.notAuthenticated.code == nil)
    }
}
