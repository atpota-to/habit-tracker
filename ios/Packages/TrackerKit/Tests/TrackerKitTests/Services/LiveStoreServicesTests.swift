// 03-services.md §3.8 and 02-store.md §3.3, §5.37 (C-128): the store's calls
// over the signed-in client. What each read answers is its service's own
// suite; here, which account a call goes as, and what a call that failed says.

import Foundation
import Testing
@testable import TrackerKit

struct LiveStoreServicesTests {
    private static let me = "did:plc:x"
    private static let other = "did:plc:b"
    private static let entry = "to.atpota.tracker.entry"
    private static let space = "at://did:plc:b/space/to.atpota.tracker.personal/self"
    private static let ok = MockTransport.Answer.json(["success": true, "data": ["uri": "at://1", "cid": "c"]])
    private static let gone = XRPCError(status: nil, code: "ACCOUNT_CHANGED", message: "Signed out of that account.")

    private func live(_ rig: BFFRig, public net: MockTransport = MockTransport()) -> LiveStoreServices {
        let spaces = SpaceService(agent: rig.client.agent, client: rig.client, cache: SpaceSupportCache(kv: rig.kv) { rig.device.now() },
                                  ids: SequenceIDSource(), clock: rig.device)
        return LiveStoreServices(client: rig.client, spaces: spaces, identity: IdentityResolver(hosts: HostSettings(kv: rig.kv), transport: net),
                                 transport: net, ids: SequenceIDSource(), clock: rig.device)
    }

    /// Every write the store makes, for `did`.
    private static func writes(_ did: String) -> [(String, (LiveStoreServices) async throws -> Void)] {
        [("putRecord", { try await $0.putRecord(did: did, collection: entry, rkey: "1", record: [:]) }),
         ("deleteRecord", { try await $0.deleteRecord(did: did, collection: entry, rkey: "1") }),
         ("space.putRecord", { try await $0.spacePutRecord(space: space, did: did, collection: entry, rkey: "1", record: [:]) }),
         ("space.deleteRecord", { try await $0.spaceDeleteRecord(space: space, did: did, collection: entry, rkey: "1") }),
         ("repo.putRecord", { _ = try await $0.sendComposedPost(did: did, post: ComposedPost(message: "Hi")) })]
    }

    /// Every read the store makes, of `did`'s.
    private static func reads(_ did: String) -> [(String, (LiveStoreServices) async throws -> Void)] {
        let connection = ConnectionConfig(raw: ["collection": "a.b.c", "metric": "count"])
        return [("loadTrackers", { _ = try await $0.loadTrackers(did: did, substrate: .number) }),
                ("loadEntriesByTracker", { _ = try await $0.loadEntriesByTracker(did: did) }),
                ("loadOwnCollection", { _ = try await $0.loadOwnCollection(did: did, collection: .follow) }),
                ("loadOwnCollection, check-ins", { _ = try await $0.loadOwnCollection(did: did, collection: .checkin) }),
                ("loadSingleton", { _ = try await $0.loadSingleton(did: did, collection: .preferences) }),
                ("loadBskyProfileRecord", { _ = try await $0.loadBskyProfileRecord(did: did) }),
                ("getRecord", { _ = try await $0.getRecord(did: did, collection: entry, rkey: "1") }),
                ("spaceGetRecord", { _ = try await $0.spaceGetRecord(space: space, did: did, collection: entry, rkey: "1") }),
                ("listForeignRecords", { _ = try await $0.listForeignRecords(did: did, collection: "a.b.c", maxPages: 1) }),
                ("previewConnection", { _ = try await $0.previewConnection(did: did, connection: connection, scale: 0) }),
                ("listRepoCollections", { _ = await $0.listRepoCollections(did: did) }),
                ("fetchSampleFields", { _ = await $0.fetchSampleFields(did: did, collection: "a.b.c") }),
                ("loadSpaceBundle", { _ = await $0.loadSpaceBundle(did: did, space: space) })]
    }

    // MARK: Which account

    /// An account's load goes on for a moment after the app has left it. The
    /// next one's host is never asked about it, least of all for its private
    /// space; nor is anyone's once its own session is gone.
    @Test func aReadGoesAsTheAccountItNames() async throws {
        let rig = BFFRig(tokens: [Self.me: "tok", Self.other: "tok-b"], active: Self.me) { request in
            guard request.path == "/oauth/proxy" else { return try MockTransport.Answer.json(BFFRig.session(Self.me)).get() }
            return try MockTransport.Answer.json(["success": true, "data": ["uri": "at://1", "value": [:], "records": [], "collections": []]]).get()
        }
        _ = await rig.client.initialize()
        let store = live(rig)
        for (name, read) in Self.reads(Self.other) {
            let before = rig.net.requests.count
            try await read(store)
            let sent = rig.net.requests.dropFirst(before)
            #expect(!sent.isEmpty && sent.allSatisfy { $0.bearer == "tok-b" }, "\(name)")
        }
        await rig.client.signOutAccount(Self.other)
        let before = rig.net.requests.count
        for (_, read) in Self.reads(Self.other) { try? await read(store) }
        #expect(rig.net.requests.count == before)
    }

