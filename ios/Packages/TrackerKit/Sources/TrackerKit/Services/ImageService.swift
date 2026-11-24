import Foundation

// utils/images.js, the network half (05 §1.25, §2.25, §3.3; 00 §3.16,
// C-53, C-77): a picture's blob uploaded through the account's agent, and
// the public address a blob is shown from.
//
// The other half, `prepareImage` (decode, scale the long edge to 2048,
// re-encode JPEG until it fits 950,000 bytes, strip every piece of metadata,
// C-56), needs ImageIO and lives in the app (`Platform/ImagePrep.swift`).
// What it makes reaches this file as a `PreparedImage`, so the upload here
// sends the bytes as they are.
//
// Uploads need a connection: a record that holds a blob can only be
// written once the host has said what the blob's reference is, so they
// never ride the outbox.
//
// A failed upload is never a reason to sign in again (C-77): the backend
// answers a host's validation error ("invalid…") with a 401
// `SESSION_EXPIRED`, which `BFFClient` already leaves alone (it is no
// sign-in code), and this service passes it on as it came. The screen that
// asked shows its own upload-failure words.
//
// The PDS address of each DID is kept for the service's life, as
// images.js keeps it for the page's. A lookup that failed is kept for five
// minutes only (C-53, where the web keeps it for the page's life too), so
// one bad moment does not hide someone's pictures until the app is closed.

/// A picture made ready for upload: the bytes, and their type. The app's
/// `ImagePrep` makes one (`PreparedJPEG`); a test makes its own.
public protocol PreparedImage: Sendable {
    var data: Data { get }
    /// `image/jpeg` for a re-encoded photo; a small GIF or PNG keeps its
    /// own. Empty is sent as `image/jpeg`.
    var mimeType: String { get }
}

/// One picture for an entry, and the words that describe it to someone who
/// cannot see it.
public struct EntryImageDraft: Sendable {
    public var image: any PreparedImage
    public var alt: String?

    public init(image: any PreparedImage, alt: String? = nil) {
        self.image = image
        self.alt = alt
    }
}

/// Why an upload did not give back a blob, in the words images.js throws.
/// Any other failure is passed on as the agent threw it.
public enum ImageServiceError: Error, Sendable, Hashable, CustomStringConvertible {
    /// `'Not signed in.'`: there is no session to upload with. The web's
    /// agent is null then; here the agent refuses before sending
    /// (`XRPCError.notAuthenticated`), and this is what that becomes.
    case notSignedIn
    /// `'Upload failed.'`: the host answered with no blob.
    case uploadFailed

    public var description: String {
        switch self {
        case .notSignedIn: "Not signed in."
        case .uploadFailed: "Upload failed."
        }
    }
}

