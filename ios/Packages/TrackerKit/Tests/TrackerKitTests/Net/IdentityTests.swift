// 03-services.md §5.13 and §5.1's address rows. The answers beyond them come
// from driving `utils/didResolver.js`, `appViewService.js` and
// `plcDirectoryService.js` with a fake `fetch` (node 22).

import Foundation
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct HostSettingsTests {
    private let kv = MemoryKeyValueStore()
    private var hosts: HostSettings { HostSettings(kv: kv) }

    @Test func xrpcAddresses() {
        let params: QueryItems = [("a", .int(1)), ("b", nil), ("d", .string("x y")), ("e", .bool(false)),
                                  ("f", .string("")), ("g", .list(["p", "q"]))]
        #expect(hosts.xrpcURL("m", params).absoluteString == "https://public.api.bsky.app/xrpc/m?a=1&d=x+y&e=false&f=&g=p%2Cq")
        #expect(hosts.xrpcURL("m", []).absoluteString == "https://public.api.bsky.app/xrpc/m")
        #expect(hosts.xrpcURL("app.bsky.actor.searchActorsTypeahead", [("q", .string("mira ok")), ("limit", .int(8))]).absoluteString
            == "https://public.api.bsky.app/xrpc/app.bsky.actor.searchActorsTypeahead?q=mira+ok&limit=8")
        #expect(hosts.xrpcURL("m", [("a", .int(1))], at: HostSettings.peopleSearch).absoluteString == "https://typeahead.waow.tech/xrpc/m?a=1")
    }

    @Test func whomASearchForPeopleAsks() {
        #expect(hosts.peopleSearchHosts() == ["https://typeahead.waow.tech", "https://public.api.bsky.app"])
        hosts.setAppViewURL("https://view.test/")
        #expect(hosts.peopleSearchHosts() == ["https://view.test"])
        hosts.setAppViewURL(nil)
        #expect(hosts.peopleSearchHosts().count == 2)
    }

    @Test func plcAddresses() {
        #expect(hosts.plcURL(did: "did:plc:abc", subPath: "/log").absoluteString == "https://plc.directory/did%3Aplc%3Aabc/log")
        #expect(hosts.plcURL(did: "did:plc:abc").absoluteString == "https://plc.directory/did%3Aplc%3Aabc")
        #expect(hosts.plcURL(did: "did:plc:abc", subPath: "//log/audit").absoluteString
            == "https://plc.directory/did%3Aplc%3Aabc/log/audit")
        #expect(hosts.plcURL(did: "did:plc:abc", subPath: "/").absoluteString == "https://plc.directory/did%3Aplc%3Aabc/")
    }

    @Test func aChosenAppView() {
        hosts.setAppViewURL("https://x.example///")
        #expect(kv.string(forKey: "tracker-appview-url") == "https://x.example")
        #expect(hosts.appViewURL() == "https://x.example")
        #expect(hosts.xrpcURL("m").absoluteString == "https://x.example/xrpc/m")
        hosts.setAppViewURL(nil)
        #expect(kv.string(forKey: "tracker-appview-url") == nil)
        #expect(hosts.appViewURL() == "https://public.api.bsky.app")
        hosts.setAppViewURL("https://x.example")
        hosts.setAppViewURL("")
        #expect(hosts.appViewURL() == HostSettings.defaultAppView)
        hosts.setAppViewURL("///")
        #expect(hosts.appViewURL() == HostSettings.defaultAppView)
    }

    @Test func aChosenDirectory() {
        hosts.setPLCDirectoryURL("https://plc.example/")
        #expect(kv.string(forKey: "tracker-plc-directory-url") == "https://plc.example")
        #expect(hosts.plcURL(did: "did:plc:a").absoluteString == "https://plc.example/did%3Aplc%3Aa")
        #expect(hosts.appViewURL() == HostSettings.defaultAppView)
        hosts.setPLCDirectoryURL(nil)
        #expect(hosts.plcDirectoryURL() == "https://plc.directory")
    }

    /// A value the web stored, or an older build: read on every call, its slashes dropped.
    @Test func aStoredValueIsReadEachTime() {
        let settings = hosts
        kv.setString("https://raw.example//", forKey: HostSettings.appViewKey)
        #expect(settings.appViewURL() == "https://raw.example")
        kv.setString(nil, forKey: HostSettings.appViewKey)
        #expect(settings.appViewURL() == HostSettings.defaultAppView)
    }

    @Test func theProxyHeader() {
        #expect(HostSettings.appViewProxyHeader == "did:web:api.bsky.app#bsky_appview")
    }
}

