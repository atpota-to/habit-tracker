// The Supabase AppView client (03 §1.6, §2.6, §3.6): src/services/supabase.js
// and what its `createClient(url, anonKey, { db: { schema: 'trackerapp' } })`
// does with a read, ported from @supabase/supabase-js and postgrest-js
// 2.108.2 (PostgrestBuilder.ts: the request, `executeWithRetry`,
// `processResponse`).
//
// A read never throws: every failure is an answer whose `error` is set,
// and each service maps that to its own empty or failed reading. No
// client (nil) is the dark AppView: the web's `supabase === null`.
//
// Where it differs from the web, each on purpose:
// - An address supabase-js would refuse (not http or https) makes no
//   client, where `createClient` throws as the web app loads.
// - supabase-js's `X-Client-Info` header is not sent (03 §2.6: optional).
// - A request with no answer is worded in fixed English, "TypeError: fetch
//   failed" (what Node's `fetch` throws with, as the BFF client words it),
//   never the platform's own words. `details` keeps the error itself, for
//   a log, where the JS keeps a stack.
// - A cancelled task is the web's aborted request: never retried, and
//   nothing more is sent. (The web's reads pass no AbortSignal; a Swift
//   task is cancelled when its screen goes.)
// - A wait past `setTimeout`'s limit (2^31 - 1 ms, from a Retry-After of
//   25 days or more) is not waited: the web's timer runs at once there.
// - A body nested deeper than `TrackerJSON.maxDepth` (00 §3.1), which
//   `JSON.parse` reads, is read without what is past the limit: a list's
//   rows one at a time, each row that would take the list past it left
//   out (`rowsWithinDepth`), so one deeply nested record cannot empty a
//   page every viewer reads. `maybeSingle` counts the rows left out (more
//   than one is still PGRST116). Anything else past the limit (one row
//   for `maybeSingle`, an object) reads as a body that is not JSON.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// What one read answered, as supabase-js hands it back
/// (`{ data, error, count, status }`).
public struct PostgRESTResponse: Sendable, Hashable {
    /// The rows (an array), one row (an object, from `maybeSingle`), or nil:
    /// no row, a HEAD, an error, or a body that was empty or JSON's `null`.
    public var data: JSONValue?
    /// Set when the read failed: the reply's own error, or one this client
    /// words (a request with no answer, more than one row for
    /// `maybeSingle`).
    public var error: PostgRESTError?
    /// The `Content-Range` total, when the query asked for a count and the
    /// reply said one. nil otherwise, also with no error.
    public var count: Int?
    /// The HTTP status, as postgrest-js reports it: 0 when there was no
    /// answer, 406 for `maybeSingle` with more than one row, 200 for a 404
    /// whose body is a JSON list, 204 for a 404 with an empty body.
    public var status: Int

    public init(data: JSONValue? = nil, error: PostgRESTError? = nil, count: Int? = nil, status: Int) {
        self.data = data
        self.error = error
        self.count = count
        self.status = status
    }

    /// `data` as a list of rows: the objects in it when it is an array, and
    /// [] for anything else. A row that is not an object (PostgREST never
    /// sends one) is left out.
    public var rows: [JSONObject] {
        data?.arrayValue?.compactMap(\.objectValue) ?? []
    }
}

/// Sends `PostgRESTQuery`s to the AppView's PostgREST.
public struct AppViewClient: Sendable {
    /// `${SUPABASE_URL}/rest/v1`, as supabase-js resolves it: the address
    /// with one "/" at its end, and `rest/v1` read against it.
    let restURL: String
    let anonKey: String
    let schema: String
    private let transport: any HTTPTransport
    private let sleep: @Sendable (Duration) async -> Void

    /// nil when the AppView is not configured (`supabase === null`): no
    /// address or no key (`AppConfig.appViewConfigured`), or an address
    /// that is not http or https.
    public init?(config: AppConfig, transport: any HTTPTransport) {
        self.init(config: config, transport: transport, sleep: AppViewClient.taskSleep)
    }

    /// `sleep` is how a retry waits: the tests' records each wait and
    /// returns at once, so no test waits for real.
    init?(config: AppConfig, transport: any HTTPTransport, sleep: @escaping @Sendable (Duration) async -> Void) {
        guard config.appViewConfigured, let supabaseURL = config.supabaseURL, let anonKey = config.supabaseAnonKey,
              let restURL = AppViewClient.restURL(supabaseURL)
        else { return nil }
        self.restURL = restURL
        self.anonKey = anonKey
        self.schema = config.supabaseSchema
        self.transport = transport
        self.sleep = sleep
    }

