// The feeds' reads (docs/ios/port/03-services.md §3.8;
// `src/services/feedService.js`). So far the one type the likes and replies
// gate takes; 03 adds the service to this file.

import Foundation

/// Who follows whom, between a viewer and an owner; nil where the AppView
/// couldn't say.
public struct Relationship: Sendable, Hashable {
    public var viewerFollowsOwner: Bool?
    public var ownerFollowsViewer: Bool?

    public init(viewerFollowsOwner: Bool? = nil, ownerFollowsViewer: Bool? = nil) {
        self.viewerFollowsOwner = viewerFollowsOwner
        self.ownerFollowsViewer = ownerFollowsViewer
    }
}
