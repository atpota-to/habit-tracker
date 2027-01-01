// Several accounts on one device, end to end (docs/ios/port/02-store.md §2.30,
// §3.10, vectors §5.37; 03-services.md §3.4): the session, the client, the
// stores and the coordinator between them as the app builds them, over a
// backend in memory where every account has a host of its own and a call
// reaches it only with that account's token. A helper, not a suite.
//
//     let world = AccountsWorld()
//     await world.signIn("did:plc:a")
//     await world.auth.switchAccount("did:plc:b")

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

@MainActor final class AccountsWorld {
    /// The BFF and the hosts behind it.
    final class Backend: Sendable {
        private struct State {
            /// Whose session each token is.
            var tokens: [String: String] = [:]
            var issued = 0
            var hosts: [String: FakeRepoAgent] = [:]
            /// Accounts signed in with the `space:` grants.
            var spaces: Set<String> = []
            var down = false
            /// The status every write gets.
            var refusing: Int?
            var writes: [String] = []
            var hold: FakeStoreServices.Gate?
            /// Sessions of an account whose data was deleted, by token.
            var emptied: Set<String> = []
            /// What `POST /account/delete` answers instead of doing it.
            var refusingDeletion: (status: Int, body: JSONObject)?
            var holdDeletion: FakeStoreServices.Gate?
            var deletes = true
            /// `/oauth/session` was asked so many times.
            var checks = 0
            /// What was asked with each account's sessions, and which of it waits.
            var asked: [String: Int] = [:]
            var holdRequest: (did: String, number: Int, gate: FakeStoreServices.Gate)?
            var holdPage: (did: String, collection: String, gate: FakeStoreServices.Gate)?
            /// Reads of one account's records with another's session.
            var crossed: [String] = []
            /// Each account's host answers its public records to anyone, and
            /// the session says where it is.
            var isOpen = false
            /// What was asked of a host with no session, `method collection`.
            var straight: [String] = []
            var odd: (@Sendable (_ method: String, _ collection: String) throws -> HTTPResponse?)?
            /// The newest version of the terms everyone here has accepted; nil:
            /// a server from before them.
            var terms: Int?
        }

        /// Where the accounts' hosts are.
        static let origin = "https://host.test"

        private let state = Mutex(State())
        /// The groups of everyone here; nil: this server has none.
        let groups: GroupBackend?

        init(groups: GroupBackend? = nil) { self.groups = groups }

        func host(_ did: String) -> FakeRepoAgent {
            state.withLock { state in
                if let host = state.hosts[did] { return host }
                let host = FakeRepoAgent(did: did)
                state.hosts[did] = host
                return host
            }
        }

        /// A session of `did`'s, signed in at its host.
        func issue(_ did: String) -> String {
            state.withLock {
                $0.issued += 1
                let token = "tok-\($0.issued)-\(did.split(separator: ":").last ?? "")"
                $0.tokens[token] = did
                return token
            }
        }

        /// The backend forgets every session of `did`'s.
        func end(_ did: String) { state.withLock { $0.tokens = $0.tokens.filter { $0.value != did } } }
        /// The account's data is deleted, by `POST /account/delete` or from
        /// another device: every session of it says so from now on.
        func empty(_ did: String) { state.withLock { state in state.emptied.formUnion(state.tokens.filter { $0.value == did }.keys) } }
        func isEmptied(_ did: String) -> Bool { state.withLock { state in state.emptied.contains { state.tokens[$0] == did } } }
        /// A backend from before deletions.
        func setDeletes(_ deletes: Bool) { state.withLock { $0.deletes = deletes } }
        func refuseDeletion(_ status: Int?, _ body: JSONObject = [:]) { state.withLock { $0.refusingDeletion = status.map { ($0, body) } } }
        var checks: Int { state.withLock { $0.checks } }
        /// The next `POST /account/delete` waits, its work done, until the gate opens.
        func holdDeletion() -> FakeStoreServices.Gate {
            let gate = FakeStoreServices.Gate()
            state.withLock { $0.holdDeletion = gate }
            return gate
        }
        func setTerms(_ accepted: Int?) { state.withLock { $0.terms = accepted } }
        func allowSpaces(_ did: String) { state.withLock { _ = $0.spaces.insert(did) } }
        func openHosts(_ isOpen: Bool = true) { state.withLock { $0.isOpen = isOpen } }
        /// What a host answers instead of what was asked; nil lets it answer.
        func answerOddly(_ odd: (@Sendable (_ method: String, _ collection: String) throws -> HTTPResponse?)?) { state.withLock { $0.odd = odd } }
        /// What was asked of a host itself since the last time.
        func takeStraight() -> [String] {
            state.withLock { state in
                defer { state.straight = [] }
                return state.straight
            }
        }

