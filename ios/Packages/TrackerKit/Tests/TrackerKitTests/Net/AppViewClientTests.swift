import Foundation
import Synchronization
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The AppView client (unit 3c; 03 §1.6, §2.6, §3.6, §5.4): `AppViewClient`
/// and `PostgRESTResponse`, ports of src/services/supabase.js and of what
/// postgrest-js 2.108.2 does with a read (`executeWithRetry`,
/// `processResponse`).
///
/// First 03 §5.4's responses, each against a scripted transport, and the
/// client's own rules; then every read in `js-postgrest.json`, answer by
/// answer: the requests, the waits between them and what the read
/// answered. No test reaches a host, and none waits: a retry's wait goes to
/// a `SleepLog`, which keeps it and returns at once.
@Suite struct AppViewClientTests {
    static let base = "https://appview.supabase.test"
    static let levels = PostgRESTQuery("trackerapp_levels").select("did,handle,xp,equipped_badge").eq("did", "did:plc:viewer")
    static let count = PostgRESTQuery("trackerapp_follow_records").select("*", count: .exact, head: true)
        .eq("did", "did:plc:viewer").eq("subject_did", "did:plc:o")
    static let row: JSONValue = ["did": "did:plc:a", "handle": "a.test", "xp": 120]
    static let otherRow: JSONValue = ["did": "did:plc:b", "handle": "b.test", "xp": 80]

    static func config(url: String? = base, key: String? = "anon") -> AppConfig {
        AppConfig(backendURL: nil, supabaseURL: url.flatMap { URL(string: $0) }, supabaseAnonKey: key, webAppURL: nil)
    }

    static func client(_ transport: MockTransport, sleeps: SleepLog = SleepLog(), url: String = base) -> AppViewClient? {
        AppViewClient(config: config(url: url), transport: transport, sleep: { await sleeps.sleep($0) })
    }

    // MARK: Configuration

    /// 03 §5.4: no address or no key, no client: the dark AppView.
    @Test func noAddressOrNoKeyIsNoClient() {
        let transport = MockTransport()
        #expect(AppViewClient(config: Self.config(url: nil), transport: transport) == nil)
        #expect(AppViewClient(config: Self.config(key: nil), transport: transport) == nil)
        #expect(AppViewClient(config: Self.config(key: ""), transport: transport) == nil)
        #expect(AppViewClient(config: Self.config(url: nil, key: nil), transport: transport) == nil)
        #expect(AppViewClient(config: Self.config(), transport: transport) != nil)
        #expect(transport.requests.isEmpty)
    }

    /// An address supabase-js refuses makes no client, where createClient
    /// throws as the web app loads.
    @Test func anAddressThatIsNotHTTPIsNoClient() {
        for url in ["ftp://h.example", "h.example", "mailto:x@h.example", "file:///tmp/x"] {
            #expect(AppViewClient(config: Self.config(url: url), transport: MockTransport()) == nil, "\(url)")
        }
        #expect(AppViewClient(config: Self.config(url: "HTTP://h.example"), transport: MockTransport()) != nil)
    }

    /// The address of a read: `rest/v1` resolved against the project's
    /// address with one "/" at its end, then the table.
    @Test func theAddressOfARead() throws {
        let client = try #require(Self.client(MockTransport()))
        #expect(client.url(for: Self.levels)?.absoluteString == "https://appview.supabase.test/rest/v1/trackerapp_levels?select=did%2Chandle%2Cxp%2Cequipped_badge&did=eq.did%3Aplc%3Aviewer")
        #expect(client.url(for: PostgRESTQuery("t"))?.absoluteString == "https://appview.supabase.test/rest/v1/t")
        let prefixed = try #require(Self.client(MockTransport(), url: "https://h.example/prefix"))
        #expect(prefixed.url(for: PostgRESTQuery("t").select())?.absoluteString == "https://h.example/prefix/rest/v1/t?select=*")
    }

