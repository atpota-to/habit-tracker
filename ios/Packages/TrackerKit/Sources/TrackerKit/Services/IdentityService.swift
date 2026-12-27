// Services/IdentityService.swift (owner 03; docs/ios/port/03-services.md
// §2.2a, §3.8; `src/services/identityService.js`): the account behind a
// sign-in handle, looked up before the trip to its host, so the sign-in and
// the Accounts sheet can ask "Is this you?" and say where the reader is about
// to go. The words are `SignInIdentity`'s.
//
//   handle → app.bsky.actor.getProfile (face and name), else
//            com.atproto.identity.resolveHandle (an account the AppView
//            hasn't indexed still signs in)
//   DID    → its document → its PDS → /.well-known/oauth-protected-resource,
//            whose first authorization server is the page they sign in on
//
// Public reads through the configured AppView and PLC directory. Every one is
// best effort but the first: a handle nobody has stops here instead of failing
// on the host's page, and a lookup that couldn't ask says so, so the page can
// offer to go on anyway.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The public fields an account list keeps, one account of
/// `loadAccountProfiles`' answer. nil or `""` leaves what was saved.
public struct AccountProfile: Sendable, Hashable {
    public var handle: String?
    public var displayName: String?
    public var avatar: String?

    public init(handle: String? = nil, displayName: String? = nil, avatar: String? = nil) {
        self.handle = handle
        self.displayName = displayName
        self.avatar = avatar
    }
}

public struct IdentityService: Sendable {
    /// Seconds an AppView read may take.
    public static let profileTimeout: TimeInterval = 8
    /// Seconds someone's own host may take.
    public static let hostTimeout: TimeInterval = 4
    /// How many accounts one `getProfiles` takes.
    private static let profilesPerCall = 25

    private let hosts: HostSettings
    private let transport: any HTTPTransport

    public init(hosts: HostSettings, transport: any HTTPTransport) {
        self.hosts = hosts
        self.transport = transport
    }

    /// The account behind a handle or a DID (`SignInIdentity.normalize`'s
    /// answer), with the host it signs in at. Throws `IdentityNotFound` when no
    /// account has it, `IdentityLookupFailed` when that couldn't be asked, and
    /// `CancellationError` when the task was cancelled.
    public func resolveSignInIdentity(_ input: String) async throws -> SignInIdentity {
        var identity: SignInIdentity?
        if let response = try await answer(hosts.xrpcURL("app.bsky.actor.getProfile", [("actor", .string(input))]),
                                           within: Self.profileTimeout), response.ok {
            identity = SignInIdentity.identityFromProfile((try? response.json())?.foreign, input: input)
        }
        if identity == nil {
            identity = SignInIdentity.isDid(input)
                ? SignInIdentity(did: input)
                : SignInIdentity(did: try await didOf(handle: input), handle: input)
        }
        guard var found = identity else { throw IdentityLookupFailed(input: input) }
        found.host = try await resolveSignInHost(found.did)
        return found
    }

    /// The host a DID signs in at (`bsky.social`), or nil when it can't be
    /// told. Throws only `CancellationError`.
    public func resolveSignInHost(_ did: String) async throws -> String? {
        guard let pds = IdentityResolver.extractPdsEndpoint(try await document(of: did)) else { return nil }
        if let url = Self.metadataURL(pds),
           let response = try await answer(url, within: Self.hostTimeout), response.ok,
           let host = SignInIdentity.hostFromResourceMeta(try? response.json()) {
            return host
        }
        return SignInIdentity.hostLabelForPds(pds)
    }

    /// The faces and names of saved accounts as they are now, by DID, for those
    /// the AppView has: the first 25 only. Never throws: any failure is `[:]`,
    /// which leaves what was saved.
    public func loadAccountProfiles(_ dids: [String]) async -> [String: AccountProfile] {
        let list = Array(SocialRows.dids(dids).prefix(Self.profilesPerCall))
        guard !list.isEmpty else { return [:] }
        let query = list.map { "actors=" + FormURLEncoding.encode($0) }.joined(separator: "&")
        guard let response = try? await answer(hosts.xrpcURL("app.bsky.actor.getProfiles", rawQuery: query),
                                               within: Self.profileTimeout), response.ok else { return [:] }
        var out: [String: AccountProfile] = [:]
        for profile in (try? response.json())?.foreign.objectValue?["profiles"]?.arrayValue ?? [] {
            guard let found = SignInIdentity.identityFromProfile(profile, input: nil) else { continue }
            out[found.did] = AccountProfile(handle: found.handle, displayName: found.displayName, avatar: found.avatar)
        }
        return out
    }

    // MARK: Pieces

    /// `resolveHandle`: no account has it when the refusal says so
    /// (`SignInIdentity.saysNoAccount`); anything else, that it couldn't be asked.
    private func didOf(handle: String) async throws -> String {
        let response: HTTPResponse
        do {
            response = try await get(hosts.xrpcURL("com.atproto.identity.resolveHandle", [("handle", .string(handle))]),
                                     within: Self.profileTimeout)
        } catch let error where !(error is CancellationError) {
            throw IdentityLookupFailed(input: handle, cause: error)
        }
        let said = (try? response.json())?.objectValue
        if SignInIdentity.saysNoAccount(response.status, said) { throw IdentityNotFound(input: handle) }
        guard response.ok, let did = said?["did"]?.stringValue, !did.isEmpty else {
            throw IdentityLookupFailed(input: handle, cause: HTTPStatusError(
                status: response.status, message: "resolveHandle \(response.status)"))
        }
        return did
    }

    /// `new URL('/.well-known/oauth-protected-resource', pds)`: at the root of
    /// the PDS's origin, whatever path its document gives; nil when that isn't
    /// a web address.
    private static func metadataURL(_ pds: String) -> URL? {
        guard let scheme = URL(string: pds)?.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = WebAddress.host(pds), !host.isEmpty else { return nil }
        return URL(string: "\(scheme)://\(host)/.well-known/oauth-protected-resource")
    }

    /// A DID's document, or nil when it can't be read. Only a did:web's own
    /// host has a time limit; the directory's is the transport's.
    private func document(of did: String) async throws -> JSONObject? {
        let response: HTTPResponse?
        if did.hasPrefix("did:plc:") {
            response = try await answer(hosts.plcURL(did: did), within: nil)
        } else if did.hasPrefix("did:web:"),
                  let url = URL(string: "https://\(did.dropFirst("did:web:".count))/.well-known/did.json") {
            response = try await answer(url, within: Self.hostTimeout)
        } else {
            return nil
        }
        guard let response, response.ok else { return nil }
        return (try? response.json())?.objectValue
    }

    /// nil when nothing answered. Throws only `CancellationError`.
    private func answer(_ url: URL, within seconds: TimeInterval?) async throws -> HTTPResponse? {
        do {
            return try await get(url, within: seconds)
        } catch let error as CancellationError {
            throw error
        } catch {
            return nil
        }
    }

    /// A cancelled task is `CancellationError`, whatever the transport said.
    private func get(_ url: URL, within seconds: TimeInterval?) async throws -> HTTPResponse {
        try Task.checkCancellation()
        do {
            return try await transport.send(HTTPRequest(method: .GET, url: url, timeout: seconds))
        } catch {
            try Task.checkCancellation()
            throw error
        }
    }
}
