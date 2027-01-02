// Net/AppView/AppViewClient.swift (owner 03; docs/ios/port/03-services.md
// §2.6, §3.6): `services/supabase.js` and what supabase-js does behind it
// (`postgrest-js@2.108.2`): the request's address and headers, the retries,
// and one answer that never throws. Services hold an `AppViewClient?`; nil
// is the dark AppView (`supabase === null`).

import Foundation
import Synchronization

/// supabase-js's `{ data, error, count, status }`.
public struct PostgRESTResponse: Sendable, Hashable {
    /// An array, an object (`maybeSingle`), or nil.
    public var data: JSONValue?
    public var error: PostgRESTError?
    /// Only when the query asked for a count and the answer carried one.
    public var count: Int?
    /// 0: no response came.
    public var status: Int

    public init(data: JSONValue? = nil, error: PostgRESTError? = nil, count: Int? = nil, status: Int) {
        self.data = data
        self.error = error
        self.count = count
        self.status = status
    }

    /// `data` as rows: the objects of an array, `[]` for anything else. Check
    /// `error` first: an error's rows are `[]` too.
    public var rows: [JSONObject] {
        data?.arrayValue?.compactMap(\.objectValue) ?? []
    }
}

public struct AppViewClient: Sendable {
    /// `DEFAULT_MAX_RETRIES`.
    static let maxRetries = 3
    /// The longest `Retry-After` waited out, in seconds. Past it the refusal is
    /// the answer, so a screen can offer Try again; the web waits however long
    /// it says.
    static let longestWait = 60

    private let base: String
    private let headers: [String: String]
    private let transport: any HTTPTransport
    private let sleep: @Sendable (Duration) async throws -> Void
    /// The views this AppView was found not to have, and when: every copy of
    /// one client shares them.
    private let views: Views

    /// `MISSING_FOR_MS`, `NO_PROBE_FOR_MS`: how long a view or a function
    /// found missing isn't asked for again. Then it is: an app left open
    /// starts reading it soon after the migration goes in. That matters for
    /// sql/038, whose views are where "kept off feeds" is enforced.
    public static let missingFor: TimeInterval = 5 * 60

    /// `services/views.js`'s memory, and the probe's (`moderationService.js`).
    private final class Views: Sendable {
        /// A view or a function → when it was found missing.
        private let missing = Mutex<[String: Date]>([:])
        let now: @Sendable () -> Date

        init(now: @escaping @Sendable () -> Date) { self.now = now }

        /// Found missing less than five minutes ago.
        func isMissing(_ name: String) -> Bool {
            let now = now()
            return missing.withLock { $0[name].map { now.timeIntervalSince($0) < AppViewClient.missingFor } ?? false }
        }

        func note(missing name: String) {
            let now = now()
            missing.withLock { $0[name] = now }
        }

        func note(found name: String) { missing.withLock { $0[name] = nil } }
        func forget() { missing.withLock { $0.removeAll() } }
    }

    /// PostgREST's and Postgres's "no such relation".
    static let noSuchRelation = ["PGRST205", "42P01"]
    /// PostgREST's and Postgres's "no such function".
    static let noSuchFunction = ["PGRST202", "42883"]
    /// Postgres's "permission denied": an answer, not a missing name.
    static let permissionDenied = "42501"

    /// nil when the build names no AppView, or one that isn't an http(s) address.
    public init?(config: AppConfig, transport: any HTTPTransport) {
        self.init(config: config, transport: transport, sleep: { try await Task.sleep(for: $0) })
    }

    /// For tests: the wait between tries passed in.
    init?(config: AppConfig, transport: any HTTPTransport, sleep: @escaping @Sendable (Duration) async throws -> Void,
          now: @escaping @Sendable () -> Date = { Date() }) {
        guard config.appViewConfigured, let url = config.supabaseURL, let key = config.supabaseAnonKey,
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        let address = url.absoluteString
        base = (address.hasSuffix("/") ? address : address + "/") + "rest/v1/"
        headers = ["apikey": key, "Authorization": "Bearer \(key)", "Accept-Profile": config.supabaseSchema]
        self.transport = transport
        self.sleep = sleep
        views = Views(now: now)
    }

    /// Runs the read. A request that fails, a 503 or a 520 is tried up to 3
    /// more times (1 s, 2 s, 4 s apart, or `Retry-After`'s seconds up to
    /// `longestWait`); a cancelled task stops at once. Never throws: a failure is `error`, with
    /// `status` 0 when nothing answered.
    @concurrent public func execute(_ q: PostgRESTQuery) async -> PostgRESTResponse {
        let query = q.queryString
        guard let url = URL(string: base + URIComponent.encode(q.table) + (query.isEmpty ? "" : "?" + query)) else {
            return Self.failed(URLError(.badURL))
        }
        var request = HTTPRequest(method: q.method, url: url, headers: headers)
        if let count = q.count { request.headers["Prefer"] = "count=" + count.rawValue }
        return await tried(request) { Self.read($0, for: q) }
    }

