import Foundation
import Testing
@testable import TrackerKit

/// services/postService.js over a repo kept in memory (`FakeRepoAgent`) and
/// a scripted network (`MockTransport`, for the OG image): 03 §5.8's
/// vectors, which hold scripts/check-sharing.mjs's two post checks, and
/// `Mention`, which unit 2w declared ahead of the service (00 §3.7). The
/// card image's five seconds are kept by `ManualStoreTimers`, which only a
/// test moves. The differential cases at the foot run the service against
/// `js-services-post.json`, the web's own module over a script.
@Suite struct PostServiceTests {
    private static let mira = Mention(did: "did:plc:mira", handle: "mira.test")
    private static let jonas = Mention(did: "did:plc:jonas", handle: "jonas.test")
    static let did = "did:plc:x"
    static let tid = "3kaaaaaaaaaa2"
    static let put = "com.atproto.repo.putRecord"
    /// 2026-10-18T19:20:00.000Z.
    static let clock = FixedStoreClock(now: Date(timeIntervalSince1970: 1_792_351_200), timeZone: TimeZone(identifier: "Europe/London")!,
                                       locale: Locale(identifier: "en_US"))
    static let og = URL(string: "https://app.test/api/og?kind=log&title=Run")!
    static let card: JSONObject = [
        "$type": "app.bsky.embed.external",
        "external": ["uri": "https://app.test/s?kind=log", "title": "Run · [App name]", "description": "5 km"],
    ]

    /// A service whose card-image wait never ends unless `timers` is moved.
    static func service(_ agent: any RepoAgent, _ transport: MockTransport = MockTransport(), tids: [String] = [tid],
                        timers: ManualStoreTimers? = nil) -> PostService {
        PostService(agent: agent, transport: transport, ids: SequenceIDSource(tids), clock: clock, timers: { timers ?? ManualStoreTimers() })
    }

    /// The record the agent was last asked to put.
    static func posted(_ agent: FakeRepoAgent) throws -> JSONObject {
        try #require(agent.calls(of: put).last?.input?["record"]?.objectValue)
    }

    /// An image answer of `size` bytes.
    static func image(_ type: String?, size: Int, status: Int = 200) -> HTTPResponse {
        HTTPResponse(status: status, headers: type.map { ["Content-Type": $0] } ?? [:], body: Data(count: size))
    }

    // MARK: Mention (00 §3.7)

    /// 06's `ChallengeDraft` and `SharePayload` are `Hashable` and hold a
    /// list of these, which is why 00 §3.7 adds `Hashable` to 03's.
    @Test func mentionsCompareAndHash() {
        #expect(Self.mira == Mention(did: "did:plc:mira", handle: "mira.test"))
        #expect(Self.mira != Self.jonas)
        #expect(Self.mira != Mention(did: "did:plc:mira", handle: "mira.bsky.social"))
        #expect(Set([Self.mira, Self.jonas, Self.mira]) == [Self.mira, Self.jonas])
        #expect([[Self.mira, Self.jonas]: 1][[Self.mira, Self.jonas]] == 1)
    }