    @Test func theAddressesAsSupabaseJSResolvesThem() throws {
        let fixture = try PostgRESTFixture.load()
        var rows = Mismatches()
        for base in fixture.bases {
            let client = AppViewClient(config: Self.config(url: base.url), transport: MockTransport())
            if base.threw != nil {
                rows.check(client == nil, true, "\(base.url) makes no client")
                continue
            }
            rows.checkText(client?.url(for: PostgRESTQuery("trackerapp_levels").select())?.absoluteString, base.request, "\(base.url)")
        }
        rows.report("js-postgrest bases")
    }

    // MARK: 03 §5.4's responses

    @Test func aHeadCountReadsContentRange() async throws {
        for (range, total) in [("*/214", 214), ("0-24/3573", 3573)] {
            let transport = MockTransport()
            transport.enqueue(.empty(200, headers: ["Content-Range": range]))
            let answer = try await #require(Self.client(transport)).execute(Self.count)
            #expect(answer.count == total)
            #expect(answer.data == nil && answer.error == nil && answer.status == 200)
            let request = try #require(transport.requests.first)
            #expect(request.method == .HEAD)
            #expect(request.headers["Prefer"] == "count=exact")
        }
    }

    @Test func maybeSingleOfNoneOneAndTwoRows() async throws {
        let single = Self.levels.maybeSingle()
        let none = MockTransport()
        none.enqueue(.json(200, []))
        let noRow = try await #require(Self.client(none)).execute(single)
        #expect(noRow.data == nil && noRow.error == nil && noRow.status == 200)

        let one = MockTransport()
        one.enqueue(.json(200, [Self.row]))
        let oneRow = try await #require(Self.client(one)).execute(single)
        #expect(oneRow.data == Self.row && oneRow.error == nil)
        #expect(oneRow.rows.isEmpty)

        let two = MockTransport()
        two.enqueue(.json(200, [Self.row, Self.otherRow], headers: ["Content-Range": "0-1/2"]))
        let twoRows = try await #require(Self.client(two)).execute(single)
        #expect(twoRows.error?.code == "PGRST116")
        #expect(twoRows.error?.message == "JSON object requested, multiple (or no) rows returned")
        #expect(twoRows.error?.details == "Results contain 2 rows, application/vnd.pgrst.object+json requires 1 row")
        #expect(twoRows.error?.hint == nil)
        #expect(twoRows.status == 406 && twoRows.data == nil && twoRows.count == nil)

        // More than one row takes the count with it; one row keeps it.
        let counted = PostgRESTQuery("trackerapp_follow_records").select("did", count: .exact).eq("did", "did:plc:viewer").maybeSingle()
        let many = MockTransport()
        many.enqueue(.json(200, [Self.row, Self.otherRow], headers: ["Content-Range": "0-1/2"]))
        let manyRows = try await #require(Self.client(many)).execute(counted)
        #expect(manyRows.count == nil && manyRows.status == 406 && manyRows.error?.code == "PGRST116")
        let lone = MockTransport()
        lone.enqueue(.json(200, [Self.row], headers: ["Content-Range": "0-0/1"]))
        let singleRow = try await #require(Self.client(lone)).execute(counted)
        #expect(singleRow.count == 1 && singleRow.data == Self.row)
    }

    @Test func a400IsItsError() async throws {
        let transport = MockTransport()
        transport.enqueue(.json(400, ["code": "42703", "message": "column trackerapp_levels.xpp does not exist"]))
        let answer = try await #require(Self.client(transport)).execute(Self.levels)
        #expect(answer.error == PostgRESTError(code: "42703", message: "column trackerapp_levels.xpp does not exist"))
        #expect(answer.data == nil && answer.status == 400 && answer.count == nil)
        #expect(transport.requests.count == 1)
    }

