import Foundation
import Testing
import TrackerKit

/// The repo agent (00 §3.6, 03 §3.5): `XRPCAgent` over the backend's
/// proxy, the typed calls every agent has (oauth-client-backend.js's
/// `_buildAgent` as the web's services call it), what they read out of an
/// answer (`AtprotoOutputs.swift`), and the test double `FakeRepoAgent`,
/// which the service suites are built on.
extension BFFClientTests {
    private static let space = "at://did:plc:x/space/to.atpota.tracker.group/3kg"
    private static let spaceEncoded = "at%3A%2F%2Fdid%3Aplc%3Ax%2Fspace%2Fto.atpota.tracker.group%2F3kg"

    /// A signed-in bench whose every request, scripted or not, is logged.
    private func signedIn() async throws -> Bench {
        let bench = try Bench()
        bench.save()
        await bench.launch()
        bench.transport.clearRequests()
        return bench
    }

    // MARK: XRPCAgent, on the wire

    /// Each query is a GET of `/oauth/proxy` with its NSID in a header and
    /// its parameters in the order the web's object literal has them.
    @Test func eachTypedQueryIsItsNSIDAndItsParametersInOrder() async throws {
        let bench = try await signedIn()
        bench.transport.setHandler { _ in .json(200, ["success": true, "data": [:]]) }
        let agent = bench.client.agent
        var wanted: [(nsid: String, query: String)] = []
        func expect(_ nsid: String, _ query: String) { wanted.append((nsid, query)) }

        _ = try await agent.getRecord(repo: "did:plc:x", collection: "to.atpota.tracker.profile", rkey: "self")
        expect("com.atproto.repo.getRecord", "repo=did%3Aplc%3Ax&collection=to.atpota.tracker.profile&rkey=self")
        _ = try await agent.listRecords(repo: "did:plc:x", collection: "to.atpota.tracker.entry")
        expect("com.atproto.repo.listRecords", "repo=did%3Aplc%3Ax&collection=to.atpota.tracker.entry&limit=100")
        _ = try await agent.listRecords(repo: "did:plc:x", collection: "app.bsky.feed.post", limit: 50, cursor: "3k1+a b")
        expect("com.atproto.repo.listRecords", "repo=did%3Aplc%3Ax&collection=app.bsky.feed.post&limit=50&cursor=3k1%2Ba+b")
        _ = try await agent.describeRepo(repo: "did:plc:x")
        expect("com.atproto.repo.describeRepo", "repo=did%3Aplc%3Ax")
        _ = try await agent.spaceGetRecord(space: Self.space, repo: "did:plc:x", collection: "to.atpota.tracker.project", rkey: "3kp")
        expect("com.atproto.space.getRecord", "space=\(Self.spaceEncoded)&repo=did%3Aplc%3Ax&collection=to.atpota.tracker.project&rkey=3kp")
        _ = try await agent.spaceListRecords(space: Self.space, repo: "did:plc:b", collection: "to.atpota.tracker.entry")
        expect("com.atproto.space.listRecords", "space=\(Self.spaceEncoded)&repo=did%3Aplc%3Ab&collection=to.atpota.tracker.entry&limit=100")
        _ = try await agent.spaceListRecords(space: Self.space, repo: "did:plc:b", collection: "to.atpota.tracker.entry", limit: 10, cursor: "c1")
        expect("com.atproto.space.listRecords",
               "space=\(Self.spaceEncoded)&repo=did%3Aplc%3Ab&collection=to.atpota.tracker.entry&limit=10&cursor=c1")
        _ = try await agent.listSpaces(limit: 1)
        expect("com.atproto.space.listSpaces", "limit=1")
        _ = try await agent.listSpaces(limit: 100, cursor: "c1", type: "to.atpota.tracker.group")
        expect("com.atproto.space.listSpaces", "limit=100&cursor=c1&type=to.atpota.tracker.group")
        // `...(type ? { type } : {})`: an empty type is not sent.
        _ = try await agent.listSpaces(limit: 100, type: "")
        expect("com.atproto.space.listSpaces", "limit=100")
        _ = try await agent.getSpace(space: Self.space)
        expect("com.atproto.simplespace.getSpace", "space=\(Self.spaceEncoded)")
        _ = try await agent.listMembers(space: Self.space)
        expect("com.atproto.simplespace.listMembers", "space=\(Self.spaceEncoded)&limit=100")
        _ = try await agent.listMembers(space: Self.space, limit: 2, cursor: "did:plc:b")
        expect("com.atproto.simplespace.listMembers", "space=\(Self.spaceEncoded)&limit=2&cursor=did%3Aplc%3Ab")

        let sent = bench.transport.requests
        #expect(sent.count == wanted.count)
        for (request, want) in zip(sent, wanted) {
            #expect(request.method == .GET && request.body == nil && request.timeout == nil, "\(want.nsid)")
            #expect(request.url.absoluteString == "https://bff.test/oauth/proxy?\(want.query)", "\(want.nsid)")
            #expect(request.headers == ["Authorization": "Bearer abc", "X-XRPC-Method": want.nsid], "\(want.nsid)")
        }
    }

