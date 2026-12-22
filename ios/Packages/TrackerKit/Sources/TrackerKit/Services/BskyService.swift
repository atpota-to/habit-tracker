// Bluesky's public AppView (docs/ios/port/03-services.md §3.8;
// `src/services/bskyService.js`, `src/services/friendsService.js`). So far the
// person its searches and follow lists give; 03 adds the reads to this file.

import Foundation

/// Someone on Bluesky, as a search or a follow list names them. Every field is
/// a string: "" where the AppView has none.
public struct ActorSummary: Sendable, Equatable, Codable {
    public var did: String
    public var handle: String
    public var displayName: String
    public var avatar: String

    public init(did: String, handle: String = "", displayName: String = "", avatar: String = "") {
        self.did = did
        self.handle = handle
        self.displayName = displayName
        self.avatar = avatar
    }
}
