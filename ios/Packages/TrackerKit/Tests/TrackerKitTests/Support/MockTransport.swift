import Foundation
import Synchronization
import Testing
import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// The network's stand-ins (03 §3.1, §5; 00 §4.6). No test reaches a real
// host: a client under test is handed a `MockTransport`, which answers
// from a script and keeps what it was asked. `URLSessionTransport` itself
// is run against `StubURLProtocol`, which answers inside the process.
// Helpers, not suites.

/// An `HTTPTransport` that answers from a script and keeps every request.
///
/// A request takes the next queued answer. With none queued the handler
/// answers, if there is one. A request that neither answers is a mistake in
/// the test: it records an issue and throws `Unscripted`. (It has to record
/// one itself: a client reads a thrown request as "offline" and carries on.)
///
/// ```swift
/// let transport = MockTransport()
/// transport.enqueue(.json(200, ["success": true, "data": ["uri": "at://did:plc:x/a.b/c"]]))
/// transport.enqueue(throwing: URLError(.notConnectedToInternet))
/// // ... the client under test makes its two requests ...
/// #expect(transport.requests.map(\.url.path) == ["/oauth/proxy", "/oauth/session"])
/// #expect(transport.unused == 0)
/// ```
final class MockTransport: HTTPTransport {
    /// Answers a request the queue has nothing for. Throw for "no answer".
    typealias Handler = @Sendable (HTTPRequest) async throws -> HTTPResponse

    /// A request nothing was scripted for.
    struct Unscripted: Error, CustomStringConvertible {
        var request: HTTPRequest
        var description: String { "MockTransport has no answer for \(request.method.rawValue) \(request.url.absoluteString)" }
    }

    private struct Scripted {
        var result: Result<HTTPResponse, any Error>
        var gate: MockGate?
    }

    private struct State {
        var requests: [HTTPRequest] = []
        var queue: [Scripted] = []
        var handler: Handler?
    }

    private let state: Mutex<State>

    init(handler: Handler? = nil) {
        state = Mutex(State(handler: handler))
    }

    // MARK: The script

    /// The next request without an answer gets this one. With a gate, the
    /// request waits there until the gate is opened (it is in `requests`
    /// from the moment it arrives).
    func enqueue(_ response: HTTPResponse, after gate: MockGate? = nil) {
        state.withLock { $0.queue.append(Scripted(result: .success(response), gate: gate)) }
    }

    /// The next request without an answer fails with `error`, as a request
    /// that got no response does (offline, a timeout).
    func enqueue(throwing error: any Error, after gate: MockGate? = nil) {
        state.withLock { $0.queue.append(Scripted(result: .failure(error), gate: gate)) }
    }

    /// Replaces the handler. nil takes it away.
    func setHandler(_ handler: Handler?) {
        state.withLock { $0.handler = handler }
    }

    /// How many queued answers no request has taken yet.
    var unused: Int {
        state.withLock { $0.queue.count }
    }

    // MARK: The log

    /// Every request, in the order they arrived.
    var requests: [HTTPRequest] {
        state.withLock { $0.requests }
    }

    /// Forgets the requests so far. The script is kept.
    func clearRequests() {
        state.withLock { $0.requests = [] }
    }

    /// Waits until `count` requests have arrived, for a test that has to
    /// act while one is still held at a gate. Records an issue and returns
    /// false if they have not arrived within `seconds`. The default is
    /// long on purpose: in a whole run on a shared machine a task can wait
    /// two minutes and more for a free core (unit 3e saw a 124-second
    /// stall). A passing wait returns as soon as the requests are in.
    @discardableResult
    func waitForRequests(_ count: Int, within seconds: Double = 600, sourceLocation: SourceLocation = #_sourceLocation) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(seconds))
        while requests.count < count {
            if clock.now >= deadline {
                Issue.record("\(requests.count) of \(count) requests arrived within \(seconds) s", sourceLocation: sourceLocation)
                return false
            }
            try? await Task.sleep(for: .milliseconds(1))
        }
        return true
    }