    /// Each procedure is a POST of `/oauth/proxy` with its input as the
    /// JSON body.
    @Test func eachTypedProcedureIsItsNSIDAndItsInput() async throws {
        let bench = try await signedIn()
        bench.transport.setHandler { _ in .json(200, ["success": true, "data": [:]]) }
        let agent = bench.client.agent
        let record: JSONObject = ["$type": "to.atpota.tracker.entry", "value": 15, "note": "a/b é"]
        var wanted: [(nsid: String, body: JSONValue)] = []
        func expect(_ nsid: String, _ body: JSONValue) { wanted.append((nsid, body)) }

        _ = try await agent.createRecord(["repo": "did:plc:x", "collection": "a.b", "record": .object(record)])
        expect("com.atproto.repo.createRecord", ["repo": "did:plc:x", "collection": "a.b", "record": .object(record)])
        _ = try await agent.putRecord(repo: "did:plc:x", collection: "to.atpota.tracker.entry", rkey: "3k1", record: record)
        expect("com.atproto.repo.putRecord", ["repo": "did:plc:x", "collection": "to.atpota.tracker.entry", "rkey": "3k1", "record": .object(record)])
        try await agent.deleteRecord(repo: "did:plc:x", collection: "to.atpota.tracker.entry", rkey: "3k1")
        expect("com.atproto.repo.deleteRecord", ["repo": "did:plc:x", "collection": "to.atpota.tracker.entry", "rkey": "3k1"])
        _ = try await agent.spacePutRecord(space: Self.space, repo: "did:plc:x", collection: "to.atpota.tracker.folder", rkey: "3kf", record: record)
        expect("com.atproto.space.putRecord", ["space": .string(Self.space), "repo": "did:plc:x", "collection": "to.atpota.tracker.folder",
                                               "rkey": "3kf", "record": .object(record)])
        try await agent.spaceDeleteRecord(space: Self.space, repo: "did:plc:x", collection: "to.atpota.tracker.folder", rkey: "3kf")
        expect("com.atproto.space.deleteRecord", ["space": .string(Self.space), "repo": "did:plc:x", "collection": "to.atpota.tracker.folder",
                                                  "rkey": "3kf"])
        let policy: JSONValue = ["$type": "com.atproto.simplespace.defs#memberListPolicy"]
        _ = try await agent.createSpace(["type": "to.atpota.tracker.personal", "skey": "self", "readPolicy": policy])
        expect("com.atproto.simplespace.createSpace", ["type": "to.atpota.tracker.personal", "skey": "self", "readPolicy": policy])
        try await agent.updateSpace(["space": .string(Self.space), "writePolicy": policy])
        expect("com.atproto.simplespace.updateSpace", ["space": .string(Self.space), "writePolicy": policy])
        try await agent.deleteSpace(space: Self.space)
        expect("com.atproto.simplespace.deleteSpace", ["space": .string(Self.space)])
        try await agent.putMember(space: Self.space, did: "did:plc:b", read: true, write: false)
        expect("com.atproto.simplespace.putMember", ["space": .string(Self.space), "did": "did:plc:b", "read": true, "write": false])
        try await agent.removeMember(space: Self.space, did: "did:plc:b")
        expect("com.atproto.simplespace.removeMember", ["space": .string(Self.space), "did": "did:plc:b"])
        // The primitive itself, with nothing in its input.
        _ = try await agent.procedure("x.y.z", input: [:])
        expect("x.y.z", [:])

        let sent = bench.transport.requests
        #expect(sent.count == wanted.count)
        for (request, want) in zip(sent, wanted) {
            #expect(request.method == .POST && request.timeout == nil, "\(want.nsid)")
            #expect(request.url.absoluteString == "https://bff.test/oauth/proxy", "\(want.nsid)")
            #expect(request.headers == ["Authorization": "Bearer abc", "X-XRPC-Method": want.nsid, "Content-Type": "application/json"],
                    "\(want.nsid)")
            #expect(request.bodyJSON == want.body, "\(want.nsid)")
        }
        // A scaled number goes out as its digits, and "/" as it is.
        #expect(sent[1].bodyText?.contains(#""value":15"#) == true && sent[1].bodyText?.contains("a/b é") == true)
    }

    /// `app.bsky.actor.getProfile` goes through the proxy to Bluesky's
    /// AppView, by the header the web's `getAppViewProxyHeader()` gives.
    @Test func aProfileIsReadThroughTheProxyAsTheAccount() async throws {
        let bench = try await signedIn()
        bench.transport.enqueue(.json(200, ["success": true, "data": ["did": "did:plc:x", "handle": "x.test", "followersCount": 3]]))
        #expect(try await bench.client.agent.getProfileViaProxy(actor: "did:plc:x") == ["did": "did:plc:x", "handle": "x.test", "followersCount": 3])
        let request = try #require(bench.transport.requests.last)
        #expect(request.method == .GET && request.url.absoluteString == "https://bff.test/oauth/proxy?actor=did%3Aplc%3Ax")
        #expect(request.headers == ["Authorization": "Bearer abc", "X-XRPC-Method": "app.bsky.actor.getProfile",
                                    "X-Atproto-Proxy": "did:web:api.bsky.app#bsky_appview"])
        // An answer with no profile is an empty one.
        bench.transport.enqueue(.json(200, ["success": true]))
        #expect(try await bench.client.agent.getProfileViaProxy(actor: "x.test") == [:])
        // The primitive: a header only for a proxy that is named.
        for none in [nil, ""] as [String?] {
            bench.transport.enqueue(.json(200, ["success": true, "data": 1]))
            #expect(try await bench.client.agent.query("m", params: [("a", .string("b"))], atprotoProxy: none) == 1)
            #expect(bench.transport.requests.last?.headers == ["Authorization": "Bearer abc", "X-XRPC-Method": "m"])
        }
    }

    // MARK: The outputs

    private func answering(_ data: JSONValue?, _ bench: Bench) {
        bench.transport.enqueue(.json(200, data.map { ["success": true, "data": $0] } ?? ["success": true]))
    }

    @Test func aWriteAnswersWhereTheRecordIs() async throws {
        let bench = try await signedIn()
        let agent = bench.client.agent
        answering(["uri": "at://did:plc:x/a.b/3k1", "cid": "bafy1", "commit": ["cid": "bafy2", "rev": "3k2"], "validationStatus": "unknown"], bench)
        #expect(try await agent.putRecord(repo: "did:plc:x", collection: "a.b", rkey: "3k1", record: [:])
            == WriteOutput(uri: "at://did:plc:x/a.b/3k1", cid: "bafy1"))
        // `res?.data?.uri || buildAtUri(…)`, `res?.data?.cid || null`: what is missing, empty or no text is nil.
        for odd in [JSONValue.object([:]), ["uri": "", "cid": ""], ["uri": 7, "cid": ["a"]], .null, [1, 2], "text"] {
            answering(odd, bench)
            #expect(try await agent.createRecord([:]) == WriteOutput(), "\(odd)")
        }
        answering(nil, bench)
        #expect(try await agent.putRecord(repo: "did:plc:x", collection: "a.b", rkey: "3k1", record: [:]) == WriteOutput(uri: nil, cid: nil))
        // A delete answers nothing worth reading, whatever came back.
        answering(["commit": ["cid": "bafy3"]], bench)
        try await agent.deleteRecord(repo: "did:plc:x", collection: "a.b", rkey: "3k1")
        #expect(bench.transport.unused == 0)
    }

    @Test func aRecordIsReadWithItsValue() async throws {
        let bench = try await signedIn()
        let agent = bench.client.agent
        func get() async throws -> GetRecordOutput { try await agent.getRecord(repo: "did:plc:x", collection: "a.b", rkey: "self") }

        answering(["uri": "at://did:plc:x/a.b/self", "cid": "bafy1", "value": ["$type": "a.b", "theme": "dark", "n": 5]], bench)
        #expect(try await get() == GetRecordOutput(uri: "at://did:plc:x/a.b/self", cid: "bafy1", value: ["$type": "a.b", "theme": "dark", "n": 5]))
        // No cid; an empty record is a record.
        answering(["uri": "at://did:plc:x/a.b/self", "value": [:]], bench)
        #expect(try await get() == GetRecordOutput(uri: "at://did:plc:x/a.b/self", cid: nil, value: [:]))
        // `value || {}` is the caller's: here a value that is missing or no object is nil.
        for odd in [JSONValue.object(["uri": "at://did:plc:x/a.b/self"]), ["value": .null], ["value": "text"], ["value": [1]], .null] {
            answering(odd, bench)
            #expect(try await get().value == nil, "\(odd)")
        }
        // A record that is not there, as the proxy forwards the PDS's answer.
        bench.transport.enqueue(.json(400, ["success": false, "error": "Could not locate record: at://did:plc:x/a.b/self", "code": "RecordNotFound"]))
        await #expect { try await get() } throws: { error in
            (error as? XRPCError)?.isRecordNotFound == true && isRecordNotFound(error)
        }
    }

    @Test func aPageOfRecordsIsReadRowByRow() async throws {
        let bench = try await signedIn()
        let agent = bench.client.agent
        func list() async throws -> ListRecordsOutput { try await agent.listRecords(repo: "did:plc:x", collection: "a.b") }

        answering(["records": [
            ["uri": "at://did:plc:x/a.b/3k2", "cid": "bafy2", "value": ["name": "Run"]],
            ["uri": "at://did:plc:x/a.b/3k1", "value": ["name": "Read"]],
        ], "cursor": "3k1"], bench)
        #expect(try await list() == ListRecordsOutput(records: [
            ListedRecord(uri: "at://did:plc:x/a.b/3k2", cid: "bafy2", value: ["name": "Run"]),
            ListedRecord(uri: "at://did:plc:x/a.b/3k1", cid: nil, value: ["name": "Read"]),
        ], cursor: "3k1"))
        // A row with no uri has no rkey to take: left out. A row with no value has an empty one.
        answering(["records": [["cid": "bafy"], 7, .null, ["uri": ""], ["uri": "at://did:plc:x/a.b/3k0"], ["uri": "at://did:plc:x/a.b/3jz", "value": 5]]],
                  bench)
        #expect(try await list() == ListRecordsOutput(records: [
            ListedRecord(uri: "at://did:plc:x/a.b/3k0"), ListedRecord(uri: "at://did:plc:x/a.b/3jz"),
        ]))
        // `res?.data?.records || []`, and a cursor a loop would stop on is none.
        for odd in [JSONValue.object([:]), ["records": .null, "cursor": ""], ["records": "x", "cursor": 5], .null, ["cursor": .null]] {
            answering(odd, bench)
            #expect(try await list() == ListRecordsOutput(records: [], cursor: nil), "\(odd)")
        }
        answering(nil, bench)
        #expect(try await list() == ListRecordsOutput())
    }

    @Test func aRepoIsDescribedByItsCollections() async throws {
        let bench = try await signedIn()
        let agent = bench.client.agent
        answering(["handle": "x.test", "did": "did:plc:x", "didDoc": [:], "handleIsCorrect": true,
                   "collections": ["app.bsky.feed.post", "to.atpota.tracker.number", 7, "fm.teal.alpha.feed.play"]], bench)
        #expect(try await agent.describeRepo(repo: "did:plc:x") == ["app.bsky.feed.post", "to.atpota.tracker.number", "fm.teal.alpha.feed.play"])
        answering(["collections": []], bench)
        #expect(try await agent.describeRepo(repo: "did:plc:x") == [])
        // No list at all: nil, which the service reads as `[]`.
        for odd in [JSONValue.object([:]), ["collections": .null], ["collections": "a.b"], .null] {
            answering(odd, bench)
            #expect(try await agent.describeRepo(repo: "did:plc:x") == nil, "\(odd)")
        }
    }

    @Test func spaceRecordsAreReadWithoutAnAddress() async throws {
        let bench = try await signedIn()
        let agent = bench.client.agent
        answering(["records": [
            ["collection": "to.atpota.tracker.entry", "rkey": "3k2", "cid": "bafy2", "value": ["a": 1]],
            ["rkey": "3k1", "cid": "c"],
            ["rkey": "3k0", "value": .null, "collection": ""],
            ["collection": "to.atpota.tracker.entry", "value": ["a": 1]],
            "x",
        ], "cursor": "3k0"], bench)
        let page = try await agent.spaceListRecords(space: Self.space, repo: "did:plc:b", collection: "to.atpota.tracker.entry")
        #expect(page == SpaceListRecordsOutput(records: [
            SpaceListedRecord(collection: "to.atpota.tracker.entry", rkey: "3k2", cid: "bafy2", value: ["a": 1]),
            // `r.collection || collection` and `r.value ?? null` are the caller's.
            SpaceListedRecord(collection: nil, rkey: "3k1", cid: "c", value: nil),
            SpaceListedRecord(rkey: "3k0"),
        ], cursor: "3k0"))
        answering([:], bench)
        #expect(try await agent.spaceListRecords(space: Self.space, repo: "did:plc:b", collection: "a.b") == SpaceListRecordsOutput())

        // `res?.data || null` for a put and a get.
        answering(["cid": "bafy3"], bench)
        #expect(try await agent.spacePutRecord(space: Self.space, repo: "did:plc:x", collection: "a.b", rkey: "c", record: [:]) == ["cid": "bafy3"])
        answering(["cid": "bafy3", "value": ["name": "Plan"]], bench)
        #expect(try await agent.spaceGetRecord(space: Self.space, repo: "did:plc:x", collection: "a.b", rkey: "c")
            == ["cid": "bafy3", "value": ["name": "Plan"]])
        for odd in [JSONValue.null, "x", [1]] {
            answering(odd, bench)
            #expect(try await agent.spaceGetRecord(space: Self.space, repo: "did:plc:x", collection: "a.b", rkey: "c") == nil, "\(odd)")
        }
        answering(nil, bench)
        #expect(try await agent.spacePutRecord(space: Self.space, repo: "did:plc:x", collection: "a.b", rkey: "c", record: [:]) == nil)
    }

    @Test func spacesAndTheirMembersAreListed() async throws {
        let bench = try await signedIn()
        let agent = bench.client.agent
        // `if (s?.uri) out.push(s.uri)`.
        answering(["spaces": [["uri": "at://did:plc:x/space/a.b/1", "type": "a.b"], ["uri": ""], [:], "x", .null, ["uri": .string(Self.space)]],
                   "cursor": "c1"], bench)
        let spaces = try await agent.listSpaces(limit: 100)
        #expect(spaces.uris == ["at://did:plc:x/space/a.b/1", Self.space] && spaces.cursor == "c1")
        answering([:], bench)
        let none = try await agent.listSpaces(limit: 1)
        #expect(none.uris.isEmpty && none.cursor == nil)

        // `{ did: m.did, read: !!m.read, write: !!m.write }`.
        answering(["members": [["did": "did:plc:a", "read": true, "write": false], ["did": "did:plc:b", "read": 1], ["read": true], 7],
                   "cursor": "did:plc:b"], bench)
        let members = try await agent.listMembers(space: Self.space)
        #expect(members.members == [SpaceMember(did: "did:plc:a", read: true, write: false), SpaceMember(did: "did:plc:b", read: true, write: false)])
        #expect(members.cursor == "did:plc:b")
        answering(["members": .null, "cursor": ""], bench)
        let last = try await agent.listMembers(space: Self.space)
        #expect(last.members.isEmpty && last.cursor == nil)

        // `res?.data?.uri || null`, `res?.data || null`.
        answering(["uri": .string(Self.space)], bench)
        #expect(try await agent.createSpace(["type": "to.atpota.tracker.group"]) == Self.space)
        answering(["uri": ""], bench)
        #expect(try await agent.createSpace(["type": "to.atpota.tracker.group"]) == nil)
        let described: JSONObject = ["uri": .string(Self.space), "readPolicy": ["$type": "x#memberListPolicy"], "appAccess": ["$type": "x#open"]]
        answering(.object(described), bench)
        #expect(try await agent.getSpace(space: Self.space) == described)
        answering(nil, bench)
        #expect(try await agent.getSpace(space: Self.space) == nil)
        // A space that is there already, by its code.
        bench.transport.enqueue(.json(400, ["success": false, "error": "Space already exists", "code": "SpaceAlreadyExists"]))
        await #expect { try await agent.createSpace(["type": "to.atpota.tracker.personal", "skey": "self"]) } throws: { error in
            (error as? XRPCError) == XRPCError(status: 400, code: "SpaceAlreadyExists", message: "Space already exists")
        }
    }

    @Test func aMemberIsReadAsTheWebReadsOne() throws {
        func decode(_ json: String) throws -> SpaceMember { try TrackerJSON.decoder.decode(SpaceMember.self, from: Data(json.utf8)) }
        #expect(try decode(#"{"did":"did:plc:a","read":true,"write":true}"#) == SpaceMember(did: "did:plc:a", read: true, write: true))
        #expect(try decode(#"{"did":"did:plc:a"}"#) == SpaceMember(did: "did:plc:a", read: false, write: false))
        #expect(try decode(#"{"did":"did:plc:a","read":"yes","write":0,"later":1}"#) == SpaceMember(did: "did:plc:a", read: true, write: false))
        for broken in ["{}", #"{"did":""}"#, #"{"did":7,"read":true}"#, "[]"] {
            #expect(throws: DecodingError.self, "\(broken)") { try decode(broken) }
        }
        let member = SpaceMember(did: "did:plc:a", read: true, write: false)
        #expect(try TrackerJSON.decoder.decode(SpaceMember.self, from: TrackerJSON.encoder.encode(member)) == member)
        #expect(Set([member, member, SpaceMember(did: "did:plc:a", read: true, write: true)]).count == 2)
    }

    // MARK: queryOrdered and proxyCallData (00 C-33)

    /// The same request as `query`, read with the order of every object's
    /// keys as JS has it after `JSON.parse`.
    @Test func aQueryCanKeepItsKeysInOrder() async throws {
        let bench = try await signedIn()
        let agent = bench.client.agent
        let body = #"{"success":true,"data":{"records":[{"uri":"at://did:plc:x/a.b/3k1","value":{"b":1,"2":2,"a":{"z":0,"y":1},"1":4}}],"cursor":"c"}}"#
        let params: QueryItems = [("repo", .string("did:plc:x")), ("collection", .string("a.b")), ("limit", .int(100))]

        bench.transport.enqueue(.text(200, body))
        let ordered = try await agent.queryOrdered("com.atproto.repo.listRecords", params: params, atprotoProxy: nil)
        bench.transport.enqueue(.text(200, body))
        let plain = try await agent.query("com.atproto.repo.listRecords", params: params, atprotoProxy: nil)
        // The two requests are the same request.
        #expect(bench.transport.requests.count == 2 && bench.transport.requests[0] == bench.transport.requests[1])
        // And the same value, one with its order.
        #expect(ordered.json == plain)
        guard case .object(let top) = ordered, case .array(let records)? = top.first(where: { $0.key == "records" })?.value,
              case .object(let record)? = records.first, case .object(let value)? = record.first(where: { $0.key == "value" })?.value
        else {
            Issue.record("the ordered answer is not { records: [{ value: {…} }] }")
            return
        }
        #expect(top.map(\.key) == ["records", "cursor"])
        #expect(record.map(\.key) == ["uri", "value"])
        // Array-index keys first, in number order, then the rest as written.
        #expect(value.map(\.key) == ["1", "2", "b", "a"])
        #expect(value.last?.value == .object([.init("z", .int(0)), .init("y", .int(1))]))

        // The bytes, as they came.
        bench.transport.enqueue(.text(200, body))
        #expect(try await bench.client.proxyCallData(.GET, "com.atproto.repo.listRecords", params: params) == Data(body.utf8))
    }

    /// `.null` exactly where `query` answers `.null`.
    @Test func anOrderedQueryWithNoDataIsNull() async throws {
        let bench = try await signedIn()
        let agent = bench.client.agent
        for body in [#"{"success":true}"#, "{}", #"{"success":true,"data":null}"#, "<html></html>", "[1,2]", "7", ""] {
            bench.transport.enqueue(.text(200, body))
            #expect(try await agent.queryOrdered("m", params: [], atprotoProxy: nil) == .null, "\(body)")
            bench.transport.enqueue(.text(200, body))
            #expect(try await agent.query("m", params: [], atprotoProxy: nil) == .null, "\(body)")
        }
        // `data` written twice: the last one, as JSON.parse keeps it.
        bench.transport.enqueue(.text(200, #"{"data":1,"success":true,"data":{"a":2}}"#))
        #expect(try await agent.queryOrdered("m", params: [], atprotoProxy: nil) == .object([.init("a", .int(2))]))
    }

    /// The status and the errors are `proxyCall`'s own, not a second copy.
    @Test func anOrderedQueryFailsAndSucceedsAsAQueryDoes() async throws {
        let bench = try Bench()
        bench.save()
        await bench.launch(Self.grantGone)
        // A success clears `.reauth`, as any proxy call's does.
        bench.transport.enqueue(.text(200, #"{"success":true,"data":{"a":1}}"#))
        #expect(try await bench.client.agent.queryOrdered("m", params: [], atprotoProxy: nil) == .object([.init("a", .int(1))]))
        #expect(await bench.client.status() == AuthStatus(session: BFFSessionInfo(did: "did:plc:x")))
        // `success: false` on a 200 is a failure.
        bench.transport.enqueue(.json(200, ["success": false, "error": "x"]))
        await #expect(throws: XRPCError(status: 200, code: nil, message: "x")) {
            try await bench.client.agent.queryOrdered("m", params: [], atprotoProxy: nil)
        }
        // A session 401 asks for sign-in.
        bench.transport.enqueue(.json(401, Self.expired))
        await #expect(throws: XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "Invalid or expired session")) {
            try await bench.client.agent.queryOrdered("m", params: [], atprotoProxy: nil)
        }
        // No answer: no status.
        bench.transport.enqueue(throwing: URLError(.timedOut))
        await #expect { try await bench.client.proxyCallData(.GET, "m") } throws: { error in
            (error as? XRPCError)?.status == nil && (error as? XRPCError)?.code == nil
        }
        #expect(await bench.finish() == [
            AuthStatus(session: BFFSessionInfo(did: "did:plc:x")),
            AuthStatus(needsSignIn: true, signInReason: .expired, session: BFFSessionInfo(did: "did:plc:x")),
        ])
    }

    // MARK: FakeRepoAgent

    private static let numbers = "to.atpota.tracker.number"

    @Test func theFakeKeepsARepo() async throws {
        let fake = FakeRepoAgent(did: "did:plc:x")
        let agent: any RepoAgent = fake
        // A record that is not there: the PDS's answer, as the proxy forwards it.
        await #expect { try await agent.getRecord(repo: "did:plc:x", collection: Self.numbers, rkey: "3k1") } throws: { error in
            (error as? XRPCError) == XRPCError(status: 400, code: "RecordNotFound",
                                              message: "Could not locate record: at://did:plc:x/to.atpota.tracker.number/3k1")
                && isRecordNotFound(error)
        }
        // Written, read back, replaced, deleted.
        let written = try await agent.putRecord(repo: "did:plc:x", collection: Self.numbers, rkey: "3k1", record: ["name": "Run"])
        #expect(written.uri == "at://did:plc:x/to.atpota.tracker.number/3k1" && written.cid != nil)
        let read = try await agent.getRecord(repo: "did:plc:x", collection: Self.numbers, rkey: "3k1")
        #expect(read == GetRecordOutput(uri: written.uri, cid: written.cid, value: ["name": "Run"]))
        let again = try await agent.putRecord(repo: "did:plc:x", collection: Self.numbers, rkey: "3k1", record: ["name": "Walk"])
        #expect(again.cid != written.cid && fake.record(collection: Self.numbers, rkey: "3k1") == ["name": "Walk"])
        #expect(fake.rkeys(collection: Self.numbers) == ["3k1"])
        // A record made without an rkey gets a TID.
        let made = try await agent.createRecord(["repo": "did:plc:x", "collection": .string(Self.numbers), "record": ["name": "Read"]])
        let rkey = try #require(made.uri?.split(separator: "/").last.map { String($0) })
        #expect(rkey.utf8.count == 13 && fake.record(collection: Self.numbers, rkey: rkey) == ["name": "Read"])
        try await agent.deleteRecord(repo: "did:plc:x", collection: Self.numbers, rkey: "3k1")
        try await agent.deleteRecord(repo: "did:plc:x", collection: Self.numbers, rkey: "never")
        #expect(fake.record(collection: Self.numbers, rkey: "3k1") == nil && fake.rkeys(collection: Self.numbers) == [rkey])
        // Another account's repo is another repo.
        fake.seed(["name": "Theirs"], repo: "did:plc:other", collection: Self.numbers, rkey: "3k1")
        #expect(try await agent.getRecord(repo: "did:plc:other", collection: Self.numbers, rkey: "3k1").value == ["name": "Theirs"])
        #expect(try await agent.describeRepo(repo: "did:plc:other") == [Self.numbers])
        #expect(try await agent.describeRepo(repo: "did:plc:nobody") == [])
        // A call that lacks what it needs is the host's 400.
        await #expect { try await agent.procedure("com.atproto.repo.putRecord", input: ["repo": "did:plc:x"]) } throws: { error in
            (error as? XRPCError)?.status == 400 && (error as? XRPCError)?.code == "InvalidRequest"
        }
    }

    /// Newest first, a page at a time, as a PDS lists a collection.
    @Test func theFakePagesACollection() async throws {
        let fake = FakeRepoAgent()
        for index in 1...5 { fake.seed(["n": .int(index)], collection: Self.numbers, rkey: "3k\(index)") }
        fake.seed(["n": 0], collection: "to.atpota.tracker.entry", rkey: "3k0")
        func uris(_ page: ListRecordsOutput) -> [String] { page.records.compactMap { $0.uri.split(separator: "/").last.map(String.init) } }

        let first = try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers, limit: 2)
        #expect(uris(first) == ["3k5", "3k4"] && first.cursor == "3k4")
        #expect(first.records.first?.value == ["n": 5] && first.records.first?.cid != nil)
        let second = try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers, limit: 2, cursor: first.cursor)
        #expect(uris(second) == ["3k3", "3k2"] && second.cursor == "3k2")
        let third = try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers, limit: 2, cursor: second.cursor)
        #expect(uris(third) == ["3k1"] && third.cursor == nil)
        // A whole collection in one page has no cursor; an empty one has no rows.
        let all = try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers)
        #expect(uris(all) == ["3k5", "3k4", "3k3", "3k2", "3k1"] && all.cursor == nil)
        #expect(try await fake.listRecords(repo: "did:plc:x", collection: "a.b") == ListRecordsOutput())
        // As the reference PDS answers: a cursor with every page that has rows, then an empty page.
        fake.cursors = .always
        let last = try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers, limit: 2, cursor: "3k2")
        #expect(uris(last) == ["3k1"] && last.cursor == "3k1")
        #expect(try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers, limit: 2, cursor: "3k1") == ListRecordsOutput())

        // The log: each call as it arrived.
        #expect(fake.calls.count == 7 && fake.calls.allSatisfy { $0.kind == .query && $0.nsid == "com.atproto.repo.listRecords" })
        #expect(fake.calls[1].query == "repo=did%3Aplc%3Ax&collection=to.atpota.tracker.number&limit=2&cursor=3k4")
        #expect(fake.calls[1].params == ["repo": "did:plc:x", "collection": "to.atpota.tracker.number", "limit": "2", "cursor": "3k4"])
        #expect(fake.calls[0].params["cursor"] == nil)
        fake.clearCalls()
        #expect(fake.calls.isEmpty && fake.calls(of: "com.atproto.repo.listRecords").isEmpty)
    }

    /// A cursor names a place, not a record: the next page is what sorts
    /// below it (the reference PDS's `rkey < cursor`, and
    /// scripts/preview/socialNet.mjs#listRecords), so a record deleted
    /// between two pages, as a drain beside a load does, stops nothing.
    @Test func theFakeGoesOnBelowACursorWhoseRecordHasGone() async throws {
        let fake = FakeRepoAgent()
        let rkeys = (0..<7).map { TID.encode(micros: 1_790_000_000_000_000 + UInt64($0) * 1_000_000, clockId: 0) }
        for rkey in rkeys { fake.seed(["rkey": .string(rkey)], collection: Self.numbers, rkey: rkey) }
        let space = "at://did:plc:x/space/to.atpota.tracker.personal/self"
        for rkey in rkeys { fake.seed(["rkey": .string(rkey)], collection: Self.numbers, rkey: rkey, space: space) }
        func names(_ page: ListRecordsOutput) -> [String] { page.records.compactMap { $0.uri.split(separator: "/").last.map(String.init) } }
        let newest = Array(rkeys.reversed())

        let first = try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers, limit: 3)
        #expect(names(first) == Array(newest[0..<3]) && first.cursor == newest[2])
        try await fake.deleteRecord(repo: "did:plc:x", collection: Self.numbers, rkey: newest[2])
        let second = try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers, limit: 3, cursor: first.cursor)
        #expect(names(second) == Array(newest[3..<6]) && second.cursor == newest[5])
        let third = try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers, limit: 3, cursor: second.cursor)
        #expect(names(third) == [newest[6]] && third.cursor == nil)

        // A space's listing goes on the same way.
        let inSpace = try await fake.spaceListRecords(space: space, repo: "did:plc:x", collection: Self.numbers, limit: 3)
        #expect(inSpace.records.map(\.rkey) == Array(newest[0..<3]))
        try await fake.spaceDeleteRecord(space: space, repo: "did:plc:x", collection: Self.numbers, rkey: newest[2])
        let next = try await fake.spaceListRecords(space: space, repo: "did:plc:x", collection: Self.numbers, limit: 3, cursor: inSpace.cursor)
        #expect(next.records.map(\.rkey) == Array(newest[3..<6]))

        // A cursor that names no record: what sorts below it, by its bytes.
        let between = newest[3] + "a"
        #expect(names(try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers, limit: 2, cursor: between)) == [newest[3], newest[4]])
        #expect(names(try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers, limit: 2, cursor: "zzzzzzzzzzzzz")) == [newest[0], newest[1]])
        #expect(try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers, cursor: "2222222222222") == ListRecordsOutput())
    }

    @Test func theFakeFailsAndAnswersAsScripted() async throws {
        let fake = FakeRepoAgent()
        fake.seed(["name": "Run"], collection: Self.numbers, rkey: "3k1")
        let later = XRPCError(status: 503, code: "VALIDATION_TRANSIENT_ERROR", message: "later")
        let put = "com.atproto.repo.putRecord"

        // The next two writes fail and change nothing; the third goes through.
        fake.failNext(put, with: later, times: 2)
        for _ in 1...2 {
            await #expect(throws: later) { try await fake.putRecord(repo: "did:plc:x", collection: Self.numbers, rkey: "3k1", record: ["name": "Walk"]) }
        }
        #expect(fake.record(collection: Self.numbers, rkey: "3k1") == ["name": "Run"])
        _ = try await fake.putRecord(repo: "did:plc:x", collection: Self.numbers, rkey: "3k1", record: ["name": "Walk"])
        #expect(fake.record(collection: Self.numbers, rkey: "3k1") == ["name": "Walk"])
        // A read is not a write's failure.
        fake.failNext(put, with: later)
        #expect(try await fake.getRecord(repo: "did:plc:x", collection: Self.numbers, rkey: "3k1").value == ["name": "Walk"])
        // Every call of a method, until it is healed.
        fake.heal()
        fake.fail("com.atproto.repo.listRecords", with: URLError(.notConnectedToInternet))
        for _ in 1...3 { await #expect(throws: URLError.self) { try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers) } }
        fake.heal("com.atproto.repo.listRecords")
        #expect(try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers).records.count == 1)

        // An answer given as it is, once.
        fake.answerNext("com.atproto.repo.listRecords", with: ["records": [["uri": "at://did:plc:x/a.b/r1", "value": [:]]], "cursor": "c1"])
        #expect(try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers).cursor == "c1")
        #expect(try await fake.listRecords(repo: "did:plc:x", collection: Self.numbers).cursor == nil)
        // A method the fake does not model answers only what was scripted.
        fake.answerNext("app.bsky.actor.getProfile", with: ["did": "did:plc:x", "handle": "x.test"])
        #expect(try await fake.getProfileViaProxy(actor: "did:plc:x") == ["did": "did:plc:x", "handle": "x.test"])
        #expect(fake.calls.last?.atprotoProxy == "did:web:api.bsky.app#bsky_appview" && fake.calls.last?.query == "actor=did%3Aplc%3Ax")
        await withKnownIssue {
            await #expect(throws: FakeRepoAgent.Unscripted.self) { try await fake.getProfileViaProxy(actor: "did:plc:x") }
        } matching: { issue in
            issue.description.contains("FakeRepoAgent does not model app.bsky.actor.getProfile")
        }
    }

    @Test(.timeLimit(.minutes(5))) func theFakeHoldsACallAtAGate() async throws {
        let fake = FakeRepoAgent()
        fake.seed(["name": "Run"], collection: Self.numbers, rkey: "3k1")
        let gate = MockGate()
        fake.hold("com.atproto.repo.getRecord", at: gate)
        let read = Task { try await fake.getRecord(repo: "did:plc:x", collection: Self.numbers, rkey: "3k1").value }
        // The call is logged when it arrives, and reads when it is let go.
        while fake.calls.isEmpty { try await Task.sleep(for: .milliseconds(1)) }
        _ = try await fake.putRecord(repo: "did:plc:x", collection: Self.numbers, rkey: "3k1", record: ["name": "Walk"])
        gate.open()
        #expect(try await read.value == ["name": "Walk"])
        #expect(fake.calls.map(\.nsid) == ["com.atproto.repo.getRecord", "com.atproto.repo.putRecord"])
        #expect(fake.calls.last?.input?["rkey"] == "3k1" && fake.calls.last?.kind == .procedure)
    }

    /// A sample record's keys come back in the order it was seeded with.
    @Test func theFakeKeepsARecordsKeyOrder() async throws {
        let fake = FakeRepoAgent()
        let sample = OrderedJSON.object([.init("text", .string("hi")), .init("createdAt", .string("2026-10-18T19:20:00.000Z")),
                                         .init("embed", .object([.init("$type", .string("app.bsky.embed.external"))]))])
        fake.seed(ordered: sample, collection: "app.bsky.feed.post", rkey: "3k1")
        let params: QueryItems = [("repo", .string("did:plc:x")), ("collection", .string("app.bsky.feed.post")), ("limit", .int(100))]
        let page = try await fake.queryOrdered("com.atproto.repo.listRecords", params: params, atprotoProxy: nil)
        guard case .object(let top) = page, case .array(let records)? = top.first?.value, case .object(let row)? = records.first else {
            Issue.record("the page is not { records: [{…}] }")
            return
        }
        #expect(row.map(\.key) == ["uri", "cid", "value"] && row.last?.value == sample)
        #expect(try await fake.query("com.atproto.repo.listRecords", params: params, atprotoProxy: nil) == page.json)
        #expect(fake.calls.map(\.kind) == [.queryOrdered, .query])
    }

    @Test func theFakeKeepsSpaces() async throws {
        let fake = FakeRepoAgent(did: "did:plc:x")
        let group = "to.atpota.tracker.group"
        let personal = try #require(try await fake.createSpace(["type": "to.atpota.tracker.personal", "skey": "self"]))
        #expect(personal == "at://did:plc:x/space/to.atpota.tracker.personal/self")
        // A space that is there already is refused by its code.
        await #expect { try await fake.createSpace(["type": "to.atpota.tracker.personal", "skey": "self"]) } throws: { error in
            (error as? XRPCError)?.code == "SpaceAlreadyExists"
        }
        let made = try #require(try await fake.createSpace(["type": .string(group), "appAccess": ["$type": "x#closed"]]))
        #expect(SpaceURI.parse(made)?.type == group && fake.spaces == [personal, made])
        #expect(try await fake.getSpace(space: made)?["appAccess"] == ["$type": "x#closed"])
        try await fake.updateSpace(["space": .string(made), "appAccess": ["$type": "x#open"]])
        #expect(try await fake.getSpace(space: made)?["appAccess"] == ["$type": "x#open"])

        // Members: added, replaced, listed a page at a time, removed.
        try await fake.putMember(space: made, did: "did:plc:x", read: true, write: true)
        try await fake.putMember(space: made, did: "did:plc:b", read: true, write: true)
        try await fake.putMember(space: made, did: "did:plc:b", read: true, write: false)
        #expect(fake.members(of: made) == [SpaceMember(did: "did:plc:x", read: true, write: true), SpaceMember(did: "did:plc:b", read: true, write: false)])
        let first = try await fake.listMembers(space: made, limit: 1)
        #expect(first.members.map(\.did) == ["did:plc:x"] && first.cursor == "did:plc:x")
        let second = try await fake.listMembers(space: made, limit: 1, cursor: first.cursor)
        #expect(second.members.map(\.did) == ["did:plc:b"] && second.cursor == nil)
        try await fake.removeMember(space: made, did: "did:plc:b")
        #expect(fake.members(of: made).map(\.did) == ["did:plc:x"])

        // Listed, all or by type.
        fake.seedSpace("at://did:plc:other/space/to.atpota.tracker.group/3kg", members: [SpaceMember(did: "did:plc:x", read: true, write: true)])
        #expect(try await fake.listSpaces(limit: 100).uris.count == 3)
        let groups = try await fake.listSpaces(limit: 100, type: group)
        #expect(groups.uris == [made, "at://did:plc:other/space/to.atpota.tracker.group/3kg"] && groups.cursor == nil)
        let one = try await fake.listSpaces(limit: 1)
        #expect(one.uris == [personal] && one.cursor == personal)

        // A space's records are not the public repo's.
        _ = try await fake.spacePutRecord(space: made, repo: "did:plc:x", collection: Self.numbers, rkey: "3k1", record: ["name": "Private"])
        fake.seed(["name": "Seeded"], collection: Self.numbers, rkey: "3k2", space: made)
        #expect(fake.record(collection: Self.numbers, rkey: "3k1") == nil)
        #expect(fake.record(collection: Self.numbers, rkey: "3k1", space: made) == ["name": "Private"])
        #expect(try await fake.spaceGetRecord(space: made, repo: "did:plc:x", collection: Self.numbers, rkey: "3k1")?["value"] == ["name": "Private"])
        let page = try await fake.spaceListRecords(space: made, repo: "did:plc:x", collection: Self.numbers)
        #expect(page.records.map(\.rkey) == ["3k2", "3k1"] && page.records.first?.value == ["name": "Seeded"])
        #expect(page.records.allSatisfy { $0.collection == nil && $0.cid != nil })
        #expect(try await fake.describeRepo(repo: "did:plc:x") == [])
        try await fake.spaceDeleteRecord(space: made, repo: "did:plc:x", collection: Self.numbers, rkey: "3k1")
        #expect(fake.rkeys(collection: Self.numbers, space: made) == ["3k2"])
        // Deleting the space takes its records with it.
        try await fake.deleteSpace(space: made)
        #expect(fake.spaces.count == 2 && fake.rkeys(collection: Self.numbers, space: made).isEmpty)
        await #expect { try await fake.getSpace(space: made) } throws: { ($0 as? XRPCError)?.code == "SpaceNotFound" }
    }

    @Test func theFakeTakesUploadsAndIsSharedBetweenTasks() async throws {
        let fake = FakeRepoAgent()
        let blob = try await fake.uploadBlob(Data([255, 216, 255]), encoding: "image/jpeg")
        #expect(blob.objectValue?["blob"]?.objectValue?["mimeType"] == "image/jpeg" && blob.objectValue?["blob"]?.objectValue?["size"] == 3)
        #expect(blob.objectValue?["blob"]?.objectValue?["$type"] == "blob")
        let plain = try await fake.uploadBlob(Data(), encoding: nil)
        #expect(plain.objectValue?["blob"]?.objectValue?["mimeType"] == "application/octet-stream")
        #expect(fake.calls.map(\.kind) == [.upload, .upload] && fake.calls.first?.bytes == Data([255, 216, 255]))
        #expect(fake.calls.first?.encoding == "image/jpeg" && fake.calls.last?.encoding == nil)

        let agent: any RepoAgent = fake
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<32 {
                group.addTask {
                    _ = try await agent.putRecord(repo: "did:plc:x", collection: Self.numbers, rkey: "r\(index)", record: ["n": .int(index)])
                }
            }
            try await group.waitForAll()
        }
        #expect(fake.rkeys(collection: Self.numbers).count == 32)
    }
}
