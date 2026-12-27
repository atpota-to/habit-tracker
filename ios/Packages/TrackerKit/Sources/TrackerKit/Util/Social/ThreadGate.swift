// Whether you may add to one entry's thread, and the sentence that stands
// where Like and Reply would be (docs/ios/port/13-screens-social-you.md §2.7,
// §20; the gate of `src/hooks/useThread.js`). The thread's reads, the like and
// the reply are `ThreadModel`'s.

import Foundation

public struct ThreadGate: Sendable, Hashable {
    /// Whether the owner follows the viewer, tagged with the pair it was read
    /// for, so an answer about another owner never opens a gate.
    public struct Edge: Sendable, Hashable {
        /// The `edgeKey` it was read for.
        public var key: String
        /// nil: the AppView couldn't say, which refuses.
        public var ownerFollowsViewer: Bool?

        public init(key: String, ownerFollowsViewer: Bool?) {
            self.key = key
            self.ownerFollowsViewer = ownerFollowsViewer
        }
    }

    public static let limited = "Responses are limited here."
    public static let inSpace = "Likes and replies aren’t available in a private space yet."
    public static let running = "Still running. It files when you stop the clock."
    public static let blocked = "You blocked this account, so you can’t like or reply."

    public var allowed: Bool
    /// The gate has what it needs: the item, and the owner's edge when the mode
    /// asks for one. Until then a closed gate is not yet an answer.
    public var ready: Bool
    /// Why not; "" while the item loads, and signed out, where the page's bar
    /// says it.
    public var reason: String
    /// The tracker's mode as stored, "everyone" without one.
    public var mode: String
    public var isMine: Bool
    /// The pair to read the owner's follow of the viewer for; nil when the
    /// answer doesn't turn on it.
    public var edgeKey: String?

    /// - `uri`: the entry's; it is known before `item`, which a cold page still
    ///   has to read. Nothing is allowed until the item names an owner.
    /// - `blockedOwner`: you blocked the item's owner.
    /// - `follows`: you follow them, by your own records; `own` says whether
    ///   those are read yet.
    /// - `edge`: the last edge read, whoever it was for.
    public init(uri: String?, item: FeedItem?, viewerDid: String?, blockedOwner: Bool = false, follows: Bool = false,
                own: OwnRecordsState = .known, edge: Edge? = nil) {
        let uri = uri ?? "", viewer = viewerDid ?? "", owner = item?.actorDid ?? ""
        let signedIn = !viewer.isEmpty, known = !owner.isEmpty
        let mode = item?.engagement.flatMap { $0.isEmpty ? nil : $0 } ?? Engagement.default.rawValue
        let mine = known && JSText.utf8Equal(owner, viewer)
        let blocks = known && !mine && blockedOwner
        let live = item?.live == true
        let spaced = SpaceURI.isSpace(uri)

        let key = known && !mine && signedIn && Engagement.needsOwnerEdge(mode) ? "\(viewer) \(owner)" : nil
        let settled = key == nil || edge?.key == key
        let ownerFollowsViewer = key != nil && settled ? edge?.ownerFollowsViewer : nil
        let open = known && Engagement.canEngage(
            ownerDid: owner, viewerDid: viewer, mode: mode,
            rel: Relationship(viewerFollowsOwner: follows, ownerFollowsViewer: ownerFollowsViewer))
        let waits = known && !open && !mine && own != .known && Engagement.needsViewerEdge(mode) && !follows
            && !(Engagement.normalized(mode) == .mutuals && ownerFollowsViewer == false)

        self.mode = mode
        isMine = mine
        edgeKey = key
        allowed = signedIn && !uri.isEmpty && !live && !spaced && !blocks && open
        ready = !uri.isEmpty && (live || spaced || blocks || known && settled)
        reason = if allowed || !signedIn {
            ""
        } else if live {
            Self.running
        } else if spaced {
            Self.inSpace
        } else if blocks {
            Self.blocked
        } else if !known {
            ""
        } else if waits {
            Engagement.followsUnknown[own] ?? ""
        } else {
            Engagement.blockedReason(mode).isEmpty ? Self.limited : Engagement.blockedReason(mode)
        }
    }
}
