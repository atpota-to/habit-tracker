// The Bluesky composer (docs/ios/port/11-screens-home-checkin.md §2.9;
// `src/app/Composer.jsx`, `src/hooks/useBskyCompose.js`): what each way out of
// it does. What the draft may do and says is TrackerKit's, tested there.

import Foundation
import Synchronization
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct ComposerTests {
    /// What the composer did outside the app's stores.
    @MainActor final class Outside {
        var posts: [(did: String, post: ComposedPost)] = []
        var answer: Result<PostResult, any Error> = .success(PostResult(uri: "at://did:plc:me/app.bsky.feed.post/3abc", rkey: "3abc"))
        var handles: [String: String] = [:]
        var copied: [String] = []
        var copies = true
        var opened: [URL] = []
        var closed = 0
        /// Runs while the post is on its way.
        var meanwhile: () async -> Void = {}

        var work: ComposerViewModel.Work {
            .init(post: { did, post in
                self.posts.append((did, post))
                await self.meanwhile()
                return try self.answer.get()
            }, handle: { self.handles[$0] }, copy: {
                self.copied.append($0)
                return self.copies
            }, open: { self.opened.append($0) })
        }
    }

    private struct Refused: Error {}

    private let container: AppContainer
    private let outside = Outside()
    private var store: TrackerStore { container.store }
    private var toasts: [ToastCenter.Toast] { container.toasts.toasts.filter { !$0.leaving } }

    init() async throws {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", "default", "-now", "2026-12-17T12:00"]))
        container = .preview(try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
        await container.start()
        for _ in 0..<1000 where container.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
        container.sync.set(online: true)
    }

    private func composer(_ payload: SharePayload) -> ComposerViewModel {
        ComposerViewModel(payload, store: container.store, auth: container.auth, sync: container.sync, toasts: container.toasts,
                          work: outside.work) { outside.closed += 1 }
    }

    private func run() throws -> TrackerRef { try #require(store.trackers.first { $0.tracker.name == "Run" }) }

    private func payload(first: Bool = false, message: String = "Ran 5.9 km.") throws -> SharePayload {
        let link = "https://app.example.com/s?kind=log"
        var post = SharePayload(kind: .log, message: message, embed: ExternalEmbed(uri: link, title: "Run", description: "This week."),
                                link: link, ogImageUrl: "https://app.example.com/api/og")
        post.trackerUri = try run().uri
        post.firstRun = first
        return post
    }

    @Test func aPostGoesOutAndIsSaid() async throws {
        let composer = composer(try payload())
        composer.message = "Ran 5.9 km, in the rain."
        #expect(await composer.post())
        #expect(outside.posts.count == 1 && outside.posts.first?.did == container.auth.session?.did)
        #expect(outside.posts.first?.post.message == "Ran 5.9 km, in the rain.")
        #expect(outside.closed == 1)
        let toast = try #require(toasts.last)
        #expect(toast.message == "Shared to Bluesky" && toast.kind == .success && toast.action?.label == "View")
        toast.action?.perform()
        #expect(outside.opened.map(\.absoluteString) == ["https://bsky.app/profile/\(container.auth.session?.handle ?? "")/post/3abc"])
        // It is over: the sheet's own going says nothing more.
        composer.dismiss()
        #expect(outside.closed == 1 && toasts.count == 1)
    }

    /// Not posted: the draft and the sheet stay, and Post is there to press again.
    @Test func aPostThatFailsKeepsTheDraft() async throws {
        outside.answer = .failure(Refused())
        let composer = composer(try payload())
        composer.message = "Mine"
        #expect(await composer.post() == false)
        #expect(outside.closed == 0 && toasts.isEmpty)
        #expect(composer.state.error == "That didn’t post. Your message is still here, so you can try again.")
        #expect(composer.message == "Mine" && !composer.state.isPosting)
        outside.answer = .success(PostResult(uri: "at://did:plc:me/app.bsky.feed.post/3abc", rkey: "3abc"))
        #expect(await composer.post())
        #expect(outside.posts.count == 2 && composer.state.error.isEmpty)
    }

    /// While it posts nothing else does, and no way out works.
    @Test func whileItPostsItStaysUp() async throws {
        let composer = composer(try payload(first: true))
        outside.meanwhile = { [outside] in
            #expect(composer.state.isPosting)
            composer.dismiss()
            #expect(outside.closed == 0)
            #expect(await composer.post() == false)
        }
        #expect(await composer.post())
        #expect(outside.posts.count == 1 && outside.closed == 1)
        #expect(toasts.map(\.message) == ["Shared to Bluesky"])
    }

    @Test func whatWaitsIsNotPosted() async throws {
        let empty = composer(try payload(message: "Something"))
        empty.message = "   "
        #expect(await empty.post() == false)
        container.sync.set(online: false)
        let offline = composer(try payload())
        #expect(!offline.state.reason(offline.reading).isEmpty)
        #expect(await offline.post() == false)
        #expect(outside.posts.isEmpty && toasts.isEmpty && outside.closed == 0)
    }

    /// A tracker's first post, left: said once, and the next is offered again
    /// unless Turn off is pressed.
    @Test func notNowIsSaidOnceAndCanTurnItOff() async throws {
        let composer = composer(try payload(first: true))
        composer.dismiss()
        composer.dismiss()
        #expect(outside.closed == 1 && toasts.count == 1)
        let toast = try #require(toasts.last)
        #expect(toast.message == ShareCompose.notNowWords("Run") && toast.action?.label == "Turn off")
        var share = ShareConfig(raw: ["message": "Mine"])
        share.enabled = true
        store.saveShareConfig(try run(), share)
        toast.action?.perform()
        #expect(toasts.last?.message == "Run won’t post to Bluesky.")
        #expect(try run().tracker.share?.enabled == false)
        // The rest of what it was set to stays.
        #expect(try run().tracker.share?.message == "Mine")
    }

    /// One already agreed to closes without a word.
    @Test func cancelSaysNothing() throws {
        composer(try payload()).dismiss()
        #expect(outside.closed == 1 && toasts.isEmpty)
    }

    @Test func theLinkIsCopied() throws {
        let composer = composer(try payload())
        composer.copyLink()
        #expect(outside.copied == ["https://app.example.com/s?kind=log"] && toasts.last?.kind == .success)
        outside.copies = false
        composer.copyLink()
        #expect(toasts.last?.message == "Couldn’t copy the link" && toasts.last?.kind == .error)
    }

    /// Those given by DID alone are looked up; one nobody knows stays, by its DID.
    @Test func handlesAreFound() async throws {
        var post = try payload()
        post.mentions = [Mention(did: "did:plc:a", handle: "a.example.com"), Mention(did: "did:plc:b", handle: ""), Mention(did: "did:plc:c", handle: "")]
        outside.handles = ["did:plc:b": "b.example.com"]
        let composer = composer(post)
        #expect(composer.state.finding == ["did:plc:b", "did:plc:c"])
        await composer.findHandles()
        #expect(composer.state.mentions.map(\.status) == [.ok, .ok, .missing])
        #expect(composer.state.mentions.map(\.handle) == ["a.example.com", "b.example.com", ""])
        #expect(composer.remove("did:plc:c") == .mention(did: "did:plc:b"))
        #expect(await composer.post())
        #expect(outside.posts.first?.post.mentions.map(\.did) == ["did:plc:a", "did:plc:b"])
    }

    /// An answer that comes once another account is in says nothing in it.
    @Test func anotherAccountIsNotTold() async throws {
        let composer = composer(try payload())
        outside.meanwhile = { [container] in await container.signOut.switchStores(to: "did:plc:next") }
        #expect(await composer.post())
        #expect(toasts.isEmpty)
    }

    /// It goes to the Bluesky of the account it opened as, whichever the app is
    /// in by the time it leaves.
    @Test func aPostGoesAsTheAccountItOpenedAs() async throws {
        let host = Host(), kept = InMemorySessionTokenStore(tokens: ["did:plc:next": "theirs"])
        let services = AppServices(config: container.config, transport: host, tokens: kept, kv: MemoryKeyValueStore(), clock: container.clock,
                                   ids: container.services.ids) { false }
        _ = try await ComposerViewModel.Work.live(services) { _ in }.post("did:plc:next", ComposedPost(message: "Ran 5.9 km."))
        #expect(host.sessions.withLock { $0 } == ["Bearer theirs"])
    }

    /// Takes whatever is written, and keeps whose session it came with.
    private final class Host: HTTPTransport {
        let sessions = Mutex<[String]>([])

        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            sessions.withLock { $0.append(request.headers["Authorization"] ?? "") }
            return HTTPResponse(status: 200, headers: ["content-type": "application/json"],
                                body: Data(#"{"success":true,"data":{"uri":"at://did:plc:next/app.bsky.feed.post/3abc","cid":"c"}}"#.utf8))
        }
    }

    /// Nothing to post, or something in a private space: it never comes up, and
    /// what waits behind it does.
    @Test func whatItRefusesNeverComesUp() throws {
        let overlays = container.router.overlays
        container.router.gate(.ready)
        container.compose.open(SharePayload(kind: .log, message: "", embed: nil, link: "", ogImageUrl: ""))
        #expect(overlays.open.isEmpty && toasts.isEmpty)
        var secret = try payload()
        secret.trackerUri = "at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.number/x"
        container.compose.open(secret)
        #expect(overlays.open.isEmpty)
        #expect(toasts.map(\.message) == ["That’s in a private space, so it isn’t posted to Bluesky."])
        container.compose.open(try payload())
        #expect(overlays.open.count == 1)
    }
}
