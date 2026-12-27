// Who a sign-in handle belongs to, worded
// (docs/ios/port/11-screens-home-checkin.md §11.1, §11.3, C-196;
// `src/utils/signInIdentity.js`). The sign-in and the Accounts sheet look the
// account up before the trip to its host (03's `IdentityService`), so they can
// ask "Is this you?" and say where the reader is about to go. The parsing and
// the words only.

import Foundation

/// A handle that resolves to no account at all.
public struct IdentityNotFound: Error, Sendable, Hashable, CustomStringConvertible {
    public let input: String

    public init(input: String) { self.input = input }

    public var message: String { "No account found for \(input)" }
    public var description: String { message }
}

/// The lookup itself failed (offline, the AppView down): the handle may be fine.
public struct IdentityLookupFailed: Error, Sendable, CustomStringConvertible {
    public let input: String
    public let cause: (any Error)?

    public init(input: String, cause: (any Error)? = nil) {
        self.input = input
        self.cause = cause
    }

    public var message: String { "Could not look up \(input)" }
    public var description: String { message }
}

/// An account as the sign-in names it: its public fields, and the host it
/// signs in at.
public struct SignInIdentity: Sendable, Hashable {
    /// `""` when only a handle is known.
    public var did: String
    public var handle: String?
    public var displayName: String?
    public var avatar: String?
    public var host: String?

    public init(did: String, handle: String? = nil, displayName: String? = nil, avatar: String? = nil,
                host: String? = nil) {
        self.did = did
        self.handle = handle
        self.displayName = displayName
        self.avatar = avatar
        self.host = host
    }
}

extension SignInIdentity {
    /// Whether `resolveHandle`'s refusal says that no account has the handle:
    /// the reference server's 400 "Unable to resolve handle", the lexicon's
    /// HandleNotFound, or that no handle is written so. `said` is its XRPC
    /// error, nil for a page. Any other refusal, a 403 or a bare 404 too, may
    /// come from in front of the server and says nothing about the handle.
    static func saysNoAccount(_ status: Int, _ said: JSONObject?) -> Bool {
        guard status == 400 || status == 404, let said else { return false }
        if said["error"]?.stringValue == "HandleNotFound" { return true }
        // /unable to resolve handle|handle not found|valid handle/i
        let words = (said["message"]?.stringValue ?? "").utf8.map { (0x41...0x5A).contains($0) ? $0 + 0x20 : $0 }
        return ["unable to resolve handle", "handle not found", "valid handle"].contains { words.firstRange(of: Array($0.utf8)) != nil }
    }
}

// MARK: - What was typed

extension SignInIdentity {
    /// `classifySignInInput`'s answers.
    public enum InputKind: String, Sendable, Hashable {
        case empty
        /// A PDS or entryway's address.
        case url
        case did, handle
    }

    /// Characters a paste can carry that no handle holds: zero-width and
    /// direction controls.
    private static func isInvisible(_ u: Unicode.Scalar) -> Bool {
        switch u.value {
        case 0x200B...0x200D, 0xFEFF, 0x202A...0x202E, 0x2066...0x2069: true
        default: false
        }
    }

    /// `normalizeSignInInput`: what was typed, cleaned: invisible characters
    /// out, one Unicode form, trimmed, lower case, a leading `@` dropped, and a
    /// pasted bsky.app profile link read as its handle. A host's address
    /// passes as it is.
    public static func normalize(_ raw: String?) -> String {
        var seen = String.UnicodeScalarView()
        for u in (raw ?? "").unicodeScalars where !isInvisible(u) { seen.append(u) }
        var value = JSText.trim(String(seen).precomposedStringWithCompatibilityMapping)
        if let actor = profileLinkActor(value) { value = URIComponent.decode(actor) ?? actor }
        if isWebAddress(value) { return value }
        return GoalText.jsLowerCase(String(decoding: value.utf8.drop { $0 == UInt8(ascii: "@") }, as: UTF8.self))
    }

    /// `/^https?:\/\/(?:www\.)?bsky\.app\/profile\/([^/?#\s]+)/i`.
    private static func profileLinkActor(_ text: String) -> String? {
        guard var rest = afterScheme(text) else { return nil }
        if let bare = dropping("www.", from: rest) { rest = bare }
        guard let actor = dropping("bsky.app/profile/", from: rest) else { return nil }
        var out = String.UnicodeScalarView()
        for u in String(decoding: actor, as: UTF8.self).unicodeScalars {
            if u == "/" || u == "?" || u == "#" || JSText.isWhitespace(u) { break }
            out.append(u)
        }
        return out.isEmpty ? nil : String(out)
    }

    /// `/^https?:\/\//i`.
    private static func isWebAddress(_ text: String) -> Bool { afterScheme(text) != nil }

    private static func afterScheme(_ text: String) -> Substring.UTF8View? {
        dropping("https://", from: text.utf8[...]) ?? dropping("http://", from: text.utf8[...])
    }