        func setDown(_ down: Bool) { state.withLock { $0.down = down } }
        func refuseWrites(_ status: Int?) { state.withLock { $0.refusing = status } }

        /// The next write waits at the host until the gate opens.
        func holdWrite() -> FakeStoreServices.Gate {
            let gate = FakeStoreServices.Gate()
            state.withLock { $0.hold = gate }
            return gate
        }

        /// How many requests came with a session of `did`'s.
        func asked(as did: String) -> Int { state.withLock { $0.asked[did] ?? 0 } }

        /// The `n`th request from now with a session of `did`'s waits, before
        /// anything is done for it, until the gate opens.
        func holdRequest(_ n: Int, as did: String) -> FakeStoreServices.Gate {
            let gate = FakeStoreServices.Gate()
            state.withLock { $0.holdRequest = (did, ($0.asked[did] ?? 0) + n, gate) }
            return gate
        }

        /// The next page of `did`'s records of `collection` waits at its host
        /// until the gate opens.
        func holdPage(of collection: String, as did: String) -> FakeStoreServices.Gate {
            let gate = FakeStoreServices.Gate()
            state.withLock { $0.holdPage = (did, collection, gate) }
            return gate
        }

        /// Every read of one account's records that came with another's
        /// session, `token method repo`.
        var crossed: [String] { state.withLock { $0.crossed } }

        /// Each write asked for since the last time, `token put collection/rkey`.
        func takeWrites() -> [String] {
            state.withLock { state in
                defer { state.writes = [] }
                return state.writes
            }
        }

        func answer(_ request: HTTPRequest) async throws -> HTTPResponse {
            guard !state.withLock({ $0.down }) else { return try MockTransport.Answer.status(503).get() }
            // A sign-in begins with nobody's session.
            guard request.path != "/oauth/login" else {
                return try MockTransport.Answer.json(["authUrl": "https://pds.test/authorize"]).get()
            }
            if request.url.absoluteString.hasPrefix(Self.origin) { return try await straight(request) }
            let token = request.bearer ?? ""
            guard let did = state.withLock({ $0.tokens[token] }) else {
                return try MockTransport.Answer.json(["authenticated": false, "code": "FRONTEND_SESSION_INVALID"], status: 401).get()
            }
            let gate = state.withLock { state in
                state.asked[did, default: 0] += 1
                return state.holdRequest.flatMap { $0.did == did && $0.number == state.asked[did] ? $0.gate : nil }
            }
            try await gate?.wait()
            // One that ended while its check was held.
            if gate != nil, request.path == "/oauth/session", state.withLock({ $0.tokens[token] }) == nil {
                return try MockTransport.Answer.json(["authenticated": false, "code": "FRONTEND_SESSION_INVALID"], status: 401).get()
            }
            // Only the session check says why an emptied account's session is over.
            if request.path == "/oauth/session" { state.withLock { $0.checks += 1 } }
            guard !state.withLock({ $0.emptied.contains(token) }) || request.path == "/account/delete" else {
                let code: JSONValue = request.path == "/oauth/session" ? "DATA_DELETED" : "FRONTEND_SESSION_INVALID"
                return try MockTransport.Answer.json(["success": false, "authenticated": false, "code": code], status: 401).get()
            }
            if let answer = try await groups?.answer(request, as: did) { return answer }
            switch request.path {
            case "/oauth/session":
                var session = BFFRig.session(did, handle: Self.handle(did)).objectValue ?? [:]
                let can = state.withLock { ($0.spaces.contains(did), $0.deletes, $0.terms) }
                session["capabilities"] = .object((groups?.read(\.capabilities) ?? [:]).merging([
                    "spaces": .bool(can.0), "accountDeletion": .bool(can.1), "terms": .bool(can.2 != nil),
                ]) { $1 })
                if let accepted = can.2 { session["terms"] = ["accepted": .int(accepted)] }
                session["issuer"] = "https://pds.test"
                if state.withLock({ $0.isOpen }) { session["pds"] = .string(Self.origin) }
                return try MockTransport.Answer.json(.object(session)).get()
            case "/account/delete":
                return try await delete(did, request.bodyJSON?.objectValue ?? [:])
            case "/oauth/logout":
                state.withLock { $0.tokens[token] = nil }
                return try MockTransport.Answer.json(["success": true]).get()
            case "/oauth/proxy":
                return try await proxy(request, token: token, did: did)
            default:
                return try MockTransport.Answer.status(404).get()
            }
        }