    /// One read by address, tried again as `execute` says.
    private func tried(_ request: HTTPRequest, read: (HTTPResponse) -> PostgRESTResponse) async -> PostgRESTResponse {
        var request = request
        var attempt = 0
        while true {
            if attempt > 0 { request.headers["X-Retry-Count"] = String(attempt) }
            var delay = Duration.seconds(min(1 << attempt, 30))
            do {
                let response = try await transport.send(request)
                guard attempt < Self.maxRetries, response.status == 503 || response.status == 520 else {
                    return read(response)
                }
                if let after = response.header("Retry-After") {
                    let seconds = max(0, Self.leadingInt(after) ?? 0)
                    guard seconds <= Self.longestWait else { return read(response) }
                    delay = .seconds(seconds)
                }
            } catch {
                guard attempt < Self.maxRetries, !(error is CancellationError), !Task.isCancelled else {
                    return Self.failed(Task.isCancelled ? CancellationError() : error)
                }
            }
            do { try await sleep(delay) } catch { return Self.failed(error) }
            attempt += 1
        }
    }

    /// `services/views.js#onView`: `q`, asked of `view` first: a view a later
    /// migration adds. On an index that doesn't have it yet, `q`'s own table,
    /// the name the view stood in for: so the app can run against an index a
    /// migration behind and read what it read before. A view found missing
    /// isn't asked for again for five minutes (`missingFor`), and then is.
    ///
    /// A refusal is an answer: only a name that isn't there sends the read
    /// to the older one. And where the OLDER name refuses the app's key
    /// inside those five minutes (sql/038 closes the challenge board, which
    /// is read through its view from then on), the migration went in since
    /// the view was found missing: the view is asked for at once, so a board
    /// open while the migration is applied never says it didn't load.
    @concurrent public func execute(_ q: PostgRESTQuery, onView view: String) async -> PostgRESTResponse {
        func lacksIt(_ answer: PostgRESTResponse) -> Bool { answer.error.map { Self.noSuchRelation.contains($0.code) } ?? false }
        guard views.isMissing(view) else {
            let answer = await execute(q.on(view))
            guard lacksIt(answer) else {
                views.note(found: view)
                return answer
            }
            views.note(missing: view)
            return await execute(q)
        }
        let older = await execute(q)
        guard older.error?.code == Self.permissionDenied else { return older }
        let answer = await execute(q.on(view))
        if lacksIt(answer) { return older }
        views.note(found: view)
        return answer
    }

    /// Whether a function was found missing in the last five minutes
    /// (`probeMissingAt`), the note that it is (an index from before the
    /// migration that adds it), and the note that it answered.
    func lacks(function name: String) -> Bool { views.isMissing("rpc/" + name) }
    func note(missingFunction name: String) { views.note(missing: "rpc/" + name) }
    func note(foundFunction name: String) { views.note(found: "rpc/" + name) }

    /// For the tests: ask for every view and function again (`forgetViews`).
    func forgetViews() { views.forget() }

    /// `supabase.rpc(name, args)`: a question put by POST, for what doesn't fit
    /// an address. Asked once, as supabase-js asks it: only a read by address
    /// is tried again. `data` is whatever the function gives back, nil for null.
    @concurrent public func rpc(_ name: String, _ arguments: JSONObject) async -> PostgRESTResponse {
        guard let url = URL(string: base + "rpc/" + URIComponent.encode(name)), let body = try? TrackerJSON.encode(.object(arguments)) else {
            return Self.failed(URLError(.badURL))
        }
        var headers = headers
        headers["Content-Profile"] = headers.removeValue(forKey: "Accept-Profile")
        headers["Content-Type"] = "application/json"
        do {
            return Self.readFunction(try await transport.send(HTTPRequest(method: .POST, url: url, headers: headers, body: body)))
        } catch {
            return Self.failed(Task.isCancelled ? CancellationError() : error)
        }
    }

    /// `supabase.rpc(name, args, { get: true })`: a function that only reads,
    /// asked as a read: its arguments in the address, in the order given, a
    /// list as PostgREST's array literal (`{a,b}`, nothing quoted, as the web
    /// sends it). Tried again as any read by address is.
    @concurrent public func rpc(_ name: String, get arguments: [(name: String, list: [String])]) async -> PostgRESTResponse {
        let query = FormURLEncoding.query(items: arguments.map { ($0.name, .string("{" + $0.list.joined(separator: ",") + "}")) })
        guard let url = URL(string: base + "rpc/" + URIComponent.encode(name) + (query.isEmpty ? "" : "?" + query)) else {
            return Self.failed(URLError(.badURL))
        }
        return await tried(HTTPRequest(method: .GET, url: url, headers: headers), read: Self.readFunction)
    }

