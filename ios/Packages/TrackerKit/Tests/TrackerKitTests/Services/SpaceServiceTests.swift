import Foundation
import Synchronization
import Testing
@testable import TrackerKit

/// services/spaceService.js's Swift port: 03 §5.6's vectors, over a repo
/// kept in memory (`FakeRepoAgent`) and a backend client answering from a
/// script (`BFFClient` over `MockTransport`, signed in, for the reads
/// across members). `+Differential` runs the service against
/// `js-services-space.json`, the web's own module over a script.
///
/// The probe's cache is aged against a clock the test moves by hand, never
/// the real one.
@Suite struct SpaceServiceTests {
    static let did = "did:plc:x"
    /// 2026-10-18T19:20:00.000Z.
    static let now = Date(timeIntervalSince1970: 1_792_351_200)
    static let stamp = "2026-10-18T19:20:00.000Z"
    static let london = TimeZone(identifier: "Europe/London")!
    static let clock = FixedStoreClock(now: now, timeZone: london, locale: Locale(identifier: "en_US"))
    static let hour: TimeInterval = 60 * 60
    static let nowMs: Int64 = 1_792_351_200_000

    static let group = "at://did:plc:a/space/to.atpota.tracker.group/3kg"
    static let personal = "at://did:plc:x/space/to.atpota.tracker.personal/self"
    static let listRecords = "com.atproto.space.listRecords"
    static let listSpaces = "com.atproto.space.listSpaces"
    static let createSpace = "com.atproto.simplespace.createSpace"
    static let putMember = "com.atproto.simplespace.putMember"
    static let spacePut = "com.atproto.space.putRecord"
    static let on: BFFCapabilities = BFFCapabilities(spaces: true)

    /// The moment the probe's cache reads, moved by hand.
    final class Moment: Sendable {
        private let held: Mutex<Date>
        init(_ date: Date) { held = Mutex(date) }
        var date: Date {
            get { held.withLock { $0 } }
            set { held.withLock { $0 = newValue } }
        }
    }

    /// What a closure was handed, in order.
    final class Seen<T: Sendable>: Sendable {
        private let held = Mutex<[T]>([])
        func add(_ item: T) { held.withLock { $0.append(item) } }
        var all: [T] { held.withLock { $0 } }
    }

