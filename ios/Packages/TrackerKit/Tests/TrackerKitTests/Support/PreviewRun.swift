// The app's stores over a preview's world, as `AppContainer.preview` builds
// them: the signed-in client on its transport, `TrackerStore` on its services
// (or on the live ones), its files and its clock. Real timers, so waiting is
// for something. A helper, not a suite.
//
//     let run = try PreviewRun(PreviewArguments("evening:3"))
//     try await run.open()

import Foundation
import Testing
@testable import TrackerKit

@MainActor final class PreviewRun {
    /// Which `StoreServices` the store reads through.
    enum Through { case preview, live }

    let world: PreviewWorld
    let client: BFFClient
    let hosts: HostSettings
    let identity: IdentityResolver
    let spaceService: SpaceService
    let db: AppViewClient?
    let spaces: SpaceStore
    let groups: AtGroupStore
    let sync = SyncStatus()
    let toasts = ToastCenter()
    let store: TrackerStore

    init(_ arguments: PreviewArguments, timeZone: TimeZone = PreviewRig.london, through: Through = .preview) throws {
        let world = try PreviewRig.world(arguments, timeZone: timeZone)
        self.world = world
        client = BFFClient(config: world.config, transport: world.transport, tokens: world.tokens, kv: world.kv,
                           isKnownOffline: { false }, clock: world.clock)
        hosts = HostSettings(kv: world.kv)
        identity = IdentityResolver(hosts: hosts, transport: world.transport)
        let support = SpaceSupportCache(kv: world.kv, now: { [clock = world.clock] in clock.now() })
        spaceService = SpaceService(agent: client.agent, client: client, cache: support, ids: world.ids, clock: world.clock)
        spaces = SpaceStore(kv: world.kv, toasts: toasts, ids: world.ids) { [client] did in
            SpaceService(agent: client.agent(as: did), client: client, cache: support, ids: world.ids, clock: world.clock)
        }
        db = AppViewClient(config: world.config, transport: world.transport)
        let services: any StoreServices = through == .preview ? world.services
            : LiveStoreServices(client: client, spaces: spaceService, identity: identity, db: db, transport: world.transport, ids: world.ids, clock: world.clock)
        store = TrackerStore(services: services, outbox: try Outbox(log: OutboxLog(url: world.files.outboxLog)),
                             snapshots: SnapshotCache(files: world.files), kv: world.kv, sync: sync, toasts: toasts, spaces: spaces,
                             device: CheckinDeviceStore(kv: world.kv, clock: world.clock), shares: ShareLedger(kv: world.kv),
                             compose: ComposeRequests(), links: AppLinks(origin: world.config.webAppURL?.absoluteString),
                             clock: world.clock, ids: world.ids, connectivity: world.connectivity, haptic: { _ in })
        groups = AtGroupStore(kv: world.kv, toasts: toasts, clock: world.clock, spaces: spaces, mayWrite: { [weak store] in store?.mayWrite($0) ?? false }) {
            [client, spaceService, db] did in
            AtGroupService(did: did, client: client, spaces: spaceService, db: db, ids: world.ids, clock: world.clock)
        }
    }

    deinit { try? FileManager.default.removeItem(at: world.files.root) }

    /// The session, then the stores on it, as a launch goes.
    func start() async throws {
        let session = await client.initialize()
        let did = try #require(session.session?.did)
        store.initialize(did: did, handle: session.session?.handle)
        spaces.start(did: did)
        groups.start(did: did)
    }

    /// `start`, with the account read whole, its spaces too where they work.
    func open() async throws {
        try await start()
        try await loaded()
    }

    func loaded() async throws {
        try await until("the account loads") { self.store.loadedAt != nil }
        try await until("its spaces are asked about") { self.spaces.reason != nil || self.store.partsAt != nil }
    }

    /// Waits for something that is about to happen.
    func until(_ what: Comment, _ isSo: @MainActor () -> Bool) async throws {
        for _ in 0 ..< 3000 where !isSo() { try await Task.sleep(for: .milliseconds(10)) }
        try #require(isSo(), what)
    }

    /// The public records and private parts the store holds, as the web's
    /// checks count them.
    var digests: JSONObject {
        var slices = store.slices
        func isPublic(_ r: RepoRecord) -> Bool { r.spaceURI == nil }
        slices.trackers.removeAll { !isPublic($0) }
        slices.entriesByTracker = slices.entriesByTracker.mapValues { $0.filter(isPublic) }
        for slice in ListSlice.allCases where slice != .entryParts && slice != .folderParts { slices[slice].removeAll { !isPublic($0) } }
        return PreviewRig.digests(slices, running: store.runningTimer).filter { $0.value.arrayValue?.first != .int(0) }
    }

    /// A read that is held is still waiting a while after it was asked for.
    nonisolated static func isHeld(_ ask: @escaping @Sendable () async throws -> Void) async -> Bool {
        await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                try? await ask()
                return Task.isCancelled
            }
            group.addTask {
                try? await Task.sleep(for: .milliseconds(150))
                return true
            }
            let first = await group.next() ?? true
            group.cancelAll()
            return first
        }
    }
}
