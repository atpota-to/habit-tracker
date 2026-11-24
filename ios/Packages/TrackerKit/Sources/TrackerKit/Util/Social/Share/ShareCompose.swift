// utils/shareCompose.js (06 §2.17, §3.10): the Bluesky composer's rules.
// What blocks Post and why, the budget's words, the one privacy sentence,
// the first-run line, what Copy link says it copied, and where a post opens
// on bsky.app.
//
// Pure. 13's composer holds the draft and draws it. Anything that writes a
// post (the composer, an intent, Foundation Models, 00 C-61) asks
// `composeBlocker` first, and a payload that names a space is refused
// before anything else is looked at (06 fact 14).

/// Where a mention's lookup stands: found (`ok`), still looking, or not
/// found.
public enum MentionStatus: String, Sendable {
    case ok, finding, missing
}

/// Someone a draft mentions, as the composer holds them: the account, the
/// handle once it is known (it may carry its "@"), the name to show while
/// it is not, and where its lookup stands. Only a mention with a DID and a
/// handle is posted (`ShareCompose.postableMentions`).
public struct ComposeMention: Sendable, Hashable {
    public var did: String?
    public var handle: String?
    public var displayName: String?
    public var status: MentionStatus?

    public init(did: String? = nil, handle: String? = nil, displayName: String? = nil, status: MentionStatus? = nil) {
        self.did = did
        self.handle = handle
        self.displayName = displayName
        self.status = status
    }

    /// A payload's mention, as the composer opens with it.
    public init(_ mention: Mention, status: MentionStatus? = nil) {
        self.init(did: mention.did, handle: mention.handle, status: status)
    }
}

/// `postBudget` of a draft, with how far over the limit it is.
public struct DraftBudget: Sendable, Hashable {
    public var used: Int
    public var left: Int
    public var max: Int
    public var over: Int

    public init(used: Int, left: Int, max: Int, over: Int) {
        self.used = used
        self.left = left
        self.max = max
        self.over = over
    }
}

/// Why Post cannot go, in the order `composeBlocker` asks. The raw value is
/// the JS's `kind`.
public enum ComposeBlockerKind: String, Sendable {
    case space
    case signedOut = "signed-out"
    case offline, empty, over
}

/// A reason Post waits, and its words.
public struct ComposeBlocker: Sendable, Hashable {
    public var kind: ComposeBlockerKind
    public var text: String

    public init(kind: ComposeBlockerKind, text: String) {
        self.kind = kind
        self.text = text
    }
}

/// shareCompose.js.
public enum ShareCompose {
    private static let bskyPost = "app.bsky.feed.post"

    /// bskyPostUrl: where a post you just made opens on Bluesky,
    /// `https://bsky.app/profile/<handle or did>/post/<rkey>`, both parts
    /// `encodeURIComponent`-escaped. The handle loses one leading "@" and is
    /// trimmed; nil when `uri` is not a post's at-uri.
    public static func bskyPostUrl(_ uri: String?, handle: String?) -> String? {
        guard let (did, collection, rkey) = ShareText.atURIParts(uri ?? "", lastStopsAtQuery: true),
              JSText.utf8Equal(collection, bskyPost)
        else { return nil }
        let who = ShareText.truthy(JSText.trim(RichText.withoutLeading(UInt8(ascii: "@"), handle ?? ""))) ?? did
        return "https://bsky.app/profile/\(URIComponent.encode(who))/post/\(URIComponent.encode(rkey))"
    }

    /// isComposable: is there anything in this payload to post: words, a
    /// link card, a link, or someone to mention?
    public static func isComposable(_ p: SharePayload?) -> Bool {
        guard let p else { return false }
        return !JSText.trim(p.message).isEmpty || ShareText.truthy(p.embed?.uri) != nil || !p.link.isEmpty || !(p.mentions ?? []).isEmpty
    }

    /// namesSpace: does the payload name something in a private space (its
    /// `subject` or its `trackerUri`)? Nothing is posted for one. (Not
    /// `LeakRule.namesSpace`, which scans a whole record, 00 C-28.)
    public static func namesSpace(_ p: SharePayload?) -> Bool {
        SpaceURI.isSpace(p?.subject) || SpaceURI.isSpace(p?.trackerUri)
    }

    /// postableMentions: the people a draft can mention, those whose DID and
    /// handle are known (a facet is drawn over "@handle").
    public static func postableMentions(_ m: [ComposeMention]) -> [ComposeMention] {
        m.filter { ShareText.truthy($0.did) != nil && ShareText.truthy($0.handle) != nil }
    }

