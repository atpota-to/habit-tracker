// A post to Bluesky as the composer hands it over (docs/ios/port/
// 00-conventions.md §3.7; 03-services.md §3.8; `src/services/postService.js`).

import Foundation

/// A person named in a post.
public struct Mention: Sendable, Hashable, Codable {
    public var did: String
    /// Without the `@`.
    public var handle: String

    public init(did: String, handle: String) {
        self.did = did
        self.handle = handle
    }
}

/// `sendComposedPost`'s post: the words, who they mention, the link card, the
/// card's picture and the languages (nil or empty: English).
public struct ComposedPost: Sendable, Hashable {
    public var message: String
    public var mentions: [Mention]
    /// The `app.bsky.embed.external` object.
    public var embed: JSONObject?
    /// Fetched and uploaded as the card's thumb (best effort).
    public var ogImageUrl: URL?
    public var langs: [String]?

    public init(message: String, mentions: [Mention] = [], embed: JSONObject? = nil, ogImageUrl: URL? = nil,
                langs: [String]? = nil) {
        self.message = message
        self.mentions = mentions
        self.embed = embed
        self.ogImageUrl = ogImageUrl
        self.langs = langs
    }
}

/// The post as the host saved it.
public struct PostResult: Sendable, Hashable {
    public var uri: String
    public var cid: String?
    public var rkey: String

    public init(uri: String, cid: String? = nil, rkey: String) {
        self.uri = uri
        self.cid = cid
        self.rkey = rkey
    }
}