    /// A function's answer: whatever it gives back, nil for null or nothing.
    private static func readFunction(_ response: HTTPResponse) -> PostgRESTResponse {
        guard response.ok else { return refused(response) }
        guard !response.body.isEmpty else { return PostgRESTResponse(status: response.status) }
        guard let json = try? response.json() else {
            return PostgRESTResponse(error: PostgRESTError(code: "", message: response.text), status: response.status)
        }
        return PostgRESTResponse(data: json.isNull ? nil : json.foreign, status: response.status)
    }

    // MARK: Reading an answer

    /// postgrest-js's `processResponse`.
    static func read(_ response: HTTPResponse, for q: PostgRESTQuery) -> PostgRESTResponse {
        guard response.ok else { return refused(response) }
        var out = PostgRESTResponse(status: response.status)
        if q.method != .HEAD && !response.body.isEmpty {
            // A 2xx doesn't promise JSON (a captive portal's page): it is an error, not an empty answer.
            // So is JSON that is no list of rows: PostgREST always answers a read with one.
            guard let json = try? response.json(), q.single || json.isNull || json.arrayValue != nil else {
                out.error = PostgRESTError(code: "", message: response.text)
                return out
            }
            out.data = json.isNull ? nil : json.foreign
        }
        if q.count != nil, let parts = response.header("Content-Range")?.split(separator: "/", omittingEmptySubsequences: false),
           parts.count > 1 {
            out.count = leadingInt(String(parts[1]))
        }
        if q.single, let rows = out.data?.arrayValue {
            guard rows.count <= 1 else {
                return PostgRESTResponse(
                    error: PostgRESTError(
                        code: "PGRST116", message: "JSON object requested, multiple (or no) rows returned",
                        details: "Results contain \(rows.count) rows, application/vnd.pgrst.object+json requires 1 row"),
                    status: 406)
            }
            out.data = rows.first.flatMap { $0.isNull ? nil : $0 }
        }
        return out
    }

    /// A status outside 2xx. Two 404s are answers (postgrest-js issue 295): an
    /// array for a body is no rows, no body at all nothing to say.
    private static func refused(_ response: HTTPResponse) -> PostgRESTResponse {
        guard let json = try? response.json() else {
            if response.status == 404 && response.body.isEmpty { return PostgRESTResponse(status: 204) }
            return PostgRESTResponse(error: PostgRESTError(code: "", message: response.text), status: response.status)
        }
        if response.status == 404 && json.arrayValue != nil { return PostgRESTResponse(data: .array([]), status: 200) }
        // A refusal whose JSON is falsy (`null`) reads as no error to the
        // web's `if (error)`, with no data either; here it is an error, so a
        // refused read is never taken for an empty one.
        let body = json.objectValue
        func text(_ key: String) -> String? { body?[key]?.stringValue }
        return PostgRESTResponse(
            error: PostgRESTError(code: text("code") ?? "", message: text("message") ?? "", details: text("details"), hint: text("hint")),
            status: response.status)
    }

    /// No response. The message is `<name>: <message>`, the error's own words
    /// alone: a `URLError` printed whole names the address it asked.
    private static func failed(_ error: any Error) -> PostgRESTResponse {
        if error is CancellationError {
            return PostgRESTResponse(
                error: PostgRESTError(code: "", message: "AbortError: The request was cancelled",
                                      hint: "Request was aborted (timeout or manual cancellation)"),
                status: 0)
        }
        // On Darwin a boxed `URLError` says its type is `NSError`, so it is asked for by cast.
        let name = error is URLError ? "URLError" : "\(type(of: error))"
        return PostgRESTResponse(
            error: PostgRESTError(code: "", message: "\(name): \(error.localizedDescription)", hint: ""), status: 0)
    }

    /// JS `parseInt(s)` for a header's decimal number: leading whitespace, a
    /// sign, then digits up to the first other character; nil for NaN and
    /// past `Int`.
    static func leadingInt(_ s: String) -> Int? {
        var rest = JSText.trim(s).utf8[...]
        var sign = ""
        if let first = rest.first, first == UInt8(ascii: "-") || first == UInt8(ascii: "+") {
            sign = first == UInt8(ascii: "-") ? "-" : ""
            rest.removeFirst()
        }
        let digits = rest.prefix { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) }
        return Int(sign + String(decoding: digits, as: UTF8.self))
    }
}