        /// `POST /account/delete` (docs/design/account-deletion.md §9.1).
        private func delete(_ did: String, _ body: JSONObject) async throws -> HTTPResponse {
            func refuse(_ status: Int, _ code: String, _ more: JSONObject = [:]) throws -> HTTPResponse {
                try MockTransport.Answer.json(.object(more.merging(["success": false, "code": .string(code)]) { $1 }), status: status).get()
            }
            if let refusal = state.withLock({ $0.refusingDeletion }) {
                return try MockTransport.Answer.json(.object(refusal.body), status: refusal.status).get()
            }
            guard body["did"]?.stringValue == did else { return try refuse(409, "WRONG_ACCOUNT") }
            let left = AccountDeletion.ours(host(did).held)
            guard left.isEmpty || body["recordsKept"] == .bool(true) else {
                return try refuse(409, "RECORDS_LEFT", ["collections": .array(left.map(JSONValue.string))])
            }
            let isAgain = isEmptied(did)
            empty(did)
            let gate = state.withLock { state in
                defer { state.holdDeletion = nil }
                return state.holdDeletion
            }
            try await gate?.wait()
            return try MockTransport.Answer.json(["success": true, "again": .bool(isAgain), "recordsLeft": [],
                                                  "support": isAgain ? .null : ["stripe": .null, "billing": []]]).get()
        }

        /// A public read, asked with no session.
        private func straight(_ request: HTTPRequest) async throws -> HTTPResponse {
            let method = request.url.lastPathComponent
            let items = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let named = Dictionary(items.map { ($0.name, $0.value ?? "") }) { $1 }, collection = named["collection"] ?? ""
            #expect(request.headers["Authorization"] == nil)
            let (odd, gate) = state.withLock { state in
                state.straight.append("\(method.split(separator: ".").last ?? "") \(collection.split(separator: ".").last ?? "")")
                let isHeld = state.holdPage.map { $0.did == named["repo"] && $0.collection == collection } ?? false
                defer { if isHeld { state.holdPage = nil } }
                return (state.odd, isHeld ? state.holdPage?.gate : nil)
            }
            try await gate?.wait()
            if let answer = try odd?(method, collection) { return answer }
            do {
                return try MockTransport.Answer.json(try await host(named["repo"] ?? "").query(method, params: items.map { item in
                    (item.name, item.name == "limit" ? item.value.flatMap(Int.init).map(QueryValue.int) : item.value.map(QueryValue.string))
                }, atprotoProxy: nil)).get()
            } catch let error as XRPCError {
                return try MockTransport.Answer.json(["error": .string(error.code ?? ""), "message": .string(error.message)], status: error.status ?? 500).get()
            }
        }