    /// `rest` after `prefix`, A to Z in any case.
    private static func dropping(_ prefix: String, from rest: Substring.UTF8View) -> Substring.UTF8View? {
        let head = rest.prefix(prefix.utf8.count).map { (0x41...0x5A).contains($0) ? $0 + 0x20 : $0 }
        return head.elementsEqual(prefix.utf8) ? rest.dropFirst(prefix.utf8.count) : nil
    }

    /// `classifySignInInput`, over what `normalize` gave.
    public static func classify(_ value: String?) -> InputKind {
        let v = value ?? ""
        if v.isEmpty { return .empty }
        if isWebAddress(v) { return .url }
        return isDid(v) ? .did : .handle
    }

    static func isDid(_ value: String?) -> Bool { value.map { PathText.hasPrefix($0, "did:") } ?? false }
}

// MARK: - Hosts

extension SignInIdentity {
    /// `hostnameOf`: an address's host, lower case and without its port, or nil.
    public static func hostnameOf(_ url: String?) -> String? { url.flatMap(WebAddress.hostname) }

    /// `hostLabelForPds`: the host a reader recognises for a PDS. Bluesky's own
    /// sit behind bsky.social, which is the page they sign in on.
    public static func hostLabelForPds(_ endpoint: String?) -> String? {
        guard let host = hostnameOf(endpoint) else { return nil }
        return host == "bsky.network" || host.hasSuffix(".bsky.network") ? "bsky.social" : host
    }

    /// `hostFromResourceMeta`: where the reader approves the app, from a PDS's
    /// `/.well-known/oauth-protected-resource`: its first authorization server
    /// that is an address, or nil when it names none.
    public static func hostFromResourceMeta(_ meta: JSONValue?) -> String? {
        for server in meta?.objectValue?["authorization_servers"]?.arrayValue ?? [] {
            if let host = hostnameOf(server.stringValue) { return host }
        }
        return nil
    }
}

// MARK: - The account

extension SignInIdentity {
    /// `identityFromProfile`: from a public `app.bsky.actor.getProfile` answer;
    /// nil when it names no account. `input` stands in for a handle the
    /// AppView marks invalid, unless it is a DID. `host` is the caller's to add.
    public static func identityFromProfile(_ profile: JSONValue?, input: String?) -> SignInIdentity? {
        guard let profile = profile?.objectValue, let did = profile["did"]?.stringValue, isDid(did) else { return nil }
        let given = profile["handle"].flatMap { jsTruthy($0) ? jsString($0) : nil }
        let typed = isDid(input) ? nil : input
        let handle = given == "handle.invalid" ? typed : given ?? typed
        let name = profile["displayName"].flatMap { jsTruthy($0) ? JSText.trim(jsString($0)) : nil }
        let avatar = profile["avatar"]?.stringValue
        return SignInIdentity(did: did, handle: nonEmpty(handle), displayName: nonEmpty(name), avatar: nonEmpty(avatar))
    }

    private static func nonEmpty(_ text: String?) -> String? { text.flatMap { $0.isEmpty ? nil : $0 } }

    /// The handle, when it is one.
    private var ownHandle: String? {
        guard let handle, !handle.isEmpty, !Self.isDid(handle) else { return nil }
        return handle
    }

    /// `identityHandle`: `@alex.bsky.social`, else the DID, else `""`.
    public var identityHandle: String { ownHandle.map { "@\($0)" } ?? did }

    /// `identityName`: the display name, else the handle, else the DID.
    public var identityName: String {
        if let displayName, !displayName.isEmpty, !Self.isDid(displayName) { return displayName }
        return ownHandle ?? did
    }

    /// `signInIdOf`: what to sign in with: the DID when known (a saved handle
    /// can be out of date), else the handle.
    public static func signInIdOf(_ identity: SignInIdentity?) -> String? {
        guard let identity else { return nil }
        return isDid(identity.did) ? identity.did : identity.ownHandle
    }
}

// MARK: - Words

extension SignInIdentity {
    /// The button that leaves for the host.
    public static func continueWords(_ host: String?) -> String {
        nonEmpty(host).map { "Continue at \($0)" } ?? "Continue to your host"
    }

    /// Its busy label, once pressed.
    public static func openingWords(_ host: String?) -> String {
        nonEmpty(host).map { "Opening \($0)" } ?? "Opening your host"
    }

    /// The line under it: the password is typed on the host's own page.
    public static func hostPageWords(_ host: String?) -> String {
        "You sign in on \(nonEmpty(host) ?? "your host")’s own page, then come straight back."
    }

    /// A handle no account has.
    public static func notFoundWords(_ value: String?) -> String {
        "No account has the handle @\(withoutAt(value)). Check the spelling, or use your full handle, like alex.bsky.social."
    }

    /// A lookup that failed: the handle may still be fine.
    public static func lookupFailedWords(_ value: String?) -> String {
        "Couldn’t look up @\(withoutAt(value)) just now."
    }

    private static func withoutAt(_ value: String?) -> String {
        let text = (value ?? "").utf8
        return String(decoding: text.first == UInt8(ascii: "@") ? text.dropFirst() : text[...], as: UTF8.self)
    }
}
