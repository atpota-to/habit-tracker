import Foundation
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The public hosts and the identity resolver (unit 3c; 00 §3.6, C-107;
/// 03 §2.7, §2.8.15, §2.8.16, §3.7): `HostSettings`, `PublicAppView` and
/// `IdentityResolver`, ports of appViewService.js, plcDirectoryService.js
/// and didResolver.js.
///
/// First 03 §5.1's rows about them and §5.13's vectors, each against a
/// scripted transport; then what the port reads as a typed value where the
/// JS hands on whatever it found; then the three modules against the web's
/// own, call by call (`js-identity.json`, written by
/// `ios/Tools/trackerkit-data/identity.mjs`). No test reaches a host.
@Suite struct IdentityTests {
    static let alice = "did:plc:alice"
    static let pds = "https://pds.example"
    static let profile = "to.atpota.tracker.profile"

    static func hosts(appView: String? = nil, plc: String? = nil) -> HostSettings {
        let kv = MemoryKeyValueStore()
        kv.setString(appView, forKey: HostSettings.appViewKey)
        kv.setString(plc, forKey: HostSettings.plcKey)
        return HostSettings(kv: kv)
    }

    static func document(_ endpoint: String = pds) -> JSONValue {
        ["id": .string(alice), "service": [["id": "#atproto_pds", "type": "AtprotoPersonalDataServer", "serviceEndpoint": .string(endpoint)]]]
    }

    // MARK: HostSettings

    @Test func theHostsAndTheirKeysAreTheWebs() {
        #expect(HostSettings.defaultAppView == "https://public.api.bsky.app")
        #expect(HostSettings.defaultPLC == "https://plc.directory")
        #expect(HostSettings.appViewKey == "tracker-appview-url")
        #expect(HostSettings.plcKey == "tracker-plc-directory-url")
        let none = Self.hosts()
        #expect(none.appViewURL() == HostSettings.defaultAppView)
        #expect(none.plcDirectoryURL() == HostSettings.defaultPLC)
    }

    /// The proxy header has one literal, the repo agent's (coordinator
    /// ruling (a), 00 §3.6): never the override.
    @Test func theProxyHeaderIsTheRepoAgentsConstant() {
        #expect(HostSettings.appViewProxyHeader == "did:web:api.bsky.app#bsky_appview")
        #expect(HostSettings.appViewProxyHeader == AppViewProxy.header)
        let elsewhere = Self.hosts(appView: "https://appview.test")
        #expect(elsewhere.appViewURL() == "https://appview.test" && HostSettings.appViewProxyHeader == AppViewProxy.header)
    }

    /// 03 §5.13: the override loses every "/" at its end on the way in, and
    /// nil takes it away.
    @Test func setAppViewURLStripsTrailingSlashesAndNilResets() {
        let kv = MemoryKeyValueStore()
        let hosts = HostSettings(kv: kv)
        hosts.setAppViewURL("https://x.example///")
        #expect(kv.string(forKey: HostSettings.appViewKey) == "https://x.example")
        #expect(hosts.appViewURL() == "https://x.example")
        hosts.setAppViewURL(nil)
        #expect(kv.string(forKey: HostSettings.appViewKey) == nil)
        #expect(hosts.appViewURL() == "https://public.api.bsky.app")
        hosts.setPLCDirectoryURL("https://plc.test//")
        #expect(hosts.plcDirectoryURL() == "https://plc.test")
        hosts.setPLCDirectoryURL("")
        #expect(kv.string(forKey: HostSettings.plcKey) == nil && hosts.plcDirectoryURL() == "https://plc.directory")
    }

    /// The override is read at every call, and stripped there too when
    /// someone else wrote it.
    @Test func theOverrideIsReadAtEveryCall() {
        let kv = MemoryKeyValueStore()
        let hosts = HostSettings(kv: kv)
        #expect(hosts.xrpcURL("m")?.absoluteString == "https://public.api.bsky.app/xrpc/m")
        kv.setString("https://later.example//", forKey: HostSettings.appViewKey)
        #expect(hosts.xrpcURL("m")?.absoluteString == "https://later.example/xrpc/m")
        kv.setString("///", forKey: HostSettings.appViewKey)
        #expect(hosts.appViewURL() == "")             // as the web reads it
        #expect(hosts.xrpcURL("m") == nil)             // and no address
    }

    /// 03 §5.1 rows 3 and 4: the query is form-encoded in order; nil is
    /// dropped and `""`, `0` and `false` are kept; no "?" with no params.
    @Test func xrpcURLEncodesItsParamsAsURLSearchParams() {
        let hosts = Self.hosts()
        let url = hosts.xrpcURL("m", [("a", .int(1)), ("b", nil), ("d", .string("x y")), ("e", .bool(false)), ("f", .string("")), ("g", .list(["p", "q"]))])
        #expect(url?.absoluteString == "https://public.api.bsky.app/xrpc/m?a=1&d=x+y&e=false&f=&g=p%2Cq")
        #expect(hosts.xrpcURL("m", [])?.absoluteString == "https://public.api.bsky.app/xrpc/m")
        #expect(hosts.xrpcURL("m", [("b", nil)])?.absoluteString == "https://public.api.bsky.app/xrpc/m")
    }

    /// 03 §5.13 and §2.8.15: `encodeURIComponent` of the DID, then the
    /// sub-path without its leading "/"s.
    @Test func plcURLEncodesTheDIDAndKeepsTheSubPath() {
        let hosts = Self.hosts()
        #expect(hosts.plcURL(did: "did:plc:abc", subPath: "/log")?.absoluteString == "https://plc.directory/did%3Aplc%3Aabc/log")
        #expect(hosts.plcURL(did: "did:plc:abc")?.absoluteString == "https://plc.directory/did%3Aplc%3Aabc")
        #expect(hosts.plcURL(did: "did:plc:abc", subPath: "//log/audit")?.absoluteString == "https://plc.directory/did%3Aplc%3Aabc/log/audit")
        #expect(hosts.plcText(did: "did:plc:abc!*'()~ +", subPath: "") == "https://plc.directory/did%3Aplc%3Aabc!*'()~%20%2B")
        #expect(Self.hosts(plc: "https://plc.test/dir/").plcURL(did: "did:plc:x")?.absoluteString == "https://plc.test/dir/did%3Aplc%3Ax")
    }

    /// An http or https address with a host, and nothing else, is one a
    /// read is sent to.
    @Test func onlyAnAbsoluteWebAddressIsAnAddress() {
        #expect(HostSettings.address("https://x.example/a")?.absoluteString == "https://x.example/a")
        #expect(HostSettings.address("HTTP://x.example/a") != nil)
        #expect(HostSettings.address("/xrpc/m") == nil)
        #expect(HostSettings.address("x/xrpc/m") == nil)
        #expect(HostSettings.address("//host/xrpc/m") == nil)
        #expect(HostSettings.address("ftp://x.example/a") == nil)
        #expect(HostSettings.address("https:///a") == nil)
        #expect(HostSettings.address("https://exa mple.com/.well-known/did.json") == nil)
        #expect(HostSettings.address("") == nil)
    }

    // MARK: PublicAppView

    /// 03 §5.1 row 6: the typeahead's address.
    @Test func theTypeaheadIsAFormEncodedGET() async throws {
        let transport = MockTransport()
        transport.enqueue(.json(200, ["actors": []]))
        let appView = PublicAppView(hosts: Self.hosts(), transport: transport)
        let answer = try await appView.get("app.bsky.actor.searchActorsTypeahead", [("q", .string("mira ok")), ("limit", .int(8))])
        #expect(answer.status == 200 && answer.json == ["actors": []])
        let sent = try #require(transport.requests.first)
        #expect(sent.url.absoluteString == "https://public.api.bsky.app/xrpc/app.bsky.actor.searchActorsTypeahead?q=mira+ok&limit=8")
        #expect(sent.method == .GET && sent.headers.isEmpty && sent.body == nil)
    }

    /// 03 §5.1 row 7: `actors=` once per DID, `encodeURIComponent`'d.
    @Test func getProfilesRepeatsActors() async throws {
        #expect(PublicAppView.profilesQuery(actors: ["did:plc:a", "did:web:ex.com"]) == "actors=did%3Aplc%3Aa&actors=did%3Aweb%3Aex.com")
        #expect(PublicAppView.profilesQuery(actors: ["a b+c"]) == "actors=a%20b%2Bc")
        #expect(PublicAppView.profilesQuery(actors: []) == "")
        let transport = MockTransport()
        transport.enqueue(.json(200, ["profiles": [["did": "did:plc:a", "handle": "a.test"]]]))
        let appView = PublicAppView(hosts: Self.hosts(appView: "https://appview.test/"), transport: transport)
        let answer = try await appView.getProfiles(rawQuery: PublicAppView.profilesQuery(actors: ["did:plc:a", "did:web:ex.com"]))
        #expect(answer.status == 200 && answer.json?.objectValue?["profiles"]?.arrayValue?.count == 1)
        #expect(transport.requests.map(\.url.absoluteString)
            == ["https://appview.test/xrpc/app.bsky.actor.getProfiles?actors=did%3Aplc%3Aa&actors=did%3Aweb%3Aex.com"])
    }

    /// The status first, and the body only when it is 2xx, as every caller
    /// reads `res`.
    @Test func aReadAnswersItsStatusAndA2xxBody() async throws {
        let transport = MockTransport()
        let appView = PublicAppView(hosts: Self.hosts(), transport: transport)
        transport.enqueue(.text(502, "<html>"))
        let failed = try await appView.get("m")
        #expect(failed.status == 502 && failed.json == nil)
        transport.enqueue(.json(400, ["error": "InvalidRequest"]))
        #expect(try await appView.get("m").json == nil)
        transport.enqueue(.text(200, "null"))
        #expect(try await appView.get("m").json == .null)
        transport.enqueue(.text(299, "\u{FEFF}[1]"))
        #expect(try await appView.get("m").json == [1])
        transport.enqueue(.text(200, "<html>"))
        await #expect(throws: JSONSyntaxError.self) { try await appView.get("m") }
        transport.enqueue(.text(200, ""))
        await #expect(throws: JSONSyntaxError.self) { try await appView.get("m") }
        transport.enqueue(throwing: URLError(.notConnectedToInternet))
        await #expect(throws: URLError(.notConnectedToInternet)) { try await appView.get("m") }
        #expect(transport.requests.count == 7 && transport.unused == 0)
    }

    @Test func anAppViewThatIsNoAddressSendsNothing() async throws {
        let transport = MockTransport()
        let appView = PublicAppView(hosts: Self.hosts(appView: "https://bad host"), transport: transport)
        await #expect(throws: URLError(.badURL)) { try await appView.get("m") }
        await #expect(throws: URLError(.badURL)) { try await appView.getProfiles(rawQuery: "actors=x") }
        #expect(transport.requests.isEmpty)
    }

    // MARK: IdentityResolver: 03 §5.13

    @Test func extractPdsEndpointsFiveCases() {
        let full: JSONObject = ["service": [["id": "#atproto_pds", "type": "AtprotoPersonalDataServer", "serviceEndpoint": "https://pds.example"]]]
        #expect(IdentityResolver.extractPdsEndpoint(full) == "https://pds.example")
        let fullFormID: JSONObject = ["service": [["id": "did:plc:x#atproto_pds", "type": "AtprotoPersonalDataServer", "serviceEndpoint": "https://p"]]]
        #expect(IdentityResolver.extractPdsEndpoint(fullFormID) == "https://p")
        #expect(IdentityResolver.extractPdsEndpoint(["service": [["id": "#atproto_pds"]]]) == nil)
        #expect(IdentityResolver.extractPdsEndpoint(["service": [["id": "#x", "type": "Y"]]]) == nil)
        #expect(IdentityResolver.extractPdsEndpoint(nil) == nil)
    }

    @Test func aDidWebDocumentIsReadFromItsWellKnownAddress() async throws {
        let transport = MockTransport()
        transport.enqueue(.json(200, Self.document()))
        let resolver = IdentityResolver(hosts: Self.hosts(), transport: transport)
        let doc = try await resolver.fetchDidDocument("did:web:example.com")
        #expect(doc == Self.document().objectValue)
        let sent = try #require(transport.requests.first)
        #expect(sent.method == .GET && sent.url.absoluteString == "https://example.com/.well-known/did.json")
        #expect(sent.headers.isEmpty && sent.body == nil)
    }

    @Test func anUnsupportedDIDMethodThrowsWithoutAsking() async {
        let transport = MockTransport()
        let resolver = IdentityResolver(hosts: Self.hosts(), transport: transport)
        await #expect(throws: HTTPStatusError(status: nil, message: "Unsupported DID method: did:key:z")) {
            try await resolver.fetchDidDocument("did:key:z")
        }
        #expect(transport.requests.isEmpty)
    }

    /// C-107: the status is kept beside the message's "HTTP NNN".
    @Test func aPLC404ThrowsWithItsStatus() async {
        let transport = MockTransport()
        transport.enqueue(.json(404, ["message": "DID not registered: did:plc:nobody"]))
        let resolver = IdentityResolver(hosts: Self.hosts(), transport: transport)
        await #expect(throws: HTTPStatusError(status: 404, message: "PLC directory lookup failed: HTTP 404")) {
            try await resolver.fetchDidDocument("did:plc:nobody")
        }
        #expect(transport.requests.map(\.url.absoluteString) == ["https://plc.directory/did%3Aplc%3Anobody"])
        #expect(isRecordNotFound(HTTPStatusError(status: 404, message: "PLC directory lookup failed: HTTP 404")))
    }

    /// 03 §5.13: handle.invalid, a 404 and a request with no answer are each
    /// kept as nil, and the second call asks nothing.
    @Test func resolveDidToHandleKeepsEveryAnswerFailuresIncluded() async {
        let transport = MockTransport()
        let resolver = IdentityResolver(hosts: Self.hosts(), transport: transport)
        transport.enqueue(.json(200, ["did": "did:plc:a", "handle": "handle.invalid"]))
        #expect(await resolver.resolveDidToHandle("did:plc:a") == nil)
        #expect(await resolver.resolveDidToHandle("did:plc:a") == nil)
        #expect(transport.requests.count == 1)
        #expect(transport.requests.first?.url.absoluteString == "https://public.api.bsky.app/xrpc/app.bsky.actor.getProfile?actor=did%3Aplc%3Aa")

        transport.enqueue(.json(404, ["error": "NotFound"]))
        #expect(await resolver.resolveDidToHandle("did:plc:b") == nil)
        #expect(await resolver.resolveDidToHandle("did:plc:b") == nil)
        #expect(transport.requests.count == 2)

        transport.enqueue(throwing: URLError(.timedOut))
        #expect(await resolver.resolveDidToHandle("did:plc:c") == nil)
        #expect(await resolver.resolveDidToHandle("did:plc:c") == nil)
        #expect(transport.requests.count == 3)

        transport.enqueue(.json(200, ["handle": "d.test"]))
        #expect(await resolver.resolveDidToHandle("did:plc:d") == "d.test")
        #expect(await resolver.resolveDidToHandle("did:plc:d") == "d.test")
        #expect(transport.requests.count == 4)

        // No DID asks nothing and keeps nothing.
        #expect(await resolver.resolveDidToHandle(nil) == nil)
        #expect(await resolver.resolveDidToHandle("") == nil)
        #expect(transport.requests.count == 4 && transport.unused == 0)
    }

    /// The cache is the resolver's own (00 §6.2): a second resolver asks
    /// again, and two calls at once each ask, as the web's do.
    @Test func theHandleCacheIsInstanceState() async {
        let transport = MockTransport { _ in .json(200, ["handle": "a.test"]) }
        let first = IdentityResolver(hosts: Self.hosts(), transport: transport)
        #expect(await first.resolveDidToHandle("did:plc:a") == "a.test")
        let second = IdentityResolver(hosts: Self.hosts(), transport: transport)
        #expect(await second.resolveDidToHandle("did:plc:a") == "a.test")
        #expect(transport.requests.count == 2)
        // Both are held at the host until both have asked.
        let gate = MockGate()
        transport.enqueue(.json(200, ["handle": "z.test"]), after: gate)
        transport.enqueue(.json(200, ["handle": "z.test"]), after: gate)
        async let one = first.resolveDidToHandle("did:plc:z")
        async let two = first.resolveDidToHandle("did:plc:z")
        await transport.waitForRequests(4)
        gate.open()
        #expect(await [one, two] == ["z.test", "z.test"])
        #expect(transport.requests.count == 4)
        #expect(await first.resolveDidToHandle("did:plc:z") == "z.test")
        #expect(transport.requests.count == 4)
    }

    /// Two DIDs JS tells apart (by code unit) are two entries.
    @Test func theCacheKeysByCodeUnits() async {
        let transport = MockTransport { request in
            request.url.absoluteString.hasSuffix("%C3%A9") ? .json(200, ["handle": "composed.test"]) : .json(200, ["handle": "decomposed.test"])
        }
        let resolver = IdentityResolver(hosts: Self.hosts(), transport: transport)
        #expect(await resolver.resolveDidToHandle("did:plc:\u{E9}") == "composed.test")
        #expect(await resolver.resolveDidToHandle("did:plc:e\u{301}") == "decomposed.test")
        #expect(transport.requests.count == 2)
    }

    @Test func resolveHandleToDidThrowsTheStatusForAHandleNoOneHas() async throws {
        let transport = MockTransport()
        transport.enqueue(.json(400, ["error": "InvalidRequest", "message": "Unable to resolve handle"]))
        let resolver = IdentityResolver(hosts: Self.hosts(), transport: transport)
        await #expect(throws: HTTPStatusError(status: 400, message: "Failed to resolve handle nobody.test: HTTP 400")) {
            try await resolver.resolveHandleToDid("nobody.test")
        }
        #expect(transport.requests.first?.url.absoluteString
            == "https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle?handle=nobody.test")
        transport.enqueue(.json(200, ["did": .string(Self.alice)]))
        #expect(try await resolver.resolveHandleToDid("alice.test") == Self.alice)
        transport.enqueue(.json(200, [:]))
        #expect(try await resolver.resolveHandleToDid("alice.test") == nil)
        // `null.did` is a TypeError in the JS.
        transport.enqueue(.text(200, "null"))
        await #expect(throws: URLError(.badServerResponse)) { try await resolver.resolveHandleToDid("alice.test") }
    }

    @Test func getRecordFromPdsThrowsTheStatusForARecordThatIsNotThere() async throws {
        let transport = MockTransport()
        transport.enqueue(.json(200, Self.document()))
        transport.enqueue(.json(400, ["error": "RecordNotFound", "message": "Could not locate record: at://did:plc:alice/to.atpota.tracker.profile/self"]))
        let resolver = IdentityResolver(hosts: Self.hosts(), transport: transport)
        await #expect(throws: HTTPStatusError(status: 400, message: "getRecord 400 for did:plc:alice/to.atpota.tracker.profile/self")) {
            try await resolver.getRecordFromPds(Self.alice, collection: Self.profile, rkey: "self")
        }
        #expect(transport.requests.map(\.url.absoluteString) == [
            "https://plc.directory/did%3Aplc%3Aalice",
            "https://pds.example/xrpc/com.atproto.repo.getRecord?repo=did%3Aplc%3Aalice&collection=to.atpota.tracker.profile&rkey=self",
        ])
    }

    @Test func getRecordFromPdsFillsInWhatTheAnswerLeftOut() async throws {
        let transport = MockTransport()
        transport.enqueue(.json(200, Self.document()))
        transport.enqueue(.json(200, ["value": ["displayName": "Alice"]]))
        transport.enqueue(.json(200, Self.document()))
        transport.enqueue(.json(200, [:]))
        let resolver = IdentityResolver(hosts: Self.hosts(), transport: transport)
        let some = try await resolver.getRecordFromPds(Self.alice, collection: Self.profile, rkey: "self")
        #expect(some == PdsRecord(did: Self.alice, pdsEndpoint: Self.pds, uri: "at://did:plc:alice/to.atpota.tracker.profile/self",
                                  cid: nil, value: ["displayName": "Alice"]))
        let none = try await resolver.getRecordFromPds(Self.alice, collection: Self.profile, rkey: "self")
        #expect(none == PdsRecord(did: Self.alice, pdsEndpoint: Self.pds, uri: "at://did:plc:alice/to.atpota.tracker.profile/self",
                                  cid: nil, value: [:]))
        // The PDS is resolved again at every call.
        #expect(transport.requests.count == 4 && transport.unused == 0)
    }

    @Test func aHandleIsResolvedToItsPDS() async throws {
        let transport = MockTransport()
        transport.enqueue(.json(200, ["did": .string(Self.alice)]))
        transport.enqueue(.json(200, Self.document("https://pds.example/")))
        let resolver = IdentityResolver(hosts: Self.hosts(plc: "https://plc.test/"), transport: transport)
        let found = try await resolver.resolvePdsEndpoint("alice.test")
        #expect(found == DidResolution(did: Self.alice, pdsEndpoint: "https://pds.example/", didDoc: try #require(Self.document("https://pds.example/").objectValue)))
        #expect(transport.requests.map(\.url.absoluteString) == [
            "https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle?handle=alice.test",
            "https://plc.test/did%3Aplc%3Aalice",
        ])
        // No PDS named: the JS's words, and no status.
        transport.enqueue(.json(200, ["id": .string(Self.alice), "service": []]))
        await #expect(throws: HTTPStatusError(status: nil, message: "No PDS endpoint found for did:plc:alice (did:plc:alice)")) {
            try await resolver.resolvePdsEndpoint(Self.alice)
        }
        // A handle that resolves to no DID: the JS's TypeError on `undefined.startsWith`.
        transport.enqueue(.json(200, [:]))
        await #expect(throws: URLError(.badServerResponse)) { try await resolver.resolvePdsEndpoint("alice.test") }
    }

    @Test func aPageOfRecordsIsOneFormEncodedGET() async throws {
        let transport = MockTransport()
        let page: JSONValue = ["records": [["uri": "at://did:plc:alice/to.atpota.tracker.checkin/3k1", "cid": "bafy", "value": [:]]], "cursor": "3k1"]
        transport.enqueue(.json(200, page))
        transport.enqueue(.json(200, ["records": []]))
        transport.enqueue(.json(500, [:]))
        let resolver = IdentityResolver(hosts: Self.hosts(), transport: transport)
        #expect(try await resolver.listRecordsFromPds(pdsEndpoint: Self.pds, did: Self.alice, collection: "to.atpota.tracker.checkin") == page.objectValue)
        _ = try await resolver.listRecordsFromPds(pdsEndpoint: Self.pds, did: Self.alice, collection: "to.atpota.tracker.checkin", cursor: "a+b c", limit: 1)
        await #expect(throws: HTTPStatusError(status: 500, message: "listRecords 500 for did:plc:alice/to.atpota.tracker.checkin")) {
            try await resolver.listRecordsFromPds(pdsEndpoint: Self.pds, did: Self.alice, collection: "to.atpota.tracker.checkin", cursor: "")
        }
        #expect(transport.requests.map(\.url.absoluteString) == [
            "https://pds.example/xrpc/com.atproto.repo.listRecords?repo=did%3Aplc%3Aalice&collection=to.atpota.tracker.checkin&limit=100",
            "https://pds.example/xrpc/com.atproto.repo.listRecords?repo=did%3Aplc%3Aalice&collection=to.atpota.tracker.checkin&limit=1&cursor=a%2Bb+c",
            "https://pds.example/xrpc/com.atproto.repo.listRecords?repo=did%3Aplc%3Aalice&collection=to.atpota.tracker.checkin&limit=100",
        ])
    }

    // MARK: Typed where the JS hands on what it found

    /// Each is a case the exporter keeps out of its scenarios: the JS hands
    /// on a value that is not text (or not an object) where the port has a
    /// typed one.
    @Test func whatIsNotTextReadsAsNone() async throws {
        let transport = MockTransport()
        let resolver = IdentityResolver(hosts: Self.hosts(), transport: transport)
        transport.enqueue(.json(200, ["handle": 5]))
        #expect(await resolver.resolveDidToHandle("did:plc:n") == nil)   // the JS answers 5
        transport.enqueue(.json(200, ["did": 5]))
        #expect(try await resolver.resolveHandleToDid("n.test") == nil)  // the JS answers 5

        transport.enqueue(.json(200, Self.document()))
        transport.enqueue(.json(200, ["uri": 5, "cid": ["x"], "value": ["a", "b"]]))
        let odd = try await resolver.getRecordFromPds(Self.alice, collection: "a.b", rkey: "c")
        #expect(odd == PdsRecord(did: Self.alice, pdsEndpoint: Self.pds, uri: "at://did:plc:alice/a.b/c", cid: nil, value: [:]))

        // A PDS endpoint that is not text: the JS hands on the object.
        let objectEndpoint: JSONValue = ["service": [["id": "#atproto_pds", "serviceEndpoint": ["uri": "https://p"]]]]
        transport.enqueue(.json(200, objectEndpoint))
        await #expect(throws: HTTPStatusError(status: nil, message: "No PDS endpoint found for did:plc:alice (did:plc:alice)")) {
            try await resolver.resolvePdsEndpoint(Self.alice)
        }
        #expect(transport.unused == 0)
    }

    /// Where the JS throws a TypeError reading the document,
    /// `extractPdsEndpoint` answers nil (and `resolvePdsEndpoint` throws,
    /// below).
    @Test func aDocumentTheJSCannotReadNamesNoPDS() {
        let entry: JSONValue = ["id": "#atproto_pds", "serviceEndpoint": "https://after"]
        #expect(IdentityResolver.extractPdsEndpoint(["service": [:]]) == nil)
        #expect(IdentityResolver.extractPdsEndpoint(["service": "x"]) == nil)
        #expect(IdentityResolver.extractPdsEndpoint(["service": 5]) == nil)
        #expect(IdentityResolver.extractPdsEndpoint(["service": [.null, entry]]) == nil)
        // A null after the entry is never reached, and other values are skipped.
        #expect(IdentityResolver.extractPdsEndpoint(["service": [entry, .null]]) == "https://after")
        #expect(IdentityResolver.extractPdsEndpoint(["service": [5, "x", true, [], entry]]) == "https://after")
        // The first entry that is one decides, even with no endpoint.
        #expect(IdentityResolver.extractPdsEndpoint(["service": [["id": "#atproto_pds", "serviceEndpoint": ""], entry]]) == nil)
        // `===`: the code units as written.
        #expect(IdentityResolver.extractPdsEndpoint(["service": [["id": "#ATPROTO_PDS", "serviceEndpoint": "https://x"]]]) == nil)
    }

    /// The JS's TypeError reading a document (`didDoc?.service?.find is not
    /// a function`, `Cannot read properties of null (reading 'id')`) is a
    /// document that did not load, which `remoteReadFailure` reads as
    /// failed, never as one that names no PDS (missing). Each of these
    /// read as missing before (review round 1).
    @Test func aDocumentTheJSCannotReadIsOneThatDidNotLoad() async throws {
        let entry: JSONValue = ["id": "#atproto_pds", "serviceEndpoint": .string(Self.pds)]
        let unreadable: [JSONValue] = ["x", [:], 5, false, 0, "", true, ["0": entry, "length": 1], [.null, entry], [5, .null, entry],
                                       [["id": "#atproto_labeler", "serviceEndpoint": "https://l"], .null], [.null]]
        for service in unreadable {
            let transport = MockTransport()
            let resolver = IdentityResolver(hosts: Self.hosts(), transport: transport)
            transport.enqueue(.json(200, ["id": .string(Self.alice), "service": service]))
            var thrown: (any Error)?
            do { _ = try await resolver.resolvePdsEndpoint(Self.alice) } catch { thrown = error }
            #expect(thrown as? URLError == URLError(.badServerResponse), "service \(service): \(String(describing: thrown))")
            #expect(thrown.map(Self.remoteReading) == "failed", "service \(service)")
            // The document itself reads as it came.
            transport.enqueue(.json(200, ["id": .string(Self.alice), "service": service]))
            #expect(try await resolver.fetchDidDocument(Self.alice)["service"] == service)
            #expect(transport.unused == 0)
        }

        // Through a handle, a did:web document and a record read too; no
        // request is made for the record.
        let transport = MockTransport()
        let resolver = IdentityResolver(hosts: Self.hosts(), transport: transport)
        transport.enqueue(.json(200, ["did": .string(Self.alice)]))
        transport.enqueue(.json(200, ["service": [:]]))
        await #expect(throws: URLError(.badServerResponse)) { try await resolver.resolvePdsEndpoint("alice.test") }
        transport.enqueue(.json(200, ["service": "x"]))
        await #expect(throws: URLError(.badServerResponse)) { try await resolver.resolvePdsEndpoint("did:web:example.com") }
        transport.enqueue(.json(200, ["service": [.null, entry]]))
        await #expect(throws: URLError(.badServerResponse)) {
            try await resolver.getRecordFromPds(Self.alice, collection: Self.profile, rkey: "self")
        }
        #expect(transport.requests.count == 4 && transport.unused == 0)

        // A null after the PDS's entry is never reached, and `service: null`
        // names no PDS ('missing'), as on the web.
        transport.enqueue(.json(200, ["service": [entry, .null]]))
        #expect(try await resolver.resolvePdsEndpoint(Self.alice).pdsEndpoint == Self.pds)
        transport.enqueue(.json(200, ["service": .null]))
        var none: (any Error)?
        do { _ = try await resolver.resolvePdsEndpoint(Self.alice) } catch { none = error }
        #expect(none as? HTTPStatusError == HTTPStatusError(status: nil, message: "No PDS endpoint found for did:plc:alice (did:plc:alice)"))
        #expect(none.map(Self.remoteReading) == "missing")
    }

    /// The PLC directory's `/log` and `/log/audit` answer lists, which come
    /// back as they came (they read as `[:]` before, review round 1); a DID
    /// document read through it is still an object.
    @Test func aPLCSubPathAnswersWhatTheDirectorySent() async throws {
        let transport = MockTransport()
        let resolver = IdentityResolver(hosts: Self.hosts(), transport: transport)
        let log: JSONValue = [["type": "plc_operation", "sig": "x"]]
        transport.enqueue(.json(200, log))
        #expect(try await resolver.fetchFromPlcDirectory("did:plc:abc", subPath: "/log") == log)
        transport.enqueue(.json(200, []))
        #expect(try await resolver.fetchFromPlcDirectory("did:plc:abc", subPath: "log/audit") == [])
        transport.enqueue(.text(200, "null"))
        #expect(try await resolver.fetchFromPlcDirectory("did:plc:abc", subPath: "/log") == .null)
        transport.enqueue(.json(200, Self.document()))
        #expect(try await resolver.fetchFromPlcDirectory(Self.alice) == Self.document())
        transport.enqueue(.json(200, log))
        #expect(try await resolver.fetchDidDocument(Self.alice) == [:])
        #expect(transport.requests.map(\.url.absoluteString) == [
            "https://plc.directory/did%3Aplc%3Aabc/log", "https://plc.directory/did%3Aplc%3Aabc/log/audit",
            "https://plc.directory/did%3Aplc%3Aabc/log", "https://plc.directory/did%3Aplc%3Aalice", "https://plc.directory/did%3Aplc%3Aalice",
        ])
    }

    // MARK: Against the web's modules

    struct Fixture: Decodable {
        var defaults: Defaults
        var reads: [Read]
        var writes: [Write]
        var xrpc: [XRPC]
        var plc: [PLC]
        var extract: [Extract]
        var profiles: [Profiles]
        var scenarios: [Scenario]

        struct Defaults: Decodable { var appView: String; var plc: String; var proxyHeader: String }
        struct Read: Decodable { var stored: String?; var appView: String; var plc: String }
        struct Write: Decodable { var before: String?; var set: String?; var stored: String?; var appView: String }
        struct XRPC: Decodable { var stored: String?; var method: String; var params: [[JSONValue]]; var text: String; var href: String? }
        struct PLC: Decodable { var stored: String?; var did: String; var subPath: String; var text: String; var href: String? }
        struct Extract: Decodable { var doc: JSONValue?; var result: JSONValue?; var threw: String? }
        struct Profiles: Decodable { var actors: [String]; var query: String }

        struct Scenario: Decodable {
            var name: String
            var storage: Storage?
            var steps: [Step]
        }

        struct Storage: Decodable { var appView: String?; var plc: String? }

        struct Step: Decodable {
            var `do`: String
            var did: String?
            var handle: String?
            var subPath: String?
            var actor: String?
            var collection: String?
            var rkey: String?
            var pdsEndpoint: String?
            var cursor: String?
            var limit: Int?
            var answers: [Answer]
            var requests: [String]
            var result: JSONValue?
            var threw: Threw?
        }

        struct Answer: Decodable {
            var status: Int?
            var body: String?
            var `throws`: Bool?
        }

        struct Threw: Decodable {
            var name: String
            var message: String
            var status: Int?
            /// utils/trackerPage.js#remoteReadFailure of the error.
            var failure: String
        }

        static let override = ProcessInfo.processInfo.environment["TRACKERKIT_IDENTITY_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

        static func load() throws -> Fixture {
            guard let override else { return try JSCoreFixture.load("js-identity") }
            let url = URL(fileURLWithPath: override).appendingPathComponent("js-identity.json")
            return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        }
    }

    static func queryItems(_ pairs: [[JSONValue]]) -> QueryItems {
        pairs.compactMap { pair -> (String, QueryValue?)? in
            guard pair.count == 2, let name = pair[0].stringValue else { return nil }
            switch pair[1] {
            case .string(let text): return (name, .string(text))
            case .int(let number): return (name, .int(number))
            case .bool(let flag): return (name, .bool(flag))
            case .array(let items): return (name, .list(items.compactMap(\.stringValue)))
            default: return (name, nil)
            }
        }
    }

    @Test func theHostsAreReadAndWrittenAsTheWebDoes() throws {
        let fixture = try Fixture.load()
        #expect(fixture.defaults.appView == HostSettings.defaultAppView)
        #expect(fixture.defaults.plc == HostSettings.defaultPLC)
        #expect(fixture.defaults.proxyHeader == HostSettings.appViewProxyHeader)
        var rows = Mismatches()
        for read in fixture.reads {
            let hosts = Self.hosts(appView: read.stored, plc: read.stored)
            rows.checkText(hosts.appViewURL(), read.appView, "read \(String(reflecting: read.stored)) appView")
            rows.checkText(hosts.plcDirectoryURL(), read.plc, "read \(String(reflecting: read.stored)) plc")
        }
        for write in fixture.writes {
            let kv = MemoryKeyValueStore()
            kv.setString(write.before, forKey: HostSettings.appViewKey)
            kv.setString(write.before, forKey: HostSettings.plcKey)
            let hosts = HostSettings(kv: kv)
            hosts.setAppViewURL(write.set)
            hosts.setPLCDirectoryURL(write.set)
            let row = "set \(String(reflecting: write.set)) over \(String(reflecting: write.before))"
            rows.checkText(kv.string(forKey: HostSettings.appViewKey), write.stored, "\(row): appView stored")
            rows.checkText(kv.string(forKey: HostSettings.plcKey), write.stored, "\(row): plc stored")
            rows.checkText(hosts.appViewURL(), write.appView, "\(row): appView read")
        }
        rows.report("HostSettings")
        #expect(fixture.reads.count >= 10 && fixture.writes.count >= 10)
    }

    /// The text byte for byte; the URL is what `fetch` requests, nil where
    /// the URL parser refuses the text.
    @Test func theAddressesAreBuiltAsTheWebBuildsThem() throws {
        let fixture = try Fixture.load()
        var rows = Mismatches()
        for row in fixture.xrpc {
            let hosts = Self.hosts(appView: row.stored)
            let params = Self.queryItems(row.params)
            let at = "xrpc \(row.method) \(row.params) over \(String(reflecting: row.stored))"
            rows.checkText(hosts.xrpcText(row.method, params), row.text, at)
            rows.checkText(hosts.xrpcURL(row.method, params)?.absoluteString, row.href, "\(at): URL")
        }
        for row in fixture.plc {
            let hosts = Self.hosts(plc: row.stored)
            let at = "plc \(String(reflecting: row.did)) \(String(reflecting: row.subPath)) over \(String(reflecting: row.stored))"
            rows.checkText(hosts.plcText(did: row.did, subPath: row.subPath), row.text, at)
            rows.checkText(hosts.plcURL(did: row.did, subPath: row.subPath)?.absoluteString, row.href, "\(at): URL")
        }
        for row in fixture.profiles {
            rows.checkText(PublicAppView.profilesQuery(actors: row.actors), row.query, "profilesQuery(\(row.actors))")
        }
        rows.report("HostSettings addresses")
        #expect(fixture.xrpc.count >= 40 && fixture.plc.count >= 40 && fixture.profiles.count >= 3)
    }

    /// A non-empty text endpoint where the JS answers one, nil for anything
    /// else it answers, and nil where it throws reading the document.
    @Test func thePDSIsFoundInADocumentAsTheWebFindsIt() throws {
        let fixture = try Fixture.load()
        var rows = Mismatches()
        for row in fixture.extract {
            let want = row.threw == nil ? row.result?.stringValue : nil
            rows.checkText(IdentityResolver.extractPdsEndpoint(row.doc?.objectValue), want, "extractPdsEndpoint(\(String(describing: row.doc)))")
        }
        rows.report("extractPdsEndpoint")
        #expect(fixture.extract.count >= 25 && fixture.extract.contains { $0.threw != nil })
    }

    @Test func theResolverDoesWhatTheWebsDoes() async throws {
        let fixture = try Fixture.load()
        var rows = Mismatches()
        var steps = 0
        var thrown = 0
        for scenario in fixture.scenarios {
            let transport = MockTransport()
            let resolver = IdentityResolver(hosts: Self.hosts(appView: scenario.storage?.appView, plc: scenario.storage?.plc), transport: transport)
            for (index, step) in scenario.steps.enumerated() {
                steps += 1
                let at = "\(scenario.name), step \(index + 1) (\(step.do))"
                transport.clearRequests()
                for answer in step.answers {
                    if answer.throws == true {
                        transport.enqueue(throwing: URLError(.notConnectedToInternet))
                    } else {
                        transport.enqueue(HTTPResponse(status: answer.status ?? 0, headers: ["Content-Type": "application/json"],
                                                       body: Data((answer.body ?? "").utf8)))
                    }
                }

                var got: JSONValue?
                var error: (any Error)?
                do {
                    got = try await Self.run(step, on: resolver)
                } catch let caught {
                    error = caught
                }
                if let threw = step.threw {
                    thrown += 1
                    Self.compare(error, threw, at, &rows)
                } else {
                    rows.check(error.map { String(describing: $0) }, nil, "\(at) threw")
                    rows.check(got, try Self.expected(step), "\(at) answer")
                }

                let sent = transport.requests
                rows.check(sent.count, step.requests.count, "\(at) requests")
                for (request, want) in zip(sent, step.requests) {
                    rows.checkText(request.url.absoluteString, want, "\(at) url")
                    rows.check(request.method, .GET, "\(at) method")
                    rows.check(request.headers, [:], "\(at) headers")
                    rows.check(request.body, nil, "\(at) body")
                }
                rows.check(transport.unused, 0, "\(at) answers left over")
            }
        }
        rows.report("IdentityResolver")
        #expect(fixture.scenarios.count >= 100 && steps >= 300 && thrown >= 50)
    }

    /// One step's call, its answer as JSON for the comparison.
    static func run(_ step: Fixture.Step, on resolver: IdentityResolver) async throws -> JSONValue? {
        switch step.do {
        case "handle":
            return await resolver.resolveDidToHandle(step.did).map(JSONValue.string)
        case "did":
            return try await resolver.resolveHandleToDid(try #require(step.handle)).map(JSONValue.string)
        case "doc":
            return .object(try await resolver.fetchDidDocument(try #require(step.did)))
        case "plc":
            return try await resolver.fetchFromPlcDirectory(try #require(step.did), subPath: step.subPath ?? "")
        case "pds":
            let found = try await resolver.resolvePdsEndpoint(try #require(step.actor))
            return ["did": .string(found.did), "pdsEndpoint": .string(found.pdsEndpoint), "didDoc": .object(found.didDoc)]
        case "record":
            let record = try await resolver.getRecordFromPds(try #require(step.actor), collection: try #require(step.collection),
                                                             rkey: try #require(step.rkey))
            return ["did": .string(record.did), "pdsEndpoint": .string(record.pdsEndpoint), "uri": .string(record.uri),
                    "cid": record.cid.map(JSONValue.string) ?? .null, "value": .object(record.value)]
        case "list":
            return .object(try await resolver.listRecordsFromPds(pdsEndpoint: try #require(step.pdsEndpoint), did: try #require(step.did),
                                                                 collection: try #require(step.collection), cursor: step.cursor,
                                                                 limit: try #require(step.limit)))
        default:
            Issue.record("no step called \(step.do)")
            return nil
        }
    }

    /// What the port answers where the JS answered `step.result`: text
    /// where the JS has text, an object where it has one (`[:]` for JSON
    /// that is not), the PLC directory's answer as it came (JSON `null`,
    /// which the fixture's decoding reads as no result, included), the
    /// rest as it is (the exporter keeps out what would differ).
    static func expected(_ step: Fixture.Step) throws -> JSONValue? {
        switch step.do {
        case "handle", "did":
            return step.result?.stringValue.map(JSONValue.string)
        case "plc":
            return step.result ?? .null
        case "doc", "list":
            return .object(step.result?.objectValue ?? [:])
        case "pds":
            var found = try #require(step.result?.objectValue)
            found["didDoc"] = .object(found["didDoc"]?.objectValue ?? [:])
            return .object(found)
        default:
            return step.result
        }
    }

    /// The JS's `Error` is an `HTTPStatusError` with its message and the
    /// status, its own or the one in "HTTP NNN" (C-107); its TypeError (a
    /// request with no answer, or an answer it cannot read) is a
    /// `URLError`; its SyntaxError is a `JSONSyntaxError`. And
    /// `remoteReadFailure` reads each as the web's does.
    static func compare(_ error: (any Error)?, _ threw: Fixture.Threw, _ at: String, _ rows: inout Mismatches) {
        guard let error else {
            rows.check("nothing", threw.name, "\(at) threw")
            return
        }
        switch threw.name {
        case "Error":
            let http = error as? HTTPStatusError
            rows.check(http != nil, true, "\(at) is an HTTPStatusError (\(error))")
            rows.checkText(http?.message, threw.message, "\(at) message")
            rows.check(http?.status, threw.status ?? statusInMessage(threw.message), "\(at) status")
        case "TypeError":
            rows.check(error is URLError, true, "\(at) is a URLError (\(error); the JS: \(threw.message))")
        case "SyntaxError":
            rows.check(error is JSONSyntaxError, true, "\(at) is a JSONSyntaxError (\(error))")
        default:
            Issue.record("\(at): the JS threw a \(threw.name)")
        }
        rows.check(remoteReading(error), threw.failure, "\(at) remoteReadFailure")
    }

    /// `/HTTP (\d{3})\b/.exec(message)?.[1]`: the first "HTTP " and three
    /// digits not followed by a letter, a digit or "_".
    static func statusInMessage(_ message: String) -> Int? {
        let bytes = Array(message.utf8)
        let needle = Array("HTTP ".utf8)
        let isDigit = { (b: UInt8) in b >= 0x30 && b <= 0x39 }
        let isWord = { (b: UInt8) in isDigit(b) || ((b | 0x20) >= 0x61 && (b | 0x20) <= 0x7A) || b == 0x5F }
        var start = 0
        while start + needle.count + 3 <= bytes.count {
            let digits = bytes[(start + needle.count)..<(start + needle.count + 3)]
            let end = start + needle.count + 3
            if bytes[start..<(start + needle.count)].elementsEqual(needle), digits.allSatisfy(isDigit),
               end == bytes.count || !isWord(bytes[end]) {
                return Int(String(decoding: digits, as: UTF8.self))
            }
            start += 1
        }
        return nil
    }

    /// 05 §2.5.8's `remoteReadFailure` as it reads a Swift error (the
    /// status, else "HTTP NNN" in the message; then a request with no
    /// answer and a page that is not JSON as failed), with
    /// `JSONSyntaxError`, which `TrackerJSON.decode` throws for a page
    /// that is not JSON, beside `DecodingError`. `TrackerPage` (unit 2k2)
    /// owns the function; this is how its vectors read these errors.
    static func remoteReading(_ error: any Error) -> String {
        var status = 0
        var message = String(describing: error)
        if let error = error as? HTTPStatusError {
            status = error.status ?? 0
            message = error.message
        } else if let error = error as? XRPCError {
            status = error.status ?? 0
            message = error.message
        }
        if status == 0 { status = statusInMessage(message) ?? 0 }
        if status != 0 { return isTransientStatus(status) ? "failed" : "missing" }
        if error is URLError || error is CancellationError || error is DecodingError || error is JSONSyntaxError { return "failed" }
        return "missing"
    }

    @Test func statusInMessageReadsAsTheRegexDoes() {
        #expect(Self.statusInMessage("PLC directory lookup failed: HTTP 404") == 404)
        #expect(Self.statusInMessage("HTTP 4040") == nil)
        #expect(Self.statusInMessage("HTTP 404x") == nil)
        #expect(Self.statusInMessage("HTTP 404_") == nil)
        #expect(Self.statusInMessage("HTTP 404.") == 404)
        #expect(Self.statusInMessage("HTTP 40") == nil)
        #expect(Self.statusInMessage("x HTTP 4040 then HTTP 503") == 503)
        #expect(Self.statusInMessage("http 404") == nil)
        #expect(Self.statusInMessage("getRecord 400 for a/b/c") == nil)
    }
}