        private func proxy(_ request: HTTPRequest, token: String, did: String) async throws -> HTTPResponse {
            let nsid = request.headers["X-XRPC-Method"] ?? "", host = host(did)
            do {
                guard request.method == .POST else {
                    let items = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                    let named = Dictionary(items.map { ($0.name, $0.value ?? "") }) { $1 }
                    let gate = state.withLock { state in
                        if let repo = named["repo"], repo != did { state.crossed.append("\(token) \(nsid) \(repo)") }
                        guard let hold = state.holdPage, hold.did == did, hold.collection == named["collection"] else { return nil as FakeStoreServices.Gate? }
                        state.holdPage = nil
                        return hold.gate
                    }
                    try await gate?.wait()
                    return try Self.success(try await host.query(nsid, params: items.map { item in
                        (item.name, item.value.map { value in Int(value).map(QueryValue.int) ?? .string(value) })
                    }, atprotoProxy: nil))
                }
                let input = request.bodyJSON?.objectValue ?? [:]
                let gate = state.withLock { state in
                    let kind = nsid.hasSuffix("deleteRecord") ? "delete" : "put"
                    let row = [input["collection"], input["rkey"]].map { $0?.stringValue ?? "" }.joined(separator: "/")
                    let batch = input["writes"]?.arrayValue.map { "batch \($0.count)" }
                    state.writes.append("\(token) \(batch ?? "\(kind) \(row.replacingOccurrences(of: "\(StoreVectors.ns).", with: ""))")")
                    defer { state.hold = nil }
                    return state.hold
                }
                try await gate?.wait()
                if let status = state.withLock({ $0.refusing }) { throw XRPCError(status: status, code: nil, message: "refused") }
                return try Self.success(try await host.procedure(nsid, input: input))
            } catch let error as XRPCError {
                var body: JSONObject = ["success": false, "error": .string(error.message)]
                body["code"] = error.code.map(JSONValue.string)
                return try MockTransport.Answer.json(.object(body), status: error.status ?? 500).get()
            }
        }

        private static func success(_ data: JSONValue) throws -> HTTPResponse {
            try MockTransport.Answer.json(["success": true, "data": data]).get()
        }

        static func handle(_ did: String) -> String { "\(did.split(separator: ":").last ?? "").test" }
    }

    /// What outlives the app, and the network it is on.
    @MainActor final class Device {
        /// The network, as the client asks from off the main actor.
        final class Reach: Sendable {
            private let online = Mutex(true)
            var isOnline: Bool { online.withLock { $0 } }
            func set(_ online: Bool) { self.online.withLock { $0 = online } }
        }

        let store = StoreWorld.Device()
        let tokens = InMemorySessionTokenStore()
        let clock: StoreWorld.Clock
        let reach = Reach()

        init(now: String) { clock = StoreWorld.Clock(now, timeZone: "Europe/London", locale: "en_GB") }
    }

    let backend: Backend
    let device: Device
    let web = FakeWebAuthenticator()
    let network = StoreWorld.Network()
    let timers = ManualStoreTimers()
    let net: MockTransport
    let client: BFFClient
    let outbox: Outbox
    let snapshots: SnapshotCache
    let sync: SyncStatus
    let toasts: ToastCenter
    let spaces: SpaceStore
    let groups: AtGroupStore
    let notifications: NotificationStore
    let store: TrackerStore
    let libraries: LibraryStore
    let signOut: StoreSignOut
    let auth: AuthSession
    let deletion: AccountDeletionModel
    private(set) var heard: [String] = []