    /// The read's answer. A GET or a HEAD that got no answer, or a 503 or
    /// a 520, is sent again up to three times, after 1, 2 and 4 s (or what
    /// a `Retry-After` says, for a status), with `X-Retry-Count: <n>`
    /// (`executeWithRetry`).
    public func execute(_ q: PostgRESTQuery) async -> PostgRESTResponse {
        guard let url = url(for: q) else {
            // `new URL(...)` throws in `from()`, a TypeError the service's
            // own catch turns into its failed reading.
            return PostgRESTResponse(error: PostgRESTError(code: "", message: "TypeError: Invalid URL", details: "", hint: ""), status: 0)
        }
        var attempt = 0
        while true {
            // A cancelled task is an aborted request: `fetch` rejects
            // before anything is sent.
            if Task.isCancelled { return AppViewClient.aborted(url) }
            let response: HTTPResponse
            do {
                response = try await transport.send(request(for: q, url: url, attempt: attempt))
            } catch {
                if Task.isCancelled || AppViewClient.isAbort(error) { return AppViewClient.aborted(url) }
                if AppViewClient.retriesWithoutAnswer(q.method), attempt < AppViewClient.maxRetries {
                    let delay = AppViewClient.retryDelay(attempt)
                    attempt += 1
                    await sleep(.milliseconds(delay))
                    continue
                }
                return AppViewClient.noAnswer(error)
            }
            if AppViewClient.shouldRetry(q.method, status: response.status, attempt: attempt) {
                let delay = AppViewClient.statusRetryDelay(response.header("Retry-After"), attempt: attempt)
                attempt += 1
                await sleep(.milliseconds(AppViewClient.timerDelay(delay)))
                continue
            }
            return await AppViewClient.process(response, for: q)
        }
    }

    // MARK: The request

    /// `${restURL}/${table}`, then "?" and the query string when it is not
    /// empty. nil when that is no URL.
    func url(for q: PostgRESTQuery) -> URL? {
        let query = q.queryString
        return URL(string: restURL + "/" + q.table + (query.isEmpty ? "" : "?" + query))
    }

    /// One attempt: the anon key as both `apikey` and the bearer
    /// (supabase-js's `fetchWithAuth`, whatever the key's format), the
    /// schema as `Accept-Profile` (a GET or a HEAD), `Prefer: count=…` when
    /// the query counts, and `X-Retry-Count` from the second attempt on.
    func request(for q: PostgRESTQuery, url: URL, attempt: Int) -> HTTPRequest {
        var headers = [
            "apikey": anonKey,
            "Authorization": "Bearer " + anonKey,
            "Accept-Profile": schema,
        ]
        if let count = q.count { headers["Prefer"] = "count=" + count.rawValue }
        if attempt > 0 { headers["X-Retry-Count"] = String(attempt) }
        return HTTPRequest(method: q.method, url: url, headers: headers)
    }

    /// supabase-js's `validateSupabaseUrl` and `new URL('rest/v1', baseUrl)`:
    /// the address trimmed, refused unless it starts `http://` or `https://`
    /// (any case), given one "/" at its end if it has none, then `rest/v1`
    /// resolved against it (so a path is kept and a query is not).
    static func restURL(_ supabaseURL: URL) -> String? {
        let trimmed = JSText.trim(supabaseURL.absoluteString)
        let lowered = JSText.lowercased(trimmed)
        guard lowered.hasPrefix("http://") || lowered.hasPrefix("https://") else { return nil }
        let base = trimmed.utf8.last == UInt8(ascii: "/") ? trimmed : trimmed + "/"
        guard let baseURL = URL(string: base), let host = baseURL.host(percentEncoded: true), !host.isEmpty,
              let rest = URL(string: "rest/v1", relativeTo: baseURL)?.absoluteURL
        else { return nil }
        return rest.absoluteString
    }

    // MARK: Retries

    /// postgrest-js's `DEFAULT_MAX_RETRIES`.
    static let maxRetries = 3

    /// `RETRYABLE_STATUS_CODES`: a Cloudflare 520 and PostgREST's 503 while
    /// its schema cache loads.
    static let retryableStatuses: Set<Int> = [520, 503]

    /// `RETRYABLE_METHODS` (GET, HEAD and OPTIONS): a request with no
    /// answer is sent again only for these.
    static func retriesWithoutAnswer(_ method: HTTPMethod) -> Bool {
        method == .GET || method == .HEAD
    }

