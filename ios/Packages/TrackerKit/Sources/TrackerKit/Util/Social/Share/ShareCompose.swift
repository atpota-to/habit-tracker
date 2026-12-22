// The Bluesky composer's rules (docs/ios/port/06-utils-social.md §2.17, §3.10;
// vectors §5.17; `src/utils/shareCompose.js`): what stops Post and why, the
// budget's words, the one privacy sentence, a tracker's first auto-share, what
// Copy link says, and where a post opens on Bluesky.
//
// A PAYLOAD NAMING A SPACE IS REFUSED BEFORE ANYTHING ELSE (fact 14): the
// builders already answer nil for one (`ShareText`), and `composeBlocker`
// checks the payload's own addresses again, signed out and offline included.
//
// A mention is drawn over "@handle" in the text, so only someone whose handle
// is known can be mentioned, and the line of mentions counts against the 300
// though the field doesn't show it.

import Foundation

/// Where looking up a person's handle has got to.
public enum MentionStatus: String, Sendable { case ok, finding, missing }

/// Someone picked to be mentioned, as the composer holds them.
public struct ComposeMention: Sendable, Hashable {
    public var did: String?
    public var handle: String?
    public var displayName: String?
    /// nil: taken as it is.
    public var status: MentionStatus?

    public init(did: String? = nil, handle: String? = nil, displayName: String? = nil, status: MentionStatus? = nil) {
        self.did = did
        self.handle = handle
        self.displayName = displayName
        self.status = status
    }
}

/// A draft against the limit, in code points.
public struct DraftBudget: Sendable, Hashable {
    public var used: Int
    public var left: Int
    public var max: Int
    /// How far past the limit, or 0.
    public var over: Int

    public init(used: Int, left: Int, max: Int, over: Int) {
        self.used = used
        self.left = left
        self.max = max
        self.over = over
    }
}

public enum ComposeBlockerKind: String, Sendable { case space, signedOut = "signed-out", offline, empty, over }

/// Why Post can't go now.
public struct ComposeBlocker: Sendable, Hashable {
    public var kind: ComposeBlockerKind
    public var text: String

    public init(kind: ComposeBlockerKind, text: String) {
        self.kind = kind
        self.text = text
    }
}

public enum ShareCompose {
    /// Where a post you just made opens; nil when `uri` isn't a post's.
    public static func bskyPostUrl(_ uri: String?, handle: String?) -> String? {
        let parts = (uri ?? "").unicodeScalars.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 5, parts[0] == "at:", parts[1].isEmpty, !parts[2].isEmpty, JSText.utf8Equal(parts[3], "app.bsky.feed.post"),
              !parts[4].isEmpty, !parts[4].unicodeScalars.contains(where: { $0 == "?" || $0 == "#" }) else { return nil }
        let who = JSText.trim(RichText.withoutLeading("@", handle ?? ""))
        let encode = URIComponent.encode
        return "https://bsky.app/profile/\(encode(who.isEmpty ? parts[2] : who))/post/\(encode(parts[4]))"
    }

    /// Is there anything to post: words, a card, a link or someone to mention?
    public static func isComposable(_ p: SharePayload?) -> Bool {
        guard let p else { return false }
        return !JSText.trim(p.message).isEmpty || !(p.embed?.uri ?? "").isEmpty || !p.link.isEmpty || !(p.mentions ?? []).isEmpty
    }

    /// Does the payload name something in a private space?
    public static func namesSpace(_ p: SharePayload?) -> Bool {
        SpaceURI.isSpace(p?.subject) || SpaceURI.isSpace(p?.trackerUri)
    }

    /// The people a draft can mention: those whose handle is known.
    public static func postableMentions(_ m: [ComposeMention]) -> [ComposeMention] {
        m.filter { !($0.did ?? "").isEmpty && !($0.handle ?? "").isEmpty }
    }

    /// The draft against the limit, the mentions that will be posted counted.
    public static func draftBudget(_ message: String?, mentions: [ComposeMention], max: Int = RichText.postMaxGraphemes) -> DraftBudget {
        let b = RichText.postBudget(message, mentionHandles: postableMentions(mentions).map(\.handle), max: max)
        return DraftBudget(used: b.used, left: b.left, max: b.max, over: Swift.max(0, b.used - b.max))
    }

    /// "275 left", or nil once it is over: the field's error says that.
    public static func budgetWords(_ b: DraftBudget?, mentions: [ComposeMention]) -> String? {
        guard let b, b.over <= 0 else { return nil }
        return "\(b.left) left\(postableMentions(mentions).isEmpty ? "" : ", mentions included")"
    }

    /// A DID cut short for a line: "did:plc:nobody7…".
    public static func shortDid(_ did: String?) -> String {
        let d = did ?? ""
        return JSText.utf16Count(d) > 16 ? "\(JSText.utf16Prefix(d, 15))…" : d
    }

    /// Who a mention is: their handle, else their name, else a shortened DID.
    public static func mentionName(_ m: ComposeMention?) -> String {
        if let handle = m?.handle, !handle.isEmpty { return "@\(RichText.withoutLeading("@", handle))" }
        let name = JSText.trim(m?.displayName ?? "")
        if !name.isEmpty { return name }
        let did = shortDid(m?.did)
        return did.isEmpty ? "Someone" : did
    }

    /// A mention's words and its remove button's name.
    public static func mentionWords(_ m: ComposeMention?) -> (text: String, remove: String) {
        let who = mentionName(m), remove = "Remove \(who)"
        if !(m?.handle ?? "").isEmpty, m?.status != .missing { return (who, remove) }
        if m?.status == .finding { return ("Looking up \(who)", remove) }
        return ("Couldn’t find \(who), so they aren’t mentioned", remove)
    }

