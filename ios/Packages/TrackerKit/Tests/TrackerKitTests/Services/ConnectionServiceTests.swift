import Foundation
import Synchronization
import Testing
import TrackerKit

/// services/connectionService.js over a repo kept in memory
/// (`FakeRepoAgent`): 03 §5.7's vectors, and `ConnectionPreview` and
/// `SampleFields`, which unit 2e declared ahead of the service (00 §3.7).
/// The differential cases at the foot run the service against
/// `js-services-post-connection.json`, the web's own module over a script.
@Suite struct ConnectionServiceTests {
    static let did = "did:plc:x"
    static let posts = "app.bsky.feed.post"
    static let list = "com.atproto.repo.listRecords"
    static let london = TimeZone(identifier: "Europe/London")!
    /// 2026-10-18T19:20:00.000Z, in London (BST).
    static let clock = FixedStoreClock(now: Date(timeIntervalSince1970: 1_792_351_200), timeZone: london, locale: Locale(identifier: "en_US"))

    static func service(_ agent: any RepoAgent) -> ConnectionService {
        ConnectionService(agent: agent, clock: clock)
    }

    /// A listRecords page of `count` rows from `first` on, with a cursor
    /// when one is given.
    static func page(_ first: Int, _ count: Int, cursor: String?) -> JSONValue {
        let rows = (first..<(first + count)).map { n -> JSONValue in
            ["uri": .string("at://\(did)/\(posts)/p\(n)"), "cid": .string("c\(n)"), "value": ["n": .int(n)]]
        }
        var data: JSONObject = ["records": .array(rows)]
        if let cursor { data["cursor"] = .string(cursor) }
        return .object(data)
    }

    // MARK: The values (00 §3.7)

    /// 03 §2.8.3: with no collection chosen a preview is
    /// `{ records: 0, entries: [], capped: false }`; `records` is a count,
    /// and the entries are 05's derived days.
    @Test func aPreviewIsACountItsDaysAndWhetherTheReadWasCut() {
        let none = ConnectionPreview(records: 0, entries: [], capped: false)
        #expect(none.records == 0 && none.entries.isEmpty && !none.capped)

        let days = [SyntheticEntry(date: "2026-10-12", value: 3), SyntheticEntry(date: "2026-10-13", value: 1)]
        var read = ConnectionPreview(records: 4, entries: days, capped: false)
        #expect(read.entries.map(\.rkey) == ["conn-2026-10-12", "conn-2026-10-13"])
        #expect(read != none)
        #expect(read == ConnectionPreview(records: 4, entries: days, capped: false))
        read.capped = true
        #expect(read != ConnectionPreview(records: 4, entries: days, capped: false))
        #expect(Set([none, read, none]).count == 2)
        // What 05 makes of it reads it from here.
        let summary = Connections.summarizePreview(read, ConnectionConfig(raw: ["collection": "app.bsky.feed.post", "metric": "count"]),
                                                   now: JSCoreFixture.london.make(2026, 9, 18, 20, 20), cal: JSCoreFixture.london)
        #expect(summary?.records == 4)
        #expect(summary?.capped == true)
        #expect(summary?.days == 2)
    }

    /// 03 §2.8.3: with no collection, and when the read failed, the JS
    /// answers `{ sample: null, fields: [] }`, with no `count`.
    @Test func noSampleIsNoFieldsAndNoCount() {
        let nothing = SampleFields()
        #expect(nothing.sample == nil && nothing.fields.isEmpty && nothing.count == nil)
        #expect(nothing == SampleFields(sample: nil, fields: [], count: nil))

        // A page that was read holds its first record, key order kept, its fields by path, and how many records it had.
        let record = OrderedJSON.object([.init("text", .string("Dry at last")), .init("langs", .array([.string("en")]))])
        let fields = [SamplePath(path: "langs", preview: "[1]", array: true), SamplePath(path: "text", preview: "Dry at last")]
        let page = SampleFields(sample: record, fields: fields, count: 2)
        #expect(page.sample == record)
        #expect(page.fields.map(\.path) == ["langs", "text"])
        #expect(page.count == 2)
        #expect(page != nothing)
        // An empty page is not a failed read: it has a count.
        #expect(SampleFields(count: 0) != nothing)
        // The sample's key order is part of it (05 OQ8: the condition builder lists the paths in that order).
        let turned = OrderedJSON.object([.init("langs", .array([.string("en")])), .init("text", .string("Dry at last"))])
        #expect(SampleFields(sample: turned, fields: fields, count: 2) != page)
        #expect(Set([page, nothing, page]).count == 2)
    }

