// services/feedService.js (03 §2.8.7, §3.8): the AppView's feeds, follow
// edges and engagement reads.
//
// For now this file holds only `Relationship`, the value type 06's
// engagement gate takes (unit 2w). K3.2 adds the rest: `ThreadComment`,
// `EngagementCounts`, `BlockEdges` and `FeedService`. `FeedItem` is 06's,
// in `Util/Social/Feed/FeedItem.swift`.

/// Who follows whom between a viewer and a tracker's owner, as
/// `loadRelationship` answers: each side is true or false once the AppView
/// has said, and nil while it is not known (no AppView, a missing DID, the
/// viewer's own tracker, a request that failed). The engagement gate reads
/// nil as "does not follow".
public struct Relationship: Sendable, Equatable {
    public var viewerFollowsOwner: Bool?
    public var ownerFollowsViewer: Bool?

    public init(viewerFollowsOwner: Bool? = nil, ownerFollowsViewer: Bool? = nil) {
        self.viewerFollowsOwner = viewerFollowsOwner
        self.ownerFollowsViewer = ownerFollowsViewer
    }
}
