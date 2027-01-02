// Net/HTTPTransport.swift (owner 03; docs/ios/port/00-conventions.md §3.6,
// 03-services.md §3.3): the one way TrackerKit reaches the network. Every
// client (the BFF, the AppView, the public hosts) takes an `HTTPTransport`;
// the app passes `URLSessionTransport`, tests a scripted `MockTransport`.
//
// `URLSessionTransport` sends what the web's `fetch` sends to another origin:
// no cookies and no stored credentials (a session is a bearer token), the
// `Authorization` header dropped when a redirect leaves the origin, http and
// https only. Nothing is cached, on disk or in memory, and nothing is logged:
// a request can carry a session token.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Synchronization

// MARK: Query values

/// One XRPC or PostgREST query parameter as the JS hands it to `URLSearchParams`
/// (`String(v)`): a string, an integer, a boolean (`"true"`/`"false"`) or an
/// array (comma-joined, one value: the BFF proxy splits it, 03 §2.4.5).
public enum QueryValue: Sendable, Hashable {
    case string(String)
    case int(Int)
    case bool(Bool)
    case list([String])

    /// JS `String(v)` of the value.
    public var text: String {
        switch self {
        case let .string(s): return s
        case let .int(n): return String(n)
        case let .bool(b): return b ? "true" : "false"
        case let .list(items): return items.joined(separator: ",")
        }
    }
}

/// Ordered query parameters; a nil value drops the pair (JS `v != null`), while
/// `0`, `false` and `""` are kept.
public typealias QueryItems = [(String, QueryValue?)]

// MARK: Requests and responses

public enum HTTPMethod: String, Sendable {
    case GET, POST, HEAD
}

public struct HTTPRequest: Sendable {
    public var method: HTTPMethod
    public var url: URL
    public var headers: [String: String]
    public var body: Data?
    /// Seconds from sending to the whole answer, as a JS `AbortController` on
    /// a timer counts them; past it `send` throws `URLError(.timedOut)`. nil
    /// is the platform's own (60 s without a byte).
    public var timeout: TimeInterval?
    /// Seconds without a byte after which it is given up too; nil is `timeout`,
    /// else the platform's own.
    public var idle: TimeInterval?
    /// False answers a redirect itself (its status and `Location`) instead of
    /// what it points at.
    public var followRedirects: Bool

    public init(method: HTTPMethod, url: URL, headers: [String: String] = [:], body: Data? = nil,
                timeout: TimeInterval? = nil, idle: TimeInterval? = nil, followRedirects: Bool = true) {
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
        self.timeout = timeout
        self.idle = idle
        self.followRedirects = followRedirects
    }
}

/// Printed, dumped or logged, a request names its method and where it goes,
/// and the names of its headers: `Authorization` holds a session's token.
extension HTTPRequest: CustomStringConvertible, CustomReflectable {
    public var description: String {
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        parts?.query = nil
        parts?.fragment = nil
        return "\(method.rawValue) \(parts?.string ?? "")"
    }

    public var customMirror: Mirror {
        Mirror(self, children: ["request": description, "headers": headers.keys.sorted(), "body": body?.count ?? 0])
    }
}

public struct HTTPResponse: Sendable {
    public var status: Int
    /// Keys lowercased (`init` lowercases them).
    public var headers: [String: String]
    public var body: Data

    public init(status: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.status = status
        self.headers = Dictionary(headers.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { $0 + ", " + $1 })
        self.body = body
    }

    /// A header by name, in any case.
    public func header(_ name: String) -> String? {
        headers[name.lowercased()]
    }

    /// JS `response.ok`.
    public var ok: Bool { (200...299).contains(status) }

    /// JS `response.text()`: the body as UTF-8, a leading byte-order mark
    /// dropped and a bad sequence read as U+FFFD.
    public var text: String {
        let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
        return String(decoding: body.starts(with: bom) ? body.dropFirst(3) : body, as: UTF8.self)
    }