    /// §5.8's two mentions, as the JS holds them: `{ did, handle }`.
    @Test func asJSONAMentionIsItsDidAndItsHandle() throws {
        let text = Data(#"[{"did":"did:plc:mira","handle":"mira.test"},{"did":"did:plc:jonas","handle":"jonas.test"}]"#.utf8)
        #expect(try JSONDecoder().decode([Mention].self, from: text) == [Self.mira, Self.jonas])
        #expect(try TrackerJSON.decode(JSONEncoder().encode(Self.mira)) == ["did": "did:plc:mira", "handle": "mira.test"])
        // A mention is whole or it is not one: half of one is not read.
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Mention.self, from: Data(#"{"did":"did:plc:x"}"#.utf8)) }
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Mention.self, from: Data(#"{"handle":"x.test"}"#.utf8)) }
    }

    // MARK: The composed post (03 §5.8)

    /// The mention with no handle is dropped; the others follow the trimmed
    /// message on a line of their own, each a facet over its `@handle`.
    @Test func mentionsBecomeFacetsAtUTF8ByteOffsets() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let result = try await Self.service(agent).sendComposedPost(did: Self.did, post: ComposedPost(
            message: "  Join me 🏃🏽‍♀️ go  ", mentions: [Self.mira, Self.jonas, Mention(did: "did:plc:x", handle: "")]))
        let input = try #require(agent.calls(of: Self.put).first?.input)
        #expect(input["collection"] == "app.bsky.feed.post")
        #expect(input["repo"] == .string(Self.did))
        let rkey = try #require(input["rkey"]?.stringValue)
        #expect(rkey == Self.tid && rkey.utf8.count == 13)
        let record = try Self.posted(agent)
        #expect(record["text"] == "Join me 🏃🏽‍♀️ go\n\n@mira.test @jonas.test")
        #expect(record["facets"] == [
            ["index": ["byteStart": 30, "byteEnd": 40], "features": [["$type": "app.bsky.richtext.facet#mention", "did": "did:plc:mira"]]],
            ["index": ["byteStart": 41, "byteEnd": 52], "features": [["$type": "app.bsky.richtext.facet#mention", "did": "did:plc:jonas"]]],
        ])
        #expect(record["langs"] == ["en"])
        #expect(RichText.utf8Len("Join me 🏃🏽‍♀️ go\n\n") == 30 && RichText.utf8Len("🏃🏽‍♀️") == 17)
        // The post's address comes back.
        #expect(result == PostResult(uri: "at://\(Self.did)/app.bsky.feed.post/\(rkey)", cid: "bafyfake1", rkey: rkey))
    }