struct PublicAppViewTests {
    private func view(_ net: MockTransport) -> PublicAppView {
        PublicAppView(hosts: HostSettings(kv: MemoryKeyValueStore()), transport: net)
    }

    @Test func getAnswersAnyStatus() async throws {
        let net = MockTransport(.json(["actors": []]), .json(["error": "InvalidRequest"], status: 400), .text("<html>"))
        let v = view(net)
        let ok = try await v.get("m", [("q", .string("a"))])
        #expect(ok.status == 200)
        #expect(ok.json == ["actors": []])
        let refused = try await v.get("m", [])
        #expect(refused.status == 400)
        #expect(refused.json == ["error": "InvalidRequest"])
        // Not JSON: nil beside a 200, which a service reads as failed.
        let page = try await v.get("m", [])
        #expect(page.status == 200)
        #expect(page.json == nil)
        #expect(net.urls == ["https://public.api.bsky.app/xrpc/m?q=a", "https://public.api.bsky.app/xrpc/m", "https://public.api.bsky.app/xrpc/m"])
    }

    @Test func getThrowsOnlyWithoutAnAnswer() async {
        await #expect(throws: URLError.self) { try await view(MockTransport(.offline)).get("m", []) }
    }

    @Test func profilesRepeatActors() async throws {
        let query = PublicAppView.actorsQuery(["did:plc:a", "did:web:ex.com"])
        #expect(query == "actors=did%3Aplc%3Aa&actors=did%3Aweb%3Aex.com")
        let net = MockTransport(.json(["profiles": []]))
        _ = try await view(net).getProfiles(rawQuery: query)
        #expect(net.urls == ["https://public.api.bsky.app/xrpc/app.bsky.actor.getProfiles?actors=did%3Aplc%3Aa&actors=did%3Aweb%3Aex.com"])
    }
}

struct IdentityTests {
    private func resolver(_ net: MockTransport) -> IdentityResolver {
        IdentityResolver(hosts: HostSettings(kv: MemoryKeyValueStore()), transport: net)
    }

    private static func document(_ endpoint: String) -> JSONValue {
        ["service": [["id": "#atproto_pds", "type": "AtprotoPersonalDataServer", "serviceEndpoint": .string(endpoint)]]]
    }

    // MARK: The document

