import Foundation
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The AppView's query builder (unit 3c; 03 §2.6, §3.6, §5.4):
/// `PostgRESTQuery`, a port of what @supabase/postgrest-js 2.108.2 builds.
///
/// First 03 §5.4's seven query strings, exactly; then the builder's rules
/// one at a time; then every query in `js-postgrest.json` (written by
/// `ios/Tools/trackerkit-data/postgrest.mjs` from the installed
/// supabase-js), each built here from the same calls and compared with the
/// request the web sent: the address, the method and the headers.
@Suite struct PostgRESTQueryTests {
    static let entries = "trackerapp_entry_records"
    static let feedOr = "backfill.is.null,backfill.eq.false"

    /// The part after `?` of the address the client would request.
    static func sent(_ q: PostgRESTQuery) -> String {
        q.queryString
    }

    // MARK: 03 §5.4

    @Test func theGlobalFeed() {
        let q = PostgRESTQuery(Self.entries).select("*").eq("visibility", "public").or(Self.feedOr)
            .order("indexed_at", ascending: false).limit(40)
            .not("did", "in", "(did:plc:a,did:plc:b)").lt("indexed_at", "2026-10-18T19:20:00.123456+00:00")
        #expect(q.method == .GET)
        #expect(Self.sent(q) == "select=*&visibility=eq.public&or=%28backfill.is.null%2Cbackfill.eq.false%29&order=indexed_at.desc&limit=40&did=not.in.%28did%3Aplc%3Aa%2Cdid%3Aplc%3Ab%29&indexed_at=lt.2026-10-18T19%3A20%3A00.123456%2B00%3A00")
    }

    @Test func theFollowingFeed() {
        let q = PostgRESTQuery(Self.entries).select("*").eq("visibility", "public").or(Self.feedOr)
            .in("did", ["did:plc:a", "did:plc:b", "did:plc:a", "x,y"])
            .order("indexed_at", ascending: false).limit(40)
        #expect(q.method == .GET)
        #expect(Self.sent(q) == "select=*&visibility=eq.public&or=%28backfill.is.null%2Cbackfill.eq.false%29&did=in.%28did%3Aplc%3Aa%2Cdid%3Aplc%3Ab%2C%22x%2Cy%22%29&order=indexed_at.desc&limit=40")
    }

    @Test func theBlockExclusionBothWays() {
        let viewer = "did:plc:viewer"
        let q = PostgRESTQuery("trackerapp_block_records").select("did,subject_did").or("did.eq.\(viewer),subject_did.eq.\(viewer)")
        #expect(q.method == .GET)
        #expect(Self.sent(q) == "select=did%2Csubject_did&or=%28did.eq.did%3Aplc%3Aviewer%2Csubject_did.eq.did%3Aplc%3Aviewer%29")
    }

    @Test func theRelationshipCountIsAHeadThatCounts() {
        let q = PostgRESTQuery("trackerapp_follow_records").select("*", count: .exact, head: true)
            .eq("did", "did:plc:viewer").eq("subject_did", "did:plc:o")
        #expect(q.method == .HEAD)
        #expect(q.count == .exact)
        #expect(Self.sent(q) == "select=*&did=eq.did%3Aplc%3Aviewer&subject_did=eq.did%3Aplc%3Ao")
    }

    @Test func discoveryOfTimeTrackersByPopularity() {
        let q = PostgRESTQuery("trackerapp_tracker_discovery")
            .select("uri,did,handle,kind,name,description,icon,unit,save_count,created_at,record")
            .eq("kind", "time").ilike("name", "%read%")
            .order("save_count", ascending: false).order("created_at", ascending: false).limit(60)
        #expect(q.method == .GET)
        #expect(Self.sent(q) == "select=uri%2Cdid%2Chandle%2Ckind%2Cname%2Cdescription%2Cicon%2Cunit%2Csave_count%2Ccreated_at%2Crecord&kind=eq.time&name=ilike.%25read%25&order=save_count.desc%2Ccreated_at.desc&limit=60")
    }

    @Test func aLevelAsOneRow() {
        let q = PostgRESTQuery("trackerapp_levels").select("did,handle,xp,equipped_badge").eq("did", "did:plc:viewer").maybeSingle()
        #expect(q.method == .GET)
        #expect(q.isMaybeSingle)
        #expect(Self.sent(q) == "select=did%2Chandle%2Cxp%2Cequipped_badge&did=eq.did%3Aplc%3Aviewer")
    }

