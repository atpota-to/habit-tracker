// 03-services.md §5.4's responses, and §2.6's: every answer here is what
// `@supabase/supabase-js@2.108.2` made of the same response through a fake
// `fetch` (node 22), with the retry waits it asked `setTimeout` for.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct AppViewClientTests {
    /// The waits between tries, recorded instead of slept.
    final class Waits: Sendable {
        private let log = Mutex<[Duration]>([])
        var all: [Duration] { log.withLock { $0 } }
        func sleep(_ d: Duration) { log.withLock { $0.append(d) } }
    }

    static func config(_ url: String? = "https://db.example", key: String? = "anon") -> AppConfig {
        AppConfig(backendURL: nil, supabaseURL: url.flatMap { URL(string: $0) }, supabaseAnonKey: key, webAppURL: nil,
                  oauthCallbackURL: AppConfig.defaultOAuthCallback)
    }

    static func client(_ net: MockTransport, waits: Waits = Waits(), url: String = "https://db.example") throws -> AppViewClient {
        let made = AppViewClient(config: config(url), transport: net, sleep: { waits.sleep($0) })
        return try #require(made)
    }

    /// One answer, read for `q`.
    static func read(_ answer: MockTransport.Answer, _ q: PostgRESTQuery = PostgRESTQuery("t").select()) async throws -> PostgRESTResponse {
        try await client(MockTransport(answer)).execute(q)
    }

    // MARK: The request

    @Test func addressAndHeaders() async throws {
        let net = MockTransport(.json([]))
        _ = try await Self.client(net).execute(PostgRESTQuery("trackerapp_levels").select().eq("did", "did:plc:a"))
        let sent = try #require(net.requests.first)
        #expect(sent.method == .GET)
        #expect(sent.url.absoluteString == "https://db.example/rest/v1/trackerapp_levels?select=*&did=eq.did%3Aplc%3Aa")
        #expect(sent.headers == ["apikey": "anon", "Authorization": "Bearer anon", "Accept-Profile": "trackerapp"])
        #expect(sent.body == nil)
    }

    @Test func aCountAsksWithPrefer() async throws {
        let net = MockTransport(.status(200, headers: ["Content-Range": "*/214"]))
        let r = try await Self.client(net).execute(PostgRESTQuery("t").select("*", count: .exact, head: true))
        #expect(net.requests.first?.method == .HEAD)
        #expect(net.requests.first?.headers["Prefer"] == "count=exact")
        #expect(r == PostgRESTResponse(count: 214, status: 200))
    }

    @Test(arguments: ["https://db.example/sub", "https://db.example/sub/"])
    func theAddressMayHaveAPath(_ url: String) async throws {
        let net = MockTransport(.json([]))
        _ = try await Self.client(net, url: url).execute(PostgRESTQuery("t").select())
        #expect(net.urls == ["https://db.example/sub/rest/v1/t?select=*"])
    }

    @Test func notConfiguredIsNoClient() {
        let net = MockTransport()
        #expect(AppViewClient(config: Self.config(nil), transport: net) == nil)
        #expect(AppViewClient(config: Self.config(key: nil), transport: net) == nil)
        #expect(AppViewClient(config: Self.config(key: ""), transport: net) == nil)
        #expect(AppViewClient(config: Self.config("db.example"), transport: net) == nil)
        #expect(AppViewClient(config: Self.config(), transport: net) != nil)
    }

    // MARK: Answers

    @Test func rowsAndCounts() async throws {
        let counted = PostgRESTQuery("t").select("*", count: .exact)
        let ranged = MockTransport.Answer.json([["a": 1]], status: 206, headers: ["content-range": "0-24/3573"])
        let r = try await Self.read(ranged, counted)
        #expect(r == PostgRESTResponse(data: [["a": 1]], count: 3573, status: 206))
        #expect(r.rows == [["a": 1]])
        // Not asked for, and not known.
        #expect(try await Self.read(ranged).count == nil)
        #expect(try await Self.read(.json([], headers: ["content-range": "0-24/*"]), counted).count == nil)
        #expect(try await Self.read(.json([]), counted).count == nil)
    }

    @Test func maybeSingle() async throws {
        let q = PostgRESTQuery("t").select("*", count: .exact).maybeSingle()
        #expect(try await Self.read(.json([]), q) == PostgRESTResponse(status: 200))
        #expect(try await Self.read(.json([["a": 1]]), q) == PostgRESTResponse(data: ["a": 1], status: 200))
        #expect(try await Self.read(.json(["a": 1]), q) == PostgRESTResponse(data: ["a": 1], status: 200))
        let two = try await Self.read(.json([["a": 1], ["a": 2]], headers: ["content-range": "0-1/2"]), q)
        #expect(two == PostgRESTResponse(
            error: PostgRESTError(code: "PGRST116", message: "JSON object requested, multiple (or no) rows returned",
                                  details: "Results contain 2 rows, application/vnd.pgrst.object+json requires 1 row"),
            status: 406))
    }

    @Test func aRefusalIsItsError() async throws {
        let r = try await Self.read(.json(
            ["code": "42703", "details": .null, "hint": .null, "message": "column trackerapp_levels.xpp does not exist"], status: 400))
        #expect(r == PostgRESTResponse(
            error: PostgRESTError(code: "42703", message: "column trackerapp_levels.xpp does not exist"), status: 400))
        #expect(r.rows.isEmpty)
        #expect(try await Self.read(.text("nope", status: 401))
            == PostgRESTResponse(error: PostgRESTError(code: "", message: "nope"), status: 401))
        #expect(try await Self.read(.status(500))
            == PostgRESTResponse(error: PostgRESTError(code: "", message: ""), status: 500))
        #expect(try await Self.read(.json(["code": "PGRST205", "details": .null, "hint": "h", "message": "m"], status: 404))
            == PostgRESTResponse(error: PostgRESTError(code: "PGRST205", message: "m", hint: "h"), status: 404))
    }

    /// The web reads a refusal whose body is `null` as no error and no data;
    /// here it is an error, never an empty answer.
    @Test func aRefusalOfNullIsStillARefusal() async throws {
        let r = try await Self.read(.text("null", status: 400))
        #expect(r == PostgRESTResponse(error: PostgRESTError(code: "", message: ""), status: 400))
    }

    @Test func two404sAreAnswers() async throws {
        #expect(try await Self.read(.json([], status: 404)) == PostgRESTResponse(data: [], status: 200))
        #expect(try await Self.read(.status(404)) == PostgRESTResponse(status: 204))
    }

    @Test func aBodyThatIsNotJSON() async throws {
        let page = PostgRESTResponse(error: PostgRESTError(code: "", message: "<html>"), status: 200)
        #expect(try await Self.read(.text("<html>")) == page)
        #expect(try await Self.read(.text("<html>"), PostgRESTQuery("t").select().maybeSingle()) == page)
        // JSON, but no rows: something else answered.
        let notice = #"{"message":"Back soon"}"#
        #expect(try await Self.read(.text(notice)) == PostgRESTResponse(error: PostgRESTError(code: "", message: notice), status: 200))
        #expect(try await Self.read(.status(200)) == PostgRESTResponse(status: 200))
        #expect(try await Self.read(.status(204)) == PostgRESTResponse(status: 204))
    }

    // MARK: Retries

    @Test func aBusyServerIsAskedFourTimes() async throws {
        let busy = MockTransport.Answer.json(["message": "up"], status: 503)
        let net = MockTransport(busy, busy, busy, busy), waits = Waits()
        let r = try await Self.client(net, waits: waits).execute(PostgRESTQuery("t").select())
        #expect(net.requests.map { $0.headers["X-Retry-Count"] } == [nil, "1", "2", "3"])
        #expect(waits.all == [.seconds(1), .seconds(2), .seconds(4)])
        #expect(r == PostgRESTResponse(error: PostgRESTError(code: "", message: "up"), status: 503))
    }

    @Test(arguments: [
        ("2", Duration.seconds(2)), ("0", .zero), ("-3", .zero), ("Wed, 21 Oct 2026", .zero), (" 1.9s", .seconds(1)),
    ])
    func retryAfter(_ header: String, _ wait: Duration) async throws {
        let net = MockTransport(.status(503, headers: ["Retry-After": header]), .status(520), .json([])), waits = Waits()
        let r = try await Self.client(net, waits: waits).execute(PostgRESTQuery("t").select())
        #expect(waits.all == [wait, .seconds(2)])
        #expect(r == PostgRESTResponse(data: [], status: 200))
    }

    /// The longest is past what `Task.sleep` takes without a trap.
    @Test(arguments: ["61", "86400", "9223372036854775807"])
    func aLongRetryAfterIsTheAnswer(_ header: String) async throws {
        let net = MockTransport(.json(["message": "up"], status: 503, headers: ["Retry-After": header])), waits = Waits()
        let r = try await Self.client(net, waits: waits).execute(PostgRESTQuery("t").select())
        #expect(waits.all.isEmpty && net.requests.count == 1)
        #expect(r == PostgRESTResponse(error: PostgRESTError(code: "", message: "up"), status: 503))
    }

    @Test(arguments: [429, 500, 502, 504])
    func otherStatusesAreNotRetried(_ status: Int) async throws {
        let net = MockTransport(.text("bad", status: status))
        let r = try await Self.client(net).execute(PostgRESTQuery("t").select())
        #expect(net.requests.count == 1)
        #expect(r.status == status)
        #expect(r.error?.message == "bad")
    }

    @Test func noResponseIsStatusZero() async throws {
        let net = MockTransport(.offline, .offline, .offline, .offline), waits = Waits()
        let r = try await Self.client(net, waits: waits).execute(PostgRESTQuery("t").select("*", count: .exact, head: true))
        #expect(net.requests.count == 4)
        #expect(waits.all == [.seconds(1), .seconds(2), .seconds(4)])
        #expect(r.status == 0)
        #expect(r.data == nil)
        #expect(r.count == nil)
        #expect(r.error?.code == "")
        #expect(r.error?.message.hasPrefix("URLError: ") == true)
        #expect(r.error?.message.contains("db.example") == false)
    }

    @Test func aLostRequestIsTriedAgain() async throws {
        let net = MockTransport(.offline, .json([2])), waits = Waits()
        #expect(try await Self.client(net, waits: waits).execute(PostgRESTQuery("t").select())
            == PostgRESTResponse(data: [2], status: 200))
        #expect(waits.all == [.seconds(1)])
    }

    @Test func aCancelledReadIsNotTriedAgain() async throws {
        let net = MockTransport(.failure(CancellationError()))
        let r = try await Self.client(net).execute(PostgRESTQuery("t").select())
        #expect(net.requests.count == 1)
        #expect(r.status == 0)
        #expect(r.error?.code == "")
        #expect(r.error?.hint == "Request was aborted (timeout or manual cancellation)")
    }

    @Test func cancellingDuringTheWaitStops() async throws {
        let net = MockTransport(.status(503))
        let made = AppViewClient(config: Self.config(), transport: net, sleep: { _ in throw CancellationError() })
        let r = try await #require(made).execute(PostgRESTQuery("t").select())
        #expect(net.requests.count == 1)
        #expect(r.status == 0)
        #expect(r.error?.hint == "Request was aborted (timeout or manual cancellation)")
    }

    @Test(arguments: [("214", 214), (" 7x", 7), ("+3", 3), ("-3", -3), ("*", nil), ("", nil), ("99999999999999999999", nil)] as [(String, Int?)])
    func leadingInt(_ s: String, _ n: Int?) {
        #expect(AppViewClient.leadingInt(s) == n)
    }

    /// A row says what someone's record says, which the index doesn't judge.
    @Test func aRowOfSomeoneElses() async throws {
        let net = MockTransport(.json([["did": "did:plc:a", "name": .string(String(repeating: "lorem ipsum ", count: 5000)), "note": "Dry."]]))
        let rows = try await Self.client(net).execute(PostgRESTQuery("t").select()).data?.arrayValue
        #expect(rows?.first?.objectValue?["name"]?.stringValue?.count == 200)
        #expect(rows?.first?.objectValue?["note"] == "Dry.")
    }
}