    /// A request with no answer is retried three times, then answers
    /// status 0 and code "".
    @Test func noAnswerIsStatusZero() async throws {
        let transport = MockTransport()
        for _ in 0..<4 { transport.enqueue(throwing: URLError(.notConnectedToInternet)) }
        let sleeps = SleepLog()
        let answer = try await #require(Self.client(transport, sleeps: sleeps)).execute(Self.levels)
        #expect(answer.status == 0)
        #expect(answer.error?.code == "")
        #expect(answer.error?.message == "TypeError: fetch failed")
        #expect(answer.error?.hint == "")
        #expect(answer.data == nil && answer.count == nil)
        #expect(transport.requests.count == 4 && transport.unused == 0)
        #expect(sleeps.milliseconds == [1000, 2000, 4000])
    }

    /// 503 four times: four attempts, 1, 2 and 4 s apart, the retries
    /// counted in `X-Retry-Count`, then the 503's own error.
    @Test func a503IsRetriedThreeTimes() async throws {
        let transport = MockTransport()
        let body: JSONValue = ["code": "PGRST002", "details": .null, "hint": .null, "message": "Could not query the database for the schema cache. Retrying."]
        for _ in 0..<4 { transport.enqueue(.json(503, body)) }
        let sleeps = SleepLog()
        let answer = try await #require(Self.client(transport, sleeps: sleeps)).execute(Self.levels)
        #expect(transport.requests.count == 4)
        #expect(transport.requests.map { $0.headers["X-Retry-Count"] } == [nil, "1", "2", "3"])
        #expect(sleeps.milliseconds == [1000, 2000, 4000])
        #expect(answer.status == 503)
        #expect(answer.error == PostgRESTError(code: "PGRST002", message: "Could not query the database for the schema cache. Retrying."))
        #expect(Set(transport.requests.map(\.url)).count == 1)
    }

    @Test func retryAfterSaysHowLongToWait() async throws {
        let transport = MockTransport()
        transport.enqueue(.json(503, ["message": "x"], headers: ["Retry-After": "2"]))
        transport.enqueue(.json(200, [Self.row]))
        let sleeps = SleepLog()
        let answer = try await #require(Self.client(transport, sleeps: sleeps)).execute(Self.levels)
        #expect(sleeps.milliseconds == [2000])
        #expect(answer.rows == [Self.row.objectValue ?? [:]])
        #expect(answer.status == 200 && answer.error == nil)
    }

    /// Only a GET or a HEAD is retried: a POST answered 503 or not
    /// answered at all would not be (the client never sends one).
    @Test func aPostIsNeverRetried() {
        for status in [503, 520] {
            #expect(AppViewClient.shouldRetry(.GET, status: status, attempt: 0))
            #expect(AppViewClient.shouldRetry(.HEAD, status: status, attempt: 2))
            #expect(!AppViewClient.shouldRetry(.POST, status: status, attempt: 0))
            #expect(!AppViewClient.shouldRetry(.GET, status: status, attempt: 3))
        }
        for status in [500, 502, 504, 429, 408, 200, 404] {
            #expect(!AppViewClient.shouldRetry(.GET, status: status, attempt: 0), "\(status)")
        }
        #expect(AppViewClient.retriesWithoutAnswer(.GET) && AppViewClient.retriesWithoutAnswer(.HEAD))
        #expect(!AppViewClient.retriesWithoutAnswer(.POST))
    }

    // MARK: The client's own rules

    @Test func theRetryWaits() {
        #expect([0, 1, 2, 3, 4, 5, 6, 40].map(AppViewClient.retryDelay) == [1000, 2000, 4000, 8000, 16000, 30000, 30000, 30000])
        #expect(AppViewClient.statusRetryDelay(nil, attempt: 1) == 2000)
        let waits: [(String, Double)] = [("2", 2000), ("0", 0), ("-1", 0), ("abc", 0), ("", 0), ("2.9", 2000), (" 3", 3000),
                                         ("+4", 4000), ("1e3", 1000), ("0x10", 0), ("5, 6", 5000), ("Wed, 21 Oct 2015 07:28:00 GMT", 0)]
        for (header, ms) in waits {
            #expect(AppViewClient.statusRetryDelay(header, attempt: 0) == ms, "\(header)")
        }
        #expect(AppViewClient.timerDelay(2_147_483_647) == 2_147_483_647)
        #expect(AppViewClient.timerDelay(2_147_483_648) == 0)
        #expect(AppViewClient.timerDelay(99_999_999_999_000) == 0)
    }

