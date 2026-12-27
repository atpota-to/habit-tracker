// 05-utils-trackers.md §2.25's network half and C-53: uploading pictures, and
// where anyone reads them. Expected values: Node 22 over `src/utils/images.js`,
// and the ruling where it differs from the web.

import Foundation
import Testing
@testable import TrackerKit

struct ImageServiceTests {
    private struct Picture: PreparedImage {
        var data = Data(count: 12)
        var mimeType = "image/jpeg"
    }

    private static let me = "did:plc:x"
    private static let photo: EntryImage = {
        var image = EntryImage()
        image.image = BlobRef(raw: ["$type": "blob", "ref": ["$link": "bafy"]])
        return image
    }()

    private let repo = FakeRepoAgent(did: me)
    private let device = BFFRig.Device(offline: false, now: BFFRig.now)

    private func service(_ net: MockTransport = MockTransport()) -> ImageService {
        ImageService(agent: repo, identity: IdentityResolver(hosts: HostSettings(kv: MemoryKeyValueStore()), transport: net), clock: device)
    }

    private static func document(_ host: String) -> MockTransport.Answer {
        .json(["service": [["id": "#atproto_pds", "type": "AtprotoPersonalDataServer", "serviceEndpoint": .string(host)]]])
    }

    // MARK: Uploading

    @Test func anEntrysPictures() async throws {
        let images = try await service().uploadEntryImages([
            EntryImageDraft(image: Picture(), alt: "  A hill\n"), EntryImageDraft(image: Picture(data: Data(count: 3), mimeType: "image/gif"), alt: " "),
            EntryImageDraft(image: Picture(mimeType: "")),
        ])
        func blob(_ n: Int, _ type: String, _ size: Int) -> JSONValue {
            ["$type": "blob", "ref": ["$link": .string("blob\(n)")], "mimeType": .string(type), "size": .int(size)]
        }
        #expect(images.map(\.json) == [
            ["image": blob(1, "image/jpeg", 12), "alt": "A hill"], ["image": blob(2, "image/gif", 3)], ["image": blob(3, "image/jpeg", 12)],
        ])
        #expect(try await service().uploadEntryImages([]).isEmpty && repo.calls.count == 3)
        #expect(ImageService.maxEntryImages == 4)
    }

    @Test func anUploadThatDidntGo() async throws {
        let down = XRPCError(status: 502, code: nil, message: "down")
        repo.fail("uploadBlob", with: down)
        await #expect(throws: down) { try await service().uploadEntryImages([EntryImageDraft(image: Picture()), EntryImageDraft(image: Picture())]) }
        #expect(repo.calls.count == 1)
        for answer: JSONValue in [[:], .null, ["blob": .null]] {
            let empty = ImageService(agent: ScriptedRepoAgent { _ in answer }, identity: IdentityResolver(hosts: HostSettings(kv: MemoryKeyValueStore()), transport: MockTransport()), clock: device)
            await #expect(throws: XRPCError(status: nil, code: nil, message: "Upload failed.")) { try await empty.uploadBlobImage(Picture()) }
        }
        #expect(try await service().uploadBlobImage(Picture()).cid == "blob1")
    }

    // MARK: Showing

    @Test func whereAPictureIs() async {
        let net = MockTransport(Self.document("https://pds.test"))
        let images = service(net)
        let url = await images.resolveImageUrl(did: Self.me, image: Self.photo)
        #expect(url?.absoluteString == "https://pds.test/xrpc/com.atproto.sync.getBlob?did=did%3Aplc%3Ax&cid=bafy")
        // The host is looked up once.
        #expect(await images.resolveImageUrl(did: Self.me, image: Self.photo) == url)
        device.pass(24 * 60 * 60)
        #expect(await images.resolveImageUrl(did: Self.me, image: Self.photo) == url)
        #expect(net.requests.count == 1)
        // Nothing to look for.
        #expect(await images.resolveImageUrl(did: "", image: Self.photo) == nil)
        #expect(await images.resolveImageUrl(did: "did:plc:b", image: EntryImage()) == nil)
        #expect(net.requests.count == 1)
    }

    @Test func aHostNotFoundIsLookedForAgain() async {
        let net = MockTransport(.offline, Self.document("https://pds.test"))
        let images = service(net)
        #expect(await images.resolveImageUrl(did: Self.me, image: Self.photo) == nil)
        device.pass(299)
        #expect(await images.resolveImageUrl(did: Self.me, image: Self.photo) == nil)
        #expect(net.requests.count == 1)
        device.pass(1)
        #expect(await images.resolveImageUrl(did: Self.me, image: Self.photo) != nil)
        #expect(net.requests.count == 2)
    }

    /// A page of one person's pictures looks their host up once.
    @Test func everyoneWaitsForTheOneAnswer() async throws {
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        let document = try Self.document("https://pds.test").get()
        let net = MockTransport { _ in
            for await _ in gate { break }
            return document
        }
        let images = service(net)
        // The first to ask goes before the answer comes.
        let gone = Task { await images.resolveImageUrl(did: Self.me, image: Self.photo) }
        while net.requests.isEmpty { await Task.yield() }
        let waiting = (0 ..< 8).map { _ in Task { await images.resolveImageUrl(did: Self.me, image: Self.photo) } }
        gone.cancel()
        for _ in 0 ..< 50 { await Task.yield() }
        open.yield()
        for task in waiting { #expect(await task.value != nil) }
        #expect(net.requests.count == 1)
    }
}