    /// Each facet decodes back, as a UTF-8 slice of the text, to exactly
    /// its `@handle`; the first starts at the message's bytes and the line
    /// break's (check-sharing: "the first offset counts bytes, not code
    /// units").
    @Test func eachFacetSpansExactlyItsHandle() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let message = "Come compete for the most km. 🏃🏽‍♀️ go"
        _ = try await Self.service(agent).sendComposedPost(did: Self.did, post: ComposedPost(message: message, mentions: [Self.mira, Self.jonas]))
        let record = try Self.posted(agent)
        let text = try #require(record["text"]?.stringValue)
        #expect(text.hasPrefix(message) && text.hasSuffix("\n\n@mira.test @jonas.test"))
        let bytes = Array(text.utf8)
        let facets = try #require(record["facets"]?.arrayValue?.compactMap(Facet.init(json:)))
        #expect(facets.count == 2)
        #expect(facets.map { String(decoding: bytes[$0.byteStart..<$0.byteEnd], as: UTF8.self) } == ["@mira.test", "@jonas.test"])
        #expect(facets.first?.byteStart == RichText.utf8Len(message + "\n\n"))
        #expect(facets.map(\.features) == [[.mention(did: "did:plc:mira")], [.mention(did: "did:plc:jonas")]])
    }

    /// A post with nothing but its text has exactly the four keys.
    @Test func aBarePostIsItsTypeTextTimeAndLanguages() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        _ = try await Self.service(agent).sendComposedPost(did: Self.did, post: ComposedPost(message: "Hello world"))
        let record = try Self.posted(agent)
        #expect(Set(record.keys) == ["$type", "text", "createdAt", "langs"])
        #expect(record == ["$type": "app.bsky.feed.post", "text": "Hello world", "createdAt": "2026-10-18T19:20:00.000Z", "langs": ["en"]])
        // Languages given are kept; none given is English.
        _ = try await Self.service(agent).sendComposedPost(did: Self.did, post: ComposedPost(message: "Bonjour", langs: ["fr", "en"]))
        #expect(try Self.posted(agent)["langs"] == ["fr", "en"])
        _ = try await Self.service(agent).sendComposedPost(did: Self.did, post: ComposedPost(message: "Hi", langs: []))
        #expect(try Self.posted(agent)["langs"] == ["en"])
    }

    /// Two mentions take `2 + 11 + 12 = 25` of the 300, so the message is
    /// clamped at 275 code points.
    @Test func theMentionLineIsReservedAsTheBudgetCountsIt() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        _ = try await Self.service(agent).sendComposedPost(did: Self.did, post: ComposedPost(message: String(repeating: "x", count: 400),
                                                                                                mentions: [Self.mira, Self.jonas]))
        let text = try #require(try Self.posted(agent)["text"]?.stringValue)
        #expect(text == String(repeating: "x", count: 274) + "…\n\n@mira.test @jonas.test")
        #expect(RichText.postBudget("", mentionHandles: ["mira.test", "jonas.test"]).used == 25)
        #expect(RichText.clampPostText(String(repeating: "x", count: 400), max: 275) == String(repeating: "x", count: 274) + "…")
    }

    /// However many mentions there are, the message keeps 60 code points.
    @Test func theMessageKeepsSixtyWhateverTheMentionsTake() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let long = Mention(did: "did:plc:long", handle: "a-very-long-handle-for-the-budget.bsky.social")
        _ = try await Self.service(agent).sendComposedPost(did: Self.did, post: ComposedPost(message: String(repeating: "m", count: 100),
                                                                                                mentions: Array(repeating: long, count: 6)))
        let text = try #require(try Self.posted(agent)["text"]?.stringValue)
        #expect(text.hasPrefix(String(repeating: "m", count: 59) + "…\n\n@a-very-long"))
        #expect(RichText.postBudget("", mentionHandles: Array(repeating: long.handle, count: 6)).used == 284)
    }

    /// check-sharing: a message the composer's budget accepts is posted
    /// whole, and an over-long one is still clamped by the service.
    @Test func aMessageTheBudgetAcceptsIsPostedWhole() async throws {
        let message = String(repeating: "y", count: RichText.postMaxGraphemes - (9 + 2) - 2)
        #expect(JSText.scalars(message).count == 287)
        #expect(RichText.postBudget(message, mentionHandles: ["mira.test"]).left == 0)
        let agent = FakeRepoAgent(did: Self.did)
        _ = try await Self.service(agent).sendComposedPost(did: Self.did, post: ComposedPost(message: message, mentions: [Self.mira]))
        let text = try #require(try Self.posted(agent)["text"]?.stringValue)
        #expect(text.hasPrefix(message) && !text.contains("…"))
        #expect(JSText.scalars(text).count <= RichText.postMaxGraphemes)

        _ = try await Self.service(agent).sendComposedPost(did: Self.did, post: ComposedPost(message: String(repeating: "z", count: 400)))
        let long = try #require(try Self.posted(agent)["text"]?.stringValue)
        #expect(JSText.scalars(long).count <= RichText.postMaxGraphemes)
    }

    /// 06's clamp and budget, as §5.8 lists them for the service.
    @Test func theClampAndTheBudget() {
        let x = RichText.clampPostText(String(repeating: "x", count: 301))
        #expect(x == String(repeating: "x", count: 299) + "…" && JSText.scalars(x).count == 300)
        let words = RichText.clampPostText(String(repeating: "word ", count: 70))
        #expect(JSText.scalars(words).count == 295 && words.hasSuffix("d word word…"))
        #expect(RichText.clampPostText("short") == "short")
        #expect(RichText.postBudget("hi", mentionHandles: ["mira.test"]) == PostBudget(used: 15, left: 285, max: 300))
    }

    // MARK: The card's image (03 §5.8)

    /// A page where the image should be: nothing uploaded, and no thumb.
    @Test func anOGAnswerThatIsNoImageGivesNoThumb() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let transport = MockTransport()
        transport.enqueue(.text(200, "<html></html>", headers: ["Content-Type": "text/html"]))
        _ = try await Self.service(agent, transport).sendComposedPost(did: Self.did, post: ComposedPost(message: "Ran 5k", embed: Self.card, ogImageUrl: Self.og))
        #expect(transport.requests.map(\.url) == [Self.og])
        #expect(transport.requests.first?.method == .GET && transport.requests.first?.headers == [:])
        #expect(agent.calls(of: "uploadBlob").isEmpty)
        #expect(try Self.posted(agent)["embed"] == .object(Self.card))
    }

    /// Larger than a PDS takes: nothing uploaded. Exactly the limit is.
    @Test func anImageTooLargeIsNotUploaded() async throws {
        for (size, uploaded) in [(2 * 1024 * 1024, false), (PostService.maxThumbBytes + 1, false), (PostService.maxThumbBytes, true), (0, false)] {
            let agent = FakeRepoAgent(did: Self.did)
            let transport = MockTransport()
            transport.enqueue(Self.image("image/png", size: size))
            _ = try await Self.service(agent, transport).sendComposedPost(did: Self.did, post: ComposedPost(message: "Ran 5k", embed: Self.card, ogImageUrl: Self.og))
            #expect(agent.calls(of: "uploadBlob").count == (uploaded ? 1 : 0), "\(size) bytes")
            #expect((try Self.posted(agent)["embed"]?.objectValue?["external"]?.objectValue?["thumb"] != nil) == uploaded, "\(size) bytes")
        }
        #expect(PostService.maxThumbBytes == 976 * 1024)
    }

    /// An image: one upload, of its bytes and its type, and the blob as
    /// the card's thumb. The rest of the card is as it was.
    @Test func anImageIsUploadedAsTheCardsThumb() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let transport = MockTransport()
        transport.enqueue(Self.image("image/png", size: 10 * 1024))
        _ = try await Self.service(agent, transport).sendComposedPost(did: Self.did, post: ComposedPost(message: "Ran 5k", embed: Self.card, ogImageUrl: Self.og))
        let uploads = agent.calls(of: "uploadBlob")
        #expect(uploads.count == 1)
        #expect(uploads.first?.encoding == "image/png" && uploads.first?.bytes == Data(count: 10 * 1024))
        var card = Self.card
        card["external"] = ["uri": "https://app.test/s?kind=log", "title": "Run · [App name]", "description": "5 km",
                            "thumb": ["$type": "blob", "ref": ["$link": "bafkfake1"], "mimeType": "image/png", "size": 10240]]
        #expect(try Self.posted(agent)["embed"] == .object(card))
        // With no type the image is read as a PNG.
        let untyped = FakeRepoAgent(did: Self.did)
        let quiet = MockTransport()
        quiet.enqueue(Self.image(nil, size: 3))
        _ = try await Self.service(untyped, quiet).sendComposedPost(did: Self.did, post: ComposedPost(message: "Ran 5k", embed: Self.card, ogImageUrl: Self.og))
        #expect(untyped.calls(of: "uploadBlob").map(\.encoding) == ["image/png"])
    }

    /// 03 §2.8.4's other ways the image fails: an answer that is not ok
    /// (`!res.ok`, an image body or not) and a fetch that throws. Each is
    /// no upload and no thumb, and the post is made all the same.
    @Test func anImageThatFailsToComeGivesNoThumb() async throws {
        let answers: [(String, (MockTransport) -> Void)] = [
            ("404", { $0.enqueue(Self.image("image/png", size: 300, status: 404)) }),
            ("500", { $0.enqueue(.text(500, "Internal Server Error", headers: ["Content-Type": "text/plain"])) }),
            ("an empty 404", { $0.enqueue(.empty(404)) }),
            ("a throw", { $0.enqueue(throwing: URLError(.cannotConnectToHost)) }),
        ]
        for (name, answer) in answers {
            let agent = FakeRepoAgent(did: Self.did)
            let transport = MockTransport()
            answer(transport)
            let result = try await Self.service(agent, transport).sendComposedPost(did: Self.did, post: ComposedPost(message: "Ran 5k", embed: Self.card, ogImageUrl: Self.og))
            #expect(transport.requests.map(\.url) == [Self.og], "\(name)")
            #expect(agent.calls(of: "uploadBlob").isEmpty, "\(name)")
            #expect(agent.calls(of: Self.put).count == 1 && result.rkey == Self.tid, "\(name)")
            #expect(try Self.posted(agent)["embed"] == .object(Self.card), "\(name)")
        }
    }

    /// An empty `content-type` is read as no type (`'' || 'image/png'`):
    /// the image is uploaded as a PNG and is the thumb.
    @Test func anEmptyContentTypeIsReadAsAPNG() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let transport = MockTransport()
        transport.enqueue(Self.image("", size: 300))
        _ = try await Self.service(agent, transport).sendComposedPost(did: Self.did, post: ComposedPost(message: "Ran 5k", embed: Self.card, ogImageUrl: Self.og))
        let uploads = agent.calls(of: "uploadBlob")
        #expect(uploads.map(\.encoding) == ["image/png"] && uploads.first?.bytes == Data(count: 300))
        #expect(try Self.posted(agent)["embed"]?.objectValue?["external"]?.objectValue?["thumb"]?.objectValue?["mimeType"] == "image/png")
    }

    /// A card whose `external` is no object takes the thumb as JS's spread
    /// gives it: a string's units and a list's items under their indexes,
    /// nothing of a number.
    @Test func aThumbIsSpreadIntoAnExternalThatIsNoObject() async throws {
        let thumb: JSONValue = ["$type": "blob", "ref": ["$link": "bafkfake1"], "mimeType": "image/png", "size": 8]
        for (external, spread) in [("ab", ["0": "a", "1": "b", "thumb": thumb]), (["x", ["y": 1]], ["0": "x", "1": ["y": 1], "thumb": thumb]),
                                   (5, ["thumb": thumb])] as [(JSONValue, JSONObject)] {
            let agent = FakeRepoAgent(did: Self.did)
            let transport = MockTransport()
            transport.enqueue(Self.image("image/png", size: 8))
            let card: JSONObject = ["$type": "app.bsky.embed.external", "external": external]
            _ = try await Self.service(agent, transport).sendComposedPost(did: Self.did, post: ComposedPost(message: "Ran 5k", embed: card, ogImageUrl: Self.og))
            #expect(try Self.posted(agent)["embed"] == ["$type": "app.bsky.embed.external", "external": .object(spread)])
        }
        #expect(PostService.spread("é😀") == ["0": "é", "1": "\u{FFFD}", "2": "\u{FFFD}"])
        #expect(PostService.spread(.null).isEmpty && PostService.spread(true).isEmpty)
    }

    /// Through the public init the wait is the main queue's own timer, in
    /// real time. An image that answers at once is the thumb unless the
    /// machine is so busy that the upload takes five seconds to be run (a
    /// whole test run can hold Swift's shared threads that long: pitfall
    /// 47), so either is right here; the post is made either way, once.
    @Test func thePublicServiceTimesTheWaitOnTheMainQueue() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let transport = MockTransport()
        transport.enqueue(Self.image("image/png", size: 16))
        let service = PostService(agent: agent, transport: transport, ids: SequenceIDSource([Self.tid]), clock: Self.clock)
        _ = try await service.sendComposedPost(did: Self.did, post: ComposedPost(message: "Ran 5k", embed: Self.card, ogImageUrl: Self.og))
        #expect(agent.calls(of: Self.put).count == 1)
        let external = try #require(try Self.posted(agent)["embed"]?.objectValue?["external"]?.objectValue)
        let card = try #require(Self.card["external"]?.objectValue)
        #expect(external == card || external["thumb"]?.objectValue?["size"] == 16)
    }

    /// No image address, no card, no external, or a card that has its
    /// thumb already: nothing is fetched.
    @Test func onlyACardWithoutAThumbFetchesTheImage() async throws {
        var thumbed = Self.card
        thumbed["external"] = ["uri": "https://x.test", "thumb": ["$type": "blob"]]
        let posts = [
            ComposedPost(message: "Ran 5k", embed: Self.card),
            ComposedPost(message: "Ran 5k", ogImageUrl: Self.og),
            ComposedPost(message: "Ran 5k", embed: ["$type": "app.bsky.embed.external"], ogImageUrl: Self.og),
            ComposedPost(message: "Ran 5k", embed: ["$type": "app.bsky.embed.external", "external": 0], ogImageUrl: Self.og),
            ComposedPost(message: "Ran 5k", embed: thumbed, ogImageUrl: Self.og),
        ]
        for post in posts {
            let agent = FakeRepoAgent(did: Self.did)
            let transport = MockTransport()
            _ = try await Self.service(agent, transport).sendComposedPost(did: Self.did, post: post)
            #expect(transport.requests.isEmpty)
            #expect(try Self.posted(agent)["embed"] == post.embed.map(JSONValue.object))
        }
    }

    /// An image slower than five seconds: the post goes without a thumb when
    /// the wait ends, and the upload is not stopped (the JS's is not): it
    /// lands later, with nothing waiting for it.
    @MainActor @Test func anImageSlowerThanFiveSecondsIsLeftBehind() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let transport = MockTransport()
        let gate = MockGate()
        transport.enqueue(Self.image("image/png", size: 10 * 1024), after: gate)
        let timers = ManualStoreTimers()
        let service = Self.service(agent, transport, timers: timers)
        let post = Task { try await service.sendComposedPost(did: Self.did, post: ComposedPost(message: "Ran 5k", embed: Self.card, ogImageUrl: Self.og)) }
        #expect(await Self.armed(timers, transport))
        timers.advance(by: .milliseconds(4999))
        #expect(agent.calls(of: Self.put).isEmpty)
        timers.advance(by: .milliseconds(1))
        _ = try await post.value
        #expect(try Self.posted(agent)["embed"] == .object(Self.card))
        #expect(agent.calls(of: "uploadBlob").isEmpty)
        #expect(PostService.thumbWait == .seconds(5))
        // The image comes in after all: it is uploaded, and the post is not changed.
        gate.open()
        #expect(await Self.reach { agent.calls(of: "uploadBlob").count == 1 })
        #expect(agent.calls(of: Self.put).count == 1)
    }

    /// The image within the five seconds: the timer never fires, and is let go.
    @MainActor @Test func anImageWithinFiveSecondsIsTheThumb() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let transport = MockTransport()
        let gate = MockGate()
        transport.enqueue(Self.image("image/jpeg", size: 20), after: gate)
        let timers = ManualStoreTimers()
        let service = Self.service(agent, transport, timers: timers)
        let post = Task { try await service.sendComposedPost(did: Self.did, post: ComposedPost(message: "Ran 5k", embed: Self.card, ogImageUrl: Self.og)) }
        #expect(await Self.armed(timers, transport))
        timers.advance(by: .milliseconds(4999))
        gate.open()
        _ = try await post.value
        #expect(try Self.posted(agent)["embed"]?.objectValue?["external"]?.objectValue?["thumb"]?.objectValue?["mimeType"] == "image/jpeg")
        #expect(await Self.reach { timers.waiting == 0 })
    }

    // MARK: Refusals (03 §5.8)

    @Test func nothingToPostOrNoOneToPostAsIsRefusedBeforeAnythingIsSent() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let service = Self.service(agent)
        await #expect(throws: PostServiceError.emptyPost) { try await service.createBskyPost(did: Self.did, text: "   ") }
        await #expect(throws: PostServiceError.notSignedIn) { try await service.createBskyPost(did: "", text: "Hello") }
        await #expect(throws: PostServiceError.emptyPost) { try await service.sendComposedPost(did: Self.did, post: ComposedPost(message: " \n ")) }
        #expect(agent.calls.isEmpty)
        #expect(PostServiceError.emptyPost.description == "empty post" && PostServiceError.notSignedIn.description == "not signed in")

        // The card's image is fetched (and uploaded) before the post finds there is no one to post as, as in the JS.
        let transport = MockTransport()
        transport.enqueue(Self.image("image/png", size: 4))
        await #expect(throws: PostServiceError.notSignedIn) {
            try await Self.service(agent, transport).sendComposedPost(did: "", post: ComposedPost(message: "Ran 5k", embed: Self.card, ogImageUrl: Self.og))
        }
        #expect(transport.requests.count == 1 && agent.calls.map(\.nsid) == ["uploadBlob"])
    }

    /// createBskyPost trims the text, keeps facets and an embed as given,
    /// and answers the address the PDS gave, else the one it built.
    @Test func createBskyPostPutsOnePost() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let facet = Facet(byteStart: 0, byteEnd: 3, features: [.tag("run")])
        let result = try await Self.service(agent).createBskyPost(did: Self.did, text: "  #run\n", facets: [facet], embed: [:], langs: ["en", "fr"])
        #expect(try Self.posted(agent) == ["$type": "app.bsky.feed.post", "text": "#run", "createdAt": "2026-10-18T19:20:00.000Z",
                                           "langs": ["en", "fr"], "facets": [facet.json], "embed": [:]])
        #expect(result.uri == "at://\(Self.did)/app.bsky.feed.post/\(Self.tid)" && result.cid == "bafyfake1")
        // No uri and no cid in the answer: the built address, and no cid.
        agent.answerNext(Self.put, with: ["cid": ""])
        let built = try await Self.service(agent, tids: ["3kbbbbbbbbbb2"]).createBskyPost(did: Self.did, text: "Hi", facets: [])
        #expect(built == PostResult(uri: "at://\(Self.did)/app.bsky.feed.post/3kbbbbbbbbbb2", cid: nil, rkey: "3kbbbbbbbbbb2"))
        #expect(try Self.posted(agent)["facets"] == nil)
    }

    // MARK: Helpers

    /// Whether, within two minutes, the wait for the image has begun: its
    /// timer is set and its request has arrived.
    @MainActor static func armed(_ timers: ManualStoreTimers, _ transport: MockTransport) async -> Bool {
        await reach { timers.waiting == 1 && transport.requests.count == 1 }
    }

    /// Whether `condition` holds within ten minutes, looked at every
    /// millisecond (as `MockTransport.waitForRequests` looks, and as long:
    /// a shared machine can stall a whole run for two minutes).
    @MainActor static func reach(_ condition: @MainActor () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(600))
        while !condition() {
            if clock.now >= deadline {
                Issue.record("not reached within 600 s", sourceLocation: sourceLocation)
                return false
            }
            try? await Task.sleep(for: .milliseconds(1))
        }
        return true
    }
}