    @Test func pdsEndpoints() {
        func endpoint(_ services: JSONValue) -> String? { IdentityResolver.extractPdsEndpoint(["service": services]) }
        #expect(endpoint([["id": "#atproto_pds", "type": "AtprotoPersonalDataServer", "serviceEndpoint": "https://pds.example"]])
            == "https://pds.example")
        #expect(endpoint([["id": "did:plc:x#atproto_pds", "type": "AtprotoPersonalDataServer", "serviceEndpoint": "https://p"]])
            == "https://p")
        #expect(endpoint([["id": "#atproto_pds"]]) == nil)
        #expect(endpoint([["id": "#x", "type": "Y"]]) == nil)
        #expect(IdentityResolver.extractPdsEndpoint(nil) == nil)
        #expect(IdentityResolver.extractPdsEndpoint([:]) == nil)
        // The first that matches decides, an empty endpoint too.
        #expect(endpoint([["id": "#atproto_pds", "serviceEndpoint": ""],
                          ["type": "AtprotoPersonalDataServer", "serviceEndpoint": "https://second"]]) == nil)
        #expect(endpoint([["id": "#atproto_labeler", "serviceEndpoint": "https://l"],
                          ["id": "#atproto_pds", "serviceEndpoint": "https://p"]]) == "https://p")
    }

    @Test func documents() async throws {
        let net = MockTransport(.json(["id": "x"]), .json(["id": "y"]))
        let r = resolver(net)
        #expect(try await r.fetchDidDocument("did:web:example.com") == ["id": "x"])
        #expect(try await r.fetchDidDocument("did:plc:abc") == ["id": "y"])
        #expect(net.urls == ["https://example.com/.well-known/did.json", "https://plc.directory/did%3Aplc%3Aabc"])
    }

    @Test func aDocumentThatDoesNotCome() async {
        let net = MockTransport(.status(404), .status(410), .status(503))
        let r = resolver(net)
        await #expect(throws: HTTPStatusError(status: nil, message: "Unsupported DID method: did:key:z")) {
            try await r.fetchDidDocument("did:key:z")
        }
        #expect(net.requests.isEmpty)
        await #expect(throws: HTTPStatusError(status: 404, message: "PLC directory lookup failed: HTTP 404")) {
            try await r.fetchDidDocument("did:plc:x")
        }
        await #expect(throws: HTTPStatusError(status: 410, message: "PLC directory lookup failed: HTTP 410")) {
            try await r.fetchFromPlcDirectory("did:plc:x", subPath: "/log")
        }
        await #expect(throws: HTTPStatusError(status: 503, message: "did:web document fetch failed: HTTP 503")) {
            try await r.fetchDidDocument("did:web:example.com")
        }
    }

    // MARK: Handles

    @Test func aHandleIsKept() async {
        let net = MockTransport(.json(["handle": "a.test"]), .json(["handle": "handle.invalid"]), .status(404), .offline, .text("<html>"))
        let r = resolver(net)
        for _ in 0..<2 {
            #expect(await r.resolveDidToHandle("did:plc:1") == "a.test")
            #expect(await r.resolveDidToHandle("did:plc:2") == nil)
            #expect(await r.resolveDidToHandle("did:plc:3") == nil)
            #expect(await r.resolveDidToHandle("did:plc:4") == nil)
            #expect(await r.resolveDidToHandle("did:plc:5") == nil)
        }
        #expect(net.requests.count == 5)
        #expect(net.urls.first == "https://public.api.bsky.app/xrpc/app.bsky.actor.getProfile?actor=did%3Aplc%3A1")
    }

    @Test func noDidAsksNothing() async {
        let r = resolver(MockTransport())
        #expect(await r.resolveDidToHandle(nil) == nil)
        #expect(await r.resolveDidToHandle("") == nil)
    }

    /// The web has no cancelled lookup; a cancelled one here isn't an answer.
    @Test func aCancelledLookupIsNotKept() async {
        let r = resolver(MockTransport(.failure(CancellationError()), .json(["handle": "a.test"])))
        #expect(await r.resolveDidToHandle("did:plc:1") == nil)
        #expect(await r.resolveDidToHandle("did:plc:1") == "a.test")
    }

    @Test func handleToDid() async throws {
        let net = MockTransport(.json(["did": "did:plc:a"]), .json([:]), .json([:], status: 400), .text("<html>"), .text("null"))
        let r = resolver(net)
        #expect(try await r.resolveHandleToDid("a.test") == "did:plc:a")
        #expect(net.urls == ["https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle?handle=a.test"])
        #expect(try await r.resolveHandleToDid("a.test") == nil)
        await #expect(throws: HTTPStatusError(status: 400, message: "Failed to resolve handle nobody.test: HTTP 400")) {
            try await r.resolveHandleToDid("nobody.test")
        }
        // Nothing answered the question: not an `HTTPStatusError`, so Try again is offered.
        await #expect(throws: DecodingError.self) { try await r.resolveHandleToDid("a.test") }
        await #expect(throws: DecodingError.self) { try await r.resolveHandleToDid("a.test") }
    }

    // MARK: The PDS

    @Test func aHandleToItsPds() async throws {
        let net = MockTransport(.json(["did": "did:plc:a"]), .json(Self.document("https://pds.example/")))
        let found = try await resolver(net).resolvePdsEndpoint("a.test")
        #expect(found == DidResolution(did: "did:plc:a", pdsEndpoint: "https://pds.example/",
                                       didDoc: try #require(Self.document("https://pds.example/").objectValue)))
        #expect(net.urls == ["https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle?handle=a.test",
                             "https://plc.directory/did%3Aplc%3Aa"])
    }

    @Test func noPds() async {
        let net = MockTransport(.json(["did": "did:plc:a"]), .json([:]), .text("null"), .json(["did": ""]), .json([:]))
        let r = resolver(net)
        await #expect(throws: HTTPStatusError(status: nil, message: "No PDS endpoint found for a.test (did:plc:a)")) {
            try await r.resolvePdsEndpoint("a.test")
        }
        await #expect(throws: HTTPStatusError(status: nil, message: "No PDS endpoint found for did:plc:a (did:plc:a)")) {
            try await r.resolvePdsEndpoint("did:plc:a")
        }
        await #expect(throws: HTTPStatusError(status: nil, message: "Unsupported DID method: ")) {
            try await r.resolvePdsEndpoint("a.test")
        }
        await #expect(throws: DecodingError.self) { try await r.resolvePdsEndpoint("a.test") }
    }

    // MARK: Records

    @Test func aRecord() async throws {
        let net = MockTransport(.json(Self.document("https://pds.example")), .json(["uri": "at://x", "cid": "c", "value": ["a": 1]]))
        let record = try await resolver(net).getRecordFromPds("did:plc:a", collection: "app.ethogram.entry", rkey: "a'b c")
        #expect(record == PdsRecord(did: "did:plc:a", pdsEndpoint: "https://pds.example", uri: "at://x", cid: "c", value: ["a": 1]))
        #expect(net.urls.last == "https://pds.example/xrpc/com.atproto.repo.getRecord?repo=did%3Aplc%3Aa&collection=app.ethogram.entry&rkey=a'b%20c")
    }

    @Test(arguments: ["{}", "null", #"{"uri":"","cid":null,"value":null}"#])
    func aBareAnswerFillsIn(_ body: String) async throws {
        let net = MockTransport(.json(Self.document("https://pds.example/")), .text(body))
        let record = try await resolver(net).getRecordFromPds("did:plc:a", collection: "c.d.e", rkey: "r")
        #expect(record == PdsRecord(did: "did:plc:a", pdsEndpoint: "https://pds.example/", uri: "at://did:plc:a/c.d.e/r", cid: nil, value: [:]))
        // The endpoint is used as the document spells it.
        #expect(net.urls.last == "https://pds.example//xrpc/com.atproto.repo.getRecord?repo=did%3Aplc%3Aa&collection=c.d.e&rkey=r")
    }

    @Test func aRecordThatDoesNotCome() async {
        let doc = MockTransport.Answer.json(Self.document("https://pds.example"))
        let net = MockTransport(doc, .json(["error": "RecordNotFound"], status: 400), doc, .text("<html>"), doc, .offline)
        let r = resolver(net)
        await #expect(throws: XRPCError(status: 400, code: "RecordNotFound", message: "getRecord 400 for did:plc:a/c.d.e/r")) {
            try await r.getRecordFromPds("did:plc:a", collection: "c.d.e", rkey: "r")
        }
        await #expect(throws: DecodingError.self) { try await r.getRecordFromPds("did:plc:a", collection: "c.d.e", rkey: "r") }
        await #expect(throws: URLError.self) { try await r.getRecordFromPds("did:plc:a", collection: "c.d.e", rkey: "r") }
    }

    /// Only the host's word that a record isn't there, or its own list's: a 404
    /// is also what a server in front of it says, and that one is asked again.
    @Test func aRecordThatIsNotThere() async throws {
        let answers: [(MockTransport.Answer, RemoteReadFailure)] = [
            (.json(["error": "RecordNotFound", "message": "Record not found"], status: 404), .missing),
            (.json(["error": "InvalidRequest", "message": "Could not locate record: at://x"], status: 400), .missing),
            (.text("record not found", status: 404), .missing),
            (.text("\"record not found\"", status: 404), .missing), (.text("[\"record not found\"]", status: 404), .missing),
            (.json(["error": "RepoTakendown", "message": "Repo is unavailable"], status: 400), .missing),
            (.text("<html><body>404 Not Found</body></html>", status: 404), .failed),
            (.text(" <p>DNS record not found</p>", status: 404), .failed),
            (.text("404 page not found", status: 404), .failed),
            (.json(["message": "no Route matched with those values"], status: 404), .failed),
            (.status(404), .failed), (.status(502), .failed),
        ]
        for (i, (answer, want)) in answers.enumerated() {
            func read(_ list: MockTransport.Answer) async throws -> (RemoteReadFailure, asked: Int) {
                let net = MockTransport { request in
                    try (request.path.hasSuffix("getRecord") ? answer : request.path.hasSuffix("listRecords") ? list
                        : .json(Self.document("https://pds.example"))).get()
                }
                let r = resolver(net)
                let error = await #expect(throws: XRPCError.self) { try await r.getRecordFromPds("did:plc:a", collection: "c.d.e", rkey: "r") }
                return (TrackerPage.remoteReadFailure(try #require(error)), net.requests.count - 2)
            }
            // The list is asked for only after a 404 that doesn't say.
            let asks = want == .failed && i < answers.count - 1 ? 1 : 0
            #expect(try await read(.status(502)) == (want, asks), "\(i)")
            #expect(try await read(.json(["records": [["uri": "at://did:plc:a/c.d.e/r", "value": [:]]]])) == (want, asks), "\(i)")
            #expect(try await read(.json(["records": []])) == (asks == 1 ? .missing : want, asks), "\(i)")
            #expect(try await read(.json(["records": .null])) == (asks == 1 ? .missing : want, asks), "\(i)")
        }
    }

    @Test func aPageOfRecords() async throws {
        let net = MockTransport(.json(["records": [], "cursor": "n"]), .json(["records": []]), .status(502), .text("null"),
                                .json([:]), .text("[]"), .json(["records": "x"]), .json(["records": .null]))
        let r = resolver(net)
        func page(_ cursor: String?, _ limit: Int = 100) async throws -> JSONObject {
            try await r.listRecordsFromPds(pdsEndpoint: "https://pds.example", did: "did:plc:a", collection: "c.d.e", cursor: cursor, limit: limit)
        }
        #expect(try await page("a+b/c=") == ["records": [], "cursor": "n"])
        #expect(try await page("", 5) == ["records": []])
        await #expect(throws: HTTPStatusError(status: 502, message: "listRecords 502 for did:plc:a/c.d.e")) { try await page(nil) }
        // An answer with no list in it isn't an empty page.
        for _ in 0 ..< 4 { await #expect(throws: DecodingError.self) { try await page(nil) } }
        #expect(try await page(nil) == ["records": .null])
        let base = "https://pds.example/xrpc/com.atproto.repo.listRecords?repo=did%3Aplc%3Aa&collection=c.d.e"
        #expect(net.urls.prefix(3) == [base + "&limit=100&cursor=a%2Bb%2Fc%3D", base + "&limit=5", base + "&limit=100"])
    }

    /// Whoever keeps the host says how long a page of theirs is, and what a record of it holds.
    @Test func aPageOfSomeoneElses() async throws {
        let long = JSONValue.string(String(repeating: "lorem ipsum ", count: 5000))
        let record: JSONValue = ["uri": "at://did:plc:a/c.d.e/r", "value": ["name": long, "goal": ["type": "reach"]]]
        let net = MockTransport(
            .json(["records": .array([record])]), .json(["records": .array([record, record])]),
            .json(["id": "did:plc:a", "service": [["id": "#atproto_pds", "serviceEndpoint": "https://pds.example"]]]), .json(record))
        let r = resolver(net)
        let page = try await r.listRecordsFromPds(pdsEndpoint: "https://pds.example", did: "did:plc:a", collection: "c.d.e", limit: 1)
        let value = page["records"]?.arrayValue?.first?.objectValue?["value"]?.objectValue
        #expect(value?["name"]?.stringValue?.count == 200)
        #expect(value?["goal"] == ["type": "reach"])
        await #expect(throws: DecodingError.self) {
            try await r.listRecordsFromPds(pdsEndpoint: "https://pds.example", did: "did:plc:a", collection: "c.d.e", limit: 1)
        }
        #expect(try await r.getRecordFromPds("did:plc:a", collection: "c.d.e", rkey: "r").value["name"]?.stringValue?.count == 200)
    }
}
