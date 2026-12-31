// Pictures as records hold them (docs/ios/port/05-utils-trackers.md §2.25,
// §3.3; `src/utils/images.js`, its network half): uploading one, and the
// public address of one someone's host keeps. Making a picked photo small
// enough, and taking its metadata out, is the app's `ImagePrep`.

import Foundation

/// A picture ready to upload: small enough for a record, with no metadata.
public protocol PreparedImage: Sendable {
    var data: Data { get }
    var mimeType: String { get }
}

/// A picture to attach to an entry, and its description.
public struct EntryImageDraft: Sendable {
    public var image: any PreparedImage
    public var alt: String?

    public init(image: any PreparedImage, alt: String? = nil) {
        self.image = image
        self.alt = alt
    }
}

public actor ImageService {
    /// The most pictures one entry holds.
    public static let maxEntryImages = 4
    /// How long a host that couldn't be found is left alone (C-53).
    private static let retryAfter: TimeInterval = 5 * 60

    /// Where an account's host is. Everyone asking while it is looked up waits for the one answer.
    private enum Lookup {
        case asking(Task<String?, Never>)
        case found(String)
        case missed(Date)
    }

    private let agent: any RepoAgent
    private let identity: IdentityResolver
    private let clock: any StoreClock
    private var hosts: [String: Lookup] = [:]

    public init(agent: any RepoAgent, identity: IdentityResolver, clock: any StoreClock) {
        self.agent = agent
        self.identity = identity
        self.clock = clock
    }

    // MARK: Uploading

    /// Uploads an entry's pictures one after another, as the entry stores
    /// them. A picture that doesn't go stops the rest: an entry can only be
    /// written with the names its host gave them all.
    public func uploadEntryImages(_ drafts: [EntryImageDraft]) async throws -> [EntryImage] {
        var out: [EntryImage] = []
        for draft in drafts {
            var image = EntryImage()
            image.image = try await uploadBlobImage(draft.image)
            let alt = JSText.trim(draft.alt ?? "")
            if !alt.isEmpty { image.alt = alt }
            out.append(image)
        }
        return out
    }

    /// Uploads one picture: an avatar, a banner.
    public func uploadBlobImage(_ image: any PreparedImage) async throws -> BlobRef {
        try await Self.upload(image, through: agent)
    }

    /// The same, as one account whoever is signed in by the time it goes
    /// (`BFFClient.agent(as:)`, C-128).
    public static func upload(_ image: any PreparedImage, through agent: any RepoAgent) async throws -> BlobRef {
        let answer = try await agent.uploadBlob(image.data, encoding: image.mimeType.isEmpty ? "image/jpeg" : image.mimeType)
        guard let blob = answer.objectValue?["blob"].flatMap(BlobRef.init(json:)) else {
            throw XRPCError(status: nil, code: nil, message: "Upload failed.")
        }
        return blob
    }

    // MARK: Showing

    /// Where anyone can read `did`'s picture; nil without one, or while its
    /// host can't be found. A host is looked up once for the life of the
    /// service, and one that wasn't found again after five minutes.
    public func resolveImageUrl(did: String, image: EntryImage) async -> URL? {
        guard !did.isEmpty, let cid = image.image?.cid, !cid.isEmpty, let host = await host(of: did) else { return nil }
        return URL(string: "\(host)/xrpc/com.atproto.sync.getBlob?did=\(URIComponent.encode(did))&cid=\(URIComponent.encode(cid))")
    }

    private func host(of did: String) async -> String? {
        switch hosts[did] {
        case .found(let host): return host
        case .asking(let task): return await task.value
        case .missed(let at) where clock.now().timeIntervalSince(at) < Self.retryAfter: return nil
        case .missed, nil: break
        }
        // A task of its own: the view that asked first may go before the others.
        let task = Task { [identity] in try? await identity.resolvePdsEndpoint(did).pdsEndpoint }
        hosts[did] = .asking(task)
        let host = await task.value
        hosts[did] = host.map(Lookup.found) ?? .missed(clock.now())
        return host
    }
}