    /// JS `parseInt` with and without a radix.
    @Test func parseIntAsJSReadsIt() {
        let cases: [(String, Bool, Double?)] = [
            ("214", false, 214), (" 12abc", false, 12), ("\u{A0}\u{FEFF}7", false, 7), ("0x1F", false, 31), ("0X1f", false, 31),
            ("0x1F", true, 0), ("-5", false, -5), ("+4", true, 4), ("2.9", true, 2), ("1e3", false, 1),
            ("99999999999999999999", false, 1e20), ("0x", false, nil), ("", false, nil), ("abc", true, nil), ("-", false, nil),
            ("\u{85}5", false, nil), ("٣", false, nil), ("0xg", false, nil), ("-0x10", false, -16), ("12\u{0}3", false, 12),
        ]
        for (text, decimal, want) in cases {
            let got = AppViewClient.jsParseInt(text, decimalOnly: decimal)
            if let want {
                #expect(got == want, "\(text.debugDescription)")
            } else {
                #expect(got.isNaN, "\(text.debugDescription)")
            }
        }
        let zero = AppViewClient.jsParseInt("-0", decimalOnly: false)
        #expect(zero == 0 && zero.sign == .minus)
    }

    /// An error body that JS reads as false is no error; any other JSON is.
    @Test func anErrorBodyIsReadAsTheWebsIfReadsIt() {
        for falsy: JSONValue in [.null, .bool(false), .int(0), .double(0), .double(-0.0), .string("")] {
            #expect(AppViewClient.errorValue(falsy, body: "x") == nil, "\(falsy)")
        }
        #expect(AppViewClient.errorValue(.int(7), body: "7") == PostgRESTError(code: "", message: "7"))
        #expect(AppViewClient.errorValue(.bool(true), body: "true") == PostgRESTError(code: "", message: "true"))
        #expect(AppViewClient.errorValue(.array([]), body: "[]") == PostgRESTError(code: "", message: "[]"))
        #expect(AppViewClient.errorValue(.object([:]), body: "{}") == PostgRESTError(code: "", message: ""))
        #expect(AppViewClient.errorValue(["code": 42, "message": ["no"], "hint": "h"], body: "") == PostgRESTError(code: "", message: "", hint: "h"))
    }

    @Test func theTwo404sThatAreNoError() async throws {
        let list = MockTransport()
        list.enqueue(.json(404, [Self.row]))
        let listed = try await #require(Self.client(list)).execute(Self.levels)
        #expect(listed.data == .array([]) && listed.error == nil && listed.status == 200)

        let empty = MockTransport()
        empty.enqueue(.empty(404))
        let nothing = try await #require(Self.client(empty)).execute(Self.levels)
        #expect(nothing.data == nil && nothing.error == nil && nothing.status == 204)

        let space = MockTransport()
        space.enqueue(.text(404, " "))
        let spaced = try await #require(Self.client(space)).execute(Self.levels)
        #expect(spaced.error == PostgRESTError(code: "", message: " ") && spaced.status == 404)
    }

    @Test func aBodyThatIsNotJSON() async throws {
        let ok = MockTransport()
        ok.enqueue(.text(200, "<html>ok</html>"))
        let page = try await #require(Self.client(ok)).execute(Self.levels)
        #expect(page.error == PostgRESTError(code: "", message: "<html>ok</html>") && page.data == nil && page.status == 200)

        let gateway = MockTransport()
        gateway.enqueue(.text(502, "<html><body>502 Bad Gateway</body></html>"))
        let failed = try await #require(Self.client(gateway)).execute(Self.levels)
        #expect(failed.error == PostgRESTError(code: "", message: "<html><body>502 Bad Gateway</body></html>") && failed.status == 502)
        #expect(gateway.requests.count == 1)
    }

