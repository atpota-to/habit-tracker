// 03-services.md §5.13a: the sign-in lookup. Its vectors, and the rows beyond
// them, come from driving `src/services/identityService.js` with a fake
// `fetch` (node 22).

import Foundation
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct IdentityServiceTests {
    static let profile: JSONValue = [
        "did": "did:plc:alice", "handle": "alice.test", "displayName": "Alice", "avatar": "https://cdn/a.jpg",
    ]
    static let document: JSONValue = [
        "service": [["id": "#atproto_pds", "type": "AtprotoPersonalDataServer",
                     "serviceEndpoint": "https://morel.us-east.host.bsky.network"]],
    ]
    static let meta: JSONValue = ["authorization_servers": ["https://bsky.social"]]

    static let getProfile = "https://public.api.bsky.app/xrpc/app.bsky.actor.getProfile?actor="
    static let resolveHandle = "https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle?handle="
    static let aliceDocument = "https://plc.directory/did%3Aplc%3Aalice"
    static let metadata = "https://morel.us-east.host.bsky.network/.well-known/oauth-protected-resource"

    static func service(_ net: MockTransport) -> IdentityService {
        IdentityService(hosts: HostSettings(kv: MemoryKeyValueStore()), transport: net)
    }

    // MARK: resolveSignInIdentity

    @Test func aHandleTheAppViewKnows() async throws {
        let net = MockTransport(.json(Self.profile), .json(Self.document), .json(Self.meta))
        let found = try await Self.service(net).resolveSignInIdentity("alice.test")
        #expect(found == SignInIdentity(did: "did:plc:alice", handle: "alice.test", displayName: "Alice",
                                        avatar: "https://cdn/a.jpg", host: "bsky.social"))
        #expect(net.urls == [Self.getProfile + "alice.test", Self.aliceDocument, Self.metadata])
        #expect(net.requests.map(\.timeout) == [8, nil, 4])
        #expect(net.requests.allSatisfy { $0.method == .GET && $0.headers.isEmpty })
    }

    @Test(arguments: [
        MockTransport.Answer.status(404), .offline, .text("<html>"), .json(["authorization_servers": []]),
        .json(["authorization_servers": "https://x.example"]), .json(["authorization_servers": [5, "nope"]]),
    ])
    func withoutMetadataThePdsNamesTheHost(_ answer: MockTransport.Answer) async throws {
        let net = MockTransport(.json(Self.profile), .json(Self.document), answer)
        #expect(try await Self.service(net).resolveSignInIdentity("alice.test").host == "bsky.social")
        #expect(net.requests.count == 3)
    }

    @Test(arguments: [
        MockTransport.Answer.json(["error": "InvalidRequest", "message": "Unable to resolve handle"], status: 400),
        .json(["error": "HandleNotFound", "message": "x"], status: 400), .json(["error": "HandleNotFound", "message": "Handle not found"], status: 404),
        .json(["error": "InvalidRequest", "message": "Error: Params/handle must be a valid handle"], status: 400),
    ])
    func aHandleNobodyHas(_ answer: MockTransport.Answer) async throws {
        let net = MockTransport(.status(400), answer)
        let error = await #expect(throws: IdentityNotFound.self) { try await Self.service(net).resolveSignInIdentity("bob.test") }
        #expect(error?.message == "No account found for bob.test")
        #expect(net.urls == [Self.getProfile + "bob.test", Self.resolveHandle + "bob.test"])
        #expect(net.requests.map(\.timeout) == [8, 8])
    }

    @Test(arguments: [
        MockTransport.Answer.status(502), .offline, .text("<html>"), .json([:]), .json(["did": ""]), .status(304), .status(408), .status(429),
        // A refusal that says nothing of the handle, from the server or from in front of it.
        .status(404), .text("<html>404 Not Found</html>", status: 404), .json(["message": "no Route matched with those values"], status: 404),
        .json(["error": "XRPCNotSupported", "message": "Not Found"], status: 404), .json(["error": "InvalidRequest"], status: 400),
        .json(["error": "Forbidden", "message": "Forbidden"], status: 403), .text("<html>Unable to resolve handle</html>", status: 403),
        .json(["message": "Handle not found"], status: 403), .json(["Unable to resolve handle"], status: 400),
    ])
    func aLookupThatCouldNotAsk(_ answer: MockTransport.Answer) async throws {
        let net = MockTransport(.status(400), answer)
        let error = await #expect(throws: IdentityLookupFailed.self) { try await Self.service(net).resolveSignInIdentity("bob.test") }
        #expect(error?.message == "Could not look up bob.test")
        #expect(net.requests.count == 2)
    }

    @Test func aHandleTheAppViewHasNotIndexed() async throws {
        let net = MockTransport(.status(400), .json(["did": "did:plc:alice"]), .json(Self.document), .json(Self.meta))
        #expect(try await Self.service(net).resolveSignInIdentity("bob.test")
            == SignInIdentity(did: "did:plc:alice", handle: "bob.test", host: "bsky.social"))
        #expect(net.urls == [Self.getProfile + "bob.test", Self.resolveHandle + "bob.test", Self.aliceDocument, Self.metadata])
    }

    /// The AppView not answering, or answering a page, is not a handle nobody has.
    @Test(arguments: [MockTransport.Answer.offline, .text("<html>"), .json(["did": "nope"]), .json(.null)])
    func aProfileThatCouldNotBeRead(_ answer: MockTransport.Answer) async throws {
        let net = MockTransport(answer, .json(["did": "did:plc:alice"]), .status(404))
        #expect(try await Self.service(net).resolveSignInIdentity("bob.test")
            == SignInIdentity(did: "did:plc:alice", handle: "bob.test"))
    }

    @Test func aDidIsItsOwnAnswer() async throws {
        let net = MockTransport(.status(404), .status(404))
        #expect(try await Self.service(net).resolveSignInIdentity("did:plc:zzz") == SignInIdentity(did: "did:plc:zzz"))
        #expect(net.urls == [Self.getProfile + "did%3Aplc%3Azzz", "https://plc.directory/did%3Aplc%3Azzz"])
    }

    @Test func aHandleTheAppViewMarksInvalid() async throws {
        let answer: JSONValue = ["did": "did:plc:alice", "handle": "handle.invalid"]
        let net = MockTransport(.json(answer), .status(404), .json(answer), .status(404))
        #expect(try await Self.service(net).resolveSignInIdentity("alice.test").handle == "alice.test")
        #expect(try await Self.service(net).resolveSignInIdentity("did:plc:alice").handle == nil)
    }

    // MARK: resolveSignInHost

    @Test func aDocumentWithNoPds() async throws {
        let net = MockTransport(.json(["service": []]))
        #expect(try await Self.service(net).resolveSignInHost("did:plc:alice") == nil)
        #expect(net.urls == [Self.aliceDocument])
    }

    @Test func aHostOfTheirOwn() async throws {
        let net = MockTransport(
            .json(["service": [["id": "#atproto_pds", "serviceEndpoint": "https://pds.example:8443/some/path?x=1"]]]),
            .json(["authorization_servers": [5, "nope", "https://auth.example/issuer"]]))
        #expect(try await Self.service(net).resolveSignInHost("did:web:mira.example") == "auth.example")
        #expect(net.urls == ["https://mira.example/.well-known/did.json",
                             "https://pds.example:8443/.well-known/oauth-protected-resource"])
        #expect(net.requests.map(\.timeout) == [4, 4])
    }

    @Test func aHostWithoutMetadataIsThePds() async throws {
        let net = MockTransport(.json(["service": [["id": "#atproto_pds", "serviceEndpoint": "https://PDS.example/"]]]), .offline)
        #expect(try await Self.service(net).resolveSignInHost("did:web:mira.example") == "pds.example")
        #expect(net.urls.last == "https://pds.example/.well-known/oauth-protected-resource")
    }

    @Test(arguments: ["nonsense", "/path", "ftp://pds.example"])
    func aPdsThatIsNoWebAddress(_ endpoint: String) async throws {
        let net = MockTransport(.json(["service": [["id": "#atproto_pds", "serviceEndpoint": .string(endpoint)]]]))
        #expect(try await Self.service(net).resolveSignInHost("did:plc:alice") == SignInIdentity.hostnameOf(endpoint))
        #expect(net.requests.count == 1)
    }

    @Test(arguments: [MockTransport.Answer.offline, .status(500), .text("<html>"), .json([]), .json(["service": "x"])])
    func aDocumentThatCannotBeRead(_ answer: MockTransport.Answer) async throws {
        let net = MockTransport(answer, answer)
        #expect(try await Self.service(net).resolveSignInHost("did:plc:alice") == nil)
        #expect(try await Self.service(net).resolveSignInHost("did:web:mira.example") == nil)
        #expect(net.requests.count == 2)
    }

    @Test func aMethodNobodyResolves() async throws {
        let net = MockTransport()
        #expect(try await Self.service(net).resolveSignInHost("did:key:z") == nil)
        #expect(net.requests.isEmpty)
    }

    // MARK: loadAccountProfiles

    @Test func savedAccountsAreReadOnce() async {
        let net = MockTransport(.status(404), .json(["profiles": [
            ["did": "did:plc:a", "handle": "handle.invalid", "displayName": "A"], ["did": "nope"],
        ]]))
        let service = Self.service(net)
        let dids = ["did:plc:a", "x", "did:plc:a", "did:web:b.test"]
        #expect(await service.loadAccountProfiles(dids) == [:])
        #expect(await service.loadAccountProfiles(dids) == ["did:plc:a": AccountProfile(displayName: "A")])
        let url = "https://public.api.bsky.app/xrpc/app.bsky.actor.getProfiles?actors=did%3Aplc%3Aa&actors=did%3Aweb%3Ab.test"
        #expect(net.urls == [url, url])
        #expect(net.requests.map(\.timeout) == [8, 8])
    }

    /// A name is one line on the sign-in's card and in the list of accounts,
    /// as it is everywhere else.
    @Test func aNameIsOneLine() async throws {
        let profile: JSONValue = ["did": "did:plc:alice", "handle": "alice.test", "displayName": "Alice\n\nof the hills"]
        let net = MockTransport(.json(profile), .json(Self.document), .json(Self.meta), .json(["profiles": [profile]]))
        #expect(try await Self.service(net).resolveSignInIdentity("alice.test").displayName == profile.foreign.objectValue?["displayName"]?.stringValue)
        let kept = await Self.service(net).loadAccountProfiles(["did:plc:alice"])["did:plc:alice"]?.displayName
        #expect(kept?.contains("Alice") == true && kept?.contains("\n") == false)
    }

    @Test func noAccountsAskNobody() async {
        let net = MockTransport()
        #expect(await Self.service(net).loadAccountProfiles([]) == [:])
        #expect(await Self.service(net).loadAccountProfiles(["x", ""]) == [:])
        #expect(net.requests.isEmpty)
    }

    @Test func atMostTwentyFive() async throws {
        let net = MockTransport(.json(["profiles": []]))
        #expect(await Self.service(net).loadAccountProfiles((0..<30).map { "did:plc:\($0)" }) == [:])
        let query = try #require(net.urls.first?.split(separator: "?").last)
        #expect(query.split(separator: "&").count == 25)
        #expect(query.hasSuffix("actors=did%3Aplc%3A24"))
    }

    @Test(arguments: [MockTransport.Answer.offline, .text("<html>"), .json([]), .json(["profiles": "x"])])
    func profilesThatCannotBeRead(_ answer: MockTransport.Answer) async {
        #expect(await Self.service(MockTransport(answer)).loadAccountProfiles(["did:plc:a"]) == [:])
    }

    // MARK: Cancelling

    /// The task is cancelled while its first read is out.
    private static func cancelled<T: Sendable>(_ work: @escaping @Sendable (IdentityService) async throws -> T) async -> Result<T, any Error> {
        let (began, start) = AsyncStream.makeStream(of: Void.self)
        let net = MockTransport { _ in
            start.yield()
            try await Task.sleep(for: .seconds(60))
            return HTTPResponse(status: 500)
        }
        let task = Task { try await work(service(net)) }
        for await _ in began { break }
        task.cancel()
        return await task.result
    }

    @Test func aCancelledLookup() async {
        let identity = await Self.cancelled { try await $0.resolveSignInIdentity("alice.test") }
        #expect(throws: CancellationError.self) { try identity.get() }
        let host = await Self.cancelled { try await $0.resolveSignInHost("did:plc:alice") }
        #expect(throws: CancellationError.self) { try host.get() }
        let profiles = await Self.cancelled { await $0.loadAccountProfiles(["did:plc:a"]) }
        #expect((try? profiles.get()) == [:])
    }

    /// `URLSession`'s own word for it, from a transport that doesn't translate it.
    @Test func aCancelledLookupHoweverTheTransportSaysIt() async {
        let net = MockTransport { _ in
            withUnsafeCurrentTask { $0?.cancel() }
            throw URLError(.cancelled)
        }
        let task = Task { try await Self.service(net).resolveSignInIdentity("alice.test") }
        let result = await task.result
        #expect(throws: CancellationError.self) { try result.get() }
        #expect(net.requests.count == 1)
    }
}
