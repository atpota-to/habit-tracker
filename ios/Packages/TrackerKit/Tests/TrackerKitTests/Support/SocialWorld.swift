// A `StoreWorld` with other people in it (docs/ios/port/13-screens-social-you.md
// §20): an AppView that answers by table, Bluesky by method, and everyone's own
// host, any of them held, failed or changed while a test runs. A helper, not a
// suite.
//
//     let social = try await SocialWorld()
//     social.net.rows("trackerapp_block_edges", [["did": "did:plc:b", "subject_did": "did:plc:me"]])
//     await social.world.signIn()
//     let gate = social.net.hold("trackerapp_feed_entries")
//     model.start()                 // asks, and waits
//     gate.open()
//     await social.until { !model.isLoading }

import Foundation
import Observation
import Synchronization
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@MainActor final class SocialWorld {
    /// Everyone's hosts, by the last part of the address asked: a table, a
    /// method, a DID's document.
    final class Net: Sendable {
        typealias Answer = @Sendable (HTTPRequest) throws -> JSONValue

        /// Requests that wait until it opens.
        final class Gate: Sendable {
            private let state = Mutex((isOpen: false, waiting: [CheckedContinuation<Void, Never>]()))

            var waiting: Int { state.withLock { $0.waiting.count } }

            func open() {
                let waiting = state.withLock { state in
                    state.isOpen = true
                    defer { state.waiting = [] }
                    return state.waiting
                }
                for request in waiting { request.resume() }
            }

            func pass() async {
                await withCheckedContinuation { request in
                    let isOpen = state.withLock { state in
                        if !state.isOpen { state.waiting.append(request) }
                        return state.isOpen
                    }
                    if isOpen { request.resume() }
                }
            }
        }

        private struct State {
            var tables: [String: [JSONObject]] = [:]
            var answers: [String: Answer] = [:]
            var failing: Set<String> = []
            var refusals: [String: (status: Int, body: JSONValue)] = [:]
            var isOffline = false
            var gates: [String: Gate] = [:]
            var records: [String: JSONObject] = [:]
            var asked: [HTTPRequest] = []
            /// Asked, not held and not answered.
            var busy = 0
        }

        private let state = Mutex(State())

        /// What a method answers from now on.
        func answer(_ name: String, _ answer: @escaping Answer) { state.withLock { $0.answers[name] = answer } }
        /// What a table holds. A query is run over it as PostgREST would.
        func rows(_ table: String, _ rows: [JSONValue]) { state.withLock { $0.tables[table] = rows.compactMap(\.objectValue) } }

        /// A 500 from each until it is `mended`.
        func fail(_ names: String...) { state.withLock { $0.failing.formUnion(names) } }
        func mend(_ names: String...) { state.withLock { $0.failing.subtract(names) } }
        /// A refusal in its own words from `name`, until nil.
        func refuse(_ name: String, _ answer: (status: Int, body: JSONValue)?) { state.withLock { $0.refusals[name] = answer } }
        func set(offline: Bool) { state.withLock { $0.isOffline = offline } }

        /// Everything asked of `name` from now on waits for the gate.
        func hold(_ name: String) -> Gate {
            let gate = Gate()
            state.withLock { $0.gates[name] = gate }
            return gate
        }

        /// What is asked of `name` from now on goes straight through.
        func release(_ name: String) { state.withLock { $0.gates[name] = nil } }

        /// A record on its owner's own host.
        func put(_ did: String, _ collection: TrackerCollection, _ rkey: String, _ value: JSONObject?) {
            state.withLock { $0.records["\(did)/\(collection.nsid)/\(rkey)"] = value }
        }

        /// What the backend reads of a group: `rows` of its members' records.
        func space(_ rows: [JSONValue], members: [String] = [], partial: Bool = false) {
            let answer: JSONValue = ["data": ["records": .array(rows), "members": .array(members.map(JSONValue.string)), "partial": .bool(partial)]]
            self.answer("read") { _ in answer }
        }

        /// What the backend reads of each group: the rows of the one asked about.
        func spaces(_ rows: [JSONValue]) {
            self.answer("read") { request in
                let space = request.body.flatMap { try? TrackerJSON.decode($0) }?.objectValue?["space"]?.stringValue ?? "?"
                let own = rows.filter { $0.objectValue?["uri"]?.stringValue?.hasPrefix(space + "/") ?? false }
                return ["data": ["records": .array(own), "members": [], "partial": false]]
            }
        }

        /// A member's record in a space.
        static func row(_ space: String, _ did: String, _ collection: TrackerCollection, _ rkey: String, _ value: JSONObject) -> JSONValue {
            ["did": .string(did), "collection": .string(collection.nsid), "rkey": .string(rkey), "value": .object(value),
             "uri": .string("\(space)/\(did)/\(collection.nsid)/\(rkey)")]
        }

        /// Who is in a space, as its maker publishes it to those who are.
        static func member(_ space: String, of maker: String, _ did: String, write: Bool = true) -> JSONValue {
            let nsid = SpacePublished.member
            return ["did": .string(maker), "collection": .string(nsid), "rkey": .string(did), "uri": .string("\(space)/\(maker)/\(nsid)/\(did)"),
                    "value": ["$type": .string(nsid), "read": true, "write": .bool(write)]]
        }

        /// The addresses asked of `name`, in order.
        func asked(_ name: String) -> [String] {
            state.withLock { $0.asked.filter { Self.name($0) == name }.map { $0.url.absoluteString.removingPercentEncoding ?? "" } }
        }

        /// Whose session each came with: "abc" is yours, "def" did:plc:two's.
        func sessions(_ name: String) -> [String?] { state.withLock { $0.asked.filter { Self.name($0) == name }.map(\.bearer) } }

        var isBusy: Bool { state.withLock { $0.busy > 0 } }
        var count: Int { state.withLock { $0.asked.count } }

        private static func name(_ request: HTTPRequest) -> String { request.url.lastPathComponent }

        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            let name = Self.name(request)
            let gate = state.withLock { s in
                s.asked.append(request)
                return s.gates[name]
            }
            await gate?.pass()
            state.withLock { $0.busy += 1 }
            defer { state.withLock { $0.busy -= 1 } }
            let now = state.withLock { (offline: $0.isOffline, fails: $0.failing.contains(name), refusal: $0.refusals[name], answer: $0.answers[name]) }
            if now.offline { throw URLError(.notConnectedToInternet) }
            if now.fails { return try MockTransport.Answer.json(["message": "down"], status: 500).get() }
            if let no = now.refusal { return try MockTransport.Answer.json(no.body, status: no.status).get() }
            if let answer = now.answer { return try MockTransport.Answer.json(answer(request)).get() }
            // Nothing is taken down until a test says so.
            if name == ModerationService.probe { return try MockTransport.Answer.json(["dids": [], "uris": []]).get() }
            return try (name.hasPrefix("trackerapp_") ? table(request, name) : host(request, name)).get()
        }

        /// The views of sql/038 (web D-66). This index is from before it
        /// until a test gives one of them rows, so the read beside it answers.
        private static let laterViews: Set<String> = [
            FeedService.profileEntries, FeedService.profileTrackers, LevelingService.leaderboard, ChallengeService.openChallenges,
            ChallengeService.standings,
        ]

        private func table(_ request: HTTPRequest, _ name: String) throws -> MockTransport.Answer {
            let params = (URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") }
            let held = state.withLock { $0.tables[name] }
            if held == nil, Self.laterViews.contains(name) {
                return .json(["code": "PGRST205", "details": .null, "hint": .null,
                              "message": .string("Could not find the table 'trackerapp.\(name)' in the schema cache")], status: 404)
            }
            let read = try PreviewPostgREST.run(held ?? [], params)
            let range = read.rows.isEmpty ? "*" : "\(read.offset)-\(read.offset + read.rows.count - 1)"
            return .json(.array(read.rows.map(JSONValue.object)), headers: ["content-range": "\(range)/\(read.total)"])
        }

        private func host(_ request: HTTPRequest, _ name: String) -> MockTransport.Answer {
            if name.hasPrefix("did:") {
                return .json(["id": .string(name), "service": [["id": "#atproto_pds", "type": "AtprotoPersonalDataServer",
                                                               "serviceEndpoint": "https://pds.example"]]])
            }
            let query = Self.query(request)
            let repo = "\(query["repo"] ?? "")/\(query["collection"] ?? "")/"
            switch name {
            case "com.atproto.repo.getRecord":
                let key = repo + (query["rkey"] ?? "")
                guard let value = state.withLock({ $0.records[key] }) else { return .json(["error": "RecordNotFound"], status: 400) }
                return .json(["uri": .string("at://\(key)"), "cid": "bafy", "value": .object(value)])
            case "com.atproto.repo.listRecords":
                let rows = state.withLock { $0.records.filter { $0.key.hasPrefix(repo) }.sorted { $0.key > $1.key } }
                return .json(["records": .array(rows.map { ["uri": .string("at://\($0.key)"), "cid": "bafy", "value": .object($0.value)] })])
            case "com.atproto.identity.resolveHandle": return .json(["message": "no such handle"], status: 400)
            default: return .json(["profiles": [], "follows": [], "actors": []])
            }
        }

        static func query(_ request: HTTPRequest) -> [String: String] {
            let items = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
        }
    }

    let world: StoreWorld
    let net = Net()
    /// Your own host, for what the models write through a service.
    let repo = FakeRepoAgent(did: StoreVectors.me)
    let services: SocialServices
    let cx: SocialContext
    /// What the session says of you.
    var me: ProfileSessionLite? {
        get { mine.value }
        set { mine.value = newValue }
    }

    @MainActor private final class Me { var value: ProfileSessionLite? = ProfileSessionLite(handle: "me.test", displayName: "Sam Reed") }
    private let mine = Me()

    /// - Parameters:
    ///   - dark: no AppView is set.
    ///   - groups: a store of groups with a host behind it (`GroupStoreRig.store`);
    ///     without one it says what a test tells it.
    init(dark: Bool = false, groups: AtGroupStore? = nil, now: String = "2026-10-18T19:20:00.000Z", timeZone: String = "Europe/London",
         health: (@MainActor (ManualStoreTimers) -> StoreHealth)? = nil) async throws {
        let hosts = Hosts(), world = StoreWorld(now: now, timeZone: timeZone, spaces: { _ in hosts.spaces }, health: health), net = net, repo = repo
        self.world = world
        let transport = MockTransport { try await net.send($0) }
        let db = dark ? nil : try AppViewClientTests.client(transport)
        let settings = HostSettings(kv: world.device.kv), identity = IdentityResolver(hosts: settings, transport: transport)
        let appView = PublicAppView(hosts: settings, transport: transport)
        let bsky = BskyService(appView: appView), levels = LevelingService(db: db), cache = UserLevelCache()
        let session = JSONValue.object((BFFRig.session(StoreVectors.me).objectValue ?? [:]).merging(["capabilities": ["spaces": true]]) { $1 })
        let rig = BFFRig(tokens: [StoreVectors.me: "abc", "did:plc:two": "def"], active: StoreVectors.me) { request in
            // The session is up before anything is asked, so it isn't counted.
            request.url.lastPathComponent == "session" ? try MockTransport.Answer.json(session).get() : try await net.send(request)
        }
        services = SocialServices(
            feed: FeedService(db: db, bsky: bsky, levels: levels, levelCache: cache), levels: levels, levelCache: cache,
            challenges: ChallengeService(db: db), discovery: DiscoveryService(db: db), friends: FriendsService(appView: appView, db: db),
            bsky: bsky, referrals: ReferralService(db: db, kv: world.device.kv, webAppURL: URL(string: "https://app.example")),
            supporters: SupporterService(config: BFFRig.config(), transport: transport, db: db),
            moderation: ModerationService(config: BFFRig.config(), transport: transport, db: db, client: rig.client),
            spaces: SpaceService(agent: repo, client: rig.client, cache: SpaceSupportCache(kv: world.device.kv, now: { world.clock.now() }),
                                 ids: world.ids, clock: world.clock),
            identity: identity, images: ImageService(agent: repo, identity: identity, clock: world.clock),
            groupPictures: AtGroupPictures(client: rig.client, clock: world.clock), agent: { _ in repo })
        cx = SocialContext(store: world.store, spaces: world.spaces, groups: groups ?? AtGroupStore(), sync: world.sync, toasts: world.toasts,
                           appView: AppViewTrust(configured: !dark),
                           caches: SocialCaches(services: services, kv: world.device.kv, clock: world.clock, timers: world.timers),
                           services: services, clock: world.clock, me: { [mine] in mine.value }, timers: world.timers)
        hosts.spaces = services.spaces
        _ = await rig.client.initialize()
    }

    /// What the store of spaces asks, made after it.
    @MainActor private final class Hosts { var spaces: SpaceService! }

    /// Your host answers about its spaces: whether they work, and which there are.
    func startSpaces() async {
        await world.spaces.initialize(did: StoreVectors.me)
        await settle()
    }

    var store: TrackerStore { world.store }
    var appView: AppViewTrust { cx.appView }

    /// Lets every request that isn't held be answered, and what it leads to happen.
    func settle() async {
        var quiet = 0, seen = -1
        for _ in 0 ..< 4000 where quiet < 4 {
            await world.settle()
            if net.isBusy || net.count != seen { quiet = 0 } else { quiet += 1 }
            seen = net.count
            try? await Task.sleep(for: .microseconds(300))
        }
    }

    /// Waits for `condition`, which a read brings.
    func until(_ condition: () -> Bool, _ here: SourceLocation = #_sourceLocation) async {
        for _ in 0 ..< 4000 {
            if condition() { return }
            await world.settle()
            try? await Task.sleep(for: .microseconds(300))
        }
        Issue.record("it never came", sourceLocation: here)
    }

    /// The network goes, or comes back.
    func set(online: Bool) async {
        net.set(offline: !online)
        world.network.isOnline = online
        world.sync.set(online: online)
        await settle()
    }

    /// What the account-change hub does (00 C-129): the social half forgets,
    /// then the stores change hands.
    func change(to did: String?) async {
        cx.accountLeft()
        store.reset()
        await settle()
        if let did { await world.signIn(did) }
        await settle()
    }
}

/// What a screen hands a model through a closure, changed while it runs.
@MainActor @Observable final class Shown<Value> {
    var value: Value

    init(_ value: Value) { self.value = value }
}
