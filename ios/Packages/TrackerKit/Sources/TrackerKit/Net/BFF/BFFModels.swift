// Net/BFF/BFFModels.swift (owner 03; docs/ios/port/03-services.md §3.4, §2.2,
// §2.2a; `oauth-client-backend.js`): what the backend says about a session and
// what the client answers with. Every reading of a backend body is the JS's:
// a missing or wrong-typed member is its default, never a decode failure, so a
// backend a version ahead or behind never signs anyone out.

import Foundation

/// Why the app asks for a sign-in while it stays usable (`signInReason`).
public enum SignInReason: String, Sendable, Codable {
    /// The app's own session token is gone or ran out.
    case expired
    /// The token stands, but the account's server ended the grant behind it.
    case reauth
    /// The grant is older than the app's scope and misses one of its own collections.
    case scope

    /// `SIGN_IN_CODES`: the two codes of a 401 that end the session.
    static func ofCode(_ code: String?) -> SignInReason? {
        switch code {
        case "FRONTEND_SESSION_INVALID": .expired
        case "OAUTH_SESSION_MISSING": .reauth
        default: nil
        }
    }
}

/// What the backend deployment can serve.
public struct BFFCapabilities: Codable, Sendable, Hashable {
    /// Whether this app can use private spaces here: sign-in asked for the
    /// `space:` grants, and spaces are in `spacesForm`. False hides
    /// everything about them.
    public var spaces: Bool = false
    /// Whether it has `POST /account/delete`: a server that doesn't can't
    /// finish a deletion, so none begins.
    public var accountDeletion: Bool = false

    /// The one form of private spaces this app reads and writes: the alpha's.
    /// The network has left it, and the backend with it, which says only that
    /// spaces are on. So they are off in every build that isn't a preview,
    /// whose backend names the form, until the app is ported (C-283); then this goes.
    static let spacesForm = "alpha"

    public init(spaces: Bool = false, accountDeletion: Bool = false) {
        self.spaces = spaces
        self.accountDeletion = accountDeletion
    }

    init(json: JSONValue?) {
        spaces = json?.objectValue?["spaces"] == .bool(true) && json?.objectValue?["spacesForm"] == .string(Self.spacesForm)
        accountDeletion = json?.objectValue?["accountDeletion"] == .bool(true)
    }

    public init(from decoder: any Decoder) throws {
        self.init(json: try JSONValue(from: decoder))
    }

    var json: OrderedJSON {
        .object([.init("spaces", .bool(spaces)), .init("spacesForm", spaces ? .string(Self.spacesForm) : .null),
                 .init("accountDeletion", .bool(accountDeletion))])
    }
}

/// What the session may write, beyond the app's own collections. nil wherever
/// the JS has `null`: an older backend, a grant the backend couldn't read, an
/// offline launch with nothing cached.
public struct BFFGrants: Codable, Sendable, Hashable {
    /// The granted scope as stored.
    public var scope: String?
    /// `transition:generic`: everything.
    public var generic: Bool
    /// `generic`, or a `repo:` grant on `*`.
    public var anyCollection: Bool
    /// Collections outside the app's own it may create records in, sorted.
    public var collections: [String]
    /// The app's own collections an older grant doesn't cover.
    public var missingAppCollections: [String]
    /// Whether a photo may be uploaded.
    public var images: Bool

    public init(scope: String? = nil, generic: Bool = false, anyCollection: Bool = false, collections: [String] = [],
                missingAppCollections: [String] = [], images: Bool = false) {
        self.scope = scope
        self.generic = generic
        self.anyCollection = anyCollection
        self.collections = collections
        self.missingAppCollections = missingAppCollections
        self.images = images
    }

    /// nil for anything but an object (`data.grants || null`).
    init?(json: JSONValue?) {
        guard let o = json?.objectValue else { return nil }
        func strings(_ key: String) -> [String] { o[key]?.arrayValue?.compactMap(\.stringValue) ?? [] }
        self.init(scope: o["scope"]?.stringValue, generic: o["generic"] == .bool(true),
                  anyCollection: o["anyCollection"] == .bool(true), collections: strings("collections"),
                  missingAppCollections: strings("missingAppCollections"), images: o["images"] == .bool(true))
    }

    /// Lenient: a missing or wrong-typed member reads false, `[]` or nil.
    public init(from decoder: any Decoder) throws {
        self = BFFGrants(json: try JSONValue(from: decoder)) ?? BFFGrants()
    }