    /// - Parameters:
    ///   - device: an earlier world's, to open the app on it again.
    ///   - launch: which launch this is, so its ids don't repeat another's.
    ///   - cut: when the app is closed, as its values see it.
    init(on device: Device? = nil, _ backend: Backend = Backend(), launch: Int = 0, cut: CutStore.Cut? = nil) {
        let device = device ?? Device(now: "2026-10-18T19:20:00.000Z")
        let kv: any KeyValueStore = if let cut { CutStore(kv: device.store.kv, cut: cut) } else { device.store.kv }
        let clock = device.clock, reach = device.reach, network = network
        network.isOnline = reach.isOnline
        self.device = device
        self.backend = backend
        net = MockTransport {
            guard reach.isOnline else { throw URLError(.notConnectedToInternet) }
            return try await backend.answer($0)
        }
        client = BFFClient(config: BFFRig.config(), transport: net, tokens: device.tokens, kv: kv,
                           isKnownOffline: { !reach.isOnline }, clock: clock)
        guard let opened = try? device.store.log.open() else { preconditionFailure("the outbox didn't open") }
        outbox = opened
        snapshots = SnapshotCache(files: device.store.files, timers: timers)
        sync = SyncStatus(timers: timers)
        toasts = ToastCenter(timers: timers)
        let client = client, ids = SequenceIDSource(startMicros: 1_792_351_200_000_000 + launch * 1_000_000, opPrefix: "op-\(launch)-")
        let anyones = SpaceService(agent: client.agent, client: client, cache: SpaceSupportCache(kv: kv) { clock.now() }, ids: ids, clock: clock)
        spaces = SpaceStore(kv: kv, toasts: toasts, ids: ids) { anyones.of($0) }
        let checkins = CheckinDeviceStore(kv: kv, clock: clock, timers: timers), compose = ComposeRequests()
        store = TrackerStore(services: LiveStoreServices(
                                 client: client, spaces: anyones,
                                 identity: IdentityResolver(hosts: HostSettings(kv: kv), transport: net), db: nil, transport: net, ids: ids, clock: clock),
                             outbox: outbox, snapshots: snapshots, kv: kv, sync: sync, toasts: toasts, spaces: spaces, device: checkins,
                             shares: ShareLedger(kv: kv), compose: compose, links: AppLinks(origin: StoreWorld.webApp), clock: clock, ids: ids,
                             connectivity: network, timers: timers, haptic: { _ in })
        libraries = LibraryStore(environment: .live(store: store, client: client))
        let groups = AtGroupStore(kv: kv, toasts: toasts, clock: clock, spaces: spaces, mayWrite: { [weak store] in store?.mayWrite($0) ?? false }) {
            AtGroupService(did: $0, client: client, spaces: anyones, db: nil, ids: ids, clock: clock)
        }
        let notifications = NotificationStore(kv: kv, connectivity: network, clock: clock) { _ in (true, []) }
        groups.onChange { [weak groups, weak notifications] in notifications?.setGroupRows(groups?.noticeRows ?? []) }
        self.groups = groups
        self.notifications = notifications
        signOut = StoreSignOut(store: store, spaces: spaces, groups: groups, device: checkins,
                               notifications: notifications, toasts: toasts,
                               compose: compose, celebrations: CelebrationCenter(), onboarding: OnboardingState(), libraries: libraries)
        auth = AuthSession(client: client, web: web, kv: kv, coordinator: signOut, clock: clock)
        let auth = auth, hosts = HostSettings(kv: kv), net = net
        deletion = AccountDeletionModel(auth: auth) { [store, spaces] did in
            .live(did: did, client: client, people: IdentityService(hosts: hosts, transport: net),
                  spaces: anyones.of(did),
                  flags: auth.marks.flags, isOnline: { reach.isOnline }, knownSpaces: { await store.spacesKnown(of: did, spaces) },
                  held: { await $0() }, now: { clock.now() }, sleep: { _ in try await Task.sleep(for: .milliseconds(1)) })
        }
        sync.set(online: reach.isOnline)
        signOut.leaving = { [weak self] did, why in self?.heard.append("leaving \(did) \(why)") }
        signOut.arrived = { [weak self] did in self?.heard.append("arrived \(did)") }
    }

    // MARK: What the app does around them

    /// The launch.
    func start() async {
        await auth.start()
        await follow()
    }

    /// The account that waits to be signed in again.
    private var waiting: String?