    /// draftBudget: `RichText.postBudget` over the message and the mentions
    /// that will be posted, with how far over `max` it is.
    public static func draftBudget(_ message: String?, mentions: [ComposeMention], max: Int = RichText.postMaxGraphemes) -> DraftBudget {
        let b = RichText.postBudget(message, mentionHandles: postableMentions(mentions).map(\.handle), max: max)
        return DraftBudget(used: b.used, left: b.left, max: b.max, over: Swift.max(0, b.used - b.max))
    }

    /// budgetWords: "275 left" under the message, or nil once it is over
    /// (the error says that). With mentions that will post, "167 left,
    /// mentions included": the mention line counts though the field does
    /// not show it.
    public static func budgetWords(_ b: DraftBudget?, mentions: [ComposeMention] = []) -> String? {
        guard let b, b.over <= 0 else { return nil }
        return postableMentions(mentions).isEmpty ? "\(b.left) left" : "\(b.left) left, mentions included"
    }

    /// shortDid: a DID cut for a line, its first 15 UTF-16 units and "…"
    /// when it is longer than 16 ("did:plc:nobody7…").
    public static func shortDid(_ did: String?) -> String {
        let d = did ?? ""
        return JSText.utf16Count(d) > 16 ? JSText.utf16Prefix(d, 15) + "…" : d
    }

    /// mentionName: who a mention is in words: `@handle` (one "@"), else
    /// their name trimmed, else a shortened DID, else `Someone`.
    public static func mentionName(_ m: ComposeMention?) -> String {
        if let handle = ShareText.truthy(m?.handle) { return "@" + RichText.withoutLeading(UInt8(ascii: "@"), handle) }
        return ShareText.truthy(JSText.trim(m?.displayName ?? "")) ?? ShareText.truthy(shortDid(m?.did)) ?? "Someone"
    }

    /// mentionWords: a mention chip's words and its remove button's name.
    ///
    ///     ok        "@mira.test"                                      "Remove @mira.test"
    ///     finding   "Looking up did:plc:nobody7…"                     "Remove did:plc:nobody7…"
    ///     missing   "Couldn’t find Nobody, so they aren’t mentioned"  "Remove Nobody"
    public static func mentionWords(_ m: ComposeMention?) -> (text: String, remove: String) {
        let who = mentionName(m)
        if ShareText.truthy(m?.handle) != nil, m?.status != .missing { return (who, "Remove \(who)") }
        if m?.status == .finding { return ("Looking up \(who)", "Remove \(who)") }
        return ("Couldn’t find \(who), so they aren’t mentioned", "Remove \(who)")
    }

    /// overWords: the message field's error once a draft is over the limit,
    /// else nil.
    public static func overWords(_ b: DraftBudget?, mentions: [ComposeMention] = []) -> String? {
        guard let b, b.over > 0 else { return nil }
        let what = postableMentions(mentions).isEmpty ? "characters" : "characters, mentions included"
        return "Too long by \(b.over). A Bluesky post holds \(b.max) \(what)."
    }

    /// composeBlocker: why Post cannot go now, or nil. Asked in this order:
    /// the payload names a space (whatever else holds), no account, no
    /// connection (a post never rides the outbox), nothing to post (a blank
    /// message and nobody to mention), too long.
    public static func composeBlocker(payload: SharePayload?, message: String?, mentions: [ComposeMention] = [],
                                      online: Bool = true, signedIn: Bool = true) -> ComposeBlocker? {
        if namesSpace(payload) { return ComposeBlocker(kind: .space, text: "This is in a private space, so it can’t go on Bluesky.") }
        if !signedIn { return ComposeBlocker(kind: .signedOut, text: "Sign in to post to Bluesky.") }
        if !online { return ComposeBlocker(kind: .offline, text: "You’re offline. Posting needs a connection.") }
        let people = postableMentions(mentions)
        if JSText.trim(message ?? "").isEmpty, people.isEmpty { return ComposeBlocker(kind: .empty, text: "Write something to post.") }
        let budget = draftBudget(message, mentions: people)
        if budget.over > 0, let words = overWords(budget, mentions: people) { return ComposeBlocker(kind: .over, text: words) }
        return nil
    }

    /// blockerAnnouncement: what the composer announces once when Post
    /// starts to wait, worded so it does not change with every key ("Too
    /// long for a Bluesky post." while over; the field's error has the
    /// count). Nothing for an empty draft or one that can go.
    public static func blockerAnnouncement(_ b: ComposeBlocker?) -> String {
        guard let b, b.kind != .empty else { return "" }
        return b.kind == .over ? "Too long for a Bluesky post." : b.text
    }

