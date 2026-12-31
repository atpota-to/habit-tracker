// 03-services.md §5.8 (`scripts/check-sharing.mjs`' `postService` checks and
// Node 22 over `src/services/postService.js`): the post the composer sends.

import Foundation
import Testing
@testable import TrackerKit

struct PostServiceTests {
    private static let me = "did:plc:alex"
    private static let picture = URL(string: "https://app.test/api/og?t=1")!
    private static let card: JSONObject = ["$type": "app.bsky.embed.external", "external": ["uri": "https://app.test/s", "title": "Run", "description": ""]]
    private static let mira = Mention(did: "did:plc:mira", handle: "mira.test")
    private static let jonas = Mention(did: "did:plc:jonas", handle: "jonas.test")
    private static let clock = FixedStoreClock(now: BFFRig.now, timeZone: .gmt, locale: Locale(identifier: "en_GB"))

    private let repo = FakeRepoAgent(did: me)

    private func service(_ net: MockTransport = MockTransport(), wait: Duration = PostService.thumbWait) -> PostService {
        PostService(agent: repo, transport: net, ids: SequenceIDSource(), clock: Self.clock, thumbWait: wait)
    }

    private func sent() throws -> JSONObject {
        let put = try #require(repo.calls.last)
        #expect(put.nsid == "com.atproto.repo.putRecord" && put.input["collection"] == "app.bsky.feed.post")
        #expect(put.input["repo"] == .string(Self.me))
        return try #require(put.input["record"]?.objectValue)
    }

    // MARK: Words

    @Test func mentionsAreFacetsOverTheirHandles() async throws {
        let result = try await service().sendComposedPost(did: Self.me, post: ComposedPost(
            message: "  Join me 🏃🏽‍♀️ go  ", mentions: [Self.mira, Self.jonas, Mention(did: "did:plc:x", handle: "")]))
        let record = try sent()
        let text = try #require(record["text"]?.stringValue)
        #expect(text == "Join me 🏃🏽‍♀️ go\n\n@mira.test @jonas.test")
        func facet(_ start: Int, _ end: Int, _ did: String) -> JSONValue {
            ["index": ["byteStart": .int(start), "byteEnd": .int(end)],
             "features": [["$type": "app.bsky.richtext.facet#mention", "did": .string(did)]]]
        }
        #expect(record["facets"] == [facet(30, 40, "did:plc:mira"), facet(41, 52, "did:plc:jonas")])
        #expect(record["langs"] == ["en"] && record["createdAt"] == "2026-10-18T19:20:00.000Z")
        #expect(RichText.utf8Len("Join me 🏃🏽‍♀️ go\n\n") == 30 && RichText.utf8Len("🏃🏽‍♀️") == 17)
        let bytes = Array(text.utf8)
        #expect(String(decoding: bytes[30 ..< 40], as: UTF8.self) == "@mira.test")
        #expect(String(decoding: bytes[41 ..< 52], as: UTF8.self) == "@jonas.test")
        #expect(result.rkey.utf8.count == 13 && repo.calls.last?.input["rkey"] == .string(result.rkey))
        #expect(result == PostResult(uri: "at://did:plc:alex/app.bsky.feed.post/\(result.rkey)", cid: "cid1", rkey: result.rkey))
    }

    @Test func plainWords() async throws {
        _ = try await service().sendComposedPost(did: Self.me, post: ComposedPost(message: "Hello world"))
        let record = try sent()
        #expect(record.keys.sorted() == ["$type", "createdAt", "langs", "text"])
        #expect(record["$type"] == "app.bsky.feed.post" && record["text"] == "Hello world")
        _ = try await service().sendComposedPost(did: Self.me, post: ComposedPost(message: "Bonjour", embed: Self.card, langs: ["fr", "en"]))
        #expect(try sent()["langs"] == ["fr", "en"] && sent()["embed"] == .object(Self.card))
        _ = try await service().sendComposedPost(did: Self.me, post: ComposedPost(message: "Hi", langs: []))
        #expect(try await service().sendComposedPost(did: Self.me, post: ComposedPost(message: "Hi", rkey: "3kkept")).rkey == "3kkept")
        #expect(try sent()["langs"] == ["en"])
        // Mentions alone are a post.
        _ = try await service().sendComposedPost(did: Self.me, post: ComposedPost(message: "", mentions: [Self.mira]))
        #expect(try sent()["text"] == "@mira.test")
    }

