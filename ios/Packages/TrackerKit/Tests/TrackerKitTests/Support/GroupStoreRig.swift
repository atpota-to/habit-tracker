// An `AtGroupStore` over a `GroupBackend`, with the stores beside it as the
// app has them, and what a switch or a sign-out does to them in its order
// (docs/ios/port/02-store.md §3.10). A helper, not a suite.
//
//     let rig = await GroupStoreRig.open()              // alex, an admin of the Crew
//     #expect(await rig.store.leave(GroupBackend.crew))

import Foundation
import Testing
@testable import TrackerKit

@MainActor final class GroupStoreRig {
    /// How an account goes while something of its is under way.
    enum Leaving: Hashable, CaseIterable, Sendable { case switched, signedOut, deleting }

    /// Everything the store shows, to tell whether an answer that came late changed it.
    struct Shown: Equatable {
        var status: AtGroupStore.Status, reason: AtGroupStore.Reason?, hasGrant: Bool
        var mine: [String], invites: [AtGroupInvite], invitesState: AtGroupStore.ReadState
        var groups: [String: AtGroupEntry]
        var asked: [String: String], events: [AtGroupEvent], declined: [String: String]
        var host: AtGroupStore.HostRead, discover: AtGroupStore.Discover, handles: [String: String]

        @MainActor init(_ store: AtGroupStore) {
            (status, reason, hasGrant) = (store.status, store.reason, store.hasGrant)
            (mine, invites, invitesState, groups) = (store.mine, store.invites, store.invitesState, store.groups)
            (asked, events, declined) = (store.asked, store.events, store.declined)
            (host, discover, handles) = (store.host, store.discover, store.handles)
        }
    }

    /// Whose data is being deleted.
    @MainActor private final class Closed { var dids: Set<String> = [] }

    let rig: GroupRig
    let toasts = ToastCenter(timers: ManualStoreTimers())
    let spaces: SpaceStore
    let store: AtGroupStore
    private let closed = Closed()

    var backend: GroupBackend { rig.backend }
    var device: BFFRig.Device { rig.device }
    var messages: [String] { toasts.toasts.map { "\($0.kind) \($0.message)" } }
    var shown: Shown { Shown(store) }

    /// `spaces`: ones that say what the test tells them, in place of the host's.
    init(_ rig: GroupRig, spaces: SpaceStore? = nil) {
        self.rig = rig
        self.spaces = spaces ?? SpaceStore(kv: rig.kv, toasts: toasts, ids: rig.ids) { rig.spaces.of($0) }
        store = AtGroupStore(kv: rig.kv, toasts: toasts, clock: rig.device, spaces: self.spaces, mayWrite: { [closed] in !closed.dids.contains($0) }) {
            rig.service($0)
        }
    }

    /// The app opened as `did`, and everything it reads then read.
    static func open(_ backend: GroupBackend = GroupBackend(), as did: String = GroupBackend.alex) async -> GroupStoreRig {
        let rig = await GroupStoreRig(GroupRig.signedIn(backend, as: did, others: [GroupBackend.alex, GroupBackend.blair].filter { $0 != did }))
        rig.start(did)
        await rig.settle { rig.store.status != .idle && rig.store.status != .waiting && rig.store.status != .loading }
        await rig.settle()
        _ = backend.takeCalls()
        return rig
    }

    func start(_ did: String) {
        spaces.start(did: did)
        store.start(did: did)
    }

    /// The account goes, and in a switch the next one arrives and is read.
    func leave(_ why: Leaving, to next: String = GroupBackend.blair, from did: String = GroupBackend.alex) async {
        switch why {
        case .switched:
            await rig.switchTo(next)
            store.reset()
            spaces.reset()
            start(next)
            await settle { store.status == .ready }
        case .signedOut:
            store.reset(forgetCache: true)
            spaces.reset(forgetCache: true)
        case .deleting:
            closed.dids.insert(did)
        }
        await settle()
    }

    func kept(_ did: String = GroupBackend.alex) -> String? { rig.kv.string(forKey: AtGroupStore.cacheKey(did)) }

    /// What is kept, read back.
    func keptJSON(_ did: String = GroupBackend.alex) -> JSONObject? {
        kept(did).flatMap { try? TrackerJSON.decode(Data($0.utf8)) }?.objectValue
    }

    func keep(_ text: String, for did: String = GroupBackend.alex) { rig.kv.setString(text, forKey: AtGroupStore.cacheKey(did)) }

    /// Until nothing more is asked for: a request held stays held.
    func settle() async {
        var quiet = 0, seen = -1
        while quiet < 5 {
            for _ in 0 ..< 60 { await Task.yield() }
            try? await Task.sleep(for: .milliseconds(1))
            let asked = rig.net.requests.count
            quiet = asked == seen ? quiet + 1 : 0
            seen = asked
        }
    }

    /// Until `done`, or a failure when it never is.
    func settle(_ sourceLocation: SourceLocation = #_sourceLocation, until done: () -> Bool) async {
        for turn in 0 ..< 15_000 where !done() {
            if turn < 10_000 { await Task.yield() } else { try? await Task.sleep(for: .milliseconds(1)) }
        }
        #expect(done(), "it never settled", sourceLocation: sourceLocation)
    }
}
