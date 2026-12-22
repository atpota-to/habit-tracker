// The Bluesky composer's state (docs/ios/port/11-screens-home-checkin.md
// §2.9; `src/hooks/useBskyCompose.js`, `src/app/Composer.jsx`): the draft one
// payload opened, who it mentions, whether Post can go and what each way out
// of the sheet says. `ShareCompose` has the rules and the words; the view
// model looks up the handles, posts and shows the toasts.
//
// A tracker's first auto-share opens here as a preview, and only posting it is
// the consent: every other way out records nothing, so the next one is
// previewed again.

import Foundation

public struct ComposerState: Sendable, Hashable {
    /// Where the account and the network stand.
    public struct Reading: Sendable, Hashable {
        /// The tracker the post is about: the payload's `trackerUri`, else its
        /// `subject` (a settings preview). nil when it names none.
        public var tracker: TrackerRef?
        public var online: Bool
        /// Signed in, and not to a session the backend has ended.
        public var signedIn: Bool

        public init(tracker: TrackerRef? = nil, online: Bool, signedIn: Bool) {
            self.tracker = tracker
            self.online = online
            self.signedIn = signedIn
        }
    }

    /// What takes focus once a chip has gone: another's remove button, or the
    /// message.
    public enum Focus: Sendable, Hashable {
        case mention(did: String)
        case message
    }

    /// The post is out: the sheet closes.
    public struct Posted: Sendable, Hashable {
        /// `markTrackerShared`, whatever opened the composer.
        public let markShared: String?
        /// "View"'s address; nil shows the toast without it.
        public let url: String?
    }

    /// The preview was closed without posting: the toast, for `notNowSeconds`,
    /// with "Turn off" for that tracker.
    public struct NotNow: Sendable, Hashable {
        public let words: String
        public let trackerUri: String
        /// "Run won’t post to Bluesky.", once it is turned off.
        public let turnedOff: String
    }

    /// Nothing to post, or something in a private space: the sheet closes
    /// before it draws, saying `words` when there are any.
    public struct Refusal: Sendable, Hashable {
        public let words: String?
    }

    public static let title = "Post to Bluesky"
    public static let sharedWords = "Shared to Bluesky"
    public static let sharedSeconds = 6.0
    public static let notNowSeconds = 8.0
    public static let copyFailedWords = "Couldn’t copy the link"
    static let failedWords = "That didn’t post. Your message is still here, so you can try again."

    /// What it opened with.
    public private(set) var payload: SharePayload
    public var message: String
    public private(set) var mentions: [ComposeMention]
    public private(set) var isPosting = false
    /// Why the last post didn’t go, `""` for none.
    public private(set) var error = ""
    /// Posted, or its preview answered: closing says nothing more.
    private var isSettled = false

    public init(_ payload: SharePayload) {
        self.payload = payload
        message = payload.message
        mentions = Self.seeded(payload)
    }

    /// Read before the sheet is drawn.
    public static func refusal(_ payload: SharePayload?) -> Refusal? {
        if ShareCompose.namesSpace(payload) { return Refusal(words: "That’s in a private space, so it isn’t posted to Bluesky.") }
        return ShareCompose.isComposable(payload) ? nil : Refusal(words: nil)
    }

    /// Another payload: a different post starts the draft again, the same one
    /// keeps what was typed.
    public mutating func open(_ payload: SharePayload) {
        let same = Self.key(self.payload).elementsEqual(Self.key(payload), by: JSText.utf8Equal)
        self.payload = payload
        guard !same else { return }
        message = payload.message
        mentions = Self.seeded(payload)
        isPosting = false
        error = ""
    }

    /// `seed`: what makes two payloads the same post.
    private static func key(_ p: SharePayload) -> [String] {
        [p.kind.rawValue, p.message, p.link, p.trackerUri ?? ""] + (p.mentions ?? []).map(\.did)
    }

    private static func seeded(_ p: SharePayload) -> [ComposeMention] {
        (p.mentions ?? []).filter { !$0.did.isEmpty }.map {
            ComposeMention(did: $0.did, handle: RichText.withoutLeading("@", $0.handle), status: $0.handle.isEmpty ? .finding : .ok)
        }
    }

    // MARK: Who it mentions

    /// The DIDs whose handles are still to look up.
    public var finding: [String] { mentions.filter { $0.status == .finding }.compactMap(\.did) }