    var json: OrderedJSON {
        .object([
            .init("scope", scope.map(OrderedJSON.string) ?? .null),
            .init("generic", .bool(generic)),
            .init("anyCollection", .bool(anyCollection)),
            .init("collections", .array(collections.map(OrderedJSON.string))),
            .init("missingAppCollections", .array(missingAppCollections.map(OrderedJSON.string))),
            .init("images", .bool(images)),
        ])
    }
}

/// Who is signed in, as the backend last said (`client.session`).
public struct BFFSessionInfo: Codable, Sendable, Hashable {
    public var did: String
    public var sub: String
    public var handle: String?
    public var displayName: String?
    public var avatar: String?

    public init(did: String, sub: String? = nil, handle: String? = nil, displayName: String? = nil, avatar: String? = nil) {
        self.did = did
        self.sub = sub ?? did
        self.handle = handle
        self.displayName = displayName
        self.avatar = avatar
    }

    /// nil without a DID.
    init?(json: JSONValue?) {
        guard let o = json?.objectValue, let did = o["did"]?.stringValue, !did.isEmpty else { return nil }
        self.init(did: did, sub: o["sub"]?.stringValue, handle: o["handle"]?.stringValue,
                  displayName: o["displayName"]?.stringValue, avatar: o["avatar"]?.stringValue)
    }

    /// A member the session lacks is left out, as `JSON.stringify` leaves `undefined`.
    var json: OrderedJSON {
        let public_: [(String, String?)] = [("handle", handle), ("displayName", displayName), ("avatar", avatar)]
        return .object([.init("did", .string(did)), .init("sub", .string(sub))]
            + public_.compactMap { key, value in value.map { .init(key, .string($0)) } })
    }
}

/// `getStatus()`: what `statusUpdates` carries.
public struct AuthStatus: Sendable, Hashable {
    /// Signed in on the saved session, without the backend's word for it.
    public var offline: Bool
    /// The session is over: writes keep queuing until someone signs in again.
    public var needsSignIn: Bool
    public var signInReason: SignInReason?
    public var session: BFFSessionInfo?

    public init(offline: Bool = false, needsSignIn: Bool = false, signInReason: SignInReason? = nil,
                session: BFFSessionInfo? = nil) {
        self.offline = offline
        self.needsSignIn = needsSignIn
        self.signInReason = signInReason
        self.session = session
    }
}

/// `initialize()`'s answer. `offline` is nil when nobody is signed in.
public struct InitializeResult: Sendable, Hashable {
    public var authenticated: Bool
    public var session: BFFSessionInfo?
    public var offline: Bool?

    public init(authenticated: Bool, session: BFFSessionInfo? = nil, offline: Bool? = nil) {
        self.authenticated = authenticated
        self.session = session
        self.offline = offline
    }
}

/// The GET /oauth/session body, read as `_applySession` reads it. Other fields are ignored.
struct SessionResponse: Decodable, Sendable, Hashable {
    /// The profile's fields; `did` is nil when the body names none.
    struct User: Sendable, Hashable {
        var did: String?
        var handle: String?
        var displayName: String?
        var avatar: String?
    }

    var authenticated: Bool
    var oauthSessionMissing: Bool
    var code: String?
    var capabilities: BFFCapabilities
    var grants: BFFGrants?
    var user: User?
    /// Where the account signs in: its authorization server (`iss`).
    var issuer: String?

    /// This session's account had its data deleted (§4.6 of
    /// docs/design/account-deletion.md). Believed from here alone.
    var isDataDeleted: Bool { code == "DATA_DELETED" && !authenticated }

    init(json: JSONValue) {
        let o = json.objectValue ?? [:]
        authenticated = jsTruthy(o["authenticated"])
        oauthSessionMissing = jsTruthy(o["oauthSessionMissing"])
        code = o["code"]?.stringValue
        capabilities = BFFCapabilities(json: o["capabilities"])
        grants = BFFGrants(json: o["grants"])
        issuer = o["issuer"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
        user = o["user"]?.objectValue.map { u in
            User(did: u["did"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }, handle: u["handle"]?.stringValue,
                 displayName: u["displayName"]?.stringValue, avatar: u["avatar"]?.stringValue)
        }
    }

    init(from decoder: any Decoder) throws {
        self.init(json: try JSONValue(from: decoder))
    }

    /// Whether the session is live, and that account's: a body that names nobody is taken at its word.
    func isSignedIn(as did: String) -> Bool {
        authenticated && (user?.did ?? did) == did
    }

    /// `data.user || { did }` as the session the app keeps.
    func session(orDid did: String) -> BFFSessionInfo {
        BFFSessionInfo(did: user?.did ?? did, handle: user?.handle, displayName: user?.displayName, avatar: user?.avatar)
    }
}

/// `requestAccess(collections:)`'s answer.
public enum StepUpAnswer: Sendable, Hashable {
    /// Nothing needed adding.
    case already
    /// Where the account's server shows what is being added: open it in the web auth sheet.
    case authURL(URL)
}

/// What the account you're in still has queued after trying to send it.
public struct ChangesLeft: Sendable, Hashable {
    /// How many changes wait until it is back.
    public var pending: Int
    /// How many of them this phone's storage wouldn't take: they are only in
    /// the app's memory.
    public var unkept: Int