    @Test func aWriteGoesAsTheAccountItNames() async throws {
        let rig = await BFFRig.signedIn(Self.me, token: "tok", others: [Self.other: "tok-b"])
        let store = live(rig)
        for (nsid, write) in Self.writes(Self.other) {
            rig.net.enqueue(Self.ok)
            try await write(store)
            let request = try #require(rig.net.requests.last)
            #expect(request.bearer == "tok-b" && request.headers["X-XRPC-Method"]?.hasSuffix(nsid) == true)
            #expect(request.bodyJSON?.objectValue?["repo"] == .string(Self.other))
        }
        #expect(rig.net.requests.count == 6)
    }

    /// The account in use goes by the session in hand, which a device that
    /// couldn't keep it has nowhere else.
    @Test func aSessionThatWasntKept() async throws {
        let rig = await BFFRig.signedIn(Self.me, token: "tok")
        rig.tokens.dropToken(for: Self.me)
        rig.net.enqueue(.json(["success": true, "data": ["collections": ["a.b.c"]]]))
        #expect(await live(rig).listRepoCollections(did: Self.me) == ["a.b.c"])
        #expect(rig.net.requests.last?.bearer == "tok")
    }

    /// 02 §5.37: a write started after its account's token has gone is not
    /// sent, as anyone: its op stays queued.
    @Test func noTokenNoWrite() async {
        let rig = await BFFRig.signedIn(Self.me, token: "tok", others: [Self.other: "tok-b"])
        let store = live(rig)
        rig.net.enqueue(.status(200))
        await rig.client.signOutAccount(Self.other)
        let before = rig.net.requests.count
        for (nsid, write) in Self.writes(Self.other) {
            #expect(await rig.refusal { try await write(store) } == Self.gone, "\(nsid)")
        }
        #expect(rig.net.requests.count == before)
        #expect(retryable(Self.gone, online: true))
        #expect(await rig.client.needsSignIn == false)
    }