    /// `res.text()` takes a byte order mark off, so a body of only one is
    /// empty.
    @Test func aByteOrderMark() async throws {
        let marked = MockTransport()
        marked.enqueue(HTTPResponse(status: 200, body: Data([0xEF, 0xBB, 0xBF]) + Data("[{\"a\":1}]".utf8)))
        let rows = try await #require(Self.client(marked)).execute(Self.levels)
        #expect(rows.data == [["a": 1]] && rows.error == nil)

        let only = MockTransport()
        only.enqueue(HTTPResponse(status: 200, body: Data([0xEF, 0xBB, 0xBF])))
        let none = try await #require(Self.client(only)).execute(Self.levels)
        #expect(none.data == nil && none.error == nil)
    }

    /// A HEAD's answer has no body to read, whatever the transport hands
    /// back; a count is read only when the query asked for one.
    @Test func aHeadReadsNoBodyAndACountNeedsAsking() async throws {
        let head = MockTransport()
        head.enqueue(.json(200, [Self.row], headers: ["Content-Range": "0-0/1"]))
        let counted = try await #require(Self.client(head)).execute(Self.count)
        #expect(counted.data == nil && counted.count == 1)

        let get = MockTransport()
        get.enqueue(.json(200, [Self.row], headers: ["content-range": "0-0/1"]))
        let unasked = try await #require(Self.client(get)).execute(Self.levels)
        #expect(unasked.count == nil && unasked.rows.count == 1)

        let noTotal = MockTransport()
        noTotal.enqueue(.empty(200, headers: ["Content-Range": "0-24/*"]))
        let star = try await #require(Self.client(noTotal)).execute(Self.count)
        #expect(star.count == nil && star.error == nil)
    }

    /// A cancelled task is the web's aborted request: not retried, and
    /// nothing more is sent.
    @Test func aCancelledReadSendsNothingMore() async throws {
        let transport = MockTransport()
        transport.enqueue(.json(503, ["message": "x"]))
        transport.enqueue(.json(200, [Self.row]))
        // The wait cancels the task it runs in, as a screen going away would.
        let cancelling: @Sendable (Duration) async -> Void = { _ in withUnsafeCurrentTask { $0?.cancel() } }
        let made = AppViewClient(config: Self.config(), transport: transport, sleep: cancelling)
        let client = try #require(made)
        let answer = await Task { await client.execute(Self.levels) }.value
        #expect(transport.requests.count == 1 && transport.unused == 1)
        #expect(answer.status == 0 && answer.error?.code == "")
        #expect(answer.error?.message == "AbortError: This operation was aborted")
        #expect(answer.error?.hint == "Request was aborted (timeout or manual cancellation)")

        let aborted = MockTransport()
        aborted.enqueue(throwing: CancellationError())
        let sleeps = SleepLog()
        let thrown = try await #require(Self.client(aborted, sleeps: sleeps)).execute(Self.levels)
        #expect(thrown.status == 0 && thrown.error?.message == "AbortError: This operation was aborted")
        #expect(aborted.requests.count == 1 && sleeps.milliseconds.isEmpty)

        let urlCancelled = MockTransport()
        urlCancelled.enqueue(throwing: URLError(.cancelled))
        let cancelled = try await #require(Self.client(urlCancelled)).execute(Self.levels)
        #expect(cancelled.error?.message == "AbortError: This operation was aborted" && urlCancelled.requests.count == 1)
    }

