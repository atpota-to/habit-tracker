// utils/shareText.js (06 "Util/Social/Share/ShareText.swift"): the words and
// payloads of a post to Bluesky.
//
// For now this file holds only the two value types the composer's hand-off
// needs (`ComposeRequests.open(_:)`, 02 §1.17, 00 §3.16), declared here ahead
// of unit 2o so that the store can be built before it. Unit 2o adds
// `ShareText`, `ShareSession`, `ShareFigure`, `ShareEvent` and
// `SummaryAnswer` to this file.

/// What a post is about: one tracker's log, a challenge, or an invite to
/// the app.
public enum ShareKind: String, Sendable, Codable {
    case log, challenge, invite
}

/// The `openBskyCompose` payload (data-map §2.19): what the composer opens
/// with.
///
/// `link` is the app's own address for the post's card, `ogImageUrl` the
/// card's picture. `trackerUri` names the tracker a log post is about, and
/// `firstRun` marks a tracker's first auto-share, which opens as a preview
/// (trackerStore.js#maybeAutoShare; the composer reads it only with a
/// `trackerUri`, app/Composer.jsx). `omitted` and `omittedAll` say which of
/// a check-in summary's answers were left out of the post (a space's, an
/// unlisted tracker's).
public struct SharePayload: Sendable, Hashable {
    public var kind: ShareKind
    public var message: String
    public var mentions: [Mention]?
    public var embed: ExternalEmbed?
    public var link: String
    public var ogImageUrl: String
    public var subject: String?
    public var trackerUri: String?
    public var firstRun: Bool?
    public var visibility: String?
    public var omitted: [String]?
    public var omittedAll: Bool?

    public init(kind: ShareKind, message: String, mentions: [Mention]? = nil, embed: ExternalEmbed? = nil, link: String,
                ogImageUrl: String, subject: String? = nil, trackerUri: String? = nil, firstRun: Bool? = nil,
                visibility: String? = nil, omitted: [String]? = nil, omittedAll: Bool? = nil) {
        self.kind = kind
        self.message = message
        self.mentions = mentions
        self.embed = embed
        self.link = link
        self.ogImageUrl = ogImageUrl
        self.subject = subject
        self.trackerUri = trackerUri
        self.firstRun = firstRun
        self.visibility = visibility
        self.omitted = omitted
        self.omittedAll = omittedAll
    }
}
