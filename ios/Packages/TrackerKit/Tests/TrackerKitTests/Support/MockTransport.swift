// A scripted `HTTPTransport` (docs/ios/port/00-conventions.md §4.6; 03 §4): it
// answers each request with the next scripted answer, or through a handler,
// and keeps every request it was sent. A helper, not a suite.
//
//     let net = MockTransport(.json(["did": "did:plc:a"]), .status(404))
//     let net = MockTransport { request in … }        // may await: a request held open
//
// A request past the script records an issue and fails as offline, so a call
// nobody expected fails its test.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class MockTransport: HTTPTransport {
    enum Answer: Sendable {
        case response(HTTPResponse)
        case failure(any Error)

        static func json(_ value: JSONValue, status: Int = 200, headers: [String: String] = [:]) -> Answer {
            .response(HTTPResponse(status: status, headers: headers, body: Data(OrderedJSON(value).stringify().utf8)))
        }

        static func text(_ body: String, status: Int = 200, headers: [String: String] = [:]) -> Answer {
            .response(HTTPResponse(status: status, headers: headers, body: Data(body.utf8)))
        }

        /// A status with no body.
        static func status(_ status: Int, headers: [String: String] = [:]) -> Answer {
            .response(HTTPResponse(status: status, headers: headers))
        }

        /// No response: the JS `TypeError: Failed to fetch`.
        static var offline: Answer { .failure(URLError(.notConnectedToInternet)) }

        func get() throws -> HTTPResponse {
            switch self {
            case .response(let response): return response
            case .failure(let error): throw error
            }
        }
    }

    private struct State {
        var script: [Answer]
        var log: [HTTPRequest] = []
    }

    private let state: Mutex<State>
    private let handler: (@Sendable (HTTPRequest) async throws -> HTTPResponse)?

    init(_ script: Answer...) {
        state = Mutex(State(script: script))
        handler = nil
    }

    init(handler: @escaping @Sendable (HTTPRequest) async throws -> HTTPResponse) {
        state = Mutex(State(script: []))
        self.handler = handler
    }

    /// Adds answers after those still waiting.
    func enqueue(_ answers: Answer...) {
        state.withLock { $0.script += answers }
    }

    /// Every request sent, in order.
    var requests: [HTTPRequest] { state.withLock { $0.log } }

    /// Their addresses.
    var urls: [String] { requests.map(\.url.absoluteString) }

    /// How many scripted answers nobody has asked for yet.
    var unused: Int { state.withLock { $0.script.count } }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        if let handler {
            state.withLock { $0.log.append(request) }
            return try await handler(request)
        }
        let answer = state.withLock { s -> Answer? in
            s.log.append(request)
            return s.script.isEmpty ? nil : s.script.removeFirst()
        }
        guard let answer else {
            Issue.record("no scripted answer for \(request.method.rawValue) \(request.url)")
            throw URLError(.notConnectedToInternet)
        }
        return try answer.get()
    }
}
