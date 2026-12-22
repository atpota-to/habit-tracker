// TrackerPage: why a record isn't here (docs/ios/port/05-utils-trackers.md
// §5.5, `missingState`, `remoteReadFailure`; scripts/check-trackers.mjs
// `states and loose ends`, check-preview-social.mjs).

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import TrackerKit

@Suite struct TrackerPageTests {
    @Test func missingState() {
        let at = Date(timeIntervalSince1970: 5)
        let rows: [(LoadStatus?, Date?, Date?, Bool, MissingState)] = [
            (.idle, nil, nil, true, .wait), (.loading, nil, nil, true, .wait), (.loading, nil, nil, false, .wait),
            (.error, nil, nil, true, .failed), (.error, nil, at, true, .failed), (.error, nil, nil, false, .offline),
            // A snapshot, its load still out.
            (.ready, nil, nil, true, .wait), (.ready, nil, nil, false, .offline),
            // Its load failed or was partial.
            (.ready, nil, at, true, .failed), (.ready, nil, at, false, .offline),
            (.ready, at, at, true, .gone), (.ready, at, at, false, .gone), (.ready, at, nil, true, .gone),
            (nil, nil, nil, true, .wait),
        ]
        for (status, loaded, settled, online, want) in rows {
            #expect(TrackerPage.missingState(LoadFacts(status: status, loadedAt: loaded, settledAt: settled), online: online) == want,
                    "\(status?.rawValue ?? "nil") \(loaded != nil) \(settled != nil) \(online)")
        }
    }

    /// An error only its words describe (a JS `Error` with a message).
    private struct Said: Error, CustomStringConvertible { let description: String }

    @Test func aReadThatThrew() {
        let http = { (status: Int?) in HTTPStatusError(status: status, message: "getRecord") }
        for status in [400, 404, 410, 302] { #expect(TrackerPage.remoteReadFailure(http(status)) == .missing, "\(status)") }
        for status in [408, 429, 500, 502, 503] { #expect(TrackerPage.remoteReadFailure(http(status)) == .failed, "\(status)") }
        #expect(TrackerPage.remoteReadFailure(XRPCError(status: 404, code: nil, message: "")) == .missing)
        #expect(TrackerPage.remoteReadFailure(XRPCError(status: 502, code: nil, message: "")) == .failed)
        #expect(TrackerPage.remoteReadFailure(XRPCError.notAuthenticated) == .missing)

        let said: [(String, RemoteReadFailure)] = [
            ("PLC directory lookup failed: HTTP 404", .missing), ("PLC directory lookup failed: HTTP 410", .missing),
            ("PLC directory lookup failed: HTTP 503", .failed), ("Failed to resolve handle old.example.com: HTTP 400", .missing),
            ("Unsupported DID method: did:key:z6Mk", .missing), ("No PDS endpoint found for did:plc:x (did:plc:x)", .missing),
            ("HTTP 4040", .missing), ("HTTP 404x", .missing), ("oops HTTP 200", .missing), ("", .missing),
            // Computed: `\b` after three digits, and the first place the whole of it fits.
            ("HTTP 5030", .missing), ("HTTP 503_", .missing), ("HTTP 503é", .failed), ("HTTP 50 HTTP 503", .failed),
            ("HTTP HTTP 502.", .failed), ("http 502", .missing), ("HTTP 000", .missing),
        ]
        for (words, want) in said {
            #expect(TrackerPage.remoteReadFailure(Said(description: words)) == want, "\(words)")
            #expect(TrackerPage.remoteReadFailure(HTTPStatusError(status: nil, message: words)) == want, "\(words)")
        }
        // A zero status falls through to the words, and a real one wins over them.
        #expect(TrackerPage.remoteReadFailure(HTTPStatusError(status: 0, message: "HTTP 502")) == .failed)
        #expect(TrackerPage.remoteReadFailure(HTTPStatusError(status: 404, message: "HTTP 502")) == .missing)

        // Nothing answered, or not in JSON.
        #expect(TrackerPage.remoteReadFailure(URLError(.notConnectedToInternet)) == .failed)
        #expect(TrackerPage.remoteReadFailure(URLError(.timedOut)) == .failed)
        #expect(TrackerPage.remoteReadFailure(CancellationError()) == .failed)
        #expect(throws: OrderedJSON.ParseError.self) { try TrackerJSON.decode(Data("<html>".utf8)) }
        do { _ = try TrackerJSON.decode(Data("<html>".utf8)) } catch { #expect(TrackerPage.remoteReadFailure(error) == .failed) }
        #expect(TrackerPage.remoteReadFailure(DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: ""))) == .failed)
    }
}
