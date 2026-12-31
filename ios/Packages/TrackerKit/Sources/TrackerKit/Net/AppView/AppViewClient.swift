// Net/AppView/AppViewClient.swift (owner 03; docs/ios/port/03-services.md
// §2.6, §3.6): `services/supabase.js` and what supabase-js does behind it
// (`postgrest-js@2.108.2`): the request's address and headers, the retries,
// and one answer that never throws. Services hold an `AppViewClient?`; nil
// is the dark AppView (`supabase === null`).

import Foundation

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

    /// nil when the build names no AppView, or one that isn't an http(s) address.
    public init?(config: AppConfig, transport: any HTTPTransport) {
        self.init(config: config, transport: transport, sleep: { try await Task.sleep(for: $0) })
    }

    /// For tests: the wait between tries passed in.
    init?(config: AppConfig, transport: any HTTPTransport, sleep: @escaping @Sendable (Duration) async throws -> Void) {
        guard config.appViewConfigured, let url = config.supabaseURL, let key = config.supabaseAnonKey,
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        let address = url.absoluteString
        base = (address.hasSuffix("/") ? address : address + "/") + "rest/v1/"
        headers = ["apikey": key, "Authorization": "Bearer \(key)", "Accept-Profile": config.supabaseSchema]
        self.transport = transport
        self.sleep = sleep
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

        var attempt = 0
        while true {
            if attempt > 0 { request.headers["X-Retry-Count"] = String(attempt) }
            var delay = Duration.seconds(min(1 << attempt, 30))
            do {
                let response = try await transport.send(request)
                guard attempt < Self.maxRetries, response.status == 503 || response.status == 520 else {
                    return Self.read(response, for: q)
                }
                if let after = response.header("Retry-After") {
                    let seconds = max(0, Self.leadingInt(after) ?? 0)
                    guard seconds <= Self.longestWait else { return Self.read(response, for: q) }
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
            let response = try await transport.send(HTTPRequest(method: .POST, url: url, headers: headers, body: body))
            guard response.ok else { return Self.refused(response) }
            guard !response.body.isEmpty else { return PostgRESTResponse(status: response.status) }
            guard let json = try? response.json() else {
                return PostgRESTResponse(error: PostgRESTError(code: "", message: response.text), status: response.status)
            }
            return PostgRESTResponse(data: json.isNull ? nil : json.foreign, status: response.status)
        } catch {
            return Self.failed(Task.isCancelled ? CancellationError() : error)
        }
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
