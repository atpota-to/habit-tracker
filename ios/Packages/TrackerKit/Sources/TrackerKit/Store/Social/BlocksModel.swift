// Who a screen leaves out for a block (docs/ios/port/13-screens-social-you.md
// §1.3; `src/hooks/useChallengeBlocks.js`): your own blocks from the store, and
// who blocked you from the AppView, read once a session. `BlockSet` puts the
// two together.

import Foundation
import Observation

@MainActor @Observable public final class BlocksModel {
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let viewer: @MainActor () -> String?
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    /// The viewer whose last read here failed.
    private var failedFor: String?
    /// The viewer whose read is running.
    private var reading: String?
    private var tries = 0

    public convenience init(_ cx: SocialContext) {
        self.init(cx, viewer: { [store = cx.store] in store.did })
    }

    /// - Parameter viewer: whose rows to read; nil reads nothing.
    init(_ cx: SocialContext, viewer: @escaping @MainActor () -> String?) {
        self.cx = cx
        self.viewer = viewer
    }

    private struct Ask: Equatable {
        var viewer: String?, answered: Bool, online: Bool, tries: Int
    }

    /// Reads until it has an answer: again after a failure when the device
    /// comes back online, or at `retry()`.
    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] () -> Ask? in
            guard let self else { return nil }
            let did = asked
            return Ask(viewer: did, answered: did.map { edges(of: $0) != nil } ?? true, online: cx.sync.online, tries: tries)
        }) { [weak self] ask in
            guard let self, let ask else { return }
            guard let did = ask.viewer, !ask.answered else {
                reads.drop()
                reading = nil
                return
            }
            reading = did
            reads.run(cx, { [caches = cx.caches] in await caches.blockEdges.read(did) }) { [weak self] edges in
                self?.failedFor = edges == nil ? did : nil
                self?.reading = nil
            }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
        reading = nil
    }

    public func retry() { tries += 1 }

    private var asked: String? { viewer().flatMap { $0.isEmpty ? nil : $0 } }
    private func edges(of did: String) -> BlockEdges? { cx.caches.blockEdges.edges(of: did) }

    /// `useChallengeBlocks`: everyone either side of a block with you.
    public var both: Set<String> {
        BlockSet.both(own: cx.store.graph.allBlocks, edges: asked.flatMap(edges), ownRecords: cx.store.ownGraph(.block, fresh: true))
    }

    /// `useBlockedBy`: one account's side of it.
    public func blockedBy(_ owner: String?) -> BlockSet.BlockedBy {
        let did = asked
        let known = did.flatMap(edges)
        return BlockSet.blockedBy(viewer: did, owner: owner, edges: known, failed: known == nil && did != nil && failedFor == did,
                                  busy: known == nil && did != nil && reading == did)
    }

    /// `unblockAccount`: Unblock counts at once, whichever half said it.
    ///
    /// - Parameter who: named in a toast when Bluesky still has the block, on a
    ///   page with no toast of its own (`unblockAccountHere`).
    public func unblock(_ did: String, who: String? = nil) {
        if let who, cx.store.blueskyHas(.block, did) { cx.toasts.push(BskyGraph.still(.block, who)) }
        if let viewer = cx.store.did { cx.caches.blockEdges.forgetBlock(of: did, by: viewer) }
        cx.store.unblockUser(did)
    }
}