    /// `shouldRetry`: a GET or a HEAD answered 503 or 520, while fewer than
    /// three retries have been made. Never a POST.
    static func shouldRetry(_ method: HTTPMethod, status: Int, attempt: Int) -> Bool {
        attempt < maxRetries && retriesWithoutAnswer(method) && retryableStatuses.contains(status)
    }

    /// `getRetryDelay(attempt)`: `min(1000 * 2^attempt, 30000)` ms, so 1, 2
    /// and 4 s.
    static func retryDelay(_ attempt: Int) -> Int {
        attempt >= 5 ? 30_000 : min(1000 << attempt, 30_000)
    }

    /// The wait before a status is retried, in ms:
    /// `max(0, parseInt(retryAfter, 10) || 0) * 1000` when the reply has a
    /// `Retry-After` (an empty one, a date or a word read as 0), else
    /// `retryDelay(attempt)`.
    static func statusRetryDelay(_ retryAfter: String?, attempt: Int) -> Double {
        guard let retryAfter else { return Double(retryDelay(attempt)) }
        let seconds = AppViewClient.jsParseInt(retryAfter, decimalOnly: true)
        return seconds.isNaN || seconds <= 0 ? 0 : seconds * 1000
    }

    /// What `setTimeout(resolve, ms)` waits, in whole ms: nothing past its
    /// 32-bit limit, which runs the timer at once.
    static func timerDelay(_ ms: Double) -> Int {
        ms > 2_147_483_647 ? 0 : Int(ms)
    }

    // MARK: No answer