/// Uploads a picture's blob, and finds the address a blob is shown from.
/// One for the app: its PDS lookups are kept here.
public actor ImageService {
    /// `MAX_ENTRY_IMAGES`: the most pictures an entry holds.
    public static let maxEntryImages = 4
    /// How long a PDS lookup that failed is kept before the DID is asked
    /// about again (C-53).
    public static let failedLookupTTL: TimeInterval = 5 * 60

    /// What a DID's PDS lookup came to.
    private enum Lookup {
        /// Still being asked. Everyone who asks meanwhile waits for the same
        /// answer, as every caller of images.js#pdsFor shares one promise.
        case asking(Task<String?, Never>)
        /// The PDS, kept for the service's life.
        case found(String)
        /// The lookup failed at this moment.
        case failed(at: Date)
    }

    private let agent: any RepoAgent
    private let identity: IdentityResolver
    private let clock: any StoreClock
    /// `_pdsCache`, keyed by the DID's UTF-8 bytes: two spellings the web's
    /// `Map` tells apart are two keys here too.
    private var lookups: [[UInt8]: Lookup] = [:]

    /// - Parameters:
    ///   - agent: the signed-in account's, which uploads.
    ///   - identity: where a DID's PDS is looked up.
    ///   - clock: what a failed lookup's five minutes are measured by.
    public init(agent: any RepoAgent, identity: IdentityResolver, clock: any StoreClock) {
        self.agent = agent
        self.identity = identity
        self.clock = clock
    }

    // MARK: Uploads

    /// images.js#uploadEntryImages: each picture uploaded in turn, as the
    /// entry's `images` (`[{ image, alt? }]`). `alt` is trimmed (JS
    /// `trim`) and kept only when something is left.
    ///
    /// One failure stops the rest; what was uploaded before it is not
    /// written anywhere, and the host drops a blob no record holds. No
    /// drafts answer `[]` without asking (the web, signed out, throws first;
    /// its one caller never passes none).
    ///
    /// - Throws: `ImageServiceError.notSignedIn` with no session, before
    ///   anything is sent; `.uploadFailed` for an answer with no blob;
    ///   otherwise what the agent threw (an `XRPCError`, status and code as
    ///   the backend sent them).
    public func uploadEntryImages(_ drafts: [EntryImageDraft]) async throws -> [EntryImage] {
        var out: [EntryImage] = []
        for draft in drafts {
            var image = EntryImage(raw: ["image": .object(try await upload(draft.image))])
            let alt = JSText.trim(draft.alt ?? "")
            if !alt.isEmpty { image.alt = alt }
            out.append(image)
        }
        return out
    }

    /// images.js#uploadBlobImage: one picture uploaded, its blob as the
    /// host answered it (a profile's `avatar` or `banner`).
    ///
    /// - Throws: as `uploadEntryImages`.
    public func uploadBlobImage(_ image: any PreparedImage) async throws -> BlobRef {
        BlobRef(raw: try await upload(image))
    }

    // MARK: Showing a blob

    /// images.js#resolveImageUrl: the public address an entry's picture is
    /// shown from, `{pds}/xrpc/com.atproto.sync.getBlob?did=…&cid=…`, with
    /// both values `encodeURIComponent`'d. Anyone can read it: a blob is as
    /// public as the record that holds it.
    ///
    /// nil for an empty DID or a picture with no CID (`BlobRef.cid`), both
    /// without a lookup; nil when the DID's PDS could not be found, or its
    /// address makes no http(s) URL.
    public func resolveImageUrl(did: String, image: EntryImage) async -> URL? {
        await resolveImageUrl(did: did, blob: image.image)
    }

    /// The same for a blob held directly, such as a profile's avatar
    /// (hooks/useAvatarUrl.js asks with `{ image: blob }`).
    public func resolveImageUrl(did: String, blob: BlobRef?) async -> URL? {
        guard !did.isEmpty, let cid = blob?.cid else { return nil }
        guard let pds = await pdsEndpoint(did) else { return nil }
        return HostSettings.address(pds + "/xrpc/com.atproto.sync.getBlob?did=" + URIComponent.encode(did)
            + "&cid=" + URIComponent.encode(cid))
    }

    // MARK: Private

    /// One picture's bytes sent as images.js sends them
    /// (`prepared.type || 'image/jpeg'`), and the `blob` of the answer. A
    /// blob that is no object is no blob: no host sends one, and a record
    /// could not hold it as `#image`.
    private func upload(_ image: any PreparedImage) async throws -> JSONObject {
        let answer: JSONValue
        do {
            answer = try await agent.uploadBlob(image.data, encoding: image.mimeType.isEmpty ? "image/jpeg" : image.mimeType)
        } catch let error as XRPCError where error == .notAuthenticated {
            throw ImageServiceError.notSignedIn
        }
        guard let blob = answer.objectValue?["blob"]?.objectValue else { throw ImageServiceError.uploadFailed }
        return blob
    }

    /// images.js#pdsFor: the DID's PDS, asked once and kept. Two callers
    /// at once share one lookup. A failure answers nil, and the DID is not
    /// asked about again for `failedLookupTTL` (measured on `clock`; a
    /// clock that has gone back since counts as time up).
    private func pdsEndpoint(_ did: String) async -> String? {
        let key = Array(did.utf8)
        switch lookups[key] {
        case .found(let endpoint):
            return endpoint
        case .asking(let task):
            return await settle(key, task)
        case .failed(let at):
            let age = clock.now().timeIntervalSince(at)
            if age >= 0, age < Self.failedLookupTTL { return nil }
        case nil:
            break
        }
        let identity = identity
        // `resolvePdsEndpoint(did).then(({ pdsEndpoint }) => pdsEndpoint).catch(() => null)`.
        let task = Task { () -> String? in try? await identity.resolvePdsEndpoint(did).pdsEndpoint }
        lookups[key] = .asking(task)
        return await settle(key, task)
    }

    /// Waits for `task` and keeps its answer, unless the DID's entry has
    /// moved on since (another caller kept it first).
    private func settle(_ key: [UInt8], _ task: Task<String?, Never>) async -> String? {
        let endpoint = await task.value
        if case .asking(let held) = lookups[key], held == task {
            lookups[key] = endpoint.map(Lookup.found) ?? .failed(at: clock.now())
        }
        return endpoint
    }
}