    /// A backend client that is signed in as `did`, over `transport`: the
    /// launch's session check is answered first, and the reads across
    /// members take what the test queues after it.
    static func signedIn(_ transport: MockTransport, did: String = did) async throws -> BFFClient {
        let config = AppConfig(backendURL: URL(string: "https://bff.test"), supabaseURL: nil, supabaseAnonKey: nil,
                               webAppURL: nil, oauthCallbackURL: try #require(URL(string: "tracker://oauth/callback")))
        let tokens = InMemorySessionTokenStore()
        tokens.setToken("t", for: did)
        let client = BFFClient(config: config, transport: transport, tokens: tokens, kv: MemoryKeyValueStore(), isKnownOffline: { false })
        transport.enqueue(.json(200, ["success": true, "authenticated": true, "capabilities": ["spaces": true], "user": ["did": .string(did)]]))
        #expect(await client.initialize().authenticated)
        transport.clearRequests()
        return client
    }

    /// A client no test reads across members with: never signed in.
    static func idleClient() throws -> BFFClient {
        let config = AppConfig(backendURL: URL(string: "https://bff.test"), supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil)
        return BFFClient(config: config, transport: MockTransport(), tokens: InMemorySessionTokenStore(), kv: MemoryKeyValueStore(),
                         isKnownOffline: { false })
    }

    struct Bench {
        let agent: FakeRepoAgent
        let kv = MemoryKeyValueStore()
        let moment = Moment(SpaceServiceTests.now)
        let cache: SpaceSupportCache
        let service: SpaceService

        init(agent: FakeRepoAgent = FakeRepoAgent(did: SpaceServiceTests.did), client: BFFClient? = nil, tids: [String] = []) throws {
            self.agent = agent
            let moment = moment
            cache = SpaceSupportCache(kv: kv, now: { moment.date })
            service = SpaceService(agent: agent, client: try client ?? SpaceServiceTests.idleClient(), cache: cache, ids: SequenceIDSource(tids),
                                   clock: SpaceServiceTests.clock)
        }

        var stored: String? { kv.string(forKey: SpaceSupportCache.key) }
    }

    static func error(_ status: Int?, _ code: String? = nil, _ message: String = "") -> XRPCError {
        XRPCError(status: status, code: code, message: message)
    }

    // MARK: looksUnsupported (03 §5.6)

    @Test func whatSaysAHostServesNoSpaces() {
        #expect(looksUnsupported(Self.error(404)))
        #expect(looksUnsupported(Self.error(501)))
        #expect(looksUnsupported(Self.error(400, "MethodNotImplemented")))
        #expect(looksUnsupported(Self.error(400, nil, "Unknown XRPC method: com.atproto.space.listSpaces")))
        #expect(looksUnsupported(Self.error(nil, nil, "Not Implemented")))
        #expect(!looksUnsupported(Self.error(401, "FRONTEND_SESSION_INVALID")))
        #expect(!looksUnsupported(Self.error(nil, nil, "The network connection was lost.")))
    }

    /// The other codes, the words without a status, and what the JS's `i`
    /// flag does not fold.
    @Test func theCodesAndTheWords() {
        for code in ["InvalidRequest", "XRPCNotSupported", "NotImplemented"] { #expect(looksUnsupported(Self.error(400, code)), "\(code)") }
        #expect(!looksUnsupported(Self.error(500, "methodnotimplemented", "Internal Server Error")))   // a code is exact
        #expect(looksUnsupported(Self.error(400, nil, "Unknown method com.atproto.space.listSpaces")))
        #expect(looksUnsupported(Self.error(502, nil, "unknown Xrpc METHOD here")))
        #expect(looksUnsupported(Self.error(500, nil, "Spaces are UNSUPPORTED on this host")))
        #expect(!looksUnsupported(Self.error(400, nil, "unknown  method")))
        #expect(!looksUnsupported(Self.error(400, nil, "unknownmethod")))
        #expect(!looksUnsupported(Self.error(400, nil, "un\u{017F}upported")))       // the long s folds onto no s without the u flag
        #expect(!looksUnsupported(Self.error(400, nil, "un\u{212A}nown method")))    // nor the Kelvin sign onto k
        #expect(!looksUnsupported(Self.error(400, nil, "not\u{00A0}implemented")))
        #expect(looksUnsupported(HTTPStatusError(status: 404, message: "HTTP 404")))
        #expect(looksUnsupported(HTTPStatusError(status: nil, message: "not implemented")))
        #expect(!looksUnsupported(URLError(.notConnectedToInternet)))
        #expect(!looksUnsupported(CancellationError()))
    }

    // MARK: probeSupport (03 §5.6)

    @Test func noSpacesCapabilityIsTheBackendWithNoRequest() async throws {
        let bench = try Bench()
        bench.kv.setString("{\"v\":true}", forKey: SpaceSupportCache.key)
        #expect(await bench.service.probeSupport(capabilities: BFFCapabilities(spaces: false), hasAgent: true) == SpaceProbe(supported: false, reason: .backend))
        #expect(await bench.service.probeSupport(capabilities: Self.on, hasAgent: false) == SpaceProbe(supported: false, reason: .backend))
        #expect(bench.agent.calls.isEmpty)
    }

    @Test func aStoredNoHoldsForADay() async throws {
        let bench = try Bench()
        bench.kv.setString("{\"v\":false,\"at\":\(Self.nowMs - 23 * 3_600_000)}", forKey: SpaceSupportCache.key)
        #expect(await bench.service.probeSupport(capabilities: Self.on, hasAgent: true) == SpaceProbe(supported: false, reason: .pds))
        #expect(bench.agent.calls.isEmpty)
    }

    /// The stored text is read by `TrackerJSON.decode`, not `JSON.parse`
    /// (00 §3.1): a byte order mark before it is skipped, where the JS
    /// finds no JSON, and nesting past `TrackerJSON.maxDepth` is none,
    /// where the JS reads `v`. `store(_:)` writes neither.
    @Test func theStoredTextIsReadByTrackerJSON() async throws {
        let bom = try Bench()
        bom.kv.setString("\u{FEFF}{\"v\":true}", forKey: SpaceSupportCache.key)
        #expect(await bom.cache.cached() == true)
        let deep = try Bench()
        let depth = TrackerJSON.maxDepth
        deep.kv.setString("{\"v\":true,\"x\":" + String(repeating: "[", count: depth) + String(repeating: "]", count: depth) + "}",
                          forKey: SpaceSupportCache.key)
        #expect(await deep.cache.cached() == nil)
        let deepest = try Bench()
        deepest.kv.setString("{\"v\":true,\"x\":" + String(repeating: "[", count: depth - 1) + String(repeating: "]", count: depth - 1) + "}",
                             forKey: SpaceSupportCache.key)
        #expect(await deepest.cache.cached() == true)
    }

    @Test func aStoredNoOlderThanADayIsAskedAgain() async throws {
        let bench = try Bench()
        bench.kv.setString("{\"v\":false,\"at\":\(Self.nowMs - 25 * 3_600_000)}", forKey: SpaceSupportCache.key)
        #expect(await bench.service.probeSupport(capabilities: Self.on, hasAgent: true) == SpaceProbe(supported: true))
        #expect(bench.agent.calls.map(\.nsid) == [Self.listSpaces])
        #expect(bench.agent.calls.first?.query == "limit=1")
        #expect(bench.stored == "{\"v\":true,\"at\":\(Self.nowMs)}")
    }

    @Test func a501IsANoThatIsKept() async throws {
        let bench = try Bench()
        bench.agent.failNext(Self.listSpaces, with: Self.error(501, nil, "Not Implemented"))
        #expect(await bench.service.probeSupport(capabilities: Self.on, hasAgent: true) == SpaceProbe(supported: false, reason: .pds))
        #expect(bench.stored == "{\"v\":false,\"at\":\(Self.nowMs)}")
    }

    @Test func a503SaysNothingAndKeepsNothing() async throws {
        let bench = try Bench()
        let failed = Self.error(503, nil, "Service Unavailable")
        bench.agent.failNext(Self.listSpaces, with: failed)
        #expect(await bench.service.probeSupport(capabilities: Self.on, hasAgent: true) == SpaceProbe(supported: false, error: failed))
        #expect(bench.stored == nil)
        #expect(await bench.cache.cached() == nil)
        // Asked again next time.
        #expect(await bench.service.probeSupport(capabilities: Self.on, hasAgent: true) == SpaceProbe(supported: true))
        #expect(bench.agent.calls.count == 2)
    }

    @Test func anAnswerIsAYesThatIsKept() async throws {
        let bench = try Bench()
        #expect(await bench.service.probeSupport(capabilities: Self.on, hasAgent: true) == SpaceProbe(supported: true))
        #expect(bench.stored == "{\"v\":true,\"at\":\(Self.nowMs)}")
        // From memory now: no second request, a year on.
        bench.moment.date = Self.now.addingTimeInterval(365 * 24 * Self.hour)
        #expect(await bench.service.probeSupport(capabilities: Self.on, hasAgent: true) == SpaceProbe(supported: true))
        #expect(bench.agent.calls.count == 1)
    }

    @Test func forceSkipsTheCache() async throws {
        let bench = try Bench()
        bench.kv.setString("{\"v\":true}", forKey: SpaceSupportCache.key)
        bench.agent.failNext(Self.listSpaces, with: Self.error(404, nil, "Not Found"))
        #expect(await bench.service.probeSupport(capabilities: Self.on, hasAgent: true, force: true) == SpaceProbe(supported: false, reason: .pds))
        #expect(bench.agent.calls.count == 1)
        #expect(bench.stored == "{\"v\":false,\"at\":\(Self.nowMs)}")
    }

    /// A "no" in memory has no expiry, unlike a stored one; only a reset
    /// forgets it, and the reset clears the device's text too.
    @Test func aNoInMemoryHoldsUntilAReset() async throws {
        let bench = try Bench()
        bench.agent.failNext(Self.listSpaces, with: Self.error(501))
        #expect(await bench.service.probeSupport(capabilities: Self.on, hasAgent: true).reason == .pds)
        bench.moment.date = Self.now.addingTimeInterval(48 * Self.hour)
        bench.kv.setString("{\"v\":true}", forKey: SpaceSupportCache.key)        // behind the service's back
        #expect(await bench.service.probeSupport(capabilities: Self.on, hasAgent: true) == SpaceProbe(supported: false, reason: .pds))
        #expect(bench.agent.calls.count == 1)
        await bench.cache.reset()
        #expect(bench.stored == nil)
        #expect(await bench.service.probeSupport(capabilities: Self.on, hasAgent: true) == SpaceProbe(supported: true))
        #expect(bench.agent.calls.count == 2)
    }

    /// An error that is not the agent's keeps what it can say.
    @Test func theProbesErrorIsAnXRPCError() {
        #expect(SpaceService.probeError(HTTPStatusError(status: 502, message: "HTTP 502")) == Self.error(502, nil, "HTTP 502"))
        #expect(SpaceService.probeError(URLError(.timedOut)) == Self.error(nil, nil, "The request timed out"))
        #expect(SpaceService.probeError(CancellationError()) == Self.error(nil, nil, "fetch failed"))
    }

    // MARK: Spaces and members

    /// 03 §5.6: the body, and a failed `putMember` let go.
    @Test func thePersonalSpaceIsMadeOnce() async throws {
        let bench = try Bench()
        bench.agent.failNext(Self.putMember, with: Self.error(500, nil, "boom"))
        #expect(try await bench.service.ensurePersonalSpace(did: Self.did) == Self.personal)
        let create = try #require(bench.agent.calls(of: Self.createSpace).first)
        #expect(create.input == [
            "type": "to.atpota.tracker.personal", "skey": "self",
            "readPolicy": ["$type": "com.atproto.simplespace.defs#memberListPolicy"],
            "writePolicy": ["$type": "com.atproto.simplespace.defs#memberListPolicy"],
            "appAccess": ["$type": "com.atproto.simplespace.defs#open"],
        ])
        #expect(bench.agent.calls(of: Self.putMember).count == 1)
        #expect(bench.agent.members(of: Self.personal).isEmpty)

        // Every run after the first: SpaceAlreadyExists names the space.
        #expect(try await bench.service.ensurePersonalSpace(did: Self.did) == Self.personal)
        #expect(bench.agent.calls(of: Self.putMember).count == 1)
        #expect(bench.agent.spaces == [Self.personal])
    }

