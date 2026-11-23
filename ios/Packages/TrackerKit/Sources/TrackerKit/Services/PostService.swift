import Foundation

// services/postService.js (03 §2.8.4, §3.8): posting to Bluesky.
//
// For now this file holds the value types: `Mention`, which 06's sharing and
// challenge drafts name (unit 2w), and `ComposedPost` and `PostResult`, which
// the store's `StoreServices.sendComposedPost` names (unit 3i, 00 §3.7).
// Unit 3d (K3.2) adds `PostService`.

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

/// What `sendComposedPost(agent, did, { message, mentions, embed,
/// ogImageUrl, langs })` is handed: the text as the person wrote it (the
/// service trims and clamps it), the accounts to mention on a line after it,
/// an `app.bsky.embed.external` card, the address of the card's image (the
/// OG card, uploaded as its thumb when the card has none), and the post's
/// languages (`['en']` when there are none).
public struct ComposedPost: Sendable, Hashable {
    public var message: String
    public var mentions: [Mention]
    public var embed: JSONObject?
    public var ogImageUrl: URL?
    public var langs: [String]?

    public init(message: String, mentions: [Mention] = [], embed: JSONObject? = nil, ogImageUrl: URL? = nil, langs: [String]? = nil) {
        self.message = message
        self.mentions = mentions
        self.embed = embed
        self.ogImageUrl = ogImageUrl
        self.langs = langs
    }
}

/// `createBskyPost`'s answer, `{ uri, cid, rkey }`: the post's address (the
/// one the PDS gave, else the one built from the DID and the key), its CID
/// when the PDS gave one, and its record key.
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
