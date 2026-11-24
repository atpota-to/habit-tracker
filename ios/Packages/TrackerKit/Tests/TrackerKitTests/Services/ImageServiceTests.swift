import Foundation
import Synchronization
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// utils/images.js's network half (`ImageService`, 05 §2.25; C-53, C-77)
/// and utils/firstRunProfile.js#probeBskyProfile (`ProfileProbe`, 05
/// §2.29, §5.13.3), the two network files of 05.
///
/// 05 gives the images no numbered vectors: the cases are its rules, with
/// the JS's answers worked out by running images.js and firstRunProfile.js
/// over the same scripted agent and `fetch` (Node 22). The probe's cases
/// are check-welcome.mjs's (lines ~318-320) and 05 §5.13.3's.
///
/// The agent is a repo in memory (`FakeRepoAgent`), a short upload script,
/// or the real `XRPCAgent` over a backend client answering from a script
/// (`MockTransport`). The DID lookups go to an `IdentityResolver` over a
/// script too: no test reaches a host. The five minutes a failed lookup is
/// kept are measured on a clock the test moves.
@Suite struct ImageServiceTests {
    static let alice = "did:plc:alice"
    static let pds = "https://pds.example"
    static let start = Date(timeIntervalSince1970: 1_792_351_200)
    static let london = TimeZone(identifier: "Europe/London")!

    /// A picture as the app's `ImagePrep` hands one over.
    struct Picture: PreparedImage {
        var data: Data
        var mimeType: String

        init(_ count: Int, _ mimeType: String) {
            data = Data((0..<count).map { UInt8(truncatingIfNeeded: $0 + 1) })
            self.mimeType = mimeType
        }
    }

    /// An agent that answers each upload from a script, in order, and
    /// keeps what it was sent. Anything else is not a call these services
    /// make.
    final class UploadScript: RepoAgent {
        struct Sent: Sendable, Hashable {
            var bytes: Data
            var encoding: String?
        }

        private let state: Mutex<(answers: [Result<JSONValue, any Error>], sent: [Sent])>

        init(_ answers: [Result<JSONValue, any Error>]) {
            state = Mutex((answers, []))
        }

        var sent: [Sent] {
            state.withLock { $0.sent }
        }

        func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue {
            let next = state.withLock { held -> Result<JSONValue, any Error>? in
                held.sent.append(Sent(bytes: bytes, encoding: encoding))
                return held.answers.isEmpty ? nil : held.answers.removeFirst()
            }
            guard let next else {
                Issue.record("an upload nothing was scripted for")
                throw XRPCError(status: 500, code: nil, message: "unscripted")
            }
            return try next.get()
        }

        func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue {
            Issue.record("query \(nsid)")
            throw XRPCError(status: 500, code: nil, message: "unscripted")
        }

        func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON {
            Issue.record("queryOrdered \(nsid)")
            throw XRPCError(status: 500, code: nil, message: "unscripted")
        }

        func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue {
            Issue.record("procedure \(nsid)")
            throw XRPCError(status: 500, code: nil, message: "unscripted")
        }
    }

    /// `{ blob }` as a PDS answers an upload.
    static func uploaded(_ cid: String, _ mimeType: String = "image/jpeg", size: Int = 3) -> JSONValue {
        ["blob": ["$type": "blob", "ref": ["$link": .string(cid)], "mimeType": .string(mimeType), "size": .int(size)]]
    }

    static func hosts() -> HostSettings {
        HostSettings(kv: MemoryKeyValueStore())
    }

    /// A did:plc document whose PDS is `endpoint`.
    static func document(_ endpoint: String = pds) -> JSONValue {
        ["id": .string(alice), "service": [["id": "#atproto_pds", "type": "AtprotoPersonalDataServer", "serviceEndpoint": .string(endpoint)]]]
    }

    static func plc(_ did: String) -> String {
        "https://plc.directory/" + URIComponent.encode(did)
    }

    static func service(agent: any RepoAgent = FakeRepoAgent(did: alice), transport: MockTransport = MockTransport(),
                        clock: any StoreClock = FixedStoreClock(now: start, timeZone: london, locale: Locale(identifier: "en_US"))) -> ImageService {
        ImageService(agent: agent, identity: IdentityResolver(hosts: hosts(), transport: transport), clock: clock)
    }

