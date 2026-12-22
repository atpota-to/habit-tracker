// Who a screen leaves out for a block (docs/ios/port/13-screens-social-you.md
// §1.3; `src/hooks/useChallengeBlocks.js`): a blocked pair never sees each
// other, whichever of them blocked. Your own blocks are the store's, fresh
// from a tap or an Unblock; that someone blocked you, only the AppView can say.
// The reads are the social caches'.

import Foundation

public enum BlockSet {
    /// `useChallengeBlocks`: everyone either side of a block. `edges` is the
    /// AppView's answer, nil until it has one. Its rows of whom you blocked
    /// count only while the store's own blocks aren't known: they outlast an
    /// Unblock until it is indexed.
    public static func both(own: Set<String>, edges: BlockEdges?, ownRecords: OwnRecordsState) -> Set<String> {
        guard let edges else { return own }
        let all = own.union(edges.incoming)
        return ownRecords == .known ? all : all.union(edges.outgoing)
    }

    /// One account's side of it, for a profile, a tracker or a check-in, which
    /// show nothing of theirs until it is `known`.
    public struct BlockedBy: Sendable, Hashable {
        /// The AppView has answered. False after a failure too.
        public var known: Bool
        /// They blocked you.
        public var blocked: Bool
        /// The AppView's row of you blocking them, for while the store's own
        /// blocks aren't known.
        public var iBlocked: Bool
        public var failed: Bool
        /// A read is running, so Try again shows it is reading again.
        public var busy: Bool

        public init(known: Bool = true, blocked: Bool = false, iBlocked: Bool = false, failed: Bool = false,
                    busy: Bool = false) {
            self.known = known
            self.blocked = blocked
            self.iBlocked = iBlocked
            self.failed = failed
            self.busy = busy
        }
    }

    /// Whether the answer turns on a read at all: nobody is blocked by
    /// themselves, or with nobody signed in.
    public static func asks(viewer: String?, owner: String?) -> Bool {
        guard let viewer, !viewer.isEmpty, let owner, !owner.isEmpty else { return false }
        return viewer != owner
    }

    /// `useBlockedBy(viewerDid, owner)`: `edges` the viewer's, with whether
    /// the last read of them `failed` and one is running (`busy`).
    public static func blockedBy(viewer: String?, owner: String?, edges: BlockEdges?, failed: Bool = false,
                                 busy: Bool = false) -> BlockedBy {
        guard asks(viewer: viewer, owner: owner), let owner else { return BlockedBy() }
        guard let edges else { return BlockedBy(known: false, failed: failed, busy: busy) }
        return BlockedBy(blocked: edges.incoming.contains(owner), iBlocked: edges.outgoing.contains(owner))
    }

    /// `unblockAccount`'s other half: the AppView's row of the block goes from
    /// what is kept, so Unblock counts at once whichever half said it.
    public static func unblocking(_ did: String, in edges: BlockEdges?) -> BlockEdges? {
        guard var edges else { return nil }
        edges.outgoing.remove(did)
        return edges
    }
}