    @Test func upcomingChallenges() {
        let q = PostgRESTQuery("trackerapp_challenge_records").select("uri,did,handle,name,start_date,end_date,visibility,record")
            .eq("visibility", "public").gt("start_date", "2026-10-18T19:20:00.000Z")
            .order("start_date", ascending: true).limit(24)
        #expect(q.method == .GET)
        #expect(Self.sent(q) == "select=uri%2Cdid%2Chandle%2Cname%2Cstart_date%2Cend_date%2Cvisibility%2Crecord&visibility=eq.public&start_date=gt.2026-10-18T19%3A20%3A00.000Z&order=start_date.asc&limit=24")
    }

    /// 03 §5.4: every request carries the anon key twice and the schema;
    /// a count adds `Prefer`.
    @Test func theHeadersOfAReadAndOfACount() throws {
        let client = try #require(AppViewClientTests.client(MockTransport()))
        let url = try #require(URL(string: "https://appview.supabase.test/rest/v1/t"))
        let read = client.request(for: PostgRESTQuery("t").select("did"), url: url, attempt: 0)
        #expect(read.headers == ["apikey": "anon", "Authorization": "Bearer anon", "Accept-Profile": "trackerapp"])
        #expect(read.method == .GET && read.body == nil)
        let count = client.request(for: PostgRESTQuery("t").select("*", count: .exact, head: true), url: url, attempt: 0)
        #expect(count.headers == ["apikey": "anon", "Authorization": "Bearer anon", "Accept-Profile": "trackerapp", "Prefer": "count=exact"])
        #expect(count.method == .HEAD && count.body == nil)
        let retry = client.request(for: PostgRESTQuery("t").select("did"), url: url, attempt: 2)
        #expect(retry.headers["X-Retry-Count"] == "2")
    }

    // MARK: The rules

    /// select() drops JS whitespace outside double quotes, and keeps
    /// what JS does not call whitespace (U+0085, U+200B).
    @Test func selectDropsWhitespaceOutsideQuotes() {
        #expect(PostgRESTQuery("t").select(" did ,\thandle\n").params == [QueryParam(name: "select", value: "did,handle")])
        #expect(PostgRESTQuery("t").select("\"my col\", other").params == [QueryParam(name: "select", value: "\"my col\",other")])
        #expect(PostgRESTQuery("t").select("a\u{A0}b\u{3000}c\u{FEFF}d\u{2028}e").params.first?.value == "abcde")
        #expect(PostgRESTQuery("t").select("a\u{85}b,c\u{200B}d").params.first?.value == "a\u{85}b,c\u{200B}d")
        #expect(PostgRESTQuery("t").select("a, \"b c, d e").params.first?.value == "a,\"b c, d e")
        #expect(PostgRESTQuery("t").select().queryString == "select=*")
        #expect(PostgRESTQuery("t").select("").queryString == "select=")
    }

    /// `select`, `order` and `limit` set their pair where it first stood;
    /// filters append.
    @Test func orderAndLimitAreSetInPlace() {
        let q = PostgRESTQuery("t").select("*").limit(5).order("a").eq("did", "x").limit(10).order("b", ascending: false)
        #expect(q.queryString == "select=*&limit=10&order=a.asc%2Cb.desc&did=eq.x")
        let again = PostgRESTQuery("t").select("did").eq("x", "1").select("uri, cid")
        #expect(again.queryString == "select=uri%2Ccid&x=eq.1")
    }

    /// A filter on a column named like the builder's own keys: `set` takes
    /// the first pair of the name, joins after its value, and drops the rest.
    @Test func aFilterOnAColumnNamedOrder() {
        let q = PostgRESTQuery("t").select("*").eq("order", "x").eq("did", "y").eq("order", "z").order("c")
        #expect(q.params == [QueryParam(name: "select", value: "*"), QueryParam(name: "order", value: "eq.x,c.asc"), QueryParam(name: "did", value: "eq.y")])
        let limits = PostgRESTQuery("t").select("*").eq("limit", "3").eq("limit", "4").limit(7)
        #expect(limits.queryString == "select=*&limit=7")
    }

    @Test func orAppendsAPairEachTime() {
        let q = PostgRESTQuery("t").select("*").or("a.eq.1").or("b.eq.2")
        #expect(q.queryString == "select=*&or=%28a.eq.1%29&or=%28b.eq.2%29")
        #expect(PostgRESTQuery("t").or("").queryString == "or=%28%29")
    }