    static func config() throws -> AppConfig {
        AppConfig(backendURL: URL(string: "https://bff.test"), supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil,
                  oauthCallbackURL: try #require(URL(string: "tracker://oauth/callback")))
    }

    /// A backend client signed in as `did` over `transport`: the launch's
    /// session check is answered first, then forgotten.
    static func signedIn(_ transport: MockTransport, did: String = alice) async throws -> BFFClient {
        let tokens = InMemorySessionTokenStore()
        tokens.setToken("t", for: did)
        let client = BFFClient(config: try config(), transport: transport, tokens: tokens, kv: MemoryKeyValueStore(), isKnownOffline: { false })
        transport.enqueue(.json(200, ["success": true, "authenticated": true, "user": ["did": .string(did)]]))
        #expect(await client.initialize().authenticated)
        transport.clearRequests()
        return client
    }

    /// A backend client with no session.
    static func signedOut(_ transport: MockTransport) throws -> BFFClient {
        BFFClient(config: try config(), transport: transport, tokens: InMemorySessionTokenStore(), kv: MemoryKeyValueStore(),
                  isKnownOffline: { false })
    }

    static func image(_ ref: JSONValue?) -> EntryImage {
        guard let ref else { return EntryImage(raw: ["image": ["$type": "blob", "mimeType": "image/jpeg", "size": 3]]) }
        return EntryImage(raw: ["image": ["$type": "blob", "ref": ref, "mimeType": "image/jpeg", "size": 3], "alt": "a tree"])
    }

    // MARK: The constants

    @Test func theLimitsAndTheWordsAreTheWebs() {
        #expect(ImageService.maxEntryImages == 4)
        #expect(ImageService.failedLookupTTL == 300)   // C-53: five minutes
        #expect("\(ImageServiceError.notSignedIn)" == "Not signed in.")
        #expect("\(ImageServiceError.uploadFailed)" == "Upload failed.")
    }

    // MARK: uploadEntryImages, uploadBlobImage

    /// Each picture goes up in turn with its own type (`image/jpeg` for
    /// none), and its words trimmed as JS `trim` trims: a zero-width space
    /// is no white space there, so it is kept; words that are only white
    /// space are no words. images.js answers these three exactly so.
    @Test func eachPictureGoesUpInTurnWithItsTypeAndItsTrimmedWords() async throws {
        let agent = FakeRepoAgent(did: Self.alice)
        let service = Self.service(agent: agent)
        let pictures = [Picture(3, "image/png"), Picture(2, ""), Picture(1, "image/gif"), Picture(4, "image/jpeg")]
        let images = try await service.uploadEntryImages([
            EntryImageDraft(image: pictures[0], alt: "  a tree  "),
            EntryImageDraft(image: pictures[1], alt: "\u{200B}"),
            EntryImageDraft(image: pictures[2], alt: " \t\n\u{00A0}\u{FEFF}\u{2028} "),
            EntryImageDraft(image: pictures[3]),
        ])
        let calls = agent.calls
        #expect(calls.map(\.kind) == Array(repeating: .upload, count: 4))
        #expect(calls.map(\.encoding) == ["image/png", "image/jpeg", "image/gif", "image/jpeg"])
        #expect(calls.map(\.bytes) == pictures.map(\.data))
        let blobs: [JSONValue] = [
            ["$type": "blob", "ref": ["$link": "bafkfake1"], "mimeType": "image/png", "size": 3],
            ["$type": "blob", "ref": ["$link": "bafkfake2"], "mimeType": "image/jpeg", "size": 2],
            ["$type": "blob", "ref": ["$link": "bafkfake3"], "mimeType": "image/gif", "size": 1],
            ["$type": "blob", "ref": ["$link": "bafkfake4"], "mimeType": "image/jpeg", "size": 4],
        ]
        #expect(images.map(\.raw) == [
            ["image": blobs[0], "alt": "a tree"],
            ["image": blobs[1], "alt": "\u{200B}"],
            ["image": blobs[2]],
            ["image": blobs[3]],
        ])
        #expect(images.map { $0.image?.cid } == ["bafkfake1", "bafkfake2", "bafkfake3", "bafkfake4"])
        #expect(try await service.uploadEntryImages([]).isEmpty)
        #expect(agent.calls.count == 4)
    }

    /// The blob as the host answered it, every key kept.
    @Test func uploadBlobImageAnswersTheBlobAsTheHostSentIt() async throws {
        let blob: JSONObject = ["$type": "blob", "ref": ["$link": "bafkavatar"], "mimeType": "image/png", "size": 9, "extra": [1, 2]]
        let script = UploadScript([.success(["blob": .object(blob)])])
        let ref = try await Self.service(agent: script).uploadBlobImage(Picture(9, "image/png"))
        #expect(ref.raw == blob && ref.cid == "bafkavatar")
        #expect(script.sent == [UploadScript.Sent(bytes: Picture(9, "image/png").data, encoding: "image/png")])
    }

    /// `if (!blob) throw new Error('Upload failed.')`: no `data`, no
    /// `blob`, a `null` one. `{}` is a blob to the JS, and kept. A blob
    /// that is no object is none here (images.js hands it on; no host
    /// sends one, and a record could not hold it).
    @Test func anAnswerWithNoBlobIsUploadFailed() async throws {
        for answer: JSONValue in [.null, [:], ["blob": .null], ["blob": "x"], ["blob": [1]], ["other": ["$type": "blob"]]] {
            let script = UploadScript([.success(answer)])
            await #expect(throws: ImageServiceError.uploadFailed, "\(answer)") {
                _ = try await Self.service(agent: script).uploadBlobImage(Picture(1, "image/png"))
            }
            let again = UploadScript([.success(answer)])
            await #expect(throws: ImageServiceError.uploadFailed, "\(answer)") {
                _ = try await Self.service(agent: again).uploadEntryImages([EntryImageDraft(image: Picture(1, "image/png"), alt: "x")])
            }
        }
        let empty = UploadScript([.success(["blob": [:]])])
        #expect(try await Self.service(agent: empty).uploadBlobImage(Picture(1, "image/png")).raw == [:])
    }

    /// One failure stops the rest, and is passed on as the agent threw it.
    @Test func oneFailureStopsTheRest() async throws {
        let refused = XRPCError(status: 400, code: "InvalidRequest", message: "blob too big")
        let script = UploadScript([.success(Self.uploaded("bafka")), .failure(refused), .success(Self.uploaded("bafkc"))])
        await #expect(throws: refused) {
            _ = try await Self.service(agent: script).uploadEntryImages([
                EntryImageDraft(image: Picture(1, "image/jpeg")), EntryImageDraft(image: Picture(2, "image/jpeg")),
                EntryImageDraft(image: Picture(3, "image/jpeg")),
            ])
        }
        #expect(script.sent.map(\.bytes.count) == [1, 2])
        let offline = UploadScript([.failure(XRPCError(status: nil, code: nil, message: "fetch failed"))])
        await #expect(throws: XRPCError(status: nil, code: nil, message: "fetch failed")) {
            _ = try await Self.service(agent: offline).uploadBlobImage(Picture(1, "image/jpeg"))
        }
    }

    /// Signed out, the web's agent is null and images.js throws
    /// `'Not signed in.'` before anything else; here the agent refuses
    /// before sending, and the words are the web's.
    @Test func signedOutNothingIsSentAndTheWordsAreTheWebs() async throws {
        let transport = MockTransport()
        let client = try Self.signedOut(transport)
        let service = Self.service(agent: client.agent)
        await #expect(throws: ImageServiceError.notSignedIn) {
            _ = try await service.uploadBlobImage(Picture(1, "image/jpeg"))
        }
        await #expect(throws: ImageServiceError.notSignedIn) {
            _ = try await service.uploadEntryImages([EntryImageDraft(image: Picture(1, "image/jpeg"), alt: "x")])
        }
        #expect(transport.requests.isEmpty)
    }

    /// Through the backend: the bytes go up as standard base64 with their
    /// type (03 §2.4.6), and the blob comes back from `data`.
    @Test func theUploadGoesThroughTheBackend() async throws {
        let transport = MockTransport()
        let client = try await Self.signedIn(transport)
        let picture = Picture(5, "image/png")
        transport.enqueue(.json(200, ["success": true, "data": Self.uploaded("bafkup", "image/png", size: 5)]))
        let images = try await Self.service(agent: client.agent).uploadEntryImages([EntryImageDraft(image: picture, alt: " up ")])
        #expect(images.map(\.raw) == [["image": ["$type": "blob", "ref": ["$link": "bafkup"], "mimeType": "image/png", "size": 5], "alt": "up"]])
        let sent = try #require(transport.requests.first)
        #expect(sent.method == .POST && sent.url.absoluteString == "https://bff.test/oauth/upload-blob")
        #expect(sent.headers["Authorization"] == "Bearer t")
        #expect(sent.bodyJSON == ["blob": .string(picture.data.base64EncodedString()), "encoding": "image/png"])
        #expect(picture.data.base64EncodedString() == "AQIDBAU=")
    }

    /// C-77: the backend answers a host's validation error ("invalid…")
    /// with a 401 `SESSION_EXPIRED`, and a session it could not read with
    /// a 401 of no code. Neither is a sign-in code: the session stands,
    /// and the failure is passed on with the backend's words for the
    /// screen's own upload-failure toast. (A 401 `OAUTH_SESSION_MISSING`
    /// is a sign-in code, on every call: `BFFClient`'s, not this file's.)
    @Test func anUploadThatFailsIsNoSignIn() async throws {
        let transport = MockTransport()
        let client = try await Self.signedIn(transport)
        let service = Self.service(agent: client.agent)
        transport.enqueue(.json(401, ["success": false, "error": "Session expired. Please re-authenticate.", "code": "SESSION_EXPIRED"]))
        await #expect(throws: XRPCError(status: 401, code: "SESSION_EXPIRED", message: "Session expired. Please re-authenticate.")) {
            _ = try await service.uploadBlobImage(Picture(1, "image/jpeg"))
        }
        transport.enqueue(.json(401, ["success": false, "error": "Invalid or expired session"]))
        await #expect(throws: XRPCError(status: 401, code: nil, message: "Invalid or expired session")) {
            _ = try await service.uploadEntryImages([EntryImageDraft(image: Picture(1, "image/jpeg"))])
        }
        #expect(await client.needsSignIn == false)
        #expect(await client.signInReason == nil)
        #expect(transport.requests.map(\.url.path) == ["/oauth/upload-blob", "/oauth/upload-blob"])
    }

    // MARK: resolveImageUrl

    /// The owner's PDS's public `getBlob`, both values
    /// `encodeURIComponent`'d (images.js answers exactly these two). The
    /// PDS is looked up once for the DID.
    @Test func theAddressIsTheOwnersGetBlob() async throws {
        let transport = MockTransport { _ in .json(200, Self.document()) }
        let service = Self.service(transport: transport)
        let linked = await service.resolveImageUrl(did: Self.alice, image: Self.image(["$link": "bafk/r\u{00E9}?&="]))
        #expect(linked?.absoluteString
            == "https://pds.example/xrpc/com.atproto.sync.getBlob?did=did%3Aplc%3Aalice&cid=bafk%2Fr%C3%A9%3F%26%3D")
        let plain = await service.resolveImageUrl(did: Self.alice, image: Self.image("bafkstring"))
        #expect(plain?.absoluteString == "https://pds.example/xrpc/com.atproto.sync.getBlob?did=did%3Aplc%3Aalice&cid=bafkstring")
        // An avatar is a blob held directly.
        let avatar = await service.resolveImageUrl(did: Self.alice, blob: BlobRef(raw: ["ref": ["$link": "bafkavatar"]]))
        #expect(avatar?.absoluteString == "https://pds.example/xrpc/com.atproto.sync.getBlob?did=did%3Aplc%3Aalice&cid=bafkavatar")
        #expect(transport.requests.map(\.url.absoluteString) == [Self.plc(Self.alice)])
    }

    /// `if (!did || !cid) return null`, before any lookup.
    @Test func noDIDOrNoCIDAsksNothing() async {
        let transport = MockTransport { _ in .json(200, Self.document()) }
        let service = Self.service(transport: transport)
        #expect(await service.resolveImageUrl(did: "", image: Self.image("bafk")) == nil)
        #expect(await service.resolveImageUrl(did: Self.alice, image: Self.image(nil)) == nil)
        #expect(await service.resolveImageUrl(did: Self.alice, image: Self.image("")) == nil)
        #expect(await service.resolveImageUrl(did: Self.alice, image: Self.image([:])) == nil)
        #expect(await service.resolveImageUrl(did: Self.alice, image: EntryImage(raw: ["alt": "no blob"])) == nil)
        #expect(await service.resolveImageUrl(did: Self.alice, blob: nil) == nil)
        #expect(transport.requests.isEmpty)
    }

    /// C-53: a lookup that failed answers nil and is kept for five
    /// minutes (the web keeps it for the page's life), then asked again;
    /// one that worked is kept for the service's life.
    @Test func aFailedLookupIsKeptForFiveMinutes() async {
        let transport = MockTransport()
        let clock = MovingStoreClock(Self.start)
        let service = Self.service(transport: transport, clock: clock)
        let picture = Self.image("bafk")
        transport.enqueue(.json(404, ["message": "DID not registered"]))
        #expect(await service.resolveImageUrl(did: Self.alice, image: picture) == nil)
        clock.advance(by: 299)
        #expect(await service.resolveImageUrl(did: Self.alice, image: picture) == nil)
        #expect(transport.requests.count == 1)

        // A request with no answer is a failure too, and its time starts again.
        clock.advance(by: 1)
        transport.enqueue(throwing: URLError(.notConnectedToInternet))
        #expect(await service.resolveImageUrl(did: Self.alice, image: picture) == nil)
        #expect(transport.requests.count == 2)
        clock.advance(by: 299.999)
        #expect(await service.resolveImageUrl(did: Self.alice, image: picture) == nil)
        #expect(transport.requests.count == 2)

        clock.advance(by: 0.001)
        transport.enqueue(.json(200, Self.document()))
        let url = "https://pds.example/xrpc/com.atproto.sync.getBlob?did=did%3Aplc%3Aalice&cid=bafk"
        #expect(await service.resolveImageUrl(did: Self.alice, image: picture)?.absoluteString == url)
        clock.advance(by: 86_400 * 30)
        #expect(await service.resolveImageUrl(did: Self.alice, image: picture)?.absoluteString == url)
        #expect(transport.requests.count == 3 && transport.unused == 0)
    }

    /// A clock that went back since the failure (the device's time was
    /// changed) counts as time up, so the DID is asked about again.
    @Test func aClockThatWentBackAsksAgain() async {
        let transport = MockTransport()
        let clock = MovingStoreClock(Self.start)
        let service = Self.service(transport: transport, clock: clock)
        transport.enqueue(.json(500, ["message": "busy"]))
        #expect(await service.resolveImageUrl(did: Self.alice, image: Self.image("bafk")) == nil)
        clock.advance(by: -60)
        transport.enqueue(.json(200, Self.document()))
        #expect(await service.resolveImageUrl(did: Self.alice, image: Self.image("bafk")) != nil)
        #expect(transport.requests.count == 2)
    }

    /// Each DID is its own lookup, by its code units: two spellings of one
    /// text that JS tells apart are asked about apart.
    @Test func eachDIDIsAskedAboutOnce() async {
        let transport = MockTransport { request in
            let host = request.url.host ?? ""
            return .json(200, Self.document(host.isEmpty ? Self.pds : "https://pds.\(host)"))
        }
        let service = Self.service(transport: transport)
        let composed = "did:plc:\u{00E9}", decomposed = "did:plc:e\u{0301}"
        for did in [Self.alice, "did:plc:bob", composed, decomposed, Self.alice, "did:plc:bob", composed, decomposed] {
            #expect(await service.resolveImageUrl(did: did, image: Self.image("bafk")) != nil, "\(did)")
        }
        #expect(transport.requests.count == 4)
    }

    /// Two callers at once share one lookup, as every caller of
    /// images.js#pdsFor shares one promise. The second asks while the
    /// first's request is held at the host; the test waits on gates, never
    /// on the clock, so a busy machine only makes it slower.
    @Test func twoCallersAtOnceShareOneLookup() async {
        let arrived = MockGate(), release = MockGate()
        let transport = MockTransport { _ in
            arrived.open()
            await release.wait()
            return .json(200, Self.document())
        }
        let service = Self.service(transport: transport)
        let first = Task { await service.resolveImageUrl(did: Self.alice, image: Self.image("bafka")) }
        await arrived.wait()
        let second = Task { await service.resolveImageUrl(did: Self.alice, image: Self.image("bafkb")) }
        for _ in 0..<50 { await Task.yield() }
        #expect(transport.requests.count == 1)
        release.open()
        let urls = [await first.value, await second.value].map { $0?.absoluteString }
        #expect(urls == ["https://pds.example/xrpc/com.atproto.sync.getBlob?did=did%3Aplc%3Aalice&cid=bafka",
                         "https://pds.example/xrpc/com.atproto.sync.getBlob?did=did%3Aplc%3Aalice&cid=bafkb"])
        #expect(transport.requests.count == 1)
    }

    /// A PDS address that makes no http(s) URL is shown from nowhere.
    @Test func aPDSThatIsNoWebAddressGivesNone() async {
        let transport = MockTransport { _ in .json(200, Self.document("pds.example")) }
        #expect(await Self.service(transport: transport).resolveImageUrl(did: Self.alice, image: Self.image("bafk")) == nil)
    }

    // MARK: probeBskyProfile (05 §5.13.3, check-welcome.mjs)

    static let profileCollection = "app.bsky.actor.profile"

    /// check-welcome's five: a profile is found; RecordNotFound is "no
    /// profile"; a 5xx, a network error or no agent is "couldn't check",
    /// never "no profile".
    @Test func theProbeTellsAbsentFromFailed() async {
        let found = FakeRepoAgent(did: "did:plc:a")
        found.seed(["displayName": "Alex"], collection: Self.profileCollection, rkey: "self")
        #expect(await ProfileProbe.probeBskyProfile(agent: found, did: "did:plc:a") == ProfileProbe(status: .found, record: ["displayName": "Alex"]))
        let call = found.calls.first
        #expect(found.calls.count == 1 && call?.nsid == "com.atproto.repo.getRecord")
        #expect(call?.query == "repo=did%3Aplc%3Aa&collection=app.bsky.actor.profile&rkey=self")

        func failing(_ error: any Error) -> FakeRepoAgent {
            let agent = FakeRepoAgent(did: "did:plc:a")
            agent.failNext("com.atproto.repo.getRecord", with: error)
            return agent
        }
        let notFound = XRPCError(status: 400, code: "RecordNotFound", message: "Could not locate record")
        #expect(await ProfileProbe.probeBskyProfile(agent: failing(notFound), did: "did:plc:a") == ProfileProbe(status: .absent))
        // The fake's own answer for a record that is not there.
        #expect(await ProfileProbe.probeBskyProfile(agent: FakeRepoAgent(did: "did:plc:a"), did: "did:plc:a") == ProfileProbe(status: .absent))
        let gateway = XRPCError(status: 502, code: nil, message: "Proxy call failed (502)")
        #expect(await ProfileProbe.probeBskyProfile(agent: failing(gateway), did: "did:plc:a") == ProfileProbe(status: .failed))
        // TypeError('Failed to fetch'): the backend client's words for no answer, or the transport's own error.
        #expect(await ProfileProbe.probeBskyProfile(agent: failing(XRPCError(status: nil, code: nil, message: "fetch failed")),
                                                    did: "did:plc:a") == ProfileProbe(status: .failed))
        #expect(await ProfileProbe.probeBskyProfile(agent: failing(URLError(.notConnectedToInternet)), did: "did:plc:a")
            == ProfileProbe(status: .failed))
        #expect(await ProfileProbe.probeBskyProfile(agent: nil, did: "did:plc:a") == ProfileProbe(status: .failed))
    }

    /// The edges firstRunProfile.js answers (run over the same agents):
    /// `{}` is a record; no `value` is none; a 404, or the words "could not
    /// locate record" with any status, is no profile; no DID asks nothing.
    @Test func theProbesEdges() async {
        func answering(_ data: JSONValue) -> FakeRepoAgent {
            let agent = FakeRepoAgent(did: "did:plc:a")
            agent.answerNext("com.atproto.repo.getRecord", with: data)
            return agent
        }
        #expect(await ProfileProbe.probeBskyProfile(agent: answering(["uri": "at://did:plc:a/app.bsky.actor.profile/self", "value": [:]]),
                                                    did: "did:plc:a") == ProfileProbe(status: .found, record: [:]))
        #expect(await ProfileProbe.probeBskyProfile(agent: answering([:]), did: "did:plc:a") == ProfileProbe(status: .absent))
        #expect(await ProfileProbe.probeBskyProfile(agent: answering(.null), did: "did:plc:a") == ProfileProbe(status: .absent))
        // The JS would take a value that is no object as found; no PDS sends one.
        #expect(await ProfileProbe.probeBskyProfile(agent: answering(["value": "str"]), did: "did:plc:a") == ProfileProbe(status: .absent))

        func failing(_ error: any Error) -> FakeRepoAgent {
            let agent = FakeRepoAgent(did: "did:plc:a")
            agent.failNext("com.atproto.repo.getRecord", with: error)
            return agent
        }
        for error: any Error in [XRPCError(status: 404, code: nil, message: "Not Found"),
                                 XRPCError(status: 500, code: nil, message: "Could not locate record: at://x"),
                                 XRPCError(status: nil, code: "RecordNotFound", message: ""),
                                 HTTPStatusError(status: 404, message: "HTTP 404"),
                                 HTTPStatusError(status: 400, message: "Could not locate record: at://did:plc:a/app.bsky.actor.profile/self")] {
            #expect(await ProfileProbe.probeBskyProfile(agent: failing(error), did: "did:plc:a") == ProfileProbe(status: .absent), "\(error)")
        }
        for error: any Error in [XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "Invalid or expired session"),
                                 XRPCError.notAuthenticated, HTTPStatusError(status: 500, message: "HTTP 500"), CancellationError()] {
            #expect(await ProfileProbe.probeBskyProfile(agent: failing(error), did: "did:plc:a") == ProfileProbe(status: .failed), "\(error)")
        }

        let untouched = FakeRepoAgent(did: "did:plc:a")
        #expect(await ProfileProbe.probeBskyProfile(agent: untouched, did: "") == ProfileProbe(status: .failed))
        #expect(await ProfileProbe.probeBskyProfile(agent: untouched, did: nil) == ProfileProbe(status: .failed))
        #expect(untouched.calls.isEmpty)
    }

    /// The probe through the backend, as the app makes it: the proxy's
    /// RecordNotFound (03 §2.4.5), a record, a 502 and no answer; signed
    /// out, nothing is sent.
    @Test func theProbeThroughTheBackend() async throws {
        let transport = MockTransport()
        let client = try await Self.signedIn(transport, did: "did:plc:a")
        transport.enqueue(.json(400, ["success": false, "error": "Could not locate record: at://did:plc:a/app.bsky.actor.profile/self",
                                      "code": "RecordNotFound"]))
        #expect(await ProfileProbe.probeBskyProfile(agent: client.agent, did: "did:plc:a") == ProfileProbe(status: .absent))
        let sent = try #require(transport.requests.first)
        #expect(sent.method == .GET && sent.headers["X-XRPC-Method"] == "com.atproto.repo.getRecord")
        #expect(sent.url.absoluteString == "https://bff.test/oauth/proxy?repo=did%3Aplc%3Aa&collection=app.bsky.actor.profile&rkey=self")

        transport.enqueue(.json(200, ["success": true, "data": ["uri": "at://did:plc:a/app.bsky.actor.profile/self", "cid": "bafy",
                                                                "value": ["displayName": "Alex", "description": "Runs"]]]))
        #expect(await ProfileProbe.probeBskyProfile(agent: client.agent, did: "did:plc:a")
            == ProfileProbe(status: .found, record: ["displayName": "Alex", "description": "Runs"]))
        transport.enqueue(.json(502, ["success": false, "error": "Bad gateway"]))
        #expect(await ProfileProbe.probeBskyProfile(agent: client.agent, did: "did:plc:a") == ProfileProbe(status: .failed))
        transport.enqueue(throwing: URLError(.timedOut))
        #expect(await ProfileProbe.probeBskyProfile(agent: client.agent, did: "did:plc:a") == ProfileProbe(status: .failed))
        #expect(transport.requests.count == 4 && transport.unused == 0)

        let quiet = MockTransport()
        #expect(await ProfileProbe.probeBskyProfile(agent: try Self.signedOut(quiet).agent, did: "did:plc:a") == ProfileProbe(status: .failed))
        #expect(quiet.requests.isEmpty)
    }
}