    /// The hint of an abort says when the address is past 8000 characters.
    @Test func anAbortedLongAddressSaysSo() throws {
        let short = try #require(URL(string: "https://h.example/rest/v1/t?select=*"))
        #expect(AppViewClient.aborted(short).error?.hint == "Request was aborted (timeout or manual cancellation)")
        let long = try #require(URL(string: "https://h.example/rest/v1/t?did=in.(" + String(repeating: "a", count: 8000) + ")"))
        let hint = AppViewClient.aborted(long).error?.hint ?? ""
        #expect(hint.hasPrefix("Request was aborted (timeout or manual cancellation). Note: Your request URL is \(long.absoluteString.utf8.count) characters"))
    }

    /// The public client waits with `Task.sleep`: a `Retry-After: 0` makes
    /// that wait nothing, so this runs at once.
    @Test func thePublicClientWaitsForReal() async throws {
        let transport = MockTransport()
        transport.enqueue(.empty(503, headers: ["Retry-After": "0"]))
        transport.enqueue(.json(200, [Self.row]))
        let client = try #require(AppViewClient(config: Self.config(), transport: transport))
        let answer = await client.execute(Self.levels)
        #expect(answer.rows.count == 1 && transport.requests.count == 2)
    }

    // MARK: A page nested past TrackerJSON.maxDepth

    /// `n` objects inside one another around a 1: `{"x":{"x":...1}}`.
    static func nest(_ n: Int) -> String {
        String(repeating: "{\"x\":", count: n) + "1" + String(repeating: "}", count: n)
    }

    /// A page of two rows whose first row's record nests `n` objects, so
    /// the page nests `n + 2` (the list and the row), as a discovery page
    /// with one hostile record would (review round 1).
    static func deepPage(_ n: Int) -> String {
        "[{\"uri\":\"at://a\",\"record\":\(nest(n))},{\"uri\":\"at://b\",\"record\":{}}]"
    }

    static let shallowRow: JSONValue = ["uri": "at://b", "record": [:]]

    /// supabase-js 2.108.2 reads both rows at every depth (run over a fake
    /// fetch). Within `TrackerJSON.maxDepth` (64) so does the port; past
    /// it the row that takes the page past is left out and the rest are
    /// read, where the page read as one that is not JSON before.
    @Test func aPageNestedPastTheLimitKeepsItsOtherRows() async throws {
        for n in 61...64 {
            let transport = MockTransport()
            transport.enqueue(.text(200, Self.deepPage(n)))
            let answer = try await #require(Self.client(transport)).execute(PostgRESTQuery("trackerapp_tracker_discovery").select("uri,record"))
            #expect(answer.error == nil && answer.status == 200 && answer.count == nil, "depth \(n + 2)")
            if n + 2 <= TrackerJSON.maxDepth {
                #expect(answer.rows.count == 2 && answer.rows.last == Self.shallowRow.objectValue, "depth \(n + 2): the JS's two rows")
            } else {
                #expect(answer.data == [Self.shallowRow], "depth \(n + 2): the row within the limit")
            }
        }
    }

    /// A 404 whose body is a list is `data: []` however deep the list (the
    /// JS's answer at every depth).
    @Test func a404ListPastTheLimitIsStillNoRows() async throws {
        let transport = MockTransport()
        transport.enqueue(.text(404, Self.deepPage(64)))
        let answer = try await #require(Self.client(transport)).execute(Self.levels)
        #expect(answer.data == .array([]) && answer.error == nil && answer.status == 200)
    }

