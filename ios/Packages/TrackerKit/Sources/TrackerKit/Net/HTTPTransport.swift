// One HTTP request and its answer, the transport every client sends
// through, and the ordered query parameters of an XRPC or BFF call
// (00 §3.6, 03 §2.1, §3.3).
//
// K1.1 wrote `QueryValue` and `QueryItems`, which
// `FormURLEncoding.query(items:)` needs. Unit 3a added the rest:
// `HTTPMethod`, `HTTPRequest`, `HTTPResponse`, `HTTPTransport` and
// `URLSessionTransport`. Every client (the backend's, the AppView's, the
// public hosts') takes `any HTTPTransport`, so the tests hand them a
// scripted one and nothing in them reaches the network.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// One query parameter's value. JS `String(v)` of each: a number in decimal,
/// `true` / `false`, an array as its items joined by commas.
public enum QueryValue: Sendable, Hashable {
    case string(String), int(Int), bool(Bool), list([String])
}

/// Query parameters in the order they are sent. A nil value drops the pair,
/// as the JS drops `null` and `undefined` (`v != null`); `""`, `0` and
/// `false` are kept.
public typealias QueryItems = [(String, QueryValue?)]

/// The methods the app sends. HEAD is the AppView's count of rows.
public enum HTTPMethod: String, Sendable {
    case GET, POST, HEAD
}

/// One request: what `fetch(url, init)` is handed.
public struct HTTPRequest: Sendable, Hashable {
    public var method: HTTPMethod
    public var url: URL
    /// Sent under the names as they are written here.
    public var headers: [String: String]
    public var body: Data?
    /// How long the whole request may take, in seconds, before it fails as
    /// a request with no answer. Only the session check sets one (8 s, the
    /// web's `SESSION_CHECK_TIMEOUT_MS`). nil leaves it to the transport.
    public var timeout: TimeInterval?
    /// false hands back a redirect's own answer (its status and
    /// `Location`), where true follows it. Nothing sets it to false since
    /// the Stripe link-out went (00 C-93).
    public var followRedirects: Bool

    public init(method: HTTPMethod, url: URL, headers: [String: String] = [:], body: Data? = nil,
                timeout: TimeInterval? = nil, followRedirects: Bool = true) {
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
        self.timeout = timeout
        self.followRedirects = followRedirects
    }
}

/// One answer: a status, the headers and the body's bytes.
public struct HTTPResponse: Sendable, Hashable {
    public var status: Int
    /// The names are lowercased, however they were handed over: a server
    /// writes `Content-Range` as it likes, and Foundation hands the names
    /// back in its own casing on Linux. Two names that differ only in case
    /// become one, their values joined with ", " in the names' order.
    public var headers: [String: String] {
        didSet { headers = HTTPResponse.lowercasingNames(headers) }
    }
    public var body: Data

    public init(status: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.status = status
        self.headers = HTTPResponse.lowercasingNames(headers)
        self.body = body
    }

    /// The header's value, whatever the casing of `name`: `Headers#get`.
    public func header(_ name: String) -> String? {
        headers[HTTPResponse.lowercased(name)]
    }

    /// `res.ok`: a status from 200 to 299.
    public var ok: Bool {
        (200...299).contains(status)
    }

    private static func lowercasingNames(_ headers: [String: String]) -> [String: String] {
        var out: [String: String] = [:]
        out.reserveCapacity(headers.count)
        // Sorted, so that names which become one are joined in a fixed order.
        for name in headers.keys.sorted(by: { $0.utf8.lexicographicallyPrecedes($1.utf8) }) {
            guard let value = headers[name] else { continue }
            let key = lowercased(name)
            if let held = out[key] {
                out[key] = held + ", " + value
            } else {
                out[key] = value
            }
        }
        return out
    }

    /// A to Z lowered and nothing else, as the Fetch `Headers` class lowers
    /// a name: a header's name is ASCII, and this must not depend on the
    /// platform's Unicode tables.
    private static func lowercased(_ name: String) -> String {
        String(decoding: name.utf8.map { byte in byte >= 0x41 && byte <= 0x5A ? byte | 0x20 : byte }, as: UTF8.self)
    }
}

/// What sends a request. The app's is `URLSessionTransport`; a test's is a
/// script of answers.
public protocol HTTPTransport: Sendable {
    /// The answer, whatever its status: a 401 or a 500 is returned, not
    /// thrown.
    ///
    /// - Throws: only when there is no HTTP answer at all (offline, DNS,
    ///   TLS, a timeout, a cancelled task). The clients turn that into an
    ///   error with no status, which every caller reads as "try again
    ///   later" (03 §2.1 rule 6).
    func send(_ request: HTTPRequest) async throws -> HTTPResponse
}

/// `HTTPTransport` over `URLSession`.
///
/// By default it keeps no cookies and no cache: every call carries its own
/// bearer token, and an answer about the session must never come from a
/// cache.
public final class URLSessionTransport: HTTPTransport, @unchecked Sendable {
    private let following: URLSession
    /// The same configuration with a delegate that refuses every redirect,
    /// for a request whose `followRedirects` is false.
    private let stopping: URLSession

    /// Nothing kept between requests.
    public static var defaultConfiguration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        return configuration
    }

    public init(configuration: URLSessionConfiguration = URLSessionTransport.defaultConfiguration) {
        following = URLSession(configuration: configuration)
        stopping = URLSession(configuration: configuration, delegate: RedirectRefuser(), delegateQueue: nil)
    }

    deinit {
        // A session keeps its delegate until it is invalidated.
        following.finishTasksAndInvalidate()
        stopping.finishTasksAndInvalidate()
    }

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = request.method.rawValue
        for (name, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }
        urlRequest.httpBody = request.body
        let session = request.followRedirects ? following : stopping
        guard let timeout = request.timeout else {
            return try await URLSessionTransport.load(urlRequest, on: session)
        }
        // `timeoutInterval` only counts the time a request sits idle. The
        // web's limit is on the whole request (an AbortController on a
        // timer), so the request is also raced against a clock.
        urlRequest.timeoutInterval = timeout
        let timed = urlRequest
        return try await withThrowingTaskGroup(of: HTTPResponse.self) { group in
            group.addTask {
                try await URLSessionTransport.load(timed, on: session)
            }
            group.addTask {
                try await Task.sleep(for: .seconds(timeout))
                throw URLError(.timedOut)
            }
            // Whichever ends first decides, and the other is cancelled: the
            // answer, the request's own failure, or the clock's.
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw URLError(.unknown) }
            return first
        }
    }

    private static func load(_ request: URLRequest, on session: URLSession) async throws -> HTTPResponse {
        let (body, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        var headers: [String: String] = [:]
        for (name, value) in http.allHeaderFields {
            guard let name = name.base as? String else { continue }
            headers[name] = value as? String ?? "\(value)"
        }
        return HTTPResponse(status: http.statusCode, headers: headers, body: body)
    }
}

/// Refuses every redirect, so the task ends with the redirect's own answer.
private final class RedirectRefuser: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