    /// A look-up answered; nil when no handle was found.
    public mutating func found(_ did: String, handle: String?) {
        for i in mentions.indices where mentions[i].did == did && mentions[i].status == .finding {
            mentions[i].handle = handle ?? ""
            mentions[i].status = (handle ?? "").isEmpty ? .missing : .ok
        }
    }

    /// Takes a mention out of the post. The next one's button takes focus,
    /// else the one before, else the message.
    public mutating func remove(_ did: String) -> Focus {
        guard !isPosting, let i = mentions.firstIndex(where: { $0.did == did }) else { return .message }
        mentions.removeAll { $0.did == did }
        let next = mentions.indices.contains(i) ? mentions[i] : mentions.last
        return next?.did.map { .mention(did: $0) } ?? .message
    }

    // MARK: What it says

    /// A tracker's first auto-share, shown before any goes out by itself.
    public var isFirstRun: Bool { payload.firstRun == true && previewed != nil }
    private var previewed: String? { payload.trackerUri.flatMap { $0.isEmpty ? nil : $0 } }

    /// "Post this one, and Run’s later posts go out without asking."
    public func detail(_ r: Reading) -> String? { isFirstRun ? ShareCompose.firstRunLine(Self.name(r)) : nil }
    public var cancelLabel: String { isFirstRun ? "Not now" : "Cancel" }

    public var budget: DraftBudget { ShareCompose.draftBudget(message, mentions: mentions) }
    /// "275 left"; nil once it is over, when `overWords` is the field's error.
    public var budgetWords: String? { ShareCompose.budgetWords(budget, mentions: mentions) }
    public var overWords: String? { ShareCompose.overWords(budget, mentions: mentions) }

    /// The link card's host.
    public var linkHost: String {
        payload.link.isEmpty ? (payload.embed?.uri).map(RichText.hostOf) ?? "" : RichText.hostOf(payload.link)
    }

    public func privacy(_ r: Reading) -> String {
        ShareCompose.composerPrivacy(payload: payload, mentions: mentions,
                                     offProfile: ShareCompose.offProfileName(r.tracker, visibility: payload.visibility))
    }

    /// Why Post waits, nil when it can go.
    public func blocker(_ r: Reading) -> ComposeBlocker? {
        ShareCompose.composeBlocker(payload: payload, message: message, mentions: mentions, online: r.online, signedIn: r.signedIn)
    }

    /// The same as a line by Post; too long is the field's error instead.
    public func reason(_ r: Reading) -> String {
        blocker(r).flatMap { $0.kind == .over ? nil : $0.text } ?? ""
    }

    /// The draft has moved from what it opened with, so leaving would lose it.
    public var isDirty: Bool { ShareCompose.draftChanged(payload, message: message, mentions: mentions) }

    // MARK: The ways out

    /// Post is pressed: what `PostService.sendComposedPost` takes, nil while it
    /// waits. `posted` or `failed` follows.
    public mutating func post(_ r: Reading) -> ComposedPost? {
        guard !isPosting, blocker(r) == nil else { return nil }
        isPosting = true
        error = ""
        return ComposedPost(message: message, mentions: ShareCompose.postableMentions(mentions).map {
            Mention(did: $0.did ?? "", handle: $0.handle ?? "")
        }, embed: payload.embed?.json, ogImageUrl: URL(string: payload.ogImageUrl))
    }

    /// It went out, at `uri`.
    public mutating func posted(_ uri: String?, handle: String?) -> Posted {
        isPosting = false
        isSettled = true
        return Posted(markShared: previewed, url: ShareCompose.bskyPostUrl(uri, handle: handle))
    }

    /// It didn’t: the draft stays.
    public mutating func failed() {
        isPosting = false
        error = Self.failedWords
    }

    /// The button beside Post, a swipe down, Esc: one answer. Never while a
    /// post is on its way (the sheet stays up). A preview’s says so, once.
    public mutating func close(_ r: Reading) -> NotNow? {
        guard !isPosting, !isSettled, isFirstRun, let uri = previewed else { return nil }
        isSettled = true
        let name = Self.name(r)
        return NotNow(words: ShareCompose.notNowWords(name), trackerUri: uri,
                      turnedOff: "\(name.isEmpty ? "This tracker" : name) won’t post to Bluesky.")
    }

    private static func name(_ r: Reading) -> String { JSText.trim(Analytics.truthyString(r.tracker?.value["name"]) ?? "") }
}