    /// `maybeSingle` counts a row left out: two rows are PGRST116, as on
    /// the web. One row past the limit cannot be held, so it reads as a
    /// body that is not JSON (the web hands on the row).
    @Test func maybeSingleCountsARowPastTheLimit() async throws {
        let single = Self.levels.maybeSingle()
        let two = MockTransport()
        two.enqueue(.text(200, Self.deepPage(64)))
        let twoRows = try await #require(Self.client(two)).execute(single)
        #expect(twoRows.error?.code == "PGRST116" && twoRows.status == 406 && twoRows.data == nil)
        #expect(twoRows.error?.details == "Results contain 2 rows, application/vnd.pgrst.object+json requires 1 row")

        let body = "[{\"uri\":\"at://a\",\"record\":\(Self.nest(64))}]"
        let one = MockTransport()
        one.enqueue(.text(200, body))
        let oneRow = try await #require(Self.client(one)).execute(single)
        #expect(oneRow.error == PostgRESTError(code: "", message: body) && oneRow.data == nil && oneRow.status == 200)

        // Within the limit, one row is the row.
        let fits = MockTransport()
        fits.enqueue(.text(200, "[{\"uri\":\"at://a\",\"record\":\(Self.nest(62))}]"))
        #expect(try await #require(Self.client(fits)).execute(single).data?.objectValue?["uri"] == "at://a")
    }

    /// What is not a list past the limit reads as a body that is not JSON:
    /// a 2xx object, and an error object (the web reads its `code`; both
    /// are an error to every service).
    @Test func anObjectPastTheLimitIsNotRead() async throws {
        let object = "{\"uri\":\"at://a\",\"record\":\(Self.nest(64))}"
        let ok = MockTransport()
        ok.enqueue(.text(200, object))
        let page = try await #require(Self.client(ok)).execute(Self.levels)
        #expect(page.error == PostgRESTError(code: "", message: object) && page.data == nil && page.status == 200)

        let failure = "{\"code\":\"X\",\"message\":\"m\",\"details\":\(Self.nest(64))}"
        let bad = MockTransport()
        bad.enqueue(.text(400, failure))
        let refused = try await #require(Self.client(bad)).execute(Self.levels)
        #expect(refused.error == PostgRESTError(code: "", message: failure) && refused.status == 400)
    }

    /// The rows are found by their brackets outside strings, so a "]", a
    /// "," or an escaped quote inside a string is the string's; each row
    /// within the limit is read as a text is, and anything that is not
    /// JSON makes the whole body not JSON, as `JSON.parse` says.
    @Test func theRowsOfADeepListAreFoundByTheirBrackets() {
        let deep = Self.nest(64)
        func rows(_ text: String) -> [JSONValue]? {
            AppViewClient.rowsWithinDepth(Data(text.utf8))?.rows
        }
        let tricky = "\u{FEFF} [ {\"a\":\"],[{\\\"x\\\\\"} ,\n\(deep)\t, \"s,]\" , [[1]] ]\r\n"
        #expect(rows(tricky) == [["a": "],[{\"x\\"], "s,]", [[1]]])
        #expect(AppViewClient.rowsWithinDepth(Data(tricky.utf8))?.inText == 4)
        #expect(rows("[\(deep),\(deep)]") == [])
        #expect(AppViewClient.rowsWithinDepth(Data("[\(deep),\(deep)]".utf8))?.inText == 2)
        #expect(rows("[]") == [] && rows(" [ ] ") == [])
        #expect(rows("[\(deep), 1x]") == nil)                 // a row within the limit that is not JSON
        #expect(rows("[\(deep) x, 1]") == nil)                // something after the row past the limit
        #expect(rows("[x \(deep), 1]") == nil)                // and before it
        #expect(rows("[\(deep)\(deep), 1]") == nil)          // two objects in one row
        #expect(rows("[[1][2], \(deep)]") == nil)
        #expect(rows("[\(deep), 1,]") == nil)                 // a comma before the end
        #expect(rows("[\(deep), 1] x") == nil)                // text after the list
        #expect(rows("[\(deep), 1") == nil)                   // no end
        #expect(rows("[\(deep.dropLast())], 1]") == nil)      // brackets that do not match
        #expect(rows("[\"\(deep), 1]") == nil)                // a string that does not end
        #expect(rows("{\"a\":\(deep)}") == nil)              // not a list
    }