    // MARK: HTTPTransport

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let (scripted, handler) = state.withLock { held -> (Scripted?, Handler?) in
            held.requests.append(request)
            return (held.queue.isEmpty ? nil : held.queue.removeFirst(), held.handler)
        }
        if let scripted {
            await scripted.gate?.wait()
            return try scripted.result.get()
        }
        if let handler {
            return try await handler(request)
        }
        let unscripted = Unscripted(request: request)
        Issue.record("\(unscripted)")
        throw unscripted
    }
}

/// Holds a `MockTransport` answer back until a test opens it.
final class MockGate: Sendable {
    private struct State {
        var isOpen = false
        var waiting: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())

    /// Returns once the gate is open; at once if it already is.
    func wait() async {
        await withCheckedContinuation { continuation in
            let isOpen = state.withLock { held -> Bool in
                if !held.isOpen { held.waiting.append(continuation) }
                return held.isOpen
            }
            if isOpen { continuation.resume() }
        }
    }

    /// Lets through everything waiting, and everything that comes later.
    func open() {
        let waiting = state.withLock { held -> [CheckedContinuation<Void, Never>] in
            held.isOpen = true
            defer { held.waiting = [] }
            return held.waiting
        }
        for continuation in waiting { continuation.resume() }
    }
}

extension HTTPResponse {
    /// A JSON answer, as the backend and the public hosts send one.
    static func json(_ status: Int, _ body: JSONValue, headers: [String: String] = [:]) -> HTTPResponse {
        var all = ["Content-Type": "application/json"]
        all.merge(headers) { _, given in given }
        // `TrackerJSON.encode` does not throw (it is declared `throws`).
        return HTTPResponse(status: status, headers: all, body: (try? TrackerJSON.encode(body)) ?? Data())
    }

    /// An answer whose body is text and not JSON: a gateway's HTML page.
    static func text(_ status: Int, _ body: String, headers: [String: String] = [:]) -> HTTPResponse {
        HTTPResponse(status: status, headers: headers, body: Data(body.utf8))
    }

    /// An answer with no body.
    static func empty(_ status: Int, headers: [String: String] = [:]) -> HTTPResponse {
        HTTPResponse(status: status, headers: headers)
    }
}

extension HTTPRequest {
    /// The body as text; nil with no body.
    var bodyText: String? {
        body.map { String(decoding: $0, as: UTF8.self) }
    }

    /// The body read as JSON; nil with no body, or one that is not JSON.
    var bodyJSON: JSONValue? {
        body.flatMap { try? TrackerJSON.decode($0) }
    }
}

/// What `URLSessionTransport` is run against: a `URLProtocol` that answers
/// every request of a session made with `StubURLProtocol.configuration()`,
/// inside the process. The answer is chosen by the request's path:
///
/// - `/hang` never answers;
/// - `/offline` fails with `URLError(.notConnectedToInternet)`;
/// - `/status/<n>` answers with status `n`;
/// - anything else answers 200.
///
/// Every answer's body is JSON saying what arrived (`method`, `url`,
/// `headers` with their names lowercased, `body` as text), and carries the
/// headers `Content-Type`, `X-Mixed-Case` and `content-range`.
final class StubURLProtocol: URLProtocol {
    /// A configuration whose requests all come here and never leave.
    static func configuration() -> URLSessionConfiguration {
        let configuration = URLSessionTransport.defaultConfiguration
        configuration.protocolClasses = [StubURLProtocol.self]
        return configuration
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let parts = url.path.split(separator: "/").map(String.init)
        if parts == ["hang"] { return }
        if parts == ["offline"] {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let status = parts.first == "status" ? Int(parts.last ?? "") ?? 200 : 200
        var sent: JSONObject = [:]
        for (name, value) in request.allHTTPHeaderFields ?? [:] { sent[name.lowercased()] = .string(value) }
        let seen: JSONValue = [
            "method": .string(request.httpMethod ?? ""),
            "url": .string(url.absoluteString),
            "headers": .object(sent),
            "body": .string(String(decoding: StubURLProtocol.body(of: request), as: UTF8.self)),
        ]
        let headers = ["Content-Type": "application/json", "X-Mixed-Case": "Yes", "content-range": "0-0/42"]
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: (try? TrackerJSON.encode(seen)) ?? Data())
        client?.urlProtocolDidFinishLoading(self)
    }

    /// A request's body, which a `URLProtocol` is handed as bytes on Linux
    /// and as a stream on Apple platforms.
    private static func body(of request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }
}