    /// JS `response.json()`. A body that isn't one JSON value throws
    /// `DecodingError.dataCorrupted` (the JS `SyntaxError`), so a caller can
    /// tell a page that isn't JSON from an answer of no (05 §2.5.8).
    public func json() throws -> JSONValue {
        do {
            return try TrackerJSON.decode(body)
        } catch {
            throw DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "The answer isn't JSON", underlyingError: error))
        }
    }
}

public protocol HTTPTransport: Sendable {
    /// Throws only when there is no HTTP response (offline, DNS, TLS, a
    /// timeout: a `URLError`; the task cancelled: `CancellationError`). Any
    /// status is an answer.
    func send(_ request: HTTPRequest) async throws -> HTTPResponse
}

// MARK: The live transport

/// `HTTPTransport` over `URLSession`.
///
/// `@unchecked Sendable`: its `URLSession` is thread-safe and never replaced
/// (00 §6.1).
public final class URLSessionTransport: HTTPTransport, @unchecked Sendable {
    /// The most of one answer that is read, unpacked. Anyone's DID document
    /// names a host, and one that goes on sending would fill the memory the
    /// app has: past this `send` throws `URLError(.dataLengthExceedsMaximum)`.
    /// A listing's hundred records, each as long as a note may be, are a tenth
    /// of it.
    static let maxBody = 32 << 20

    private let session: URLSession
    private let maxBody: Int

    public convenience init() {
        self.init(configuration: Self.configuration())
    }

    /// For tests: a configuration with its own `protocolClasses`.
    init(configuration: URLSessionConfiguration, maxBody: Int = maxBody) {
        session = URLSession(configuration: configuration)
        self.maxBody = maxBody
    }

    deinit {
        session.finishTasksAndInvalidate()
    }

    /// No cookies, no stored credentials, nothing cached: a session's answers
    /// never reach the disk, and Try again always asks again.
    static func configuration() -> URLSessionConfiguration {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        c.httpCookieAcceptPolicy = .never
        c.urlCredentialStorage = nil
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return c
    }

    @concurrent public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        // A PDS's address comes from someone's DID document: `file:` and
        // `data:` would otherwise be read by URLSession.
        guard let scheme = request.url.scheme?.lowercased(), scheme == "https" || scheme == "http" else {
            throw URLError(.unsupportedURL)
        }
        do {
            guard let timeout = request.timeout else { return try await perform(request) }
            return try await withThrowingTaskGroup(of: HTTPResponse.self) { group in
                group.addTask { try await self.perform(request) }
                group.addTask {
                    try await Task.sleep(for: .seconds(max(0, timeout)))
                    throw URLError(.timedOut)
                }
                defer { group.cancelAll() }
                guard let first = try await group.next() else { throw CancellationError() }
                return first
            }
        } catch let error as URLError where error.code == .cancelled && Task.isCancelled {
            throw CancellationError()
        }
    }

    private func perform(_ request: HTTPRequest) async throws -> HTTPResponse {
        let (data, response) = try await session.answer(to: Self.urlRequest(request), follow: request.followRedirects, atMost: maxBody)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        var headers: [String: String] = [:]
        for (name, value) in http.allHeaderFields {
            if let name = name as? String { headers[name] = value as? String ?? String(describing: value) }
        }
        return HTTPResponse(status: http.statusCode, headers: headers, body: data)
    }

    static func urlRequest(_ request: HTTPRequest) -> URLRequest {
        var r = URLRequest(url: request.url)
        r.httpMethod = request.method.rawValue
        r.httpBody = request.body
        r.httpShouldHandleCookies = false
        if let timeout = request.idle ?? request.timeout { r.timeoutInterval = max(0.001, timeout) }
        for (name, value) in request.headers { r.setValue(value, forHTTPHeaderField: name) }
        return r
    }

    /// The request a redirect leads to: the session's own, with the
    /// `Authorization` of the request that was redirected when it stays on
    /// that origin and without one when it leaves it (the fetch standard's
    /// HTTP-redirect rule), so a token never follows a link off its host.
    /// `URLSession` drops the header from every redirect, so an address that
    /// moved within the backend would read as a session that ended.
    static func redirected(_ next: URLRequest, from last: URLRequest?) -> URLRequest {
        var token: String?
        if let from = last?.url, let to = next.url, sameOrigin(from, to) { token = last?.value(forHTTPHeaderField: "Authorization") }
        var r = next
        r.setValue(token, forHTTPHeaderField: "Authorization")
        return r
    }

    static func sameOrigin(_ a: URL, _ b: URL) -> Bool {
        func port(_ u: URL) -> Int { u.port ?? (u.scheme?.lowercased() == "http" ? 80 : 443) }
        return a.scheme?.lowercased() == b.scheme?.lowercased()
            && a.host()?.lowercased() == b.host()?.lowercased() && port(a) == port(b)
    }
}