// MARK: - Against the JS

/// `PostService` against the web's own postService.js
/// (`js-services-post.json`, written by
/// `ios/Tools/trackerkit-data/services-post.mjs`): each post made over the
/// same scripted answers and the same OG image, which must fetch the same
/// address, make the same calls and answer the same, or fail the same way.
/// A `slow` image is held until the five seconds have passed on the test's
/// timers; the JS ran it with a `setTimeout` that fired at once.
extension PostServiceTests {
    static let replayDid = "did:plc:svc"

    static func mentions(_ value: JSONValue?) -> [Mention] {
        (value?.arrayValue ?? []).compactMap { item in
            guard let object = item.objectValue else { return nil }
            return Mention(did: object["did"]?.stringValue ?? "", handle: object["handle"]?.stringValue ?? "")
        }
    }

    /// The image the row's fetch answers, on `transport`; the gate a slow
    /// one waits at (its answer, once let through, is a 404).
    static func script(_ image: JSONObject?, on transport: MockTransport) -> MockGate? {
        guard let image else { return nil }
        if image["slow"] == true {
            let gate = MockGate()
            transport.enqueue(.empty(404), after: gate)
            return gate
        }
        if image["throws"] == true {
            transport.enqueue(throwing: URLError(.cannotConnectToHost))
            return nil
        }
        transport.enqueue(Self.image(image["type"]?.stringValue, size: image["size"]?.intValue ?? 0, status: image["status"]?.intValue ?? 200))
        return nil
    }