    // MARK: listForeignRecords (03 §5.7)

    /// 45 pages there, the default cap: exactly 40 requests, each after the
    /// first asking with the cursor the one before gave, and `capped`.
    @Test func aReadStopsAtFortyPagesAndSaysSo() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        for n in 1...45 { agent.answerNext(Self.list, with: Self.page(n, 1, cursor: n < 45 ? "c\(n)" : nil)) }
        let read = try await Self.service(agent).listForeignRecords(did: Self.did, collection: Self.posts)
        let calls = agent.calls(of: Self.list)
        #expect(calls.count == 40)
        #expect(read.capped)
        #expect(read.records == (1...40).map { ["n": .int($0)] })
        #expect(calls.map { $0.params["cursor"] } == [nil] + (1...39).map { "c\($0)" })
        #expect(calls.allSatisfy { $0.params["repo"] == Self.did && $0.params["collection"] == Self.posts && $0.params["limit"] == "100" })
        #expect(calls.first?.query == "repo=did%3Aplc%3Ax&collection=app.bsky.feed.post&limit=100")
        #expect(ConnectionService.page == 100 && ConnectionService.defaultMaxPages == 40)
    }

    /// Three pages there: three requests, all read, not capped.
    @Test func threePagesAreReadWhole() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        for n in 1...250 { agent.seed(["n": .int(n)], collection: Self.posts, rkey: TID.encode(micros: 1_790_000_000_000_000 + UInt64(n), clockId: 0)) }
        let read = try await Self.service(agent).listForeignRecords(did: Self.did, collection: Self.posts)
        #expect(agent.calls(of: Self.list).count == 3)
        #expect(!read.capped)
        // Newest first, as the PDS lists them.
        #expect(read.records.count == 250)
        #expect(read.records.first == ["n": 250] && read.records.last == ["n": 1])
    }

    /// The first page is always read, whatever the cap; a cap the read
    /// reaches with a cursor left is `capped`.
    @Test func aCapOfNoneStillReadsOnePage() async throws {
        for cap in [0, -1, 1] {
            let agent = FakeRepoAgent(did: Self.did)
            agent.answerNext(Self.list, with: Self.page(1, 2, cursor: "c1"))
            let read = try await Self.service(agent).listForeignRecords(did: Self.did, collection: Self.posts, maxPages: cap)
            #expect(agent.calls(of: Self.list).count == 1)
            #expect(read.capped)
            #expect(read.records.count == 2)
        }
        // An empty cursor is none.
        let agent = FakeRepoAgent(did: Self.did)
        agent.answerNext(Self.list, with: Self.page(1, 1, cursor: ""))
        let read = try await Self.service(agent).listForeignRecords(did: Self.did, collection: Self.posts)
        #expect(!read.capped && read.records.count == 1)
    }

    @Test func noCollectionReadsNothing() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        for collection in [nil, ""] as [String?] {
            let read = try await Self.service(agent).listForeignRecords(did: Self.did, collection: collection)
            #expect(read.records.isEmpty && !read.capped)
        }
        #expect(agent.calls.isEmpty)
    }

    /// A row's value as it is, a row with none or no object as `null`, a
    /// failed page failing the read, and what the JS cannot walk throwing.
    @Test func oddPagesAreReadAsTheJSReadsThem() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let service = Self.service(agent)
        agent.answerNext(Self.list, with: ["records": [["uri": "at://a/b/1", "value": ["a": 1]], ["uri": "at://a/b/2"], 5, ["value": "text"], ["value": .null]]])
        #expect(try await service.listForeignRecords(did: Self.did, collection: Self.posts).records == [["a": 1], .null, .null, "text", .null])

        // `records` missing, null or empty: no rows. A string: a row per code point, each with no value.
        for records in [nil, .null, "", 0, false, []] as [JSONValue?] {
            agent.answerNext(Self.list, with: .object(records.map { ["records": $0] } ?? [:]))
            #expect(try await service.listForeignRecords(did: Self.did, collection: Self.posts).records.isEmpty)
        }
        agent.answerNext(Self.list, with: ["records": "é😀"])
        #expect(try await service.listForeignRecords(did: Self.did, collection: Self.posts).records == [.null, .null])

        // A null row, or a records that is no list: the JS throws reading it.
        for records in [[.null], ["value": 1], 5, true] as [JSONValue] {
            agent.answerNext(Self.list, with: ["records": records])
            await #expect(throws: URLError(.badServerResponse)) { try await service.listForeignRecords(did: Self.did, collection: Self.posts) }
        }

        // One failed page fails the whole read, after the pages before it.
        let scripted = try ScriptReplayAgent(row: OrderedJSON(["script": [
            "\(Self.list) \(Self.posts)": [["data": Self.page(1, 1, cursor: "c1")], ["error": ["status": 500, "message": "Internal Server Error"]]],
        ]]))
        await #expect(throws: XRPCError(status: 500, code: nil, message: "Internal Server Error")) {
            try await Self.service(scripted).listForeignRecords(did: Self.did, collection: Self.posts)
        }
        #expect(scripted.calls.count == 2 && scripted.unused.isEmpty)
    }

    // MARK: listRepoCollections (03 §5.7)

    @Test func theCollectionsOrNilWhenTheyCouldNotBeListed() async {
        let agent = FakeRepoAgent(did: Self.did)
        let service = Self.service(agent)
        agent.failNext("com.atproto.repo.describeRepo", with: XRPCError(status: nil, code: nil, message: "offline"))
        #expect(await service.listRepoCollections(did: Self.did) == nil)
        agent.answerNext("com.atproto.repo.describeRepo", with: ["collections": []])
        #expect(await service.listRepoCollections(did: Self.did) == [])
        agent.answerNext("com.atproto.repo.describeRepo", with: ["handle": "x.test"])
        #expect(await service.listRepoCollections(did: Self.did) == [])
        // What the repo holds, as the PDS lists it.
        agent.seed(["text": "hi"], collection: Self.posts, rkey: "3kaaaaaaaaaa2")
        agent.seed(["name": "Run"], collection: "to.atpota.tracker.number", rkey: "3kaaaaaaaaaa2")
        #expect(await service.listRepoCollections(did: Self.did) == [Self.posts, "to.atpota.tracker.number"])
        #expect(agent.calls(of: "com.atproto.repo.describeRepo").map(\.params) == Array(repeating: ["repo": Self.did], count: 4))
    }

    // MARK: previewConnection (03 §5.7)

    @Test func aPreviewWithNoCollectionReadsNothing() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let service = Self.service(agent)
        let none = ConnectionPreview(records: 0, entries: [], capped: false)
        for connection in [nil, ConnectionConfig(raw: [:]), ConnectionConfig(raw: ["collection": "", "metric": "count"]),
                           ConnectionConfig(raw: ["collection": .null])] as [ConnectionConfig?] {
            #expect(try await service.previewConnection(did: Self.did, connection: connection) == none)
        }
        #expect(agent.calls.isEmpty)
    }

    /// `connection.collection` read as the JS reads it: any truthy value,
    /// sent as its text, as the proxy sends the JS's.
    @Test func aPreviewReadsAnyTruthyCollection() async throws {
        for (collection, sent) in [(5, "5"), (true, "true")] as [(JSONValue, String)] {
            let agent = FakeRepoAgent(did: Self.did)
            let preview = try await Self.service(agent).previewConnection(did: Self.did, connection: ConnectionConfig(raw: ["collection": collection]))
            #expect(preview == ConnectionPreview(records: 0, entries: [], capped: false))
            #expect(agent.calls(of: Self.list).map { $0.params["collection"] } == [sent])
        }
    }

    /// The records counted, and put on London's days at the time of the
    /// read: 23:30 UTC on the 17th is half past midnight on the 18th.
    @Test func aPreviewCountsTheRecordsReadByLocalDay() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let stamps = ["2026-10-17T10:00:00.000Z", "2026-10-17T23:30:00.000Z", "2026-10-18T10:00:00.000Z", "not a date"]
        for (n, stamp) in stamps.enumerated() {
            agent.seed(["createdAt": .string(stamp)], collection: Self.posts, rkey: "3kaaaaaaaaa\(n)2")
        }
        let connection = ConnectionConfig(raw: ["collection": .string(Self.posts), "metric": "count"])
        let preview = try await Self.service(agent).previewConnection(did: Self.did, connection: connection)
        #expect(preview == ConnectionPreview(records: 4, entries: [SyntheticEntry(date: "2026-10-17", value: 1), SyntheticEntry(date: "2026-10-18", value: 2)],
                                             capped: false))
        // At a scale of 1 each day's figure is stored times ten.
        let scaled = try await Self.service(agent).previewConnection(did: Self.did, connection: connection, scale: 1)
        #expect(scaled.entries.map(\.value) == [10, 20])
        // A failed read fails the preview.
        agent.failNext(Self.list, with: XRPCError(status: 503, code: nil, message: "later"))
        await #expect(throws: XRPCError(status: 503, code: nil, message: "later")) {
            try await Self.service(agent).previewConnection(did: Self.did, connection: connection)
        }
    }

    // MARK: fetchSampleFields (03 §5.7)

    @Test func aFailedSampleIsNoSampleNoFieldsAndNoCount() async {
        let agent = FakeRepoAgent(did: Self.did)
        agent.failNext(Self.list, with: XRPCError(status: 500, code: nil, message: "Internal Server Error"))
        let got = await Self.service(agent).fetchSampleFields(did: Self.did, collection: Self.posts)
        #expect(got == SampleFields(sample: nil, fields: [], count: nil))
        // With no collection, nothing is asked.
        agent.clearCalls()
        #expect(await Self.service(agent).fetchSampleFields(did: Self.did, collection: "") == SampleFields())
        #expect(await Self.service(agent).fetchSampleFields(did: Self.did, collection: nil) == SampleFields())
        #expect(agent.calls.isEmpty)
    }

    /// The paths sorted as node's `localeCompare` sorts them, which is not
    /// code-unit order: an ordinal sort would give
    /// `["$type","Zebra","apple","subjectURI","subjectid","track.id","track_id"]`.
    @Test func samplePathsAreSortedAsLocaleCompareSortsThem() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let record = OrderedJSON.object([
            .init("subjectURI", .string("at://x")), .init("subjectid", .string("a")), .init("track", .object([.init("id", .int(1))])),
            .init("track_id", .int(2)), .init("$type", .string("x")), .init("Zebra", .string("z")), .init("apple", .string("a")),
        ])
        agent.seed(ordered: record, collection: Self.posts, rkey: "3kaaaaaaaaaa2")
        let got = await Self.service(agent).fetchSampleFields(did: Self.did, collection: Self.posts)
        #expect(got.fields.map(\.path) == ["$type", "apple", "subjectid", "subjectURI", "track_id", "track.id", "Zebra"])
        // The sample is the record with its keys in order, and the read is one page of 100 with no cursor.
        #expect(got.sample == record)
        #expect(got.count == 1)
        #expect(agent.calls.map(\.kind) == [.queryOrdered])
        #expect(agent.calls.first?.params == ["repo": Self.did, "collection": Self.posts, "limit": "100"])
    }

    /// `é` written composed and decomposed are two keys to JS and two paths
    /// (a Map's keys are compared by code unit), which `localeCompare`
    /// calls equal, so they stay in the order they came (node: composed
    /// first, as written; then the other way round). A committed fixture
    /// cannot hold the pair: JSONDecoder, which every one is read with too,
    /// refuses two keys that are one Swift string.
    @Test func twoPathsThatAreOneSwiftStringStayTwo() async throws {
        let composed = "\u{e9}"
        let decomposed = "e\u{301}"
        for keys in [[composed, decomposed], [decomposed, composed]] {
            let agent = FakeRepoAgent(did: Self.did)
            // Told apart by code unit: Swift's `==` calls the two equal.
            let name = { (key: String) in JSText.utf8Equal(key, composed) ? "composed" : "decomposed" }
            let record = OrderedJSON.object(keys.map { .init($0, .string(name($0))) } + [.init("e", .string(""))])
            agent.seed(ordered: record, collection: Self.posts, rkey: "3kaaaaaaaaaa2")
            let got = await Self.service(agent).fetchSampleFields(did: Self.did, collection: Self.posts)
            let want = [""] + keys.map(name)
            #expect(Set(want) == ["", "composed", "decomposed"])
            #expect(got.fields.map(\.preview) == want)
            #expect(got.fields.map { Array($0.path.utf8) } == [Array("e".utf8)] + keys.map { Array($0.utf8) })
            #expect(got.sample.map { $0.stringify() } == record.stringify())
        }
    }

    /// A path keeps the first preview that is not empty, and its place;
    /// the sample is the first record; `count` is how many the page held.
    @Test func eachPathKeepsItsFirstPreviewThatSaysSomething() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        // Listed newest first: c, then b, then a.
        agent.seed(ordered: .object([.init("text", .string("")), .init("reply", .null)]), collection: Self.posts, rkey: "3kccccccccccc")
        agent.seed(ordered: .object([.init("text", .string("Dry at last")), .init("langs", .array([.string("en")]))]), collection: Self.posts,
                   rkey: "3kbbbbbbbbbbb")
        agent.seed(ordered: .object([.init("text", .string("later")), .init("reply", .string("at://p"))]), collection: Self.posts, rkey: "3kaaaaaaaaaaa")
        let got = await Self.service(agent).fetchSampleFields(did: Self.did, collection: Self.posts)
        #expect(got.fields == [SamplePath(path: "langs", preview: "[1]", array: true), SamplePath(path: "reply", preview: "at://p"),
                               SamplePath(path: "text", preview: "Dry at last")])
        #expect(got.sample == .object([.init("text", .string("")), .init("reply", .null)]))
        #expect(got.count == 3)

        // An empty page is read: no sample, no field, a count of none.
        let empty = FakeRepoAgent(did: Self.did)
        #expect(await Self.service(empty).fetchSampleFields(did: Self.did, collection: Self.posts) == SampleFields(count: 0))
    }
}