    /// An error that is the web's aborted request (`AbortError`): never
    /// retried.
    static func isAbort(_ error: any Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    /// The catch at the end of postgrest-js's `then`: a request that got
    /// no answer, after any retries.
    static func noAnswer(_ error: any Error) -> PostgRESTResponse {
        PostgRESTResponse(error: PostgRESTError(code: "", message: "TypeError: fetch failed",
                                                details: String(describing: error), hint: ""),
                          status: 0)
    }

    /// The same for an aborted request, with postgrest-js's hint, and its
    /// note when the address is longer than `urlLengthLimit` (8000).
    static func aborted(_ url: URL) -> PostgRESTResponse {
        var hint = "Request was aborted (timeout or manual cancellation)"
        let length = JSText.utf16Count(url.absoluteString)
        if length > 8000 {
            hint += ". Note: Your request URL is \(length) characters, which may exceed server limits. If selecting many fields, consider using views. If filtering with large arrays (e.g., .in('id', [many IDs])), consider using an RPC function to pass values server-side."
        }
        return PostgRESTResponse(error: PostgRESTError(code: "", message: "AbortError: This operation was aborted",
                                                       details: "", hint: hint),
                                 status: 0)
    }

    // MARK: The reply

    /// `processResponse`.
    ///
    /// A 2xx: `data` is the body as JSON (nil for an empty body; a HEAD has
    /// none), or `error` is `{ message: <body> }` when it is not JSON. A
    /// list nested past `TrackerJSON.maxDepth` is read without the rows
    /// that take it past (`parse`).
    /// `count` is the number after the first "/" of `Content-Range`, read
    /// as `parseInt` reads it, when the query counted. `maybeSingle` then
    /// turns a list into its one row, nil for none, and the PGRST116 error
    /// (status 406) for more.
    ///
    /// Any other status: `error` is the body as JSON, or `{ message: <body> }`
    /// when it is not JSON. Two 404s are not errors: one whose body is a
    /// JSON list answers `data: []` with status 200, and one with an empty
    /// body answers nothing with status 204.
    ///
    /// The web hands on whatever JSON an error body held, and its services
    /// test it with `if (error)`. So here a body that is JSON's `null`,
    /// `false`, `0` or `""` is no error (the web reads the same), an object
    /// is read for its `code`, `message`, `details` and `hint` (a member
    /// that is not text reads as none: `""` for the first two), and any
    /// other JSON (a number, text, a list, `true`) is an error whose message
    /// is the body.
    static func process(_ response: HTTPResponse, for q: PostgRESTQuery) async -> PostgRESTResponse {
        // A HEAD's answer has no body, whatever a transport hands back.
        let body = q.method == .HEAD ? Data() : response.body
        let text = bodyText(body)
        var answer = PostgRESTResponse(status: response.status)
        guard response.ok else {
            if let parsed = await parse(body) {
                if parsed.arrayValue != nil, response.status == 404 {
                    answer.data = .array([])
                    answer.status = 200
                } else {
                    answer.error = errorValue(parsed.value, body: text)
                }
            } else if response.status == 404, text.isEmpty {
                answer.status = 204
            } else {
                answer.error = PostgRESTError(code: "", message: text)
            }
            return answer
        }
        // Rows in the list as the text holds them, those past the depth
        // limit included (`maybeSingle` counts them).
        var rowsInText: Int?
        if q.method != .HEAD, !text.isEmpty {
            if let parsed = await parse(body) {
                answer.data = parsed.isNull ? nil : parsed.value
                rowsInText = parsed.rowsInText
            } else {
                answer.error = PostgRESTError(code: "", message: text)
            }
        }
        if q.count != nil, let range = response.header("Content-Range") {
            let parts = range.split(separator: "/", omittingEmptySubsequences: false)
            if parts.count > 1 {
                answer.count = Int(exactly: AppViewClient.jsParseInt(String(parts[1]), decimalOnly: false))
            }
        }
        if q.isMaybeSingle, let list = answer.data?.arrayValue {
            let rows = rowsInText ?? list.count
            if rows > 1 {
                answer.error = PostgRESTError(code: "PGRST116", message: "JSON object requested, multiple (or no) rows returned",
                                              details: "Results contain \(rows) rows, application/vnd.pgrst.object+json requires 1 row",
                                              hint: nil)
                answer.data = nil
                answer.count = nil
                answer.status = 406
            } else if let row = list.first {
                answer.data = row.isNull ? nil : row
            } else if rows == 1 {
                // The one row is past the depth limit: not held, so the
                // body reads as one that is not JSON.
                answer.data = nil
                answer.error = PostgRESTError(code: "", message: text)
            } else {
                answer.data = nil
            }
        }
        return answer
    }

    /// `res.text()`: UTF-8, a byte order mark at the start taken off, bytes
    /// that are not UTF-8 read as U+FFFD.
    static func bodyText(_ body: Data) -> String {
        var bytes = body[...]
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes = bytes.dropFirst(3) }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// `JSON.parse(await res.text())`, nil where it throws. Parsed off the
    /// caller's actor: a page of feed rows can be large (00 §6.1).
    ///
    /// A list nested past `TrackerJSON.maxDepth` is read without the rows
    /// that take it past (`rowsWithinDepth`); `rowsInText` then says how
    /// many rows the text held. Anything else past the limit is nil, as a
    /// body that is not JSON.
    @concurrent
    static func parse(_ body: Data) async -> ParsedBody? {
        do {
            return ParsedBody(value: try TrackerJSON.decode(body), rowsInText: nil)
        } catch let error as JSONSyntaxError where error.problem == .tooDeep {
            guard let list = rowsWithinDepth(body) else { return nil }
            return ParsedBody(value: .array(list.rows), rowsInText: list.inText)
        } catch {
            return nil
        }
    }

    /// A body read as JSON, and for a list read row by row
    /// (`rowsWithinDepth`), how many rows its text held.
    struct ParsedBody {
        var value: JSONValue
        var rowsInText: Int?

        var isNull: Bool { value.isNull }
        var arrayValue: [JSONValue]? { value.arrayValue }
    }

    /// A text that is a JSON list and that `TrackerJSON.decode` refused for
    /// its depth, read one row at a time: each row whose lists and objects
    /// would take the list past `TrackerJSON.maxDepth` is left out, and the
    /// rest are read as `TrackerJSON.decode` reads a text (`rows`, in
    /// order). `inText` counts every row, those left out included.
    ///
    /// The scan keeps its own stack of the lists and objects a row has
    /// open, so the machine's stack does not grow with the text. A row
    /// left out is not read past its brackets and strings (it must be one
    /// list or object whose brackets match, with only white space around
    /// it); PostgREST writes its pages from Postgres's own JSON, so its
    /// tokens are JSON's.
    ///
    /// nil when the text is not a list, a row within the limit is not
    /// JSON, or anything is left after the list: a body that is not JSON.
    static func rowsWithinDepth(_ body: Data) -> (rows: [JSONValue], inText: Int)? {
        let bytes = [UInt8](body)
        let quote = UInt8(ascii: "\""), backslash = UInt8(ascii: "\\"), comma = UInt8(ascii: ",")
        let openList = UInt8(ascii: "["), closeList = UInt8(ascii: "]")
        let openObject = UInt8(ascii: "{"), closeObject = UInt8(ascii: "}")
        // JSON's white space: space, tab, line feed, carriage return.
        func isSpace(_ byte: UInt8) -> Bool { byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D }

        var index = bytes.starts(with: [0xEF, 0xBB, 0xBF]) ? 3 : 0
        while index < bytes.count, isSpace(bytes[index]) { index += 1 }
        guard index < bytes.count, bytes[index] == openList else { return nil }
        index += 1

        var rows: [JSONValue] = []
        var inText = 0
        // The closing byte each list or object open in the row waits for.
        var open: [UInt8] = []
        var deepest = 0
        var inString = false
        var rowStart = index
        // Where the row's outermost list or object closed.
        var closedAt: Int?

        /// The row in `rowStart..<end`: read, or left out when it nests
        /// too deep. false when it is not JSON.
        func take(_ end: Int) -> Bool {
            let slice = bytes[rowStart..<end]
            // The list counts as one level.
            if deepest + 1 > TrackerJSON.maxDepth {
                guard let first = slice.firstIndex(where: { !isSpace($0) }),
                      let last = slice.lastIndex(where: { !isSpace($0) }),
                      bytes[first] == openList || bytes[first] == openObject,
                      closedAt == last
                else { return false }
                inText += 1
                return true
            }
            guard let row = try? TrackerJSON.decode(Data(slice)) else { return false }
            rows.append(row)
            inText += 1
            return true
        }

        while index < bytes.count {
            let byte = bytes[index]
            if inString {
                if byte == backslash {
                    index += 2
                    continue
                }
                if byte == quote { inString = false }
                index += 1
                continue
            }
            switch byte {
            case quote:
                inString = true
            case openList, openObject:
                // A second list or object in one row is not JSON.
                if open.isEmpty, closedAt != nil { return nil }
                open.append(byte == openList ? closeList : closeObject)
                deepest = max(deepest, open.count)
            case closeList, closeObject:
                if open.isEmpty {
                    // The list's own end: the last row, unless it had none.
                    guard byte == closeList else { return nil }
                    let empty = inText == 0 && bytes[rowStart..<index].allSatisfy(isSpace)
                    guard empty || take(index) else { return nil }
                    index += 1
                    while index < bytes.count, isSpace(bytes[index]) { index += 1 }
                    return index == bytes.count ? (rows, inText) : nil
                }
                guard open.removeLast() == byte else { return nil }
                if open.isEmpty { closedAt = index }
            case comma where open.isEmpty:
                guard take(index) else { return nil }
                rowStart = index + 1
                deepest = 0
                closedAt = nil
            default:
                break
            }
            index += 1
        }
        return nil   // the text ends inside the list
    }

    /// The `error` an error body that is JSON makes: nil where the web's
    /// `if (error)` is false.
    static func errorValue(_ parsed: JSONValue, body: String) -> PostgRESTError? {
        switch parsed {
        case .null, .bool(false), .int(0), .string(""):
            return nil
        case .double(let number) where number == 0 || number.isNaN:
            return nil
        case .object(let object):
            return PostgRESTError(code: object["code"]?.stringValue ?? "", message: object["message"]?.stringValue ?? "",
                                  details: object["details"]?.stringValue, hint: object["hint"]?.stringValue)
        default:
            return PostgRESTError(code: "", message: body)
        }
    }

    /// The wait the default retries use: `Task.sleep`, which ends early
    /// when the task is cancelled (the next attempt then sends nothing).
    static let taskSleep: @Sendable (Duration) async -> Void = { duration in
        try? await Task.sleep(for: duration)
    }

    /// JS `parseInt(s)` (`decimalOnly` false) or `parseInt(s, 10)` (true), as a
    /// double: JS whitespace skipped at the start, a sign, then, without a
    /// radix, `0x` or `0X` for hexadecimal; the longest run of digits after
    /// that, and NaN when there is none. `-0` comes back as -0.
    static func jsParseInt(_ s: String, decimalOnly: Bool) -> Double {
        var scalars = Substring(s).unicodeScalars[...]
        while let first = scalars.first, JSText.isWhitespace(first) { scalars = scalars.dropFirst() }
        var negative = false
        if let first = scalars.first, first == "-" || first == "+" {
            negative = first == "-"
            scalars = scalars.dropFirst()
        }
        var hex = false
        if !decimalOnly, scalars.starts(with: ["0", "x"]) || scalars.starts(with: ["0", "X"]) {
            hex = true
            scalars = scalars.dropFirst(2)
        }
        let digits = scalars.prefix { scalar in
            switch scalar.value {
            case 0x30...0x39: return true
            case 0x41...0x46, 0x61...0x66: return hex
            default: return false
            }
        }
        guard !digits.isEmpty else { return .nan }
        // `Double(String)` rounds a run of any length to the nearest double, as
        // JS does for both radixes.
        let magnitude = Double((hex ? "0x" : "") + String(String.UnicodeScalarView(digits))) ?? .nan
        return negative ? -magnitude : magnitude
    }
}