    @Test func rowsAreTheObjectsOfAList() {
        #expect(PostgRESTResponse(data: [Self.row, 1, .null, Self.otherRow], status: 200).rows.count == 2)
        #expect(PostgRESTResponse(data: Self.row, status: 200).rows.isEmpty)
        #expect(PostgRESTResponse(status: 200).rows.isEmpty)
    }

    // MARK: Against supabase-js

    @Test func everyReadAnswersAsTheWebsDoes() async throws {
        let fixture = try PostgRESTFixture.load()
        var rows = Mismatches()
        for row in fixture.responses {
            let name = row.name ?? "\(row.table) \(row.steps)"
            let q = try PostgRESTFixture.query(row.table, row.steps)
            let transport = MockTransport()
            for answer in row.answers {
                switch answer.throws {
                case "fetch": transport.enqueue(throwing: URLError(.notConnectedToInternet))
                case "abort": transport.enqueue(throwing: CancellationError())
                default:
                    transport.enqueue(HTTPResponse(status: answer.status ?? 0, headers: answer.headers ?? [:], body: Data((answer.body ?? "").utf8)))
                }
            }
            let sleeps = SleepLog()
            let client = try #require(fixture.client(transport, sleeps: sleeps))
            let answer = await client.execute(q)

            let sent = transport.requests
            rows.check(sent.map(\.method.rawValue), row.requests.map(\.method), "\(name) methods")
            rows.check(sent.map { $0.headers["X-Retry-Count"] }, row.requests.map(\.retry), "\(name) X-Retry-Count")
            rows.check(transport.unused, 0, "\(name) answers left")
            rows.check(sleeps.milliseconds, row.delays.map { $0 > 2_147_483_647 ? 0 : $0 }, "\(name) waits")

            let want = row.result
            rows.check(answer.status, want.status, "\(name) status")
            rows.check(answer.data, want.data, "\(name) data")
            rows.check(answer.count, Self.count(want.count), "\(name) count")
            let lastBody = row.answers.last?.body.map { AppViewClient.bodyText(Data($0.utf8)) } ?? ""
            let wantError = Self.error(want.error, body: lastBody)
            if want.status == 0 {
                // The web's details is a stack trace: not compared.
                rows.check(answer.error.map { [$0.code, $0.message, $0.hint ?? "nil"] }, wantError.map { [$0.code, $0.message, $0.hint ?? "nil"] }, "\(name) error")
            } else {
                rows.check(answer.error, wantError, "\(name) error")
            }
        }
        rows.report("js-postgrest responses")
    }

    /// The JS count as the port spells it: "NaN" and a number past `Int`
    /// are nil.
    static func count(_ value: JSONValue?) -> Int? {
        value?.intValue
    }

    /// The JS `error` as the port reads it (`AppViewClient.process`): what
    /// JS's `if (error)` calls false is nil; an object gives its text
    /// members; anything else is an error whose message is the body.
    static func error(_ value: JSONValue?, body: String) -> PostgRESTError? {
        guard let value else { return nil }
        switch value {
        case .null, .bool(false), .int(0), .string(""): return nil
        case .double(let number) where number == 0: return nil
        case .object(let object):
            return PostgRESTError(code: object["code"]?.stringValue ?? "", message: object["message"]?.stringValue ?? "",
                                  details: object["details"]?.stringValue, hint: object["hint"]?.stringValue)
        default:
            return PostgRESTError(code: "", message: body)
        }
    }
}

/// Keeps every wait a client asks for and returns at once, so a test of
/// the retries takes no time.
final class SleepLog: Sendable {
    private let held = Mutex<[Duration]>([])

    func sleep(_ duration: Duration) async {
        held.withLock { $0.append(duration) }
    }

    var waits: [Duration] {
        held.withLock { $0 }
    }

    /// Each wait in whole milliseconds.
    var milliseconds: [Int] {
        waits.map { wait in
            let (seconds, attoseconds) = wait.components
            return Int(seconds) * 1000 + Int(attoseconds / 1_000_000_000_000_000)
        }
    }
}