    @Test func aCardsPictureGoesAsThePost() async throws {
        let rig = await BFFRig.signedIn(Self.me, token: "tok", others: [Self.other: "tok-b"])
        let net = MockTransport(.response(HTTPResponse(status: 200, headers: ["content-type": "image/png"], body: Data(count: 9))))
        rig.net.enqueue(.json(["success": true, "data": ["blob": ["$type": "blob", "ref": ["$link": "bafy"]]]]), Self.ok)
        let result = try await live(rig, public: net).sendComposedPost(did: Self.other, post: ComposedPost(
            message: "Hi", embed: ["external": ["uri": "https://a"]], ogImageUrl: URL(string: "https://app.test/api/og")!))
        #expect(rig.net.requests.dropFirst().map(\.path) == ["/oauth/upload-blob", "/oauth/proxy"])
        #expect(rig.net.requests.dropFirst().allSatisfy { $0.bearer == "tok-b" })
        #expect(rig.net.requests.last?.bodyJSON?.objectValue?["record"]?.objectValue?["embed"]
            == ["external": ["uri": "https://a", "thumb": ["$type": "blob", "ref": ["$link": "bafy"]]]])
        // The picture is the app's own: no session goes with the question.
        #expect(net.requests.count == 1 && net.requests.first?.bearer == nil)
        #expect(result.uri == "at://1" && result.cid == "c")
    }

    // MARK: What the store reads

    @Test func recordsAndNone() async throws {
        let rig = await BFFRig.signedIn(Self.me)
        let store = live(rig)
        rig.net.enqueue(.json(["success": true, "data": ["uri": "at://1", "cid": "c1", "value": ["n": 1]]]))
        #expect(try await store.getRecord(did: Self.me, collection: "a.b.c", rkey: "1")
            == RepoRecord(uri: "at://1", rkey: "1", cid: "c1", collection: "a.b.c", value: ["n": 1]))
        #expect(rig.net.requests.last?.bearer == "tok")
        let missing = MockTransport.Answer.json(["error": "Could not locate record: at://1", "code": "InvalidRequest"], status: 400)
        rig.net.enqueue(missing, missing)
        #expect(try await store.getRecord(did: Self.me, collection: "a.b.c", rkey: "1") == nil)
        #expect(try await store.loadSingleton(did: Self.me, collection: .preferences) == nil)
        // Down, or an answer without the record: not none.
        rig.net.enqueue(.json(["error": "down"], status: 502), .json(["success": true, "data": [:]]))
        #expect(await rig.refusal { _ = try await store.getRecord(did: Self.me, collection: "a.b.c", rkey: "1") }?.status == 502)
        #expect(await rig.refusal { _ = try await store.getRecord(did: Self.me, collection: "a.b.c", rkey: "1") }?.status == .some(nil))
    }

    @Test func oneRecordOfASpace() async throws {
        let rig = await BFFRig.signedIn(Self.me), space = "at://\(Self.me)/space/to.atpota.tracker.personal/self"
        let store = live(rig)
        rig.net.enqueue(.json(["success": true, "data": ["cid": "c1", "value": ["n": 1]]]))
        let held = try await store.spaceGetRecord(space: space, did: Self.me, collection: "a.b.c", rkey: "1")
        #expect(held?.value == ["n": 1] && held?.cid == "c1" && held?.spaceURI == space)
        let missing = MockTransport.Answer.json(["error": "Could not locate record", "code": "RecordNotFound"], status: 400)
        rig.net.enqueue(missing, .json(["error": "down"], status: 502))
        #expect(try await store.spaceGetRecord(space: space, did: Self.me, collection: "a.b.c", rkey: "1") == nil)
        #expect(await rig.refusal { _ = try await store.spaceGetRecord(space: space, did: Self.me, collection: "a.b.c", rkey: "1") }?.status == 502)
    }

    @Test func listsInTheirOrder() async throws {
        let rig = await BFFRig.signedIn(Self.me)
        let store = live(rig)
        func page(_ rows: [(String, JSONObject)]) -> MockTransport.Answer {
            .json(["success": true, "data": ["records": .array(rows.map { ["uri": .string("at://did:plc:x/a.b.c/\($0.0)"), "value": .object($0.1)] })]])
        }
        rig.net.enqueue(page([("old", ["createdAt": "2026-01-01"]), ("new", ["createdAt": "2026-02-01"])]))
        #expect(try await store.loadTrackers(did: Self.me, substrate: .number).map(\.rkey) == ["new", "old"])
        rig.net.enqueue(page([("old", ["createdAt": "2026-01-01"]), ("new", ["createdAt": "2026-02-01"])]))
        #expect(try await store.loadOwnCollection(did: Self.me, collection: .follow).map(\.rkey) == ["new", "old"])
        rig.net.enqueue(page([("b", ["date": "2026-02-01"]), ("a", ["date": "2026-01-01"])]))
        #expect(try await store.loadOwnCollection(did: Self.me, collection: .checkin).map(\.rkey) == ["a", "b"])
        rig.net.enqueue(page([("2", ["tracker": "at://t", "date": "2026-02-01"]), ("1", ["tracker": "at://t", "date": "2026-01-01"])]))
        #expect(try await store.loadEntriesByTracker(did: Self.me).mapValues { $0.map(\.rkey) } == ["at://t": ["1", "2"]])
        rig.net.enqueue(page([("1", ["n": 1])]))
        let foreign = try await store.listForeignRecords(did: Self.me, collection: "a.b.c", maxPages: 1)
        #expect(foreign.records == [["n": 1]] && !foreign.capped)
        rig.net.enqueue(page([("1", ["createdAt": "2026-10-18T10:00:00Z"])]))
        let preview = try await store.previewConnection(did: Self.me, connection: ConnectionConfig(raw: ["collection": "a.b.c", "metric": "count"]), scale: 0)
        #expect(preview.entries.map(\.date) == ["2026-10-18"])
        rig.net.enqueue(page([("1", ["text": "hi"])]))
        #expect(await store.fetchSampleFields(did: Self.me, collection: "a.b.c").fields.map(\.path) == ["text"])
        rig.net.enqueue(.json(["success": true, "data": ["collections": ["a.b.c"]]]))
        #expect(await store.listRepoCollections(did: Self.me) == ["a.b.c"])
        rig.net.enqueue(.json(["success": true, "data": ["value": ["displayName": "Alex"]]]))
        #expect(try await store.loadBskyProfileRecord(did: Self.me) == ["displayName": "Alex"])
    }

    /// A space that couldn't be read is named, not thrown.
    @Test func aSpaceThatIsDown() async {
        let rig = BFFRig(tokens: [Self.me: "tok"], active: Self.me) { request in
            request.path == "/oauth/session" ? try MockTransport.Answer.json(BFFRig.session(Self.me)).get()
                : try MockTransport.Answer.json(["error": "down"], status: 502).get()
        }
        _ = await rig.client.initialize()
        #expect(await live(rig).loadSpaceBundle(did: Self.me, space: Self.space).failed.count == 12)
    }

    // MARK: One error

    /// The store reads `XRPCError` alone, with no status where no host answered.
    @Test func everyFailureIsOne() async throws {
        let rig = await BFFRig.signedIn(Self.me)
        let net = MockTransport(.status(400), .offline, .failure(CancellationError()), .text("<html>"))
        let store = live(rig, public: net)
        let refused = await rig.refusal { _ = try await store.resolveHandleToDid("mira.test") }
        #expect(refused == XRPCError(status: 400, code: nil, message: "Failed to resolve handle mira.test: HTTP 400"))
        for _ in 0 ..< 3 {
            let error = await rig.refusal { _ = try await store.resolveHandleToDid("mira.test") }
            #expect(error != nil && error?.status == nil && error?.code == nil)
        }
        for answer in [MockTransport.Answer.offline, .failure(CancellationError())] {
            rig.net.enqueue(answer)
            let error = await rig.refusal { try await store.putRecord(did: Self.me, collection: Self.entry, rkey: "1", record: [:]) }
            #expect(error != nil && error?.status == nil)
        }
        net.enqueue(.json(["did": "did:plc:mira"]))
        #expect(try await store.resolveHandleToDid("mira.test") == "did:plc:mira")
    }
}