    static func written(_ result: PostResult) -> JSONValue {
        ["uri": .string(result.uri), "cid": result.cid.map(JSONValue.string) ?? .null, "rkey": .string(result.rkey)]
    }

    @MainActor @Test func sendComposedPostMatchesJS() async throws {
        let fixture = try ConnectionServiceTests.fixture("js-services-post")
        let rows = try ConnectionServiceTests.rows(fixture, "posts")
        var mismatches = Mismatches()
        for (n, ordered) in rows.enumerated() {
            let row = try #require(ordered.json.objectValue)
            let args = try #require(row["args"]?.objectValue)
            let agent = try ScriptReplayAgent(row: ordered)
            let transport = MockTransport()
            let image = row["image"]?.objectValue
            let gate = Self.script(image, on: transport)
            let timers = ManualStoreTimers()
            let service = PostService(agent: agent, transport: transport, ids: SequenceIDSource((row["tids"]?.arrayValue ?? []).compactMap(\.stringValue)),
                                      clock: Self.clock, timers: { timers })
            let post = ComposedPost(message: args["message"]?.stringValue ?? "", mentions: Self.mentions(args["mentions"]), embed: args["embed"]?.objectValue,
                                    ogImageUrl: args["ogImageUrl"]?.stringValue.flatMap(URL.init(string:)),
                                    langs: args["langs"]?.arrayValue.map { $0.compactMap(\.stringValue) })
            let did = row["did"]?.stringValue ?? Self.replayDid
            let sent = Task { await ConnectionServiceTests.outcome { Self.written(try await service.sendComposedPost(did: did, post: post)) } }
            if gate != nil {
                // The image never answers within the five seconds.
                #expect(await Self.armed(timers, transport), "posts[\(n)]")
                timers.advance(by: PostService.thumbWait)
            }
            let got = await sent.value
            let calls = agent.calls
            gate?.open()
            let label = "posts[\(n)]"
            mismatches.check(ConnectionServiceTests.text(got["result"]), ConnectionServiceTests.text(row["result"]), label)
            mismatches.check(ConnectionServiceTests.text(got["throws"]), ConnectionServiceTests.text(row["throws"]), label)
            mismatches.check(transport.requests.map(\.url.absoluteString), (row["fetched"]?.arrayValue ?? []).compactMap(\.stringValue), "\(label) fetched")
            mismatches.check(ConnectionServiceTests.text(.array(calls)), ConnectionServiceTests.text(row["calls"]), "\(label) calls")
            mismatches.check(agent.unused, [], "\(label) answers left")
        }
        mismatches.report("postService.js#sendComposedPost")
        #expect(mismatches.checked == rows.count * 5)
    }

