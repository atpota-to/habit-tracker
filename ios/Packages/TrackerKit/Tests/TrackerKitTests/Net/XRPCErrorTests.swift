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

    /// A 404 that doesn't say is settled by the host's own list, asked for
    /// then and never otherwise. As `check-services.mjs`' "a 404 that doesn’t
    /// say …" has it.
    @Test func aRecordThatIsMissing() async {
        func missing(_ status: Int?, code: String? = nil, says message: String = "Not found", list: ListRecordsOutput?) async -> [Bool] {
            var asked = false
            let said = await isRecordMissing(XRPCError(status: status, code: code, message: message), rkey: "self") {
                asked = true
                guard let list else { throw XRPCError(status: 404, code: nil, message: "404 page not found") }
                return list
            }
            return [said, asked]
        }
        func row(_ rkey: String) -> ListedRecord { ListedRecord(uri: "at://did:plc:a/a.b.c/\(rkey)", value: [:]) }
        let none = ListRecordsOutput(), others = ListRecordsOutput(records: [row("other"), row("myself")])
        #expect(await missing(404, list: none) == [true, true])
        #expect(await missing(404, code: "NotFound", list: others) == [true, true])
        #expect(await missing(404, list: ListRecordsOutput(records: [row("other"), row("self")])) == [false, true])
        // There is more of it.
        #expect(await missing(404, list: ListRecordsOutput(records: [row("other")], cursor: "other")) == [false, true])
        #expect(await missing(404, list: nil) == [false, true])
        #expect(await missing(404, code: "RecordNotFound", list: others) == [true, false])
        #expect(await missing(400, code: "InvalidRequest", says: "Could not locate record: at://x", list: nil) == [true, false])
        for status in [nil, 400, 401, 403, 410, 500, 502] as [Int?] { #expect(await missing(status, list: none) == [false, false]) }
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