// MARK: - Against the JS

/// `ConnectionService` against the web's own connectionService.js
/// (`js-services-post-connection.json`, written by
/// `ios/Tools/trackerkit-data/services-post.mjs`): each function run over
/// the same scripted answers, which must make the same calls and answer
/// the same, or fail the same way. The fixture is read with its key order,
/// which the samples keep.
extension ConnectionServiceTests {
    /// A folder holding larger `js-services-post-*.json` files
    /// (services-post.mjs's `build`), read in place of the committed ones
    /// when it is set.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_SERVICES_POST_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }
    static let replayDid = "did:plc:svc"

    /// One of the two fixtures, read with its key order.
    static func fixture(_ name: String) throws -> [OrderedJSON.Member] {
        let url = try override.map { URL(fileURLWithPath: $0).appendingPathComponent("\(name).json") }
            ?? #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
                        "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        guard case .object(let members) = try OrderedJSON.parse(Data(contentsOf: url)) else {
            Issue.record("\(name).json is not an object")
            return []
        }
        #expect(ScriptReplayAgent.member(.object(members), "did") == .string(replayDid))
        return members
    }

    static func rows(_ fixture: [OrderedJSON.Member], _ key: String) throws -> [OrderedJSON] {
        guard case .array(let rows)? = ScriptReplayAgent.member(.object(fixture), key) else {
            Issue.record("the fixture has no \(key)")
            return []
        }
        return rows
    }

    /// An error as the fixture writes one (services-post.mjs#thrown).
    static func written(_ error: any Error) -> JSONValue {
        if let error = error as? XRPCError {
            var out: JSONObject = ["message": .string(error.message)]
            if let status = error.status { out["status"] = .int(status) }
            if let code = error.code { out["code"] = .string(code) }
            return .object(out)
        }
        if let error = error as? PostServiceError { return ["message": .string(error.description)] }
        if let error = error as? URLError, error.code == .badServerResponse { return ["type": true] }
        return ["unexpected": .string("\(error)")]
    }

    static func outcome(_ run: () async throws -> JSONValue) async -> JSONObject {
        do {
            return ["result": try await run()]
        } catch {
            return ["throws": written(error)]
        }
    }

    /// The JSON text of a value with its keys sorted: two values that differ
    /// only in a string's code units (`"é"` and `"e"` + U+0301), which Swift's
    /// `==` would call equal, give different texts.
    static func text(_ value: JSONValue?) -> String {
        value.map { OrderedJSON($0).stringify() } ?? "undefined"
    }

    @Test func listForeignRecordsMatchesJS() async throws {
        let rows = try Self.rows(Self.fixture("js-services-post-connection"), "lists")
        var mismatches = Mismatches()
        for (n, row) in rows.enumerated() {
            let agent = try ScriptReplayAgent(row: row)
            let collection = ScriptReplayAgent.member(row, "collection")?.json.stringValue
            let maxPages = ScriptReplayAgent.member(row, "maxPages")?.json.intValue
            let got = await Self.outcome {
                let read = try await Self.service(agent).listForeignRecords(did: Self.replayDid, collection: collection,
                                                                            maxPages: maxPages ?? ConnectionService.defaultMaxPages)
                return ["records": .array(read.records), "capped": .bool(read.capped)]
            }
            let label = "lists[\(n)]"
            mismatches.check(Self.text(got["result"]), Self.text(ScriptReplayAgent.member(row, "result")?.json), label)
            mismatches.check(Self.text(got["throws"]), Self.text(ScriptReplayAgent.member(row, "throws")?.json), label)
            mismatches.check(Self.text(.array(agent.calls)), Self.text(ScriptReplayAgent.member(row, "calls")?.json), "\(label) calls")
            mismatches.check(agent.unused, [], "\(label) answers left")
        }
        mismatches.report("connectionService.js#listForeignRecords")
        #expect(mismatches.checked == rows.count * 4)
    }

    @Test func listRepoCollectionsMatchesJS() async throws {
        let rows = try Self.rows(Self.fixture("js-services-post-connection"), "collections")
        var mismatches = Mismatches()
        for (n, row) in rows.enumerated() {
            let agent = try ScriptReplayAgent(row: row)
            let got = await Self.service(agent).listRepoCollections(did: Self.replayDid)
            let label = "collections[\(n)]"
            mismatches.check(Self.text(got.map { .array($0.map(JSONValue.string)) } ?? .null), Self.text(ScriptReplayAgent.member(row, "result")?.json), label)
            mismatches.check(Self.text(.array(agent.calls)), Self.text(ScriptReplayAgent.member(row, "calls")?.json), "\(label) calls")
            mismatches.check(agent.unused, [], "\(label) answers left")
        }
        mismatches.report("connectionService.js#listRepoCollections")
        #expect(mismatches.checked == rows.count * 3)
    }

    @Test func previewConnectionMatchesJS() async throws {
        let rows = try Self.rows(Self.fixture("js-services-post-connection"), "previews")
        var mismatches = Mismatches()
        for (n, row) in rows.enumerated() {
            let agent = try ScriptReplayAgent(row: row)
            let connection = ScriptReplayAgent.member(row, "connection")?.json.objectValue.map(ConnectionConfig.init(raw:))
            let scale = try #require(ScriptReplayAgent.member(row, "scale")?.json.intValue)
            let got = await Self.outcome {
                let preview = try await Self.service(agent).previewConnection(did: Self.replayDid, connection: connection, scale: scale)
                return ["records": .int(preview.records), "capped": .bool(preview.capped),
                        "entries": .array(preview.entries.map { ["date": .string($0.date), "value": .int($0.value)] })]
            }
            let label = "previews[\(n)]"
            mismatches.check(Self.text(got["result"]), Self.text(ScriptReplayAgent.member(row, "result")?.json), label)
            mismatches.check(Self.text(got["throws"]), Self.text(ScriptReplayAgent.member(row, "throws")?.json), label)
            mismatches.check(Self.text(.array(agent.calls)), Self.text(ScriptReplayAgent.member(row, "calls")?.json), "\(label) calls")
            mismatches.check(agent.unused, [], "\(label) answers left")
        }
        mismatches.report("connectionService.js#previewConnection")
        #expect(mismatches.checked == rows.count * 4)
    }

    /// The whole answer compared as JSON text with its key order: the
    /// sample's keys, the fields' order and every path's code units.
    @Test func fetchSampleFieldsMatchesJS() async throws {
        let rows = try Self.rows(Self.fixture("js-services-post-connection"), "samples")
        var mismatches = Mismatches()
        for (n, row) in rows.enumerated() {
            let agent = try ScriptReplayAgent(row: row)
            let collection = ScriptReplayAgent.member(row, "collection")?.json.stringValue
            let got = await Self.service(agent).fetchSampleFields(did: Self.replayDid, collection: collection)
            var answer: [OrderedJSON.Member] = [
                .init("sample", got.sample ?? .null),
                .init("fields", .array(got.fields.map { field in
                    .object([.init("path", .string(field.path)), .init("preview", .string(field.preview))]
                        + (field.array ? [.init("array", .bool(true))] : []))
                })),
            ]
            if let count = got.count { answer.append(.init("count", .int(count))) }
            let label = "samples[\(n)]"
            mismatches.checkText(OrderedJSON.object(answer).stringify(), ScriptReplayAgent.member(row, "result")?.stringify(), label)
            mismatches.check(Self.text(.array(agent.calls)), Self.text(ScriptReplayAgent.member(row, "calls")?.json), "\(label) calls")
            mismatches.check(agent.unused, [], "\(label) answers left")
        }
        mismatches.report("connectionService.js#fetchSampleFields")
        #expect(mismatches.checked == rows.count * 3)
    }
}

