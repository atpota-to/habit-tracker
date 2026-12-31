// Posts to Bluesky (docs/ios/port/00-conventions.md §3.7; 03-services.md
// §2.8.4, §3.8; `src/services/postService.js`): what the composer hands over,
// and the service that sends it.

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
    /// The post's key, for one that may be tried again: at the same key it can
    /// never be there twice. nil makes one.
    public var rkey: String?

    public init(message: String, mentions: [Mention] = [], embed: JSONObject? = nil, ogImageUrl: URL? = nil,
                langs: [String]? = nil, rkey: String? = nil) {
        self.message = message
        self.mentions = mentions
        self.embed = embed
        self.ogImageUrl = ogImageUrl
        self.langs = langs
        self.rkey = rkey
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

/// Writes posts to the signed-in account's own Bluesky.
///
/// A post never goes through the outbox, which keeps one write per record and
/// tries it again by itself: every post is a record of its own, and trying
/// one again could post it twice. The key is made here, unless the caller
/// keeps one to try again with (`ShareLedger.Waiting`), and the post put at
/// it, so the caller waits for the answer and says how it went.
public struct PostService: Sendable {
    public static let collection = "app.bsky.feed.post"
    /// A host takes about 1 MB.
    public static let maxThumbBytes = 976 * 1024
    /// A card's picture never holds a post back longer than this.
    public static let thumbWait: Duration = .seconds(5)

    private let agent: any RepoAgent
    private let transport: any HTTPTransport
    private let ids: any IDSource
    private let clock: any StoreClock
    private let wait: Duration

    public init(agent: any RepoAgent, transport: any HTTPTransport, ids: any IDSource, clock: any StoreClock) {
        self.init(agent: agent, transport: transport, ids: ids, clock: clock, thumbWait: Self.thumbWait)
    }

    /// For tests: a shorter wait for the picture.
    init(agent: any RepoAgent, transport: any HTTPTransport, ids: any IDSource, clock: any StoreClock, thumbWait: Duration) {
        self.agent = agent
        self.transport = transport
        self.ids = ids
        self.clock = clock
        wait = thumbWait
    }

    /// One post, at `rkey` when one is given. `embed` is as the record stores
    /// it.
    public func createBskyPost(did: String, text: String, facets: [Facet]? = nil, embed: JSONObject? = nil,
                               langs: [String]? = nil, rkey: String? = nil) async throws -> PostResult {
        guard !did.isEmpty else { throw Self.refused("not signed in") }
        let body = JSText.trim(text)
        guard !body.isEmpty else { throw Self.refused("empty post") }
        let rkey = rkey ?? ids.tid()
        let langs = langs.flatMap { $0.isEmpty ? nil : $0 } ?? ["en"]
        var record: JSONObject = [
            "$type": .string(Self.collection), "text": .string(body), "createdAt": .string(ISOTime.string(clock.now())),
            "langs": .array(langs.map(JSONValue.string)),
        ]
        if let facets, !facets.isEmpty { record["facets"] = .array(facets.map { .object($0.json) }) }
        if let embed { record["embed"] = .object(embed) }
        let written = try await agent.putRecord(repo: did, collection: Self.collection, rkey: rkey, record: record)
        return PostResult(uri: written.uri.flatMap { $0.isEmpty ? nil : $0 } ?? buildAtUri(did: did, collection: Self.collection, rkey: rkey),
                          cid: written.cid, rkey: rkey)
    }

    /// The composer's post: its words, cut only when the mentions leave no
    /// room, then a line of mentions, each its own facet. The card's picture is
    /// fetched and uploaded when it can be; a post goes without it otherwise.
    public func sendComposedPost(did: String, post: ComposedPost) async throws -> PostResult {
        let mentions = post.mentions.filter { !$0.did.isEmpty && !$0.handle.isEmpty }
        let most = RichText.postMaxGraphemes
        // The line as `RichText.postBudget` counts it, so what the composer takes is never cut.
        let line = mentions.isEmpty ? 0 : 2 + mentions.reduce(0) { $0 + JSText.utf16Count($1.handle) + 2 }
        let body = RichText.clampPostText(JSText.trim(post.message), max: max(60, most - line))
        var segments: [RichSegment] = [.plain(mentions.isEmpty || body.isEmpty ? body : "\(body)\n\n")]
        for (i, m) in mentions.enumerated() {
            if i > 0 { segments.append(.plain(" ")) }
            segments.append(.rich(text: "@\(m.handle)", mention: m.did))
        }
        let rich = RichText.buildRichText(segments)
        return try await createBskyPost(did: did, text: rich.text, facets: rich.facets,
                                        embed: await withThumb(post.embed, from: post.ogImageUrl), langs: post.langs,
                                        rkey: post.rkey)
    }

    // MARK: The card's picture

    private func withThumb(_ embed: JSONObject?, from url: URL?) async -> JSONObject? {
        guard let url, var external = embed?["external"]?.objectValue, !jsTruthy(external["thumb"]),
              let thumb = await uploadedInTime(url) else { return embed }
        external["thumb"] = thumb
        return embed?.merging(["external": .object(external)]) { $1 }
    }

    /// The picture as the host keeps it; nil when it isn't there in time.
    private func uploadedInTime(_ url: URL) async -> JSONValue? {
        await withTaskGroup(of: JSONValue?.self) { group in
            group.addTask { await upload(url) }
            group.addTask { [wait] in
                try? await Task.sleep(for: wait)
                return nil
            }
            defer { group.cancelAll() }
            return await group.next() ?? nil
        }
    }

    private func upload(_ url: URL) async -> JSONValue? {
        guard let answer = try? await transport.send(HTTPRequest(method: .GET, url: url)), answer.ok else { return nil }
        let type = answer.header("content-type").flatMap { $0.isEmpty ? nil : $0 } ?? "image/png"
        guard type.hasPrefix("image/"), !answer.body.isEmpty, answer.body.count <= Self.maxThumbBytes else { return nil }
        let blob = (try? await agent.uploadBlob(answer.body, encoding: type))?.objectValue?["blob"]
        return jsTruthy(blob) ? blob : nil
    }

    /// Nothing was sent.
    private static func refused(_ message: String) -> XRPCError {
        XRPCError(status: nil, code: nil, message: message)
    }
}
