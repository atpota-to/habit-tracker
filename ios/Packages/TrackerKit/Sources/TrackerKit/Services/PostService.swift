import Foundation
import Synchronization

// services/postService.js (03 §2.8.4, §3.8): posting to Bluesky.
//
// The value types come first: `Mention`, which 06's sharing and challenge
// drafts name (unit 2w), and `ComposedPost` and `PostResult`, which the
// store's `StoreServices.sendComposedPost` names (unit 3i, 00 §3.7). Then
// the service itself (unit 3d, K3.2): `PostService`.
//
// A post is written to the account's own repo with `putRecord` at a TID of
// its own, never through the outbox: the outbox coalesces by key and
// retries on its own, and a feed post retried blindly would be posted
// twice. A retry with the same key overwrites the one post instead. The
// caller awaits the answer and says how it went.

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

/// Why `createBskyPost` refused to post, before anything was sent. The
/// description is the JS's message.
public enum PostServiceError: Error, Sendable, Hashable, CustomStringConvertible {
    /// No account to post as: `'not signed in'`.
    case notSignedIn
    /// Nothing to post once the text is trimmed: `'empty post'`.
    case emptyPost

    public var description: String {
        switch self {
        case .notSignedIn: "not signed in"
        case .emptyPost: "empty post"
        }
    }
}

/// Posts to the signed-in account's own Bluesky, through the same agent the
/// rest of the app writes with (the session's scope already allows
/// `app.bsky.*`).
public struct PostService: Sendable {
    /// `BSKY_POST`.
    public static let collection = "app.bsky.feed.post"
    /// `MAX_THUMB_BYTES`: the largest card image uploaded, comfortably under
    /// a PDS's blob limit of about 1 MB.
    public static let maxThumbBytes = 976 * 1024
    /// `THUMB_WAIT_MS`: the longest a post waits for its card image. A slow
    /// or missing OG image never holds a post back longer than this.
    public static let thumbWait: Duration = .seconds(5)

    public let agent: any RepoAgent
    /// What the card image is fetched through.
    public let transport: any HTTPTransport
    public let ids: any IDSource
    public let clock: any StoreClock
    /// The timers the card image's wait is kept by: the main queue's, or a
    /// test's (00 §6.4 pitfall 47: a timeout is a timer, not a sleeping
    /// task). Made on the main actor for each wait.
    let timers: @MainActor @Sendable () -> any StoreTimers

    public init(agent: any RepoAgent, transport: any HTTPTransport, ids: any IDSource, clock: any StoreClock) {
        self.init(agent: agent, transport: transport, ids: ids, clock: clock, timers: { SystemStoreTimers() })
    }

    /// The same with timers of the caller's: a test's, which only it moves.
    init(agent: any RepoAgent, transport: any HTTPTransport, ids: any IDSource, clock: any StoreClock,
         timers: @escaping @MainActor @Sendable () -> any StoreTimers) {
        self.agent = agent
        self.transport = transport
        self.ids = ids
        self.clock = clock
        self.timers = timers
    }

    /// postService.js#createBskyPost: one post of `text` (trimmed), put at
    /// a fresh TID of the account's repo. The record is `$type`, `text`,
    /// `createdAt` (now) and `langs` (`["en"]` when there are none), with
    /// `facets` when there are any and `embed` when there is one.
    ///
    /// The answer's `uri` is the one the PDS gave, else the one built from
    /// the DID and the key; its `cid` the one the PDS gave, if any.
    ///
    /// - Throws: `PostServiceError.notSignedIn` for an empty `did` and
    ///   `.emptyPost` for a text that is only whitespace, both before
    ///   anything is sent; else what the put throws.
    public func createBskyPost(did: String, text: String, facets: [Facet]? = nil, embed: JSONObject? = nil,
                               langs: [String]? = nil) async throws -> PostResult {
        guard !did.isEmpty else { throw PostServiceError.notSignedIn }
        let body = JSText.trim(text)
        guard !body.isEmpty else { throw PostServiceError.emptyPost }
        let rkey = ids.tid()
        var record: JSONObject = [
            "$type": .string(Self.collection),
            "text": .string(body),
            "createdAt": .string(ISOTime.string(clock.now())),
            "langs": .array((langs.flatMap { $0.isEmpty ? nil : $0 } ?? ["en"]).map(JSONValue.string)),
        ]
        if let facets, !facets.isEmpty { record["facets"] = .array(facets.map(\.json)) }
        if let embed { record["embed"] = .object(embed) }
        let written = try await agent.putRecord(repo: did, collection: Self.collection, rkey: rkey, record: record)
        return PostResult(uri: written.uri ?? buildAtUri(did: did, collection: Self.collection, rkey: rkey), cid: written.cid, rkey: rkey)
    }