    /// The message field's error once a draft is over the limit, else nil.
    public static func overWords(_ b: DraftBudget?, mentions: [ComposeMention]) -> String? {
        guard let b, b.over > 0 else { return nil }
        let what = postableMentions(mentions).isEmpty ? "characters" : "characters, mentions included"
        return "Too long by \(b.over). A Bluesky post holds \(b.max) \(what)."
    }

    /// Why Post can't go now, or nil, in this order: a private space, no
    /// account, no connection (a post never waits in the queue), nothing to
    /// post, too long.
    public static func composeBlocker(payload: SharePayload?, message: String?, mentions: [ComposeMention] = [],
                                      online: Bool = true, signedIn: Bool = true) -> ComposeBlocker? {
        if namesSpace(payload) { return ComposeBlocker(kind: .space, text: "This is in a private space, so it can’t go on Bluesky.") }
        if !signedIn { return ComposeBlocker(kind: .signedOut, text: "Sign in to post to Bluesky.") }
        if !online { return ComposeBlocker(kind: .offline, text: "You’re offline. Posting needs a connection.") }
        if JSText.trim(message ?? "").isEmpty, postableMentions(mentions).isEmpty {
            return ComposeBlocker(kind: .empty, text: "Write something to post.")
        }
        return overWords(draftBudget(message, mentions: mentions), mentions: mentions).map { ComposeBlocker(kind: .over, text: $0) }
    }

    /// What VoiceOver is told once, when Post starts to wait: worded so it
    /// doesn't change with every key. Nothing for an empty draft.
    public static func blockerAnnouncement(_ b: ComposeBlocker?) -> String {
        guard let b, b.kind != .empty else { return "" }
        return b.kind == .over ? "Too long for a Bluesky post." : b.text
    }

    /// The name the privacy sentence gives a tracker off your profile: nil
    /// with no tracker, for one in a space (refused outright) and for a public
    /// one, `""` for an unnamed one. `visibility` is a draft's, which stands in
    /// for the saved one before it is saved.
    public static func offProfileName(_ t: TrackerRef?, visibility: String? = nil) -> String? {
        guard let t, !ShareText.inSpace(space: t.space, uri: t.uri) else { return nil }
        let draft = visibility.flatMap { $0 == "public" || $0 == "unlisted" ? JSONValue.string($0) : nil }
        if Units.isString(draft ?? t.value["visibility"], "public") { return nil }
        return JSText.trim(Analytics.truthyString(t.value["name"]) ?? "")
    }

    /// The composer's one privacy sentence, the first that applies: what a
    /// summary or a board left out, a tracker off your profile, the people
    /// told, else that anyone can see it.
    public static func composerPrivacy(payload: SharePayload?, mentions: [ComposeMention] = [], offProfile: String? = nil) -> String {
        if payload?.omittedAll == true { return "Bluesky posts are public, so your answers are left out." }
        let left = (payload?.omitted ?? []).filter { !$0.isEmpty }
        if left.count > 3 { return "Bluesky posts are public, so \(left.count) trackers that aren’t public are left out." }
        if let last = left.last {
            let names = left.count == 1 ? last : "\(left.dropLast().joined(separator: ", ")) and \(last)"
            return "Bluesky posts are public, so \(names) \(left.count == 1 ? "is" : "are") left out."
        }
        if let offProfile {
            let name = JSText.trim(offProfile)
            return "\(name.isEmpty ? "This tracker" : name) is off your profile, but this post is public on Bluesky."
        }
        let people = postableMentions(mentions)
        if people.count == 1 { return "Bluesky posts are public, and @\(people[0].handle ?? "") is told." }
        if !people.isEmpty { return "Bluesky posts are public, and the people you mention are told." }
        return "Bluesky posts are public: anyone can see this one."
    }

    private static func possessive(_ name: String?) -> String {
        let n = JSText.trim(name ?? "")
        return n.isEmpty ? "this tracker’s" : "\(n)’s"
    }

    /// The first auto-share preview's one sentence: posting it is the consent.
    public static func firstRunLine(_ name: String?) -> String {
        "Post this one, and \(possessive(name)) later posts go out without asking."
    }

    /// What skipping that preview says.
    public static func notNowWords(_ name: String?) -> String {
        "Not posted. You’ll see \(possessive(name)) next post before it goes out."
    }

    /// The words under a tracker's "Post to Bluesky as you log".
    public static func autoShareWords(enabled: Bool = false, offProfile: Bool = false) -> String {
        let place = offProfile ? "Public on Bluesky, though this tracker is off your profile."
            : enabled ? "Public, on your Bluesky account." : "Public, on your own Bluesky account."
        return enabled ? "\(place) Until you post the first one, each opens for you to check." : place
    }

    /// What Copy link says it copied.
    public static func copiedWords(_ p: SharePayload?) -> String {
        switch p?.kind {
        case .challenge: "Challenge link copied"
        case .invite: "Invite link copied"
        case .log, nil: "Link copied"
        }
    }

    /// Has the draft moved from what the payload opened with, so that leaving
    /// would lose it?
    public static func draftChanged(_ p: SharePayload?, message: String?, mentions: [ComposeMention]) -> Bool {
        guard let p else { return false }
        if !JSText.utf8Equal(message ?? "", p.message) { return true }
        let opened = (p.mentions ?? []).map(\.did).filter { !$0.isEmpty }
        let now = mentions.compactMap(\.did).filter { !$0.isEmpty }
        return !opened.elementsEqual(now, by: JSText.utf8Equal)
    }
}