    public init(pending: Int = 0, unkept: Int = 0) {
        self.pending = pending
        self.unkept = unkept
    }
}

/// `switchTo`'s answer (03 §2.2a).
public struct AccountSwitch: Sendable, Hashable {
    public enum Reason: String, Sendable, Hashable {
        /// Its session ended: sign in at its host.
        case signedOut = "signed-out"
        /// Its token stands, but the grant behind it is gone: sign in at its host.
        case reauth
        /// Changes of the account you're in are still queued (`AuthSession.switchAccount` only).
        case pending
        /// Its data was deleted from another device, so it is gone from this one.
        case deleted
    }

    public var ok: Bool
    /// It is the account the app is in already.
    public var same: Bool = false
    /// It moved without the backend's word: the app opens on that account's snapshot.
    public var offline: Bool = false
    public var reason: Reason? = nil
    /// With `.pending`: how many.
    public var pending: Int? = nil
    /// With `.pending`: how many of them this phone can't keep.
    public var unkept = 0

    public init(ok: Bool, same: Bool = false, offline: Bool = false, reason: Reason? = nil, pending: Int? = nil,
                unkept: Int = 0) {
        self.ok = ok
        self.same = same
        self.offline = offline
        self.reason = reason
        self.pending = pending
        self.unkept = unkept
    }
}

/// One record of someone's repo in a space, as `POST /spaces/read` assembles them.
public struct SpaceReadRecord: Sendable, Hashable, Codable {
    public var did: String
    public var collection: String
    public var rkey: String
    public var cid: String?
    public var uri: String
    public var value: JSONValue?

    public init(did: String, collection: String, rkey: String, cid: String? = nil, uri: String, value: JSONValue? = nil) {
        self.did = did
        self.collection = collection
        self.rkey = rkey
        self.cid = cid
        self.uri = uri
        self.value = value
    }

    /// nil for a row that names no record.
    init?(json: JSONValue) {
        guard let o = json.objectValue, let did = o["did"]?.stringValue, let collection = o["collection"]?.stringValue,
              let rkey = o["rkey"]?.stringValue, let uri = o["uri"]?.stringValue else { return nil }
        self.init(did: did, collection: collection, rkey: rkey, cid: o["cid"]?.stringValue, uri: uri,
                  value: o["value"].flatMap { $0.isNull ? nil : $0.foreign })
    }
}

/// `readSpace`'s answer: one or more collections across every member's repo.
public struct SpaceReadResult: Sendable, Hashable, Codable {
    public struct Failure: Sendable, Hashable, Codable {
        public var did: String
        public var error: String

        public init(did: String, error: String) {
            self.did = did
            self.error = error
        }
    }

    public var space: String?
    /// Collections in the order asked for; within one, members in theirs.
    public var records: [SpaceReadRecord]
    public var members: [String]
    /// At least one member's host failed, or a row of theirs couldn't be read:
    /// say so, never hide it.
    public var partial: Bool
    public var failures: [Failure]

    public init(space: String? = nil, records: [SpaceReadRecord] = [], members: [String] = [], partial: Bool = false,
                failures: [Failure] = []) {
        self.space = space
        self.records = records
        self.members = members
        self.partial = partial
        self.failures = failures
    }

    /// nil for an answer with no `records` in it: nothing was read, which is not "nothing there".
    init?(json: JSONValue?) {
        guard let o = json?.objectValue, let records = json?.rows("records") else { return nil }
        let read = records.compactMap(SpaceReadRecord.init(json:))
        self.init(space: o["space"]?.stringValue,
                  records: read,
                  members: o["members"]?.arrayValue?.compactMap(\.stringValue) ?? [],
                  partial: jsTruthy(o["partial"]) || read.count < records.count,
                  failures: o["failures"]?.arrayValue?.compactMap { row in
                      guard let f = row.objectValue, let did = f["did"]?.stringValue else { return nil }
                      return Failure(did: did, error: f["error"]?.stringValue ?? "")
                  } ?? [])
    }
}
