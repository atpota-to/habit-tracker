// A launch on an account this device knows, with its session's check held
// (docs/ios/port/03-services.md §2.2, "Opening ahead"; 02-store.md §2.1;
// 00-conventions.md C-332): the whole app over a backend in memory. What it
// draws meanwhile, what leaves and in what order, and what stays behind when
// the answer, or the person, says otherwise.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct LaunchAheadOnADeviceTests {
    private static let a = "did:plc:a", b = "did:plc:b"
    private static let over = "These may be out of date.", listSpaces = "com.atproto.space.listSpaces"

    /// `a` as the app last left it: two trackers and a row on its host, all of
    /// it on this device, and a tracker made offline since.
    private func left(terms: Int? = Terms.version, spaces: Bool = true, others: Bool = false, queued: Bool = true,
                      groups: GroupBackend? = nil) async -> AccountsWorld {
        let world = AccountsWorld(AccountsWorld.Backend(groups: groups)), preferences = TrackerCollection.preferences.nsid, number = TrackerCollection.number.nsid
        world.backend.setTerms(terms)
        for did in others ? [Self.b, Self.a] : [Self.a] {
            world.backend.allowSpaces(did)
            let host = world.backend.host(did)
            if !spaces {
                let unknown = XRPCError(status: 501, code: "MethodNotImplemented", message: "Method Not Implemented")
                host.fail(Self.listSpaces, with: unknown, unknown, unknown, unknown)
            }
            host.put(preferences, "self", ["$type": .string(preferences), "onboardedAt": "2026-10-01T10:00:00.000Z"])
            for name in ["one", "two"] {
                host.put(number, name, ["$type": .string(number), "name": .string(name), "createdAt": "2026-10-01T10:00:00.000Z"])
            }
        }
        await world.start()
        if others {
            await world.signIn(Self.b)
            world.device.clock.advance(seconds: 1)
        }
        await world.signIn(Self.a)
        await world.settle { world.store.loadedAt != nil && world.spaces.status != .checking }
        if queued {
            await world.setOnline(false)
            world.create(.number, "three")
        }
        world.store.persistNow()
        await world.settle()
        world.device.reach.set(true)
        _ = world.backend.takeWrites()
        return world
    }

    /// The same device's next launch, with its first request held.
    private func launch(after first: AccountsWorld, number: Int = 1) async -> (world: AccountsWorld, gate: FakeStoreServices.Gate, start: Task<Void, Never>) {
        let world = AccountsWorld(on: first.device, first.backend, launch: number), gate = first.backend.holdRequest(1, as: Self.a)
        let start = Task { await world.start() }
        await world.settle { gate.isWaiting }
        for _ in 0 ..< 4 { await world.settle() }
        return (world, gate, start)
    }

    /// What left, each as its path, or the call the proxy was asked for.
    private func sent(_ world: AccountsWorld) -> [String] {
        world.net.requests.map { r in
            guard r.path == "/oauth/proxy" else { return r.path }
            let method = String((r.headers["X-XRPC-Method"] ?? "").split(separator: ".").last ?? "")
            let rkey = r.bodyJSON?.objectValue?["rkey"]?.stringValue
            return rkey.map { "\(method) \($0)" } ?? method
        }
    }

    private func phase(_ world: AccountsWorld) -> GatePhase {
        let store = world.store, auth = world.auth
        return GatePhase.of(
            auth: GatePhase.Auth(isReady: auth.isReady, isAuthenticated: auth.isAuthenticated, offline: auth.offline, termsAccepted: auth.termsAccepted),
            store: OnboardingFacts(load: store.loadFacts, onboardedAt: store.preferences?.preferences.onboardedAt,
                                   hasTrackers: !store.trackers.isEmpty, hasFolders: !store.folders.isEmpty),
            sync: GatePhase.Sync(online: world.sync.online), onboardingOpen: false,
            deletion: GatePhase.Deletion(isDone: auth.marks.note != nil, isStuck: auth.marks.stuck != nil, isUnderWay: auth.marks.isFlagged(auth.session?.did)))
    }

    /// The names of what the phone still holds of `did`.
    private func kept(_ world: AccountsWorld, of did: String) -> [String] {
        world.device.store.kv.keys.filter { $0.contains(did) }.sorted() + (world.snapshots.holds(did) ? ["snapshot"] : [])
    }

    // MARK: The launch

    /// The app is up on what this phone holds, with one request out; then the
    /// queue goes, and only then is the account read.
    @Test func theAppIsUpBeforeTheAnswer() async throws {
        let first = await left(), (world, gate, start) = await launch(after: first)
        #expect(phase(world) == .ready && world.store.trackers.map(\.rkey).sorted() == ["one", "three", "two"])
        #expect(sent(world) == ["/oauth/session"])
        #expect(!world.auth.offline && !world.auth.needsSignIn && !world.sync.syncing)
        #expect(SyncWords.connection(online: world.sync.online, unreachable: world.auth.offline) == .online)
        // What the phone was told last time of its spaces stands meanwhile.
        #expect(world.spaces.supported && world.spaces.status == .ready)

        gate.open()
        await start.value
        await world.settle { world.store.loadedAt != nil && world.queued(Self.a).isEmpty }
        let sent = sent(world), put = try #require(sent.firstIndex(of: "putRecord three"))
        #expect(sent.first == "/oauth/session" && sent.filter { $0 == "/oauth/session" }.count == 1)
        // The spaces may be asked about beside it; the account's own records come after it.
        #expect(!sent[..<put].contains { $0 == "listRecords" || $0 == "getRecord" })
        #expect(world.backend.takeWrites().count == 1 && world.store.trackers.count == 3)
    }

    /// Every launch whose answer could draw another page waits for it, as
    /// before, and then goes on by it.
    @Test(arguments: ["terms", "terms not asked", "first run", "no copy", "a deletion", "ended"])
    func theOnesThatWait(_ why: String) async {
        let first = await left(terms: why == "terms" ? 0 : why == "terms not asked" ? nil : Terms.version, queued: false)
        let kv = first.device.store.kv
        switch why {
        case "first run":
            first.store.trackers = []
            first.store.preferences = nil
            first.store.persist()
            first.store.persistNow()
        case "no copy": first.snapshots.remove(did: Self.a)
        case "a deletion": kv.setString(#"{"at":"2026-10-18T19:00:00.000Z"}"#, forKey: "tracker-deleting-\(Self.b)")
        case "ended":
            first.backend.end(Self.a)
            await first.client.revalidate()
        default: break
        }
        let world = AccountsWorld(on: first.device, first.backend, launch: 1)
        // An ended session's request is nobody's, and isn't held.
        let gate = first.backend.holdRequest(1, as: Self.a), start = Task { await world.start() }
        if why != "ended" {
            await world.settle { gate.isWaiting }
            for _ in 0 ..< 4 { await world.settle() }
            #expect(!world.auth.isReady && phase(world) == .booting && sent(world) == ["/oauth/session"])
        }
        gate.open()
        await start.value
        #expect(world.auth.isReady && world.auth.isAuthenticated == (why != "ended"))
        if why == "terms" { #expect(phase(world) == .terms) }
        if why == "ended" { #expect(phase(world) == .signedOut) }
    }

    /// The other accounts here are asked about once the backend has answered.
    @Test func theOthersWaitToo() async {
        let first = await left(others: true), (world, gate, start) = await launch(after: first)
        #expect(phase(world) == .ready && world.net.requests.count == 1)
        gate.open()
        await start.value
        await world.settle { world.net.requests.contains { $0.path == "/oauth/session" && $0.bearer?.hasSuffix("-b") == true } }
    }

    /// A host that said it serves no spaces may by now, so until this launch
    /// has asked nothing is said of them, nor of the groups, which need them.
    @Test func aKeptNoAboutSpacesIsNotAnAnswer() async {
        let first = await left(spaces: false, groups: GroupBackend())
        #expect(first.spaces.status == .unsupported && first.spaces.reason == .pds && first.groups.status == .off)
        first.backend.host(Self.a).mend(Self.listSpaces)
        // A host's no is taken for a day.
        first.device.clock.advance(seconds: 25 * 60 * 60)
        let (world, gate, start) = await launch(after: first)
        #expect(world.spaces.status == .checking && !world.spaces.supported && world.groups.status == .waiting)
        gate.open()
        await start.value
        await world.settle { world.spaces.status == .ready && world.groups.status != .waiting }
        #expect(world.spaces.supported)
    }

    // MARK: An answer that says otherwise

    /// The page stays, with the sign-in asked for over it and the change still
    /// queued; nothing of the account was sent or read.
    @Test func aSessionThatIsOver() async {
        let first = await left(), (world, gate, start) = await launch(after: first)
        #expect(world.sync.pending == 1)
        first.backend.end(Self.a)
        gate.open()
        await start.value
        await world.settle { world.auth.needsSignIn && world.store.settledAt != nil }
        await world.follow()
        #expect(sent(world) == ["/oauth/session"])
        #expect(phase(world) == .ready && world.auth.signInReason == .expired && !world.auth.offline)
        #expect(world.store.trackers.count == 3 && world.store.loadedAt == nil && world.queued(Self.a) == ["put number/three"])
        #expect(LoadNotice.make(world.store.loadFacts, total: 3, online: true, isOver: world.auth.needsSignIn)?.text == Self.over)
        // No timer sends it again: only signing in mends this.
        world.timers.advance(by: .seconds(300))
        await world.settle()
        #expect(sent(world) == ["/oauth/session"])

        // Signed in again, the queue goes and the account is read.
        await world.signIn(Self.a)
        await world.settle { world.store.loadedAt != nil && world.queued(Self.a).isEmpty }
        #expect(!world.auth.needsSignIn && world.backend.takeWrites().count == 1)
    }

    /// As offline from then on, and the account is read once it is back.
    @Test func noAnswer() async {
        let first = await left(), (world, gate, start) = await launch(after: first)
        world.backend.setDown(true)
        gate.open(URLError(.timedOut))
        await start.value
        await world.settle { world.auth.offline && world.store.settledAt != nil }
        #expect(phase(world) == .ready && !world.auth.needsSignIn && world.store.trackers.count == 3)
        #expect(SyncWords.connection(online: world.sync.online, unreachable: world.auth.offline) != .online)
        #expect(world.queued(Self.a) == ["put number/three"])

        world.backend.setDown(false)
        await world.store.refresh()
        await world.settle { !world.auth.offline }
        #expect(world.store.loadedAt != nil && world.queued(Self.a).isEmpty)
    }

    // MARK: Leaving in the gap

    /// Nothing of the account goes but the sign-out itself, and nothing the
    /// launch wrote of it stays on the phone.
    @Test func aSignOut() async {
        let first = await left(queued: false), (world, gate, start) = await launch(after: first)
        #expect(await world.auth.logout().ok)
        gate.open()
        await start.value
        await world.follow()
        #expect(sent(world) == ["/oauth/session", "/oauth/logout"])
        #expect(!world.auth.isAuthenticated && world.store.did == nil && phase(world) == .signedOut)
        #expect(kept(world, of: Self.a) == [])
        #expect(world.device.tokens.token(for: Self.a) == nil)
    }

    /// The account moved to loads, and the one left keeps its queue for when it
    /// is back: none of it is sent on the way.
    @Test func aSwitch() async {
        let first = await left(others: true), (world, gate, start) = await launch(after: first)
        #expect(await world.auth.switchAccount(Self.b, leavePending: true).ok)
        await world.follow()
        await world.settle { world.store.loadedAt != nil }
        #expect(world.store.did == Self.b && world.auth.session?.did == Self.b)
        gate.open()
        await start.value
        await world.settle()
        // The account left is only asked about, as every other one here is.
        #expect(Set(world.net.requests.filter { $0.bearer?.hasSuffix("-a") == true }.map(\.path)) == ["/oauth/session"])
        #expect(world.queued(Self.a) == ["put number/three"] && world.backend.takeWrites().isEmpty && world.backend.crossed.isEmpty)
        #expect(world.auth.session?.did == Self.b && !world.auth.needsSignIn)
    }

    /// Deleted from another device: this one is cleared, and says so.
    @Test func anAccountDeletedElsewhere() async {
        let first = await left(queued: false), (world, gate, start) = await launch(after: first)
        #expect(phase(world) == .ready)
        first.backend.empty(Self.a)
        gate.open()
        await start.value
        await world.settle { !world.auth.isAuthenticated }
        await world.follow()
        #expect(sent(world) == ["/oauth/session"])
        #expect(kept(world, of: Self.a) == [] && world.store.did == nil && phase(world) == .signedOut)
        #expect(world.toasts.toasts.count == 1)
    }
}