/// Replays a services-post.mjs script, read with its key order: the answers
/// each `"<nsid> <collection>"` gives, in turn (`"uploadBlob undefined"`
/// for an upload, `"… undefined"` for a call that names no collection). A
/// call is kept as the fixture writes one: `{ nsid, params }`, an upload
/// `{ nsid: "uploadBlob", size, encoding }`. PostServiceTests replays its
/// posts with it too.
final class ScriptReplayAgent: RepoAgent {
    struct Unscripted: Error, CustomStringConvertible {
        var key: String
        var description: String { "no answer scripted for \(key)" }
    }

    private struct State {
        var left: [String: [OrderedJSON]]
        var calls: [JSONValue] = []
    }

    private let state: Mutex<State>

    /// The agent for a fixture row: its `script`.
    convenience init(row: OrderedJSON) throws {
        guard case .object(let pairs)? = Self.member(row, "script") else { throw Unscripted(key: "the row's script") }
        var left: [String: [OrderedJSON]] = [:]
        for pair in pairs {
            guard case .array(let answers) = pair.value else { throw Unscripted(key: pair.key) }
            left[pair.key] = answers
        }
        self.init(left: left)
    }

    private init(left: [String: [OrderedJSON]]) {
        state = Mutex(State(left: left))
    }

    /// The calls, in the order they were made.
    var calls: [JSONValue] {
        state.withLock { $0.calls }
    }

