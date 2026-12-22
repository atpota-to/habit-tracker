// What the Bluesky composer opens with (docs/ios/port/06-utils-social.md
// §3.10; `src/utils/shareText.js`; data-map §2.19): the payload
// `ComposeRequests` carries from the store and the screens.

import Foundation

/// What is being shared: your own progress, a challenge, or the app.
public enum ShareKind: String, Sendable, Codable { case log, challenge, invite }

/// The `openBskyCompose` payload.
public struct SharePayload: Sendable, Hashable {
    public var kind: ShareKind
    /// The words the composer starts with.
    public var message: String
    public var mentions: [Mention]?
    /// The link card.
    public var embed: ExternalEmbed?
    public var link: String
    /// The card's picture, fetched when it is posted.
    public var ogImageUrl: String
    /// The record shared, whose repo the post must be allowed to name.
    public var subject: String?
    public var trackerUri: String?
    /// The tracker's visibility when it isn't its saved one (a draft's).
    public var visibility: String?
    /// The names left out because they aren't public.
    public var omitted: [String]?
    /// Nothing was left to share.
    public var omittedAll: Bool?
    /// A tracker's first auto-share, previewed before it posts by itself
    /// (`trackerStore.js#autoShare`).
    public var firstRun: Bool?

    public init(kind: ShareKind, message: String, mentions: [Mention]? = nil, embed: ExternalEmbed? = nil,
                link: String, ogImageUrl: String, subject: String? = nil, trackerUri: String? = nil,
                visibility: String? = nil, omitted: [String]? = nil, omittedAll: Bool? = nil, firstRun: Bool? = nil) {
        self.kind = kind
        self.message = message
        self.mentions = mentions
        self.embed = embed
        self.link = link
        self.ogImageUrl = ogImageUrl
        self.subject = subject
        self.trackerUri = trackerUri
        self.visibility = visibility
        self.omitted = omitted
        self.omittedAll = omittedAll
        self.firstRun = firstRun
    }
}