    @Test func thePersonalSpaceThrowsWhatIsNotADuplicate() async throws {
        let bench = try Bench()
        bench.agent.failNext(Self.createSpace, with: Self.error(400, "InvalidRequest", "no"))
        await #expect(throws: Self.error(400, "InvalidRequest", "no")) { try await bench.service.ensurePersonalSpace(did: Self.did) }
        bench.agent.failNext(Self.createSpace, with: Self.error(500, "SpaceAlreadyExists", "odd"))
        #expect(try await bench.service.ensurePersonalSpace(did: Self.did) == Self.personal)
        #expect(bench.agent.calls(of: Self.putMember).isEmpty)
    }

    @Test func aGroupIsMadeWithItsMembersAndItsName() async throws {
        let bench = try Bench(tids: ["3kgroupkey22", "3kdescriptor"])
        let uri = try await bench.service.createGroupSpace(did: Self.did, name: "Family", description: "Us",
                                                           members: [Self.did, "did:plc:a", "", "did:plc:a", "did:plc:b"])
        #expect(uri == "at://did:plc:x/space/to.atpota.tracker.group/3kgroupkey22")
        #expect(bench.agent.calls(of: Self.putMember).map { $0.input?["did"] } == ["did:plc:x", "did:plc:a", "did:plc:a", "did:plc:b"])
        #expect(bench.agent.members(of: uri) == [SpaceMember(did: "did:plc:x", read: true, write: true), SpaceMember(did: "did:plc:a", read: true, write: true),
                                                 SpaceMember(did: "did:plc:b", read: true, write: true)])
        let descriptor = try #require(bench.agent.record(collection: "to.atpota.tracker.folder", rkey: "3kdescriptor", space: uri))
        #expect(descriptor == ["$type": "to.atpota.tracker.folder", "name": "Family", "description": "Us", "members": [], "visibility": "unlisted",
                               "createdAt": .string(Self.stamp), "updatedAt": .string(Self.stamp)])
    }

    /// The members are added one after another; a failure stops there,
    /// with the space made and the members before it added.
    @Test func aGroupStopsAtAFailedMember() async throws {
        let agent = ScriptReplayAgent(script: [
            "\(Self.createSpace) undefined": [["data": [:]]],
            "\(Self.putMember) undefined": [["data": [:]], ["error": ["status": 400, "code": "InvalidRequest", "message": "unknown did"]]],
        ])
        let service = SpaceService(agent: agent, client: try Self.idleClient(), cache: SpaceSupportCache(kv: MemoryKeyValueStore(), clock: Self.clock),
                                   ids: SequenceIDSource(["3kgroupkey22"]), clock: Self.clock)
        await #expect(throws: Self.error(400, "InvalidRequest", "unknown did")) {
            try await service.createGroupSpace(did: Self.did, name: "Fails", description: nil, members: ["did:plc:a", "did:plc:b"])
        }
        let space = "at://did:plc:x/space/to.atpota.tracker.group/3kgroupkey22"
        #expect(agent.calls == [
            ["nsid": .string(Self.createSpace), "params": [
                "type": "to.atpota.tracker.group", "skey": "3kgroupkey22", "readPolicy": .object(SpacePolicy.memberList),
                "writePolicy": .object(SpacePolicy.memberList), "appAccess": .object(AppAccess.open),
            ]],
            ["nsid": .string(Self.putMember), "params": ["space": .string(space), "did": "did:plc:x", "read": true, "write": true]],
            ["nsid": .string(Self.putMember), "params": ["space": .string(space), "did": "did:plc:a", "read": true, "write": true]],
        ])
        #expect(agent.unused.isEmpty)
    }

    @Test func aGroupWithNoNameHasNoDescriptor() async throws {
        let bench = try Bench(tids: ["3kgroupkey22"])
        _ = try await bench.service.createGroupSpace(did: Self.did, name: "", description: "ignored", members: [])
        #expect(bench.agent.calls(of: Self.spacePut).isEmpty)
        #expect(bench.agent.calls(of: Self.putMember).count == 1)
    }

    /// 03 §5.6: the name is cut to 200 UTF-16 units.
    @Test func theDescriptorIsCut() async throws {
        let bench = try Bench(tids: ["3kdescriptor"])
        let written = try await bench.service.writeSpaceDescriptor(did: Self.did, space: Self.group, name: String(repeating: "a", count: 250),
                                                                    description: String(repeating: "d", count: 3100))
        #expect(written.rkey == "3kdescriptor")
        #expect(written.value["name"]?.stringValue?.utf16.count == 200)
        #expect(written.value["description"]?.stringValue?.utf16.count == 3000)
        #expect(written.value["members"] == [])
        #expect(written.value["visibility"] == "unlisted")
        #expect(bench.agent.record(collection: "to.atpota.tracker.folder", rkey: "3kdescriptor", space: Self.group) == written.value)

        // A cut inside a surrogate pair: the JS keeps the lone half, which a
        // Swift string cannot hold, so it is dropped (JSText.utf16Prefix).
        let pair = try await bench.service.writeSpaceDescriptor(did: Self.did, space: Self.group, name: String(repeating: "a", count: 199) + "😀b",
                                                                 description: nil, rkey: "3kgiven")
        #expect(pair.rkey == "3kgiven")
        #expect(pair.value["name"] == .string(String(repeating: "a", count: 199)))
        #expect(pair.value["description"] == nil)
    }

    @Test func membersAndSpacesArePaged() async throws {
        let bench = try Bench()
        bench.agent.cursors = .always
        let spaces = (0..<3).map { "at://did:plc:x/space/to.atpota.tracker.group/3kg\($0)" }
        for space in spaces { bench.agent.seedSpace(space, members: [SpaceMember(did: "did:plc:x", read: true, write: true)]) }
        bench.agent.seedSpace(Self.personal)
        #expect(try await bench.service.listSpaces() == spaces + [Self.personal])
        #expect(try await bench.service.listSpaces(type: "to.atpota.tracker.group") == spaces)
        #expect(try await bench.service.listMembers(spaces[0]) == [SpaceMember(did: "did:plc:x", read: true, write: true)])
        try await bench.service.putMember(spaces[0], did: "did:plc:m", write: false)
        #expect(try await bench.service.listMembers(spaces[0]).last == SpaceMember(did: "did:plc:m", read: true, write: false))
        try await bench.service.removeMember(spaces[0], did: "did:plc:m")
        #expect(try await bench.service.listMembers(spaces[0]).count == 1)
    }

    // MARK: Records (03 §5.6)

    @Test func aSpaceRecordGetsItsAddress() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        agent.answerNext(Self.listRecords, with: ["records": [["rkey": "3k", "cid": "c", "value": ["a": 1]], ["rkey": "3l", "cid": "d"]]])
        let bench = try Bench(agent: agent)
        let rows = try await bench.service.listSpaceRecords(space: Self.group, did: "did:plc:b", collection: "to.atpota.tracker.entry")
        #expect(rows == [
            SpaceRecord(uri: "at://did:plc:a/space/to.atpota.tracker.group/3kg/did:plc:b/to.atpota.tracker.entry/3k", cid: "c", rkey: "3k",
                        did: "did:plc:b", space: Self.group, collection: "to.atpota.tracker.entry", value: ["a": 1]),
            SpaceRecord(uri: "at://did:plc:a/space/to.atpota.tracker.group/3kg/did:plc:b/to.atpota.tracker.entry/3l", cid: "d", rkey: "3l",
                        did: "did:plc:b", space: Self.group, collection: "to.atpota.tracker.entry", value: nil),
        ])
        #expect(agent.calls.first?.params == ["space": Self.group, "repo": "did:plc:b", "collection": "to.atpota.tracker.entry", "limit": "100"])
    }

    /// 03 §5.6: the entry read and the time tracker read fail; the rest
    /// come through.
    @Test func aBundleNamesWhatFailed() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        agent.seed(["name": "Run", "updatedAt": "2026-10-18T10:00:00.000Z"], collection: "to.atpota.tracker.number", rkey: "3kn", space: Self.group)
        agent.seed(["name": "Family"], collection: "to.atpota.tracker.folder", rkey: "3kf", space: Self.group)
        agent.seed(["tracker": "at://t", "date": "2026-10-18"], collection: "to.atpota.tracker.entry", rkey: "3ke", space: Self.group)
        agent.fail(Self.listRecords, collection: "to.atpota.tracker.entry", with: Self.error(500, nil, "entries down"))
        agent.fail(Self.listRecords, collection: "to.atpota.tracker.time", with: Self.error(500, nil, "time down"))
        let bench = try Bench(agent: agent)
        let bundle = await bench.service.loadSpaceBundle(did: Self.did, space: Self.group)
        #expect(bundle.failed == ["to.atpota.tracker.time", "to.atpota.tracker.entry"])
        #expect(bundle.entriesByTracker == [:])
        #expect(bundle.space == Self.group)
        #expect(bundle.trackers.map(\.uri) == ["\(Self.group)/did:plc:x/to.atpota.tracker.number/3kn"])
        #expect(bundle.trackers.first?.substrate == .number && bundle.trackers.first?.space == Self.group && bundle.trackers.first?.cid != nil)
        #expect(bundle.folders.map(\.rkey) == ["3kf"] && bundle.folders.first?.collection == "to.atpota.tracker.folder")
        #expect(bundle.challenges.isEmpty && bundle.participations.isEmpty)
        agent.heal()
    }

    /// Every collection failing: each named once, in the order read.
    @Test func aBundleThatFailsWhole() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        agent.fail(Self.listRecords, with: Self.error(nil, nil, "fetch failed"))
        let bench = try Bench(agent: agent)
        let bundle = await bench.service.loadSpaceBundle(did: Self.did, space: Self.personal)
        #expect(bundle == SpaceBundle(space: Self.personal, failed: [
            "number", "time", "list", "dataset", "game", "project", "entry", "folder", "challenge", "challengeParticipant",
        ].map { "to.atpota.tracker.\($0)" }))
        agent.heal()
    }

    /// A repo agent that hands every call on to `agent` and opens `arrived`
    /// once `count` calls have come in: a wait on the calls themselves, so
    /// a test run that keeps every thread busy makes it slower, never
    /// wrong.
    final class Arrivals: RepoAgent {
        let agent: FakeRepoAgent
        let arrived = MockGate()
        private let count: Int
        private let seen = Mutex(0)

        init(_ agent: FakeRepoAgent, count: Int) {
            self.agent = agent
            self.count = count
        }

        /// How many calls have come in.
        var calls: Int { seen.withLock { $0 } }

        private func arrive() {
            let reached = seen.withLock { held -> Bool in
                held += 1
                return held == count
            }
            if reached { arrived.open() }
        }

        func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue {
            arrive()
            return try await agent.query(nsid, params: params, atprotoProxy: atprotoProxy)
        }

        func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON {
            arrive()
            return try await agent.queryOrdered(nsid, params: params, atprotoProxy: atprotoProxy)
        }

        func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue {
            arrive()
            return try await agent.procedure(nsid, input: input)
        }

        func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue {
            arrive()
            return try await agent.uploadBlob(bytes, encoding: encoding)
        }
    }

    /// The ten reads are made at once: with the first held, the other nine
    /// still arrive. A bundle that made one read after another would send
    /// one and wait. The test waits for the ten to come in, never for a
    /// time to pass; the time limit is only the backstop for a bundle that
    /// never sends them, and it lets the wait go, so such a bundle fails
    /// the test rather than hangs the run.
    @Test(.timeLimit(.minutes(10))) func aBundlesReadsAreMadeAtOnce() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let gate = MockGate()
        agent.hold(Self.listRecords, at: gate)
        let arrivals = Arrivals(agent, count: 10)
        let service = SpaceService(agent: arrivals, client: try Self.idleClient(),
                                   cache: SpaceSupportCache(kv: MemoryKeyValueStore(), now: { Self.now }), ids: SequenceIDSource([]),
                                   clock: Self.clock)
        async let bundle = service.loadSpaceBundle(did: Self.did, space: Self.group)
        await withTaskCancellationHandler {
            await arrivals.arrived.wait()
        } onCancel: {
            arrivals.arrived.open()
        }
        #expect(arrivals.calls == 10)
        gate.open()
        #expect(await bundle.failed.isEmpty)
        #expect(agent.calls.count == 10)
        #expect(agent.calls.allSatisfy { $0.nsid == Self.listRecords })
    }

    @Test func spaceTrackersAreNotSorted() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        agent.seed(["updatedAt": "2026-01-01"], collection: "to.atpota.tracker.list", rkey: "3kl", space: Self.group)
        agent.seed(["updatedAt": "2026-10-01"], collection: "to.atpota.tracker.time", rkey: "3kt", space: Self.group)
        agent.seed(["updatedAt": "2026-05-01"], collection: "to.atpota.tracker.number", rkey: "3kn1", space: Self.group)
        agent.seed(["updatedAt": "2026-09-01"], collection: "to.atpota.tracker.number", rkey: "3kn2", space: Self.group)
        agent.fail(Self.listRecords, collection: "to.atpota.tracker.game", with: Self.error(503))
        agent.fail(Self.listRecords, collection: "to.atpota.tracker.dataset", with: Self.error(500))
        let bench = try Bench(agent: agent)
        let asked = Seen<Substrate>()
        let kept = RepoRecord(uri: "\(Self.group)/did:plc:x/to.atpota.tracker.game/3kheld", rkey: "3kheld", collection: "to.atpota.tracker.game",
                              space: Self.group, value: [:])
        let trackers = await bench.service.loadSpaceTrackers(did: Self.did, space: Self.group) { substrate, _ in
            asked.add(substrate)
            return substrate == .game ? [kept] : []
        }
        // Substrate.order, each in the host's order (newest key first), never byNewest.
        #expect(trackers.map(\.rkey) == ["3kn2", "3kn1", "3kt", "3kl", "3kheld"])
        #expect(asked.all == [.dataset, .game])
        #expect(await bench.service.loadSpaceTrackers(did: Self.did, space: Self.group).map(\.rkey) == ["3kn2", "3kn1", "3kt", "3kl"])
        agent.heal()
    }

    @Test func spaceEntriesAreGroupedAndOrdered() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let tracker = "\(Self.group)/did:plc:x/to.atpota.tracker.number/3kn"
        agent.seed(["tracker": .string(tracker), "date": "2026-10-18", "createdAt": "b"], collection: "to.atpota.tracker.entry", rkey: "3k1", space: Self.group)
        agent.seed(["tracker": .string(tracker), "date": "2026-10-17"], collection: "to.atpota.tracker.entry", rkey: "3k2", space: Self.group)
        agent.seed(["tracker": .string(tracker), "date": "2026-10-18", "createdAt": "a"], collection: "to.atpota.tracker.entry", rkey: "3k3", space: Self.group)
        agent.seed(["tracker": "", "date": "2026-10-18"], collection: "to.atpota.tracker.entry", rkey: "3k4", space: Self.group)
        agent.seed(["tracker": 5], collection: "to.atpota.tracker.entry", rkey: "3k5", space: Self.group)
        let bench = try Bench(agent: agent)
        let byTracker = try await bench.service.loadSpaceEntriesByTracker(did: Self.did, space: Self.group)
        #expect(byTracker.mapValues { $0.map(\.rkey) } == [tracker: ["3k2", "3k3", "3k1"], "5": ["3k5"]])
        #expect(byTracker[tracker]?.allSatisfy { $0.space == Self.group && $0.collection == "to.atpota.tracker.entry" } == true)
    }

    // MARK: Reads across members

    /// 03 §5.6: the folder with a name wins, then a challenge's, then none.
    @Test func aSpacesLabel() async throws {
        func label(_ records: [JSONValue]) async throws -> String? {
            let transport = MockTransport()
            let bench = try Bench(client: try await Self.signedIn(transport))
            transport.enqueue(.json(200, ["success": true, "data": ["records": .array(records), "members": ["did:plc:x"]]]))
            let name = try await bench.service.loadSpaceLabel(Self.group)
            let request = try #require(transport.requests.last)
            #expect(request.url.absoluteString == "https://bff.test/spaces/read")
            #expect(request.bodyJSON == ["space": .string(Self.group), "collections": ["to.atpota.tracker.challenge", "to.atpota.tracker.folder"]])
            return name
        }
        func row(_ collection: String, _ name: JSONValue) -> JSONValue {
            ["did": "did:plc:x", "collection": .string("to.atpota.tracker.\(collection)"), "rkey": "3k",
             "uri": .string("\(Self.group)/did:plc:x/to.atpota.tracker.\(collection)/3k"), "value": ["name": name]]
        }
        #expect(try await label([row("challenge", "League"), row("folder", ""), row("folder", "Family")]) == "Family")
        #expect(try await label([row("challenge", "League")]) == "League")
        #expect(try await label([]) == nil)
        // A truthy name that is no text still wins, and reads as none.
        #expect(try await label([row("folder", 5), row("folder", "Family")]) == nil)
    }

    @Test func aChallengesFieldAcrossMembers() async throws {
        let transport = MockTransport()
        let bench = try Bench(client: try await Self.signedIn(transport))
        let tracker = "\(Self.group)/did:plc:m/to.atpota.tracker.number/3kn"
        func row(_ did: String, _ collection: String, _ rkey: String, _ value: JSONValue) -> JSONValue {
            ["did": .string(did), "collection": .string("to.atpota.tracker.\(collection)"), "rkey": .string(rkey),
             "uri": .string("\(Self.group)/\(did)/to.atpota.tracker.\(collection)/\(rkey)"), "value": value]
        }
        let records: [JSONValue] = [
            row("did:plc:x", "challengeParticipant", "3kp", ["challenge": "c"]),
            row("did:plc:m", "entry", "3ke1", ["tracker": .string(tracker), "date": "2026-10-18"]),
            row("did:plc:m", "entry", "3ke2", ["tracker": .string(tracker), "date": "2026-10-17"]),
            row("did:plc:m", "entry", "3ke3", "text"),
            row("did:plc:m", "number", "3kn", ["name": "Run"]),
        ]
        transport.enqueue(.json(200, ["success": true, "data": ["records": .array(records), "members": ["did:plc:x", "did:plc:m"], "partial": 1]]))
        let field = try await bench.service.loadSpaceChallengeField(space: Self.group, substrate: "number")
        #expect(transport.requests.last?.bodyJSON == ["space": .string(Self.group), "collections": [
            "to.atpota.tracker.challengeParticipant", "to.atpota.tracker.entry", "to.atpota.tracker.number",
        ]])
        #expect(field.participants.map(\.rkey) == ["3kp"])
        #expect(field.trackers.map(\.rkey) == ["3kn"])
        #expect(field.entriesByTracker.mapValues { $0.map(\.rkey) } == [tracker: ["3ke2", "3ke1"]])
        #expect(field.partial && field.members == ["did:plc:x", "did:plc:m"])

        // A substrate the registry does not name reads no trackers.
        transport.enqueue(.json(200, ["success": true, "data": ["records": .array(records)]]))
        let none = try await bench.service.loadSpaceChallengeField(space: Self.group, substrate: nil)
        #expect(transport.requests.last?.bodyJSON?.objectValue?["collections"] == ["to.atpota.tracker.challengeParticipant", "to.atpota.tracker.entry"])
        #expect(none.trackers.isEmpty && !none.partial && none.members.isEmpty)
    }

    @Test func theRegistryIsLookedUpByItsKeys() {
        #expect(SpaceService.registryCollection("number") == .number)
        #expect(SpaceService.registryCollection("dashboardWidget") == .dashboardWidget)
        #expect(SpaceService.registryCollection("dashboard.widget") == nil)
        #expect(SpaceService.registryCollection("entry") == .entry)
        #expect(SpaceService.registryCollection("Number") == nil)
        #expect(SpaceService.registryCollection("") == nil)
    }

    @Test func aReadAcrossMembersNamesTheDIDs() async throws {
        let transport = MockTransport()
        let bench = try Bench(client: try await Self.signedIn(transport))
        transport.enqueue(.json(200, ["success": true, "data": ["records": [], "members": ["did:plc:x"], "partial": false, "failures": []]]))
        let read = try await bench.service.readAcrossMembers(space: Self.group, collections: ["to.atpota.tracker.entry"], dids: ["did:plc:x"])
        #expect(read == SpaceReadResult(records: [], members: ["did:plc:x"]))
        #expect(transport.requests.last?.bodyJSON == ["space": .string(Self.group), "collections": ["to.atpota.tracker.entry"], "dids": ["did:plc:x"]])
        transport.enqueue(.json(503, ["success": false, "error": "Space read failed"]))
        await #expect(throws: Self.error(503, nil, "Space read failed")) {
            try await bench.service.readAcrossMembers(space: Self.group, collections: ["to.atpota.tracker.entry"])
        }
    }

    @Test func whoseSpaceItIs() {
        #expect(SpaceService.isOwnSpace(Self.group, did: "did:plc:a"))
        #expect(!SpaceService.isOwnSpace(Self.group, did: "did:plc:x"))
        #expect(SpaceService.isOwnSpace("\(Self.group)/did:plc:x/to.atpota.tracker.entry/3k", did: "did:plc:a"))
        #expect(!SpaceService.isOwnSpace("at://did:plc:a/to.atpota.tracker.number/3k", did: "did:plc:a"))
        #expect(!SpaceService.isOwnSpace("at://did:plc:a/space", did: "did:plc:a"))
    }
}
