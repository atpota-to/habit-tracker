// NOT TO BE LANDED: the app over the real backend at 127.0.0.1.
import Foundation
import Synchronization
import Testing
@testable import TrackerKit

/// The test's own line to the server.
struct JointServer: Sendable {
    static let scratch = "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/delete-check-whole"
    static let origin: String? = (try? String(contentsOfFile: scratch + "/joint.port", encoding: .utf8))?.split(separator: "\n").first.map(String.init)
    let origin = JointServer.origin!
    @discardableResult func ask(_ what: String, _ body: JSONObject = [:]) async -> JSONObject {
        var r = URLRequest(url: URL(string: "\(origin)/_/\(what)")!)
        r.httpMethod = "POST"
        r.httpBody = try! JSONEncoder().encode(JSONValue.object(body))
        r.timeoutInterval = 120
        guard let (data, answer) = try? await URLSession.shared.data(for: r), (answer as? HTTPURLResponse)?.statusCode == 200,
              let o = try? TrackerJSON.decode(data).objectValue else { Issue.record("the server said nothing to \(what)"); return [:] }
        return o
    }
    func advance(_ d: Duration, _ clock: StoreWorld.Clock) async {
        let ms = Int(d.components.seconds) * 1000
        clock.advance(ms: ms)
        await ask("advance", ["ms": .int(ms)])
    }
}

/// One launch of the app: closed at its `n`th request, before it goes or with its answer on the way.
final class Life: Sendable {
    private let state: Mutex<(n: Int, at: Int?, after: Bool, dead: Bool)> = Mutex((0, nil, false, false))
    let cut: CutStore.Cut?
    init(cut: CutStore.Cut?) { self.cut = cut }
    var isOver: Bool { state.withLock { $0.dead } }
    var asked: Int { state.withLock { $0.n } }
    func end(at n: Int, after: Bool) { state.withLock { $0.at = $0.n + n; $0.after = after } }
    func end() { state.withLock { $0.dead = true }; cut?.after(0) }
    static func never() async { await withUnsafeContinuation { (_: UnsafeContinuation<Void, Never>) in } }
    func around(_ send: () async throws -> HTTPResponse) async throws -> HTTPResponse {
        let (isOver, ends, after) = state.withLock { state in
            state.n += 1
            return (state.dead, state.at.map { state.n >= $0 } ?? false, state.after)
        }
        if isOver { await Self.never() }
        if ends, !after { end(); await Self.never() }
        let answer = try await send()
        if ends { end() }
        if self.isOver { await Self.never() }
        return answer
    }
}

/// The app's own transport, to the real handlers.
struct JointTransport: HTTPTransport {
    static let live = URLSessionTransport()
    let isOnline: @Sendable () -> Bool
    let life: Life
    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        guard isOnline() else { throw URLError(.notConnectedToInternet) }
        guard request.url.host() == "127.0.0.1" else { throw URLError(.cannotFindHost) }
        return try await life.around { try await Self.live.send(request) }
    }
}

/// The sheet: the person presses Allow at their host.
@MainActor final class JointSheet: WebAuthenticator {
    let server: JointServer
    var did = ""
    init(server: JointServer) { self.server = server }
    func authenticate(url: URL, callback: NativeCallback) async throws -> URL {
        let back = await server.ask("allow", ["url": .string(url.absoluteString), "did": .string(did)])
        return URL(string: back["address"]?.stringValue ?? "about:blank")!
    }
}

@MainActor final class JointWorld {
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

    let server: JointServer
    let life: Life
    let device: Device
    let web: JointSheet
    let network = StoreWorld.Network()
    let timers = ManualStoreTimers()
    let net: JointTransport
    let client: BFFClient
    let outbox: Outbox
    let snapshots: SnapshotCache
    let sync: SyncStatus
    let toasts: ToastCenter
    let spaces: SpaceStore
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
    init(on device: Device? = nil, _ server: JointServer, launch: Int = 0, cut: CutStore.Cut? = nil) {
        let device = device ?? Device(now: "2026-10-18T19:20:00.000Z")
        let kv: any KeyValueStore = if let cut { CutStore(kv: device.store.kv, cut: cut) } else { device.store.kv }
        let clock = device.clock, reach = device.reach, network = network
        network.isOnline = reach.isOnline
        self.device = device
        self.server = server
        let life = Life(cut: cut)
        self.life = life
        web = JointSheet(server: server)
        net = JointTransport(isOnline: { reach.isOnline }, life: life)
        client = BFFClient(config: BFFRig.config(backend: server.origin), transport: net, tokens: device.tokens, kv: kv,
                           isKnownOffline: { !reach.isOnline }, clock: clock)
        guard let opened = try? device.store.log.open() else { preconditionFailure("the outbox didn't open") }
        outbox = opened
        snapshots = SnapshotCache(files: device.store.files, timers: timers)
        sync = SyncStatus(timers: timers)
        toasts = ToastCenter(timers: timers)
        let client = client, ids = SequenceIDSource(startMicros: 1_792_351_200_000_000 + launch * 1_000_000, opPrefix: "op-\(launch)-")
        let support = SpaceSupportCache(kv: kv) { clock.now() }
        spaces = SpaceStore(kv: kv, toasts: toasts, ids: ids) {
            SpaceService(agent: client.agent(as: $0), client: client, cache: support, ids: ids, clock: clock)
        }
        let checkins = CheckinDeviceStore(kv: kv, clock: clock, timers: timers), compose = ComposeRequests()
        store = TrackerStore(services: LiveStoreServices(
                                 client: client, spaces: SpaceService(agent: client.agent, client: client, cache: support, ids: ids, clock: clock),
                                 identity: IdentityResolver(hosts: HostSettings(kv: kv), transport: net), transport: net, ids: ids, clock: clock),
                             outbox: outbox, snapshots: snapshots, kv: kv, sync: sync, toasts: toasts, spaces: spaces, device: checkins,
                             shares: ShareLedger(kv: kv), compose: compose, links: AppLinks(origin: StoreWorld.webApp), clock: clock, ids: ids,
                             connectivity: network, timers: timers, haptic: { _ in })
        libraries = LibraryStore(environment: .live(store: store, client: client))
        signOut = StoreSignOut(store: store, spaces: spaces, device: checkins,
                               notifications: NotificationStore(kv: kv, connectivity: network) { _ in (true, []) }, toasts: toasts,
                               compose: compose, celebrations: CelebrationCenter(), onboarding: OnboardingState(), libraries: libraries)
        auth = AuthSession(client: client, web: web, kv: kv, coordinator: signOut, clock: clock)
        let auth = auth, hosts = HostSettings(kv: kv), net = net
        deletion = AccountDeletionModel(auth: auth) { [store, spaces] did in
            .live(did: did, client: client, people: IdentityService(hosts: hosts, transport: net),
                  spaces: SpaceService(agent: client.agent(as: did), client: client, cache: support, ids: ids, clock: clock),
                  flags: auth.marks.flags, isOnline: { reach.isOnline }, knownSpaces: { await store.spacesKnown(of: did, spaces) },
                  held: { await $0() }, now: { clock.now() }, sleep: { await server.advance($0, clock) })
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
        web.did = did
        await auth.login(did)
        await follow()
    }

    /// The network goes or comes back.
    func setOnline(_ online: Bool) async {
        device.reach.set(online)
        network.isOnline = online
        sync.set(online: online)
        store.connectivityChanged(online: online)
        if online { auth.connectivityRestored() }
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
        for _ in 0 ..< 4000 where !done() { await settle() }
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