    @Test func onlyWhatDoesntFitIsCut() async throws {
        func posted(_ message: String, _ mentions: [Mention] = []) async throws -> String {
            _ = try await service().sendComposedPost(did: Self.me, post: ComposedPost(message: message, mentions: mentions))
            return try sent()["text"]?.stringValue ?? ""
        }
        // What the composer's budget takes is posted whole.
        let whole = String(repeating: "z", count: RichText.postMaxGraphemes - 11 - 2)
        #expect(whole.count == 287 && RichText.postBudget(whole, mentionHandles: ["mira.test"]).left == 0)
        #expect(try await posted(whole, [Self.mira]) == "\(whole)\n\n@mira.test")
        // Two mentions keep 25 of the 300.
        #expect(try await posted(String(repeating: "x", count: 276), [Self.mira, Self.jonas])
            == String(repeating: "x", count: 274) + "…\n\n@mira.test @jonas.test")
        #expect(try await posted(String(repeating: "x", count: 275), [Self.mira, Self.jonas]).hasPrefix(String(repeating: "x", count: 275) + "\n"))
        #expect(try await posted(String(repeating: "z", count: 400)).unicodeScalars.count == 300)
        // However many are mentioned, 60 are the message's.
        let crowd = (0 ..< 40).map { Mention(did: "did:plc:\($0)", handle: "person\($0).test") }
        #expect(try await posted(String(repeating: "x", count: 100), crowd).hasPrefix(String(repeating: "x", count: 59) + "…\n\n@person0.test @person1.test"))
    }

    @Test func theLengthsThemselves() {
        #expect(RichText.clampPostText(String(repeating: "x", count: 301)) == String(repeating: "x", count: 299) + "…")
        let words = RichText.clampPostText(String(repeating: "word ", count: 70))
        #expect(words.unicodeScalars.count == 295 && words.hasSuffix("d word word…"))
        #expect(RichText.clampPostText("short") == "short")
        #expect(RichText.postBudget("hi", mentionHandles: ["mira.test"]) == PostBudget(used: 15, left: 285, max: 300))
    }

    @Test func nothingToPost() async {
        await #expect(throws: XRPCError(status: nil, code: nil, message: "empty post")) { try await service().createBskyPost(did: Self.me, text: "   ") }
        await #expect(throws: XRPCError(status: nil, code: nil, message: "not signed in")) { try await service().createBskyPost(did: "", text: "Hi") }
        #expect(repo.calls.isEmpty)
    }

    @Test func whatTheHostSays() async throws {
        let refused = XRPCError(status: 403, code: "SCOPE_MISSING", message: "no", collection: "app.bsky.feed.post")
        repo.fail("com.atproto.repo.putRecord", with: refused)
        await #expect(throws: refused) { try await service().createBskyPost(did: Self.me, text: "Hi") }
        // An answer that names no address: the one it was put at.
        let quiet = PostService(agent: ScriptedRepoAgent { _ in [:] }, transport: MockTransport(), ids: SequenceIDSource(), clock: Self.clock)
        let result = try await quiet.createBskyPost(did: Self.me, text: " Hi ", facets: [])
        #expect(result.uri == "at://did:plc:alex/app.bsky.feed.post/\(result.rkey)" && result.cid == nil)
    }

    // MARK: The card's picture

    /// What the card holds once a picture answered with `answer`, and how many were uploaded.
    private func thumb(_ answer: MockTransport.Answer, card: JSONObject? = card) async throws -> (thumb: JSONValue?, uploads: Int) {
        let before = repo.calls.filter { $0.nsid == "uploadBlob" }.count
        let net = MockTransport(answer)
        _ = try await service(net).sendComposedPost(did: Self.me, post: ComposedPost(message: "Hi", embed: card, ogImageUrl: Self.picture))
        #expect(net.urls.allSatisfy { $0 == Self.picture.absoluteString })
        return (try sent()["embed"]?.objectValue?["external"]?.objectValue?["thumb"], repo.calls.filter { $0.nsid == "uploadBlob" }.count - before)
    }

    @Test func aPictureIsUploadedWhenItIsOne() async throws {
        func image(_ bytes: Int, _ type: String? = "image/png", status: Int = 200) -> MockTransport.Answer {
            .response(HTTPResponse(status: status, headers: type.map { ["Content-Type": $0] } ?? [:], body: Data(count: bytes)))
        }
        let whole = try await thumb(image(10 * 1024))
        #expect(whole.uploads == 1 && whole.thumb?.objectValue?["mimeType"] == "image/png" && whole.thumb?.objectValue?["size"] == 10240)
        #expect(try sent()["embed"]?.objectValue?["external"]?.objectValue?["title"] == "Run")
        #expect(try await thumb(image(PostService.maxThumbBytes, nil)).thumb != nil)
        let page = try await thumb(.text("<html></html>", headers: ["content-type": "text/html"]))
        #expect(page.thumb == nil && page.uploads == 0)
        #expect(try sent()["embed"] == .object(Self.card))
        for none in [image(2 * 1024 * 1024), image(PostService.maxThumbBytes + 1), image(0), image(10, status: 404), .offline] {
            let read = try await thumb(none)
            #expect(read.thumb == nil && read.uploads == 0)
        }
        repo.fail("uploadBlob", with: XRPCError(status: 413, code: nil, message: "too big"))
        #expect(try await thumb(image(10)).thumb == nil)
    }

    @Test func aCardWithAPictureKeepsIt() async throws {
        let blob: JSONValue = ["$type": "blob", "ref": ["$link": "bafy"]]
        let net = MockTransport()
        for card: JSONObject? in [["external": ["uri": "https://a", "thumb": blob]], ["$type": "app.bsky.embed.images"], nil] {
            _ = try await service(net).sendComposedPost(did: Self.me, post: ComposedPost(message: "Hi", embed: card, ogImageUrl: Self.picture))
            #expect(try sent()["embed"] == card.map(JSONValue.object))
        }
        #expect(net.requests.isEmpty)
    }

    @Test func aSlowPictureHoldsNothingBack() async throws {
        #expect(PostService.thumbWait == .seconds(5))
        let net = MockTransport { _ in
            try await Task.sleep(for: .seconds(600))
            return HTTPResponse(status: 200, headers: ["content-type": "image/png"], body: Data(count: 10))
        }
        _ = try await service(net, wait: .milliseconds(50)).sendComposedPost(did: Self.me, post: ComposedPost(message: "Hi", embed: Self.card, ogImageUrl: Self.picture))
        #expect(net.requests.count == 1)
        #expect(try sent()["embed"] == .object(Self.card))
    }
}