    /// in() drops repeats by code unit, keeping the first where it was, and
    /// quotes a value holding `,`, `(` or `)`, never escaping a `"`.
    @Test func inDeDuplicatesAndQuotes() {
        let q = PostgRESTQuery("t").in("did", ["b", "a", "b", "a,b", "(x)", "p)q", "\"q\"", "", "a"])
        #expect(q.params == [QueryParam(name: "did", value: "in.(b,a,\"a,b\",\"(x)\",\"p)q\",\"q\",)")])
        let spellings = PostgRESTQuery("t").in("name", ["é", "e\u{301}", "é", "K", "\u{212A}", "K"])
        #expect(spellings.queryString == "name=in.%28%C3%A9%2Ce%CC%81%2CK%2C%E2%84%AA%29")
        #expect(PostgRESTQuery("t").in("did", []).queryString == "did=in.%28%29")
    }

    @Test func theOtherFilters() {
        let q = PostgRESTQuery("t").gt("a", "1").gte("b", "2").lt("c", "3").lte("d", "4").ilike("e", "*x y*").not("f", "is", "null")
        #expect(q.queryString == "a=gt.1&b=gte.2&c=lt.3&d=lte.4&e=ilike.*x+y*&f=not.is.null")
    }

    /// Form encoding: a space is "+", "+" is `%2B`, and only `*-._` and
    /// letters and digits are left as they are.
    @Test func valuesAreFormEncoded() {
        let q = PostgRESTQuery("t").eq("a b", "c++ a&b=d#e?f/g~!'()").eq("é", "日本 🏃")
        #expect(q.queryString == "a+b=eq.c%2B%2B+a%26b%3Dd%23e%3Ff%2Fg%7E%21%27%28%29&%C3%A9=eq.%E6%97%A5%E6%9C%AC+%F0%9F%8F%83")
    }

    @Test func maybeSingleAndHeadChangeNoParameter() {
        let plain = PostgRESTQuery("t").select("did").eq("did", "x")
        #expect(plain.maybeSingle().queryString == plain.queryString)
        #expect(plain.maybeSingle().isMaybeSingle && !plain.isMaybeSingle)
        let head = PostgRESTQuery("t").select("did", head: true)
        #expect(head.queryString == "select=did" && head.method == .HEAD && head.count == nil)
        #expect(plain.method == .GET)
        #expect(PostgRESTQuery("t").queryString.isEmpty)
    }

    /// A later select keeps a count or a HEAD an earlier one asked for.
    @Test func aCountOrAHeadOnceAskedStays() {
        let q = PostgRESTQuery("t").select("*", count: .exact, head: true).select("did")
        #expect(q.count == .exact && q.method == .HEAD && q.queryString == "select=did")
    }

    /// A query is a value: a call returns a new one and leaves the first
    /// alone. Two are equal only when they send the same bytes.
    @Test func queriesAreValuesComparedByBytes() {
        let base = PostgRESTQuery("t").select("did")
        _ = base.eq("did", "x").limit(3)
        #expect(base.queryString == "select=did")
        #expect(base.eq("a", "é") == base.eq("a", "é"))
        #expect(base.eq("a", "é").hashValue == base.eq("a", "é").hashValue)
        #expect(base.eq("a", "é") != base.eq("a", "e\u{301}"))
        #expect(PostgRESTQuery("é") != PostgRESTQuery("e\u{301}"))
        #expect(base != base.maybeSingle())
        #expect(base != base.select("did", count: .exact))
        #expect(QueryParam(name: "K", value: "") != QueryParam(name: "\u{212A}", value: ""))
    }

    // MARK: Against supabase-js

    /// The fixture was written by the postgrest-js 03 §5.4's strings came
    /// from; a bump shows here before anywhere else.
    @Test func theFixtureIsFromTheVersionTheSpecNames() throws {
        let fixture = try PostgRESTFixture.load()
        #expect(fixture.versions.postgrestJs == "2.108.2")
        #expect(fixture.versions.supabaseJs == "2.108.2")
        #expect(fixture.schema == AppConfig(backendURL: nil, supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil).supabaseSchema)
    }

    @Test func everyQueryIsSentAsTheWebSendsIt() throws {
        let fixture = try PostgRESTFixture.load()
        let client = try #require(fixture.client(MockTransport()))
        var rows = Mismatches()
        for row in fixture.queries {
            let name = row.name ?? "\(row.table) \(row.steps)"
            let q = try PostgRESTFixture.query(row.table, row.steps)
            rows.check(q.method.rawValue, row.method, "\(name) method")
            let url = client.url(for: q)
            rows.checkText(url?.absoluteString, row.url, "\(name) url")
            let query = row.url.split(separator: "?", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
            rows.checkText(q.queryString, query, "\(name) query")
            if let url {
                let request = client.request(for: q, url: url, attempt: 0)
                rows.check(PostgRESTFixture.lowercased(request.headers), row.headers, "\(name) headers")
                rows.check(request.body, nil, "\(name) body")
            }
        }
        rows.report("js-postgrest queries")
    }
}

/// `js-postgrest.json` (PostgRESTQueryTests, AppViewClientTests): what the
/// web's supabase-js sent and answered.
struct PostgRESTFixture: Decodable {
    var versions: Versions
    var supabaseURL: String
    var anonKey: String
    var schema: String
    var bases: [Base]
    var queries: [Query]
    var responses: [Response]

