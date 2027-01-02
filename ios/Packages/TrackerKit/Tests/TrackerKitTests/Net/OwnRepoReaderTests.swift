// 03-services.md §3.5a (`scripts/check-services.mjs`, "the repo straight from
// your host"): an account's own public records read off its host, in ranges
// where the host's cursors are its keys, and through the backend wherever the
// host's answer isn't one.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct OwnRepoReaderTests {
    static let me = "did:plc:me", ns = "app.ethogram", origin = "https://host.test"

    /// What a server answers: its method and its query.
    typealias Server = @Sendable (String, [String: String]) async throws -> HTTPResponse

    /// A reader of one host over one backend, and what each was asked.
    final class Rig: Sendable {
        private struct State {
            var host: Server, backend: Server
            var asked: [String] = []
            var out = 0, most = 0
            var signedIn = true
        }

        let net: MockTransport
        let reader: OwnRepoReader
        private let box: Box

        init(host: @escaping Server, backend: @escaping Server = OwnRepoReaderTests.never) {
            let box = Box(State(host: host, backend: backend))
            self.box = box
            net = MockTransport { request in
                let (method, query) = (request.url.lastPathComponent, request.query)
                let server = box.ask("host", method, query) { $0.host }
                defer { box.over() }
                try await Task.sleep(for: .milliseconds(1))
                return try await server(method, query)
            }
            reader = OwnRepoReader(host: OwnRepoReaderTests.origin, did: OwnRepoReaderTests.me, transport: net,
                                   proxied: Backend(box: box), isSignedIn: { box.isSignedIn }, stands: { true })
        }

        /// What the two servers share.
        private final class Box: Sendable {
            private let state: Mutex<State>
            init(_ initial: sending State) { state = Mutex(initial) }
            func ask(_ who: String, _ method: String, _ query: [String: String], _ server: (State) -> Server) -> Server {
                state.withLock {
                    $0.asked.append([who, method.split(separator: ".").last.map(String.init), query["collection"]?.split(separator: ".").last.map(String.init),
                                     query["cursor"]].compactMap(\.self).joined(separator: " "))
                    $0.out += 1
                    $0.most = max($0.most, $0.out)
                    return server($0)
                }
            }
            func over() { state.withLock { $0.out -= 1 } }
            var isSignedIn: Bool { state.withLock { $0.signedIn } }
            func change(_ body: (inout State) -> Void) { state.withLock { body(&$0) } }
            var most: Int { state.withLock { $0.most } }
            func takeAsked() -> [String] { state.withLock { s in defer { s.asked = [] }; return s.asked } }
        }

        private struct Backend: RepoAgent {
            let box: Box
            func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue {
                let query = Dictionary(uniqueKeysWithValues: params.compactMap { name, value in value.map { (name, $0.text) } })
                let server = box.ask("backend", nsid, query) { $0.backend }
                defer { box.over() }
                let answer = try await server(nsid, query)
                let said = try answer.json()
                guard answer.ok else { throw XRPCError(status: answer.status, code: said.objectValue?["error"]?.stringValue, message: "no") }
                return said
            }
            func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON { .null }
            func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue { .null }
            func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue { .null }
        }

        func set(host: Server? = nil, backend: Server? = nil, signedIn: Bool? = nil) {
            box.change {
                if let host { $0.host = host }
                if let backend { $0.backend = backend }
                if let signedIn { $0.signedIn = signedIn }
            }
        }
        /// What was asked since the last time.
        func asked() -> [String] { box.takeAsked() }
        /// The most questions out at once.
        var most: Int { box.most }

        /// The services' own reads through it.
        func trackers(now: Date = OwnRepoReaderTests.now) -> TrackerService {
            TrackerService(agent: reader, ids: SequenceIDSource(), clock: FixedStoreClock(now: now, timeZone: .gmt, locale: Locale(identifier: "en_GB")))
        }
    }

    static let now = JSEpoch.date(ms: 1_792_351_200_000)
    static let never: Server = { method, query in
        Issue.record("asked for nothing: \(method) \(query)")
        return HTTPResponse(status: 500)
    }

    // MARK: Servers

    static func row(_ collection: String, _ rkey: String, _ value: JSONObject = ["createdAt": "2026-10-01T10:00:00.000Z"]) -> JSONValue {
        ["uri": .string("at://\(me)/\(ns).\(collection)/\(rkey)"), "cid": .string("cid-\(rkey)"), "value": .object(value)]
    }
    static func key(_ row: JSONValue) -> String { row.objectValue?["uri"]?.stringValue?.split(separator: "/").last.map(String.init) ?? "" }
    static func json(_ value: JSONValue, _ status: Int = 200) -> HTTPResponse {
        HTTPResponse(status: status, headers: ["content-type": "application/json"], body: try! TrackerJSON.encode(value))
    }

    /// As a PDS lists: newest key first, a cursor the last key given, and one
    /// on the last page too while it has a row.
    static func paged(_ rows: [JSONValue], _ size: Int = 100) -> Server {
        let all = rows.map { (key: key($0), row: $0) }.sorted { $1.key.utf8.lexicographicallyPrecedes($0.key.utf8) }
        return { method, query in
            let under = "at://\(me)/\(query["collection"] ?? "")/"
            let of = all.filter { $0.row.objectValue?["uri"]?.stringValue?.hasPrefix(under) == true }
            if method.hasSuffix("getRecord") {
                return of.first { $0.key == query["rkey"] }.map { json($0.row) }
                    ?? json(["error": "RecordNotFound", "message": "Could not locate record"], 400)
            }
            let page = of.filter { row in query["cursor"].map { row.key.utf8.lexicographicallyPrecedes($0.utf8) } ?? true }.prefix(min(size, Int(query["limit"] ?? "") ?? size))
            var out: JSONObject = ["records": .array(page.map(\.row))]
            out["cursor"] = page.last.map { .string($0.key) }
            return json(.object(out))
        }
    }

    /// What isn't the page that was asked for.
    static let oddAnswers: [(String, Server)] = [
        ("no answer", { _, _ in throw URLError(.cannotConnectToHost) }),
        ("one that never comes", { _, _ in throw URLError(.timedOut) }),
        ("a page of HTML", { _, _ in HTTPResponse(status: 200, headers: ["content-type": "text/html"], body: Data("<html>Sign in</html>".utf8)) }),
        ("too many requests", { _, _ in json(["error": "RateLimitExceeded"], 429) }),
        ("a server error", { _, _ in HTTPResponse(status: 502) }),
        ("a repo it doesn't have", { _, _ in json(["error": "InvalidRequest", "message": "Could not find repo"], 400) }),
        ("no list", { _, _ in json([:]) }),
        ("no records in it", { _, _ in json(["records": .null]) }),
        ("someone else's records", { _, query in
            json(["records": [["uri": .string("at://did:plc:b/\(query["collection"] ?? "")/a"), "cid": "c", "value": [:]]]])
        }),
        ("another collection's", { _, _ in json(["records": [row("like", "a")]]) }),
        ("a row with no value", { _, query in json(["records": [["uri": .string("at://\(me)/\(query["collection"] ?? "")/a"), "cid": "c"]]]) }),
        ("a cursor that isn't text", { _, query in json(["records": [], "cursor": 7]) }),
    ]

    // MARK: A page at a time

    @Test func theHostAnswersAndTheBackendIsNotAsked() async throws {
        let rig = Rig(host: Self.paged([Self.row("number", "aaa"), Self.row("number", "bbb"), Self.row("preferences", "self", ["theme": "dark"])]))
        let trackers = rig.trackers()
        #expect(try await trackers.loadTrackers(did: Self.me, substrate: .number).map(\.rkey) == ["bbb", "aaa"])
        #expect(try await trackers.loadFolders(did: Self.me).isEmpty)
        #expect(try await trackers.loadSingleton(did: Self.me, collection: "\(Self.ns).preferences")?.value == ["theme": "dark"])
        #expect(rig.asked() == ["host listRecords number", "host listRecords number aaa", "host listRecords folder", "host getRecord preferences"])
        // Anyone could have asked: no token, and no header of ours.
        #expect(rig.net.requests.allSatisfy { $0.headers.isEmpty && $0.method == .GET && $0.url.absoluteString.hasPrefix(Self.origin + "/xrpc/") })
        #expect(rig.net.requests.allSatisfy { $0.idle == 10 && $0.timeout == 40 })
        // There is no such record, in the host's own words: nobody else is asked.
        #expect(try await trackers.loadSingleton(did: Self.me, collection: "\(Self.ns).profile") == nil)
        #expect(rig.asked() == ["host getRecord profile"])
    }

    /// The person's own title and note come whole: cut short here, the next
    /// edit would write them back short. Other people's are (`foreign`).
    @Test func aRecordComesAsItWasWritten() async throws {
        let value: JSONObject = ["title": .string(String(repeating: "é", count: 40_000)), "note": .string(String(repeating: "n", count: 200_000)),
                                 "members": .array(Array(repeating: "at://x/y/z", count: 3000)), "unknown": ["deep": [1, 2, [3, .null]]]]
        let rig = Rig(host: Self.paged([Self.row("list", "a", value), Self.row("preferences", "self", value)]))
        #expect(try await rig.trackers().loadTrackers(did: Self.me, substrate: .list).first?.value == value)
        #expect(try await rig.trackers().loadSingleton(did: Self.me, collection: "\(Self.ns).preferences")?.value == value)
    }

    @Test func onlyOneReadsAreAskedOfTheHost() async throws {
        let rig = Rig(host: Self.never, backend: { _, _ in Self.json(["ok": true]) })
        // Someone else's repo, a method it isn't for, a call through a service.
        _ = try await rig.reader.query("com.atproto.repo.listRecords", params: [("repo", .string("did:plc:b")), ("collection", .string("a.b.c"))], atprotoProxy: nil)
        _ = try await rig.reader.query("com.atproto.repo.describeRepo", params: [("repo", .string(Self.me))], atprotoProxy: nil)
        _ = try await rig.reader.query("com.atproto.space.listRecords", params: [("repo", .string(Self.me)), ("collection", .string("a.b.c"))], atprotoProxy: nil)
        _ = try await rig.reader.query("com.atproto.repo.listRecords", params: [("repo", .string(Self.me)), ("collection", .string("a.b.c"))], atprotoProxy: "did:web:x#y")
        #expect(rig.asked().allSatisfy { $0.hasPrefix("backend") })
    }

    @Test func whatIsNotAnAnswerIsAskedOnceThenOfTheBackendForTheRestOfThatLoad() async throws {
        let rows = [Self.row("number", "aaa"), Self.row("number", "bbb"), Self.row("folder", "ccc")]
        for (what, odd) in Self.oddAnswers {
            let rig = Rig(host: odd, backend: Self.paged(rows)), trackers = rig.trackers()
            #expect(try await trackers.loadTrackers(did: Self.me, substrate: .number).count == 2, "\(what)")
            #expect(try await trackers.loadFolders(did: Self.me).count == 1)
            #expect(rig.asked() == ["host listRecords number", "backend listRecords number", "backend listRecords number aaa",
                                    "backend listRecords folder", "backend listRecords folder ccc"], "\(what)")
            // Nor an answer from the backend: a failed read, never none.
            rig.set(backend: { _, _ in Self.json(["error": "InternalServerError"], 500) })
            await #expect(throws: XRPCError.self, "\(what)") { try await trackers.loadFolders(did: Self.me) }
            // Half way through a list, from where it was.
            let half = Rig(host: { method, query in query["cursor"] == nil ? try await Self.paged(rows, 1)(method, query) : try await odd(method, query) },
                           backend: Self.paged(rows, 1))
            #expect(try await half.trackers().loadTrackers(did: Self.me, substrate: .number).map(\.rkey) == ["bbb", "aaa"], "\(what), after the first page")
            #expect(half.asked().filter { $0.hasPrefix("host") }.count == 2)
        }
    }

    @Test func aRecordThatIsNotTheOneAskedForIsNotBelieved() async throws {
        let others: [(String, Server)] = [
            ("another record", { _, _ in Self.json(Self.row("preferences", "other", ["theme": "dark"])) }),
            ("one with no value", { _, _ in Self.json(["uri": .string("at://\(Self.me)/\(Self.ns).preferences/self")]) }),
            // A server in front of the host says 404 too, while it is away.
            ("a 404 that doesn't say", { _, _ in Self.json(["message": "Not found"], 404) }),
        ]
        for (what, odd) in Self.oddAnswers + others {
            let rig = Rig(host: odd, backend: Self.paged([Self.row("preferences", "self", ["theme": "light"])]))
            let read = try await rig.trackers().loadSingleton(did: Self.me, collection: "\(Self.ns).preferences")
            #expect(read?.value == ["theme": "light"], "\(what)")
            #expect(rig.asked() == ["host getRecord preferences", "backend getRecord preferences"], "\(what)")
        }
    }

    @Test func aShortPageIsNotTheEndAndCursorsThatGoRoundFailIt() async throws {
        let rig = Rig(host: Self.paged((0 ..< 7).map { Self.row("number", "k\($0)") }, 3))
        #expect(try await rig.trackers().loadTrackers(did: Self.me, substrate: .number).count == 7)
        #expect(rig.asked().count == 4, "up to the page with nothing after it")
        rig.set(host: { _, _ in Self.json(["records": [Self.row("number", "k1")], "cursor": "k1"]) })
        await #expect(throws: XRPCError(status: nil, code: nil, message: "The list goes in a circle")) {
            try await rig.trackers().loadTrackers(did: Self.me, substrate: .number)
        }
    }

    @Test func aLoadOfAnAccountLeftAsksNothingMore() async throws {
        let rig = Rig(host: Self.paged([Self.row("folder", "a")]))
        rig.set(signedIn: false)
        await #expect(throws: XRPCError.notAuthenticated) { try await rig.trackers().loadFolders(did: Self.me) }
        #expect(rig.asked().isEmpty)
    }

    // MARK: In ranges

    /// Number days (a hash), and sessions and notes (TIDs) over two years, some
    /// of them keyed by the very letter a range starts at.
    static let many: [JSONValue] = {
        let letters = Array("234567abcdefghijklmnopqrstuvwxyz")
        var seed = 7
        func next() -> Int { seed = (seed * 48271) % 2_147_483_647; return seed }
        var keys: Set<String> = ["v", "j", "f", "5"]
        for _ in 0 ..< 1100 { keys.insert(String((0 ..< 13).map { _ in letters[next() % 32] })) }
        for i in 0 ..< 700 { keys.insert(tidFrom(micros: (JSEpoch.ms(now) - i * 95_040_000) * 1000)!) }
        return keys.enumerated().map { n, key in
            row("entry", key, ["tracker": .string("at://\(me)/\(ns).number/water"), "date": "2026-10-01", "createdAt": "2026-10-01T10:00:00.000Z", "n": .int(n)])
        }
    }()
    static let walk = many.map(key).sorted { $1.utf8.lexicographicallyPrecedes($0.utf8) }

    /// The entries a load gets, in the order they came: all of one day and one
    /// stamp, so nothing sorts them again.
    static func entries(_ rig: Rig) async throws -> [String] {
        try await rig.trackers().loadEntriesByTracker(did: me).values.flatMap { $0 }.map(\.rkey)
    }

    @Test func aLongListIsReadInRangesSideBySide() async throws {
        let plain = Self.many.count / 100 + 2
        let rig = Rig(host: Self.paged(Self.many))
        let sorted = try await rig.trackers().loadOwnCollection(did: Self.me, collection: "\(Self.ns).entry").inEntryOrder().map(\.rkey)
        let walked = rig.asked()
        #expect(walked.count <= plain && rig.most == 1, "without cuts, a page at a time")
        #expect(try await Self.entries(rig) == sorted, "the same rows in the same order")
        #expect(rig.most > 5)
        #expect(rig.asked().count <= plain + 12)
        // The list itself, as a walk gives it.
        let whole = try await rig.reader.listInRanges(repo: Self.me, collection: "\(Self.ns).entry") { OwnReadCuts.entries(now: Self.now) }
        #expect(whole?.records.map { String($0.uri.split(separator: "/").last ?? "") } == Self.walk)
        #expect(whole?.cursor == nil)
        // A first page that isn't full is no proof: walked.
        let short = Rig(host: Self.paged(Self.many, 37))
        #expect(try await Self.entries(short).count == Self.many.count)
        #expect(short.most == 1)
        // Short pages after a full one are.
        let count = Counter()
        let later = Rig(host: { method, query in try await Self.paged(Self.many, count.next() == 1 ? 100 : 37)(method, query) })
        #expect(try await Self.entries(later) == sorted)
        #expect(later.most > 5)
        // A page or less asks for nothing more than it did.
        let few = Rig(host: Self.paged(Array(Self.many.prefix(60))))
        #expect(try await Self.entries(few).count == 60)
        #expect(few.asked().count == 2 && few.most == 1)
    }

    final class Counter: Sendable {
        private let n = Mutex(0)
        func next() -> Int { n.withLock { $0 += 1; return $0 } }
    }

    @Test func aHostWhoseCursorsAreNotKeysIsWalkedAndNeverReadShort() async throws {
        let real = Self.paged(Self.many), known = Set(Self.walk)
        // Newest made first, as some hosts list; a cursor names a row or a time.
        let made = Self.many.enumerated().sorted { ($0.offset * 7919) % Self.many.count > ($1.offset * 7919) % Self.many.count }.map(\.element)
        func byTime(_ cursorOf: @escaping @Sendable (Int) -> String, _ from: @escaping @Sendable (String) -> Int) -> Server {
            { _, query in
                let at = query["cursor"].map(from) ?? 0, rows = made.dropFirst(at).prefix(100)
                var out: JSONObject = ["records": .array(Array(rows))]
                if !rows.isEmpty { out["cursor"] = .string(cursorOf(at + rows.count)) }
                return Self.json(.object(out))
            }
        }
        func changed(_ nth: Int, _ change: @escaping @Sendable (JSONObject, [String: String]) async throws -> HTTPResponse) -> Server {
            let n = Counter()
            return { method, query in
                let answer = try await real(method, query)
                return n.next() == nth ? try await change(answer.json().objectValue!, query) : answer
            }
        }
        let list = "com.atproto.repo.listRecords", collection = ["collection": "\(Self.ns).entry", "limit": "100"]
        let hosts: [(String, Server)] = [
            ("a place in the list for a cursor", byTime({ "n\($0)" }, { Int($0.dropFirst())! })),
            ("made first, its last key for a cursor", byTime({ Self.key(made[$0 - 1]) }, { cursor in made.firstIndex { Self.key($0) == cursor }.map { $0 + 1 } ?? 0 })),
            ("keys, and nothing below one it doesn't hold", { method, query in
                query["cursor"].map(known.contains) == false ? Self.json(["records": []]) : try await real(method, query)
            }),
            ("keys, and the top of the list for one it doesn't hold", { method, query in
                var query = query
                if query["cursor"].map(known.contains) == false { query["cursor"] = nil }
                return try await real(method, query)
            }),
            ("keys, and the next row but one for one it doesn't hold", { method, query in
                guard let cursor = query["cursor"], !known.contains(cursor),
                      let next = Self.walk.first(where: { $0.utf8.lexicographicallyPrecedes(cursor.utf8) }) else { return try await real(method, query) }
                return try await Self.paged(Self.many.filter { Self.key($0) != next })(method, query)
            }),
            ("a page out of order", changed(16) { page, _ in
                var page = page, rows = page["records"]!.arrayValue!
                rows.swapAt(0, 1)
                page["records"] = .array(rows)
                return Self.json(.object(page))
            }),
            ("the top of the list again, part way down", changed(16) { _, _ in try await real(list, collection) }),
            ("a cursor that isn't its last row", changed(15) { page, _ in Self.json(.object(page.merging(["cursor": "zzz"]) { $1 })) }),
        ]
        for (what, host) in hosts {
            let got = try await Self.entries(Rig(host: host))
            #expect(got.sorted() == Self.walk.sorted(), "\(what): \(got.count) of \(Self.many.count), each once")
        }
    }

    @Test func aHostThatStopsAnsweringHalfWayIsReadFromTheStartThroughTheBackend() async throws {
        let real = Self.paged(Self.many)
        for (what, odd) in Self.oddAnswers {
            let n = Counter()
            let host: Server = { method, query in n.next() > 5 ? try await odd(method, query) : try await real(method, query) }
            let rig = Rig(host: host, backend: real)
            #expect(try await Self.entries(rig).sorted() == Self.walk.sorted(), "\(what)")
            #expect(rig.asked().filter { $0.hasPrefix("backend") }.count == Self.many.count / 100 + 2, "\(what): a whole walk of its own")
            let neither = Rig(host: odd, backend: { _, _ in Self.json(["error": "InternalServerError"], 500) })
            await #expect(throws: XRPCError.self, "\(what), nor the backend: a failed read") { try await Self.entries(neither) }
        }
        // Signed out with the ranges out.
        let out = Rig(host: real), n = Counter()
        out.set(host: { [weak out] method, query in
            if n.next() == 5 { out?.set(signedIn: false) }
            return try await real(method, query)
        })
        await #expect(throws: XRPCError.notAuthenticated) { try await Self.entries(out) }
        #expect(out.asked().count < 15)
    }

    @Test func occurrencesAreCutByEachCheckinAndItsAge() async throws {
        func day(_ back: Int) -> String { String(ISOTime.string(JSEpoch.date(ms: JSEpoch.ms(Self.now) - back * 86_400_000)).prefix(10)) }
        let rows = ["evening", "morning", "mood-sample", "gone"].flatMap { id in
            (0 ..< 420).map { Self.row("checkin", "\(id)-\(day($0))-1", ["date": .string(day($0)), "startedAt": .string("\(day($0))T08:00:00.000Z")]) }
        }
        let setup: JSONObject = ["checkins": [["id": "evening"], ["id": "morning"], ["id": "mood-sample"], [:], .null]]
        for (what, given) in [("the setup", setup), ("none made, or one that didn't read", nil)] as [(String, JSONObject?)] {
            let rig = Rig(host: Self.paged(rows))
            let list = try await rig.trackers().loadCheckinRecords(did: Self.me) { given }
            #expect(list.count == rows.count && Set(list.map(\.rkey)).count == rows.count, "\(what)")
            #expect(list.first?.value["date"] == .string(day(419)) && list.last?.value["date"] == .string(day(0)))
            #expect((rig.most > 1) == (given != nil), "\(what)")
        }
        #expect(OwnReadCuts.occurrences(setup: ["checkins": [["id": "a"]]], now: Self.now) == ["a-2026-10-19", "a-2026-04-21", "a-2025-10-18", "a-2024-10-18"])
    }
}

private extension HTTPRequest {
    var query: [String: String] {
        Dictionary((URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { $1 }
    }
}