    @Test func createBskyPostMatchesJS() async throws {
        let rows = try ConnectionServiceTests.rows(ConnectionServiceTests.fixture("js-services-post"), "creates")
        var mismatches = Mismatches()
        for (n, ordered) in rows.enumerated() {
            let row = try #require(ordered.json.objectValue)
            let args = try #require(row["args"]?.objectValue)
            let agent = try ScriptReplayAgent(row: ordered)
            let service = PostService(agent: agent, transport: MockTransport(), ids: SequenceIDSource((row["tids"]?.arrayValue ?? []).compactMap(\.stringValue)),
                                      clock: Self.clock, timers: { ManualStoreTimers() })
            let facets = try args["facets"]?.arrayValue.map { try $0.map { try #require(Facet(json: $0)) } }
            let got = await ConnectionServiceTests.outcome {
                Self.written(try await service.createBskyPost(did: row["did"]?.stringValue ?? Self.replayDid, text: args["text"]?.stringValue ?? "",
                                                             facets: facets, embed: args["embed"]?.objectValue,
                                                             langs: args["langs"]?.arrayValue.map { $0.compactMap(\.stringValue) }))
            }
            let label = "creates[\(n)]"
            mismatches.check(ConnectionServiceTests.text(got["result"]), ConnectionServiceTests.text(row["result"]), label)
            mismatches.check(ConnectionServiceTests.text(got["throws"]), ConnectionServiceTests.text(row["throws"]), label)
            mismatches.check(ConnectionServiceTests.text(.array(agent.calls)), ConnectionServiceTests.text(row["calls"]), "\(label) calls")
            mismatches.check(agent.unused, [], "\(label) answers left")
        }
        mismatches.report("postService.js#createBskyPost")
        #expect(mismatches.checked == rows.count * 4)
    }
}