    /// postService.js#sendComposedPost: a post from what the composer
    /// holds. The message is trimmed and clamped (`RichText.clampPostText`)
    /// to what the mention line leaves, at least 60 code points; the
    /// mentions with a DID and a handle follow it on a line of their own,
    /// `@a @b`, each a facet over exactly its `@handle`, at UTF-8 byte
    /// offsets (the spaces between are plain text). The room the line
    /// takes is counted as `RichText.postBudget` counts it, so a message
    /// the composer accepts is never cut.
    ///
    /// When there is an `ogImageUrl` and the card (`embed.external`) has no
    /// thumb yet, the OG image is fetched and uploaded as the card's thumb,
    /// for at most `thumbWait`: a slow image is left behind (its upload is
    /// not stopped, as the JS's is not), and any failure means no thumb.
    ///
    /// - Throws: what `createBskyPost` throws, after the image's wait.
    public func sendComposedPost(did: String, post: ComposedPost) async throws -> PostResult {
        let clean = post.mentions.filter { !$0.did.isEmpty && !$0.handle.isEmpty }
        // The mention line as RichText.postBudget counts it: two for the line break, each handle and two more.
        let reserve = clean.isEmpty ? 0 : 2 + clean.reduce(0) { $0 + JSText.utf16Count($1.handle) + 2 }
        let body = RichText.clampPostText(JSText.trim(post.message), max: max(60, 300 - reserve))
        var segments: [RichSegment] = []
        if clean.isEmpty {
            segments.append(.plain(body))
        } else {
            segments.append(.plain(body.isEmpty ? "" : body + "\n\n"))
            for (place, mention) in clean.enumerated() {
                if place > 0 { segments.append(.plain(" ")) }
                segments.append(.rich(text: "@" + mention.handle, mention: mention.did))
            }
        }
        let rich = RichText.buildRichText(segments)
        var embed = post.embed
        if let url = post.ogImageUrl, let card = post.embed, let external = card["external"], jsTruthy(external),
           !jsTruthy(external.objectValue?["thumb"]), let thumb = await thumb(from: url) {
            // `{ ...embed, external: { ...embed.external, thumb } }`
            var spread = Self.spread(external)
            spread["thumb"] = thumb
            var next = card
            next["external"] = .object(spread)
            embed = next
        }
        return try await createBskyPost(did: did, text: rich.text, facets: rich.facets, embed: embed, langs: post.langs)
    }

    // MARK: The card's image

    /// `Promise.race([uploadImageFromUrl(url), wait(THUMB_WAIT_MS) → null])`:
    /// the upload's answer if it comes within `thumbWait`, else nil. The
    /// upload is left to finish on its own when the wait ends first.
    func thumb(from url: URL) async -> JSONValue? {
        let race = ThumbRace()
        let timers = self.timers
        let wait = Self.thumbWait
        return await withCheckedContinuation { continuation in
            race.begin(continuation)
            Task { race.answer(await uploadImageFromUrl(url)) }
            Task { @MainActor in race.arm(timers().after(wait) { race.answer(nil) }) }
        }
    }

    /// postService.js#uploadImageFromUrl: the OG image fetched and uploaded
    /// as a blob, for a card's thumb. The blob reference, or nil for any
    /// failure: an answer that is not ok, a type that is not `image/…` (none
    /// is read as `image/png`), no bytes or more than `maxThumbBytes`, a
    /// failed fetch or upload, or an upload that answers no blob.
    func uploadImageFromUrl(_ url: URL) async -> JSONValue? {
        do {
            let response = try await transport.send(HTTPRequest(method: .GET, url: url))
            guard response.ok else { return nil }
            let type = response.header("content-type").flatMap { $0.isEmpty ? nil : $0 } ?? "image/png"
            // `/^image\//`: by code unit, case and all.
            guard type.utf8.starts(with: "image/".utf8) else { return nil }
            let bytes = response.body
            guard !bytes.isEmpty, bytes.count <= Self.maxThumbBytes else { return nil }
            let uploaded = try await agent.uploadBlob(bytes, encoding: type)
            // `up?.data?.blob || null`
            guard let blob = uploaded.objectValue?["blob"], jsTruthy(blob) else { return nil }
            return blob
        } catch {
            return nil
        }
    }

    /// `{ ...value }`: an object's members; a list's items under their
    /// indexes; a string's UTF-16 units under theirs (a unit that is half a
    /// pair becomes U+FFFD, which a Swift string must); nothing of a number
    /// or a boolean.
    static func spread(_ value: JSONValue) -> JSONObject {
        switch value {
        case .object(let members):
            return members
        case .array(let items):
            var out = JSONObject(minimumCapacity: items.count)
            for (index, item) in items.enumerated() { out[String(index)] = item }
            return out
        case .string(let text):
            var out = JSONObject()
            for (index, unit) in text.utf16.enumerated() { out[String(index)] = .string(String(decoding: [unit], as: UTF16.self)) }
            return out
        case .null, .bool, .int, .double:
            return [:]
        }
    }
}

/// The two sides of the card image's race, settled by whichever answers
/// first: the upload, or the timer with nil. The other's answer is
/// dropped, and a timer the upload beat is cancelled.
private final class ThumbRace: Sendable {
    private struct State {
        var continuation: CheckedContinuation<JSONValue?, Never>?
        var settled = false
        var timer: StoreTimer?
    }

    private let state = Mutex(State())

    func begin(_ continuation: CheckedContinuation<JSONValue?, Never>) {
        state.withLock { $0.continuation = continuation }
    }

    /// The first answer resumes the waiting post; a later one does nothing.
    func answer(_ thumb: JSONValue?) {
        let (continuation, timer) = state.withLock { held -> (CheckedContinuation<JSONValue?, Never>?, StoreTimer?) in
            guard !held.settled else { return (nil, nil) }
            held.settled = true
            defer {
                held.continuation = nil
                held.timer = nil
            }
            return (held.continuation, held.timer)
        }
        continuation?.resume(returning: thumb)
        if let timer { Task { @MainActor in timer.cancel() } }
    }

    /// Keeps the timer, so the upload can cancel it; cancels it at once
    /// when the upload has already answered.
    @MainActor func arm(_ timer: StoreTimer) {
        let settled = state.withLock { held -> Bool in
            if !held.settled { held.timer = timer }
            return held.settled
        }
        if settled { timer.cancel() }
    }
}