    /// The pairs with answers no call took.
    var unused: [String] {
        state.withLock { held in held.left.filter { !$0.value.isEmpty }.map(\.key).sorted() }
    }

    func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue {
        try await queryOrdered(nsid, params: params, atprotoProxy: atprotoProxy).json
    }

    func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON {
        var object: JSONObject = [:]
        for (name, value) in params {
            switch value {
            case nil: continue
            case .string(let text)?: object[name] = .string(text)
            case .int(let number)?: object[name] = .int(number)
            case .bool(let flag)?: object[name] = .bool(flag)
            case .list(let items)?: object[name] = .array(items.map(JSONValue.string))
            }
        }
        return try answer(key: "\(nsid) \(object["collection"]?.stringValue ?? "undefined")", call: ["nsid": .string(nsid), "params": .object(object)])
    }

    func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue {
        try answer(key: "\(nsid) \(input["collection"]?.stringValue ?? "undefined")", call: ["nsid": .string(nsid), "params": .object(input)]).json
    }

    func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue {
        var call: JSONObject = ["nsid": "uploadBlob", "size": .int(bytes.count)]
        if let encoding { call["encoding"] = .string(encoding) }
        return try answer(key: "uploadBlob undefined", call: .object(call)).json
    }

    private func answer(key: String, call: JSONValue) throws -> OrderedJSON {
        let next = state.withLock { held -> OrderedJSON? in
            held.calls.append(call)
            guard var answers = held.left[key], !answers.isEmpty else { return nil }
            let next = answers.removeFirst()
            held.left[key] = answers
            return next
        }
        guard let next, case .object = next else { throw Unscripted(key: key) }
        if let error = Self.member(next, "error")?.json.objectValue {
            throw XRPCError(status: error["status"]?.intValue, code: error["code"]?.stringValue, message: error["message"]?.stringValue ?? "")
        }
        return Self.member(next, "data") ?? .null
    }

    /// An object's member by key, by code unit.
    static func member(_ value: OrderedJSON, _ key: String) -> OrderedJSON? {
        guard case .object(let members) = value else { return nil }
        return members.first { $0.key.utf8.elementsEqual(key.utf8) }?.value
    }
}