    /// offProfileName: the name the privacy sentence gives a tracker that is
    /// off your profile, else nil: nil with no tracker, for one in a space
    /// (that is refused outright) and for a public one. A settings preview
    /// passes its draft's `visibility` (`public` or `unlisted`; any other
    /// word is ignored), which stands in for the saved one. No saved
    /// visibility reads as off your profile. An unnamed tracker is `""`.
    public static func offProfileName(_ t: TrackerRef?, visibility: String? = nil) -> String? {
        guard let t, !ShareText.inSpace(t) else { return nil }
        let vis: JSONValue? = visibility == "public" || visibility == "unlisted" ? visibility.map(JSONValue.string) : t.value["visibility"]
        if vis == .string("public") { return nil }
        return JSText.trim(jsTruthyText(t.value["name"]) ?? "")
    }

    /// composerPrivacy: the composer's one privacy sentence (spec §7), the
    /// first that applies: a summary with no public answer; a summary or a
    /// board that left some out (named up to three, else counted); a tracker
    /// off your profile (`offProfile`, its name); the people mentioned;
    /// else that anyone can see it.
    public static func composerPrivacy(payload: SharePayload?, mentions: [ComposeMention] = [], offProfile: String? = nil) -> String {
        if payload?.omittedAll == true { return "Bluesky posts are public, so your answers are left out." }
        let left = (payload?.omitted ?? []).filter { !$0.isEmpty }
        if left.count > 3 { return "Bluesky posts are public, so \(left.count) trackers that aren’t public are left out." }
        if !left.isEmpty { return "Bluesky posts are public, so \(listWords(left)) \(left.count == 1 ? "is" : "are") left out." }
        if let offProfile {
            return "\(ShareText.truthy(JSText.trim(offProfile)) ?? "This tracker") is off your profile, but this post is public on Bluesky."
        }
        let people = postableMentions(mentions)
        if people.count == 1 { return "Bluesky posts are public, and @\(people[0].handle ?? "") is told." }
        if !people.isEmpty { return "Bluesky posts are public, and the people you mention are told." }
        return "Bluesky posts are public: anyone can see this one."
    }

    /// firstRunLine: the first auto-share preview's one sentence. Posting it
    /// is the consent; any other way out skips this one only.
    public static func firstRunLine(_ name: String?) -> String {
        "Post this one, and \(possessive(name)) later posts go out without asking."
    }

    /// notNowWords: what skipping a first-run preview says.
    public static func notNowWords(_ name: String?) -> String {
        "Not posted. You’ll see \(possessive(name)) next post before it goes out."
    }

    /// autoShareWords: the words under a tracker's "Post to Bluesky as you
    /// log". Off your profile says the posts are public anyway; turned on,
    /// it says each opens for you to check until you post one.
    public static func autoShareWords(enabled: Bool = false, offProfile: Bool = false) -> String {
        let place = offProfile ? "Public on Bluesky, though this tracker is off your profile."
            : enabled ? "Public, on your Bluesky account." : "Public, on your own Bluesky account."
        return enabled ? "\(place) Until you post the first one, each opens for you to check." : place
    }

    /// copiedWords: what Copy link says it copied, by the payload's kind.
    public static func copiedWords(_ p: SharePayload?) -> String {
        switch p?.kind {
        case .challenge?: "Challenge link copied"
        case .invite?: "Invite link copied"
        default: "Link copied"
        }
    }

    /// draftChanged: has the draft moved from what the payload opened with
    /// (so leaving would lose it)? The message by code unit, then the
    /// mentions' DIDs in order.
    public static func draftChanged(_ p: SharePayload?, message: String?, mentions: [ComposeMention]) -> Bool {
        guard let p else { return false }
        if !JSText.utf8Equal(message ?? "", p.message) { return true }
        let a = (p.mentions ?? []).compactMap { ShareText.truthy($0.did) }
        let b = mentions.compactMap { ShareText.truthy($0.did) }
        return a.count != b.count || zip(a, b).contains { !JSText.utf8Equal($0, $1) }
    }

    /// `this tracker’s`, or the trimmed name's possessive.
    private static func possessive(_ name: String?) -> String {
        ShareText.truthy(JSText.trim(name ?? "")).map { "\($0)’s" } ?? "this tracker’s"
    }

    /// `a and b`, `a, b and c`.
    private static func listWords(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.joined() }
        return "\(names.dropLast().joined(separator: ", ")) and \(last)"
    }
}
