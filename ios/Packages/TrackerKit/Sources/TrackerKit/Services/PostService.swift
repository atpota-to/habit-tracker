// services/postService.js (03 §2.8.4, §3.8): posting to Bluesky.
//
// For now this file holds only `Mention`, the value type 06's sharing and
// challenge drafts name (unit 2w). K3.2 adds the rest: `ComposedPost`,
// `PostResult` and `PostService`.

/// Someone a post mentions: the account and the handle the post prints.
/// A mention with no `did` or no `handle` is not one, and is dropped
/// before a post is built (`ShareText.cleanMentions`, `sendComposedPost`).
public struct Mention: Sendable, Hashable, Codable {
    public var did: String
    public var handle: String

    public init(did: String, handle: String) {
        self.did = did
        self.handle = handle
    }
}