    /// The app's own `bind`: the stores follow a session that began, ended or
    /// was signed in again.
    func follow() async {
        await settle()
        let waited = waiting
        waiting = auth.isAuthenticated && auth.needsSignIn ? auth.session?.did : nil
        if let did = auth.isAuthenticated ? auth.session?.did : nil {
            if store.did == nil {
                store.initialize(did: did, handle: auth.session?.handle)
                spaces.start(did: did)
                groups.start(did: did)
            } else if waited == did, waiting == nil {
                signOut.spacesNeedRefresh()
                await store.refresh()
            }
        } else if store.did != nil {
            await signOut.sessionEnded()
        }
        await settle()
    }

    /// Signs in at the account's host and comes back.
    func signIn(_ did: String) async {
        web.then(.address("app.ethogram://oauth/callback?session=\(backend.issue(did))&did=\(did)"))
        await auth.login(Backend.handle(did))
        await follow()
    }

    /// The network goes or comes back.
    func setOnline(_ online: Bool) async {
        device.reach.set(online)
        network.isOnline = online
        sync.set(online: online)
        store.connectivityChanged(online: online)
        if online {
            auth.connectivityRestored()
            Task { await groups.recheck() }
        }
        await settle()
    }

    /// Lets the client, the hosts and the stores finish.
    func settle() async {
        for _ in 0 ..< 8 {
            for _ in 0 ..< 60 { await Task.yield() }
            try? await Task.sleep(for: .milliseconds(1))
        }
    }

    /// Until `done`, or a failure when it never is.
    func settle(_ sourceLocation: SourceLocation = #_sourceLocation, until done: () -> Bool) async {
        for _ in 0 ..< 300 where !done() { await settle() }
        #expect(done(), "it never settled", sourceLocation: sourceLocation)
    }

    /// `createTracker`'s write.
    func create(_ collection: TrackerCollection, _ rkey: String, _ value: JSONObject = [:]) {
        let value = value.merging(["$type": .string(collection.nsid), "name": .string(rkey), "createdAt": .string(ISOTime.string(device.clock.now()))]) { old, _ in old }
        let row = store.record(collection, rkey, value)
        store.trackers = [row] + store.trackers.filter { $0.uri != row.uri }
        store.persist()
        store.enqueuePut(collection, rkey, value)
    }

    func queued(_ did: String) -> [String] {
        outbox.ops(for: did).map { "\($0.type.rawValue) \($0.collection.dropFirst(StoreVectors.ns.count + 1))/\($0.rkey)" }
    }
}

/// This device's values as an app writes them that is closed after so many
/// changes: what it would have written then never reaches them. Or as a device
/// that won't let go of one of them.
struct CutStore: KeyValueStore {
    final class Cut: Sendable {
        private let left: Mutex<Int?> = Mutex(nil)
        /// Closes the app after `changes` more; nil keeps it open.
        func after(_ changes: Int?) { left.withLock { $0 = changes } }
        /// Whether it was closed.
        var isClosed: Bool { left.withLock { $0 == -1 } }
        private let stuck: Mutex<String?> = Mutex(nil)
        /// The value under `key` stays whatever is written there; nil lets go of it.
        func stick(_ key: String?) { stuck.withLock { $0 = key } }
        fileprivate func mayWrite(_ key: String) -> Bool {
            guard stuck.withLock({ $0 }) != key else { return false }
            return left.withLock {
                guard let more = $0 else { return true }
                $0 = max(more - 1, -1)
                return more > 0
            }
        }
    }

    let kv: MemoryKeyValueStore
    let cut: Cut

    func string(forKey key: String) -> String? { kv.string(forKey: key) }
    func data(forKey key: String) -> Data? { kv.data(forKey: key) }
    func setString(_ value: String?, forKey key: String) { if cut.mayWrite(key) { kv.setString(value, forKey: key) } }
    func setData(_ value: Data?, forKey key: String) { if cut.mayWrite(key) { kv.setData(value, forKey: key) } }
    func removeAll(withPrefix prefix: String) { for key in kv.keys(withPrefix: prefix) where cut.mayWrite(key) { kv.setString(nil, forKey: key) } }
    func keys(withPrefix prefix: String) -> [String] { kv.keys(withPrefix: prefix) }
}