    struct Versions: Decodable { var postgrestJs: String; var supabaseJs: String }
    struct Base: Decodable { var url: String; var request: String?; var threw: String? }

    struct Query: Decodable {
        var name: String?
        var table: String
        var steps: [[JSONValue]]
        var method: String
        var url: String
        var headers: [String: String]
    }

    struct Response: Decodable {
        var name: String?
        var table: String
        var steps: [[JSONValue]]
        var answers: [Answer]
        var requests: [Request]
        var delays: [Int]
        var result: Result
    }

    struct Answer: Decodable {
        var status: Int?
        var headers: [String: String]?
        var body: String?
        /// "fetch" (no answer) or "abort".
        var `throws`: String?
    }

    struct Request: Decodable { var method: String; var retry: String? }

    struct Result: Decodable {
        var data: JSONValue?
        /// The JS `error` as it was: any JSON.
        var error: JSONValue?
        /// A number, null, or "NaN".
        var count: JSONValue?
        var status: Int
    }

    struct BadStep: Error, CustomStringConvertible {
        var step: [JSONValue]
        var description: String { "a step the suite cannot replay: \(step)" }
    }

    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_POSTGREST_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func load() throws -> PostgRESTFixture {
        guard let override else { return try JSCoreFixture.load("js-postgrest") }
        let url = URL(fileURLWithPath: override).appendingPathComponent("js-postgrest.json")
        return try JSONDecoder().decode(PostgRESTFixture.self, from: Data(contentsOf: url))
    }

    /// A client made as every row's was, over `transport`.
    func client(_ transport: MockTransport, sleeps: SleepLog = SleepLog()) -> AppViewClient? {
        AppViewClient(config: AppConfig(backendURL: nil, supabaseURL: URL(string: supabaseURL), supabaseAnonKey: anonKey, webAppURL: nil),
                      transport: transport, sleep: { await sleeps.sleep($0) })
    }

    /// The query the row's builder calls make.
    static func query(_ table: String, _ steps: [[JSONValue]]) throws -> PostgRESTQuery {
        var q = PostgRESTQuery(table)
        for step in steps {
            let args = Array(step.dropFirst())
            func text(_ i: Int) throws -> String {
                guard i < args.count, let value = args[i].stringValue else { throw BadStep(step: step) }
                return value
            }
            switch step.first?.stringValue {
            case "select":
                let options = args.count > 1 ? args[1].objectValue : nil
                let count = try options?["count"].map { value -> PostgRESTCount in
                    guard let raw = value.stringValue, let count = PostgRESTCount(rawValue: raw) else { throw BadStep(step: step) }
                    return count
                }
                q = q.select(args.isEmpty ? "*" : try text(0), count: count, head: options?["head"]?.boolValue ?? false)
            case "eq": q = q.eq(try text(0), try text(1))
            case "gt": q = q.gt(try text(0), try text(1))
            case "gte": q = q.gte(try text(0), try text(1))
            case "lt": q = q.lt(try text(0), try text(1))
            case "lte": q = q.lte(try text(0), try text(1))
            case "ilike": q = q.ilike(try text(0), try text(1))
            case "in":
                guard args.count > 1, let values = args[1].arrayValue else { throw BadStep(step: step) }
                q = q.in(try text(0), try values.map { value in
                    guard let item = value.stringValue else { throw BadStep(step: step) }
                    return item
                })
            case "not": q = q.not(try text(0), try text(1), try text(2))
            case "or": q = q.or(try text(0))
            case "order":
                guard args.count > 1, let ascending = args[1].boolValue else { throw BadStep(step: step) }
                q = q.order(try text(0), ascending: ascending)
            case "limit":
                guard let n = args.first?.intValue else { throw BadStep(step: step) }
                q = q.limit(n)
            case "maybeSingle": q = q.maybeSingle()
            default: throw BadStep(step: step)
            }
        }
        return q
    }

    /// Header names lowercased, as the web's `Headers` hands them over.
    static func lowercased(_ headers: [String: String]) -> [String: String] {
        Dictionary(headers.map { (JSText.lowercased($0.key), $0.value) }, uniquingKeysWith: { first, _ in first })
    }
}