extension URLSession {
    /// An answer of at most `limit` bytes, unpacked. One that goes on past them
    /// is let go of there, with `URLError(.dataLengthExceedsMaximum)`:
    /// `data(for:)` holds whatever a server cares to send.
    public func answer(to request: URLRequest, follow: Bool = true, atMost limit: Int) async throws -> (Data, URLResponse) {
        let delegate = TaskDelegate(follow: follow, maxBody: limit)
        #if canImport(FoundationNetworking)
        // There a task's own delegate hears of its redirects and nothing else.
        let (data, response) = try await data(for: request, delegate: delegate)
        guard data.count <= limit else { throw URLError(.dataLengthExceedsMaximum) }
        return (data, response)
        #else
        let task = dataTask(with: request)
        task.delegate = delegate
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { waiting in
                delegate.answer(waiting)
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
        #endif
    }
}

/// One task's redirects, and its answer as it comes. A delegate of its own
/// per task, so requests that follow and requests that don't share the
/// session.
private final class TaskDelegate: NSObject, URLSessionDataDelegate {
    private enum State {
        case reading(Data, CheckedContinuation<(Data, URLResponse), any Error>?)
        /// Over before anyone waited (cancelled first), or answered.
        case ended(Result<(Data, URLResponse), any Error>)
    }
    private let state = Mutex(State.reading(Data(), nil))
    private let follow: Bool
    private let maxBody: Int

    init(follow: Bool, maxBody: Int) {
        self.follow = follow
        self.maxBody = maxBody
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(follow ? URLSessionTransport.redirected(request, from: task.currentRequest) : nil)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let isTooLong = state.withLock { state in
            guard case .reading(var body, let waiting) = state else { return false }
            // Not two of it while it grows.
            state = .reading(Data(), waiting)
            body.append(data)
            let isTooLong = body.count > maxBody
            state = .reading(body, waiting)
            return isTooLong
        }
        guard isTooLong else { return }
        end { _ in .failure(URLError(.dataLengthExceedsMaximum)) }
        dataTask.cancel()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        end { body in
            if let error { return .failure(error) }
            return task.response.map { .success((body, $0)) } ?? .failure(URLError(.badServerResponse))
        }
    }

    /// Answers `waiting` when it is over, now if it already is.
    func answer(_ waiting: CheckedContinuation<(Data, URLResponse), any Error>) {
        let ended: Result<(Data, URLResponse), any Error>? = state.withLock { state in
            if case .ended(let result) = state { return result }
            state = .reading(Data(), waiting)
            return nil
        }
        if let ended { waiting.resume(with: ended) }
    }

    private func end(_ result: (Data) -> Result<(Data, URLResponse), any Error>) {
        let answered: (CheckedContinuation<(Data, URLResponse), any Error>, Result<(Data, URLResponse), any Error>)? = state.withLock { state in
            guard case .reading(let body, let waiting) = state else { return nil }
            let result = result(body)
            state = .ended(result)
            return waiting.map { ($0, result) }
        }
        if let answered { answered.0.resume(with: answered.1) }
    }
}
