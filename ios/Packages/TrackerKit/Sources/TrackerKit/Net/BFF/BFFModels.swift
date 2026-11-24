// What the backend client reports and what it reads out of the backend's
// answers (03 §2.2, §2.4.3, §2.4.7, §3.4; oauth-client-backend.js).
//
// The answers are read the way the JS reads them, key by key, and never as
// a whole that one odd key can make unreadable: an answer of the session
// endpoint that failed to decode would read as "signed out". So each type
// here is read from the `JSONValue` of the reply (`init(json:)`), and its
// `Decodable` goes through that same reading. Keys the app does not read
// (a profile's `followersCount`, `banner`) are left where they are.
//
// `SpaceReadRecord` and `SpaceReadResult` are 03 §3.8's, declared here
// because `BFFClient.readSpace` returns them (03 §3.1); `SpaceService` uses
// them and does not declare them again.

/// Why a session has to be signed in to again (the client's
/// `signInReason`).
public enum SignInReason: String, Sendable, Hashable, Codable {
    /// The app's own session token is gone.
    case expired
    /// The token is good, but the PDS grant behind it died.
    case reauth

    /// oauth-client-backend.js#SIGN_IN_CODES: the two error codes of a 401
    /// that mean "sign in again". nil for every other code, and for none.
    public init?(code: String?) {
        guard let code else { return nil }
        if JSText.utf8Equal(code, SignInReason.expired.code) {
            self = .expired
        } else if JSText.utf8Equal(code, SignInReason.reauth.code) {
            self = .reauth
        } else {
            return nil
        }
    }

    /// The backend's error code that names this reason.
    public var code: String {
        switch self {
        case .expired: "FRONTEND_SESSION_INVALID"
        case .reauth: "OAUTH_SESSION_MISSING"
        }
    }
}

/// What the backend deployment can serve (`capabilities` of a session
/// answer). `spaces` is false unless the backend asked for the `space:`
/// grants at sign-in.
public struct BFFCapabilities: Sendable, Hashable, Codable {
    public var spaces: Bool

    public init(spaces: Bool = false) {
        self.spaces = spaces
    }

    /// `capabilities.spaces !== true` is the web's one reading of it
    /// (spaceService.js#probeSupport), so only the boolean `true` is true:
    /// a missing key, another value, or something that is no object at all
    /// reads as `{ spaces: false }`.
    init(json: JSONValue?) {
        spaces = json?.objectValue?["spaces"] == .bool(true)
    }

    /// Never fails on a JSON value: see `init(json:)`.
    public init(from decoder: any Decoder) throws {
        self.init(json: try JSONValue(from: decoder))
    }
}

/// Who is signed in: the client's `session`,
/// `{ did, sub, handle, displayName, avatar }`. `sub` is the DID again.
public struct BFFSessionInfo: Sendable, Hashable, Codable {
    public var did: String
    public var sub: String
    public var handle: String?
    public var displayName: String?
    public var avatar: String?

    /// `sub` is `did` unless one is given.
    public init(did: String, sub: String? = nil, handle: String? = nil, displayName: String? = nil, avatar: String? = nil) {
        self.did = did
        self.sub = sub ?? did
        self.handle = handle
        self.displayName = displayName
        self.avatar = avatar
    }

    /// A session as the profile cache holds one. nil without a `did`, which
    /// is what the cache is checked by (`s.did === this.userDid`). A `sub`
    /// that is missing is the DID; a name, handle or avatar that is not
    /// text is missing.
    init?(json: JSONValue?) {
        guard let object = json?.objectValue, let did = object["did"]?.stringValue else { return nil }
        self.init(did: did, sub: object["sub"]?.stringValue, handle: object["handle"]?.stringValue,
                  displayName: object["displayName"]?.stringValue, avatar: object["avatar"]?.stringValue)
    }

    /// - Throws: `DecodingError.dataCorrupted` for a value with no `did`.
    public init(from decoder: any Decoder) throws {
        guard let session = BFFSessionInfo(json: try JSONValue(from: decoder)) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "A session has a did."))
        }
        self = session
    }
}

/// The client's `getStatus()`: what the shell watches.
public struct AuthStatus: Sendable, Hashable {
    /// Signed in on a saved session the backend could not confirm.
    public var offline: Bool
    /// The backend said the session is over. The token, the agent and the
    /// queued writes are kept.
    public var needsSignIn: Bool
    public var signInReason: SignInReason?
    public var session: BFFSessionInfo?

    /// With nothing given, a client's state before anything happened.
    public init(offline: Bool = false, needsSignIn: Bool = false, signInReason: SignInReason? = nil, session: BFFSessionInfo? = nil) {
        self.offline = offline
        self.needsSignIn = needsSignIn
        self.signInReason = signInReason
        self.session = session
    }
}

/// What `initialize()` and `completeSignIn(callbackURL:)` answer.
public struct InitializeResult: Sendable, Hashable {
    public var authenticated: Bool
    public var session: BFFSessionInfo?
    /// true for a session the backend could not confirm, false for one it
    /// did. nil when not signed in, where the JS answer has no such key.
    public var offline: Bool?

    public init(authenticated: Bool, session: BFFSessionInfo? = nil, offline: Bool? = nil) {
        self.authenticated = authenticated
        self.session = session
        self.offline = offline
    }

    /// `{ authenticated: false, session: null }`.
    public static let signedOut = InitializeResult(authenticated: false)
}

/// The body of `GET /oauth/session` (03 §2.4.3), each key as the JS reads
/// it. A body that is not an object has none of them.
struct SessionResponse: Decodable, Sendable, Hashable {
    /// The boolean as sent; nil for anything else.
    var success: Bool?
    /// true for a truthy value (`data.authenticated`) and false only for
    /// the boolean `false` (`data?.authenticated === false`). nil for a
    /// missing key and for the other falsy values, which are neither.
    var authenticated: Bool?
    /// The same reading of `oauthSessionMissing`: true when truthy.
    var oauthSessionMissing: Bool?
    /// The error code as sent, when it is text.
    var code: String?
    /// The error's words as sent, when they are text.
    var error: String?
    /// nil when the answer names none: the caller's `{ spaces: false }`.
    var capabilities: BFFCapabilities?
    /// nil when the answer names no one: the caller keeps the DID it asked
    /// with (`data.user || { did: this.userDid }`).
    var user: User?

    struct User: Sendable, Hashable {
        var did: String
        var handle: String?
        var displayName: String?
        var avatar: String?

        /// nil without a `did` that is text and not empty. The backend
        /// always sends the DID it checked the token against, so a `user`
        /// without one is read as no user, where the JS would go on with
        /// `undefined` for a DID. The profile's other keys are not read.
        init?(json: JSONValue?) {
            guard let object = json?.objectValue, let did = object["did"]?.stringValue, !did.isEmpty else { return nil }
            self.did = did
            handle = object["handle"]?.stringValue
            displayName = object["displayName"]?.stringValue
            avatar = object["avatar"]?.stringValue
        }
    }

    init(json: JSONValue?) {
        let object = json?.objectValue ?? [:]
        success = object["success"]?.boolValue
        authenticated = SessionResponse.flag(object["authenticated"])
        oauthSessionMissing = SessionResponse.flag(object["oauthSessionMissing"])
        code = object["code"]?.stringValue
        error = object["error"]?.stringValue
        capabilities = object["capabilities"]?.objectValue == nil ? nil : BFFCapabilities(json: object["capabilities"])
        user = User(json: object["user"])
    }

    /// - Throws: only what the decoder throws for a text that is not JSON.
    init(from decoder: any Decoder) throws {
        self.init(json: try JSONValue(from: decoder))
    }

    /// A key the JS reads both as `!!x` and as `x === false`.
    private static func flag(_ value: JSONValue?) -> Bool? {
        if jsTruthy(value) { return true }
        return value == .bool(false) ? false : nil
    }
}

/// One record of a read across a space's members (`POST /spaces/read`,
/// 03 §2.4.7): whose repo it is in, where, and what it holds.
public struct SpaceReadRecord: Sendable, Hashable, Codable {
    public var did: String
    public var collection: String
    public var rkey: String
    public var cid: String?
    /// `<space>/<did>/<collection>/<rkey>`, as the backend wrote it.
    public var uri: String
    /// nil where the backend sent `null`: the host gave no value.
    public var value: JSONValue?

    public init(did: String, collection: String, rkey: String, cid: String? = nil, uri: String, value: JSONValue? = nil) {
        self.did = did
        self.collection = collection
        self.rkey = rkey
        self.cid = cid
        self.uri = uri
        self.value = value
    }

    /// nil for a row without `did`, `collection`, `rkey` and `uri` as
    /// text. The backend writes all four on every row.
    init?(json: JSONValue?) {
        guard let object = json?.objectValue,
              let did = object["did"]?.stringValue, let collection = object["collection"]?.stringValue,
              let rkey = object["rkey"]?.stringValue, let uri = object["uri"]?.stringValue
        else { return nil }
        let value = object["value"]
        self.init(did: did, collection: collection, rkey: rkey, cid: object["cid"]?.stringValue, uri: uri,
                  value: value == .null ? nil : value)
    }

    /// - Throws: `DecodingError.dataCorrupted` for a value that is no row.
    public init(from decoder: any Decoder) throws {
        guard let record = SpaceReadRecord(json: try JSONValue(from: decoder)) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "A space record has a did, a collection, an rkey and a uri."))
        }
        self = record
    }
}

/// The answer of `BFFClient.readSpace`: `data` of `POST /spaces/read`.
public struct SpaceReadResult: Sendable, Hashable, Codable {
    /// The space as the backend parsed it.
    public var space: String?
    /// In the order asked for: by collection, then by member, then as the
    /// member's host listed them.
    public var records: [SpaceReadRecord]
    /// The DIDs that were read, or tried.
    public var members: [String]
    /// true when a member's host failed. A caller that shows the records
    /// says so.
    public var partial: Bool
    public var failures: [Failure]

    /// A member whose records could not be read, and the host's words.
    public struct Failure: Sendable, Hashable, Codable {
        public var did: String
        public var error: String

        public init(did: String, error: String) {
            self.did = did
            self.error = error
        }

        init?(json: JSONValue) {
            guard let object = json.objectValue, let did = object["did"]?.stringValue else { return nil }
            self.init(did: did, error: object["error"]?.stringValue ?? "")
        }

        /// - Throws: `DecodingError.dataCorrupted` for a value with no `did`.
        public init(from decoder: any Decoder) throws {
            guard let failure = Failure(json: try JSONValue(from: decoder)) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "A failure names a did."))
            }
            self = failure
        }
    }

    public init(space: String? = nil, records: [SpaceReadRecord] = [], members: [String] = [], partial: Bool = false,
                failures: [Failure] = []) {
        self.space = space
        self.records = records
        self.members = members
        self.partial = partial
        self.failures = failures
    }

    /// As the web reads the answer: `out?.records || []`,
    /// `out?.members || []`, `!!out?.partial`. So an answer with no `data`
    /// is an empty read, and a row that is no record, a member that is no
    /// text and a failure with no DID are left out.
    init(json: JSONValue?) {
        let object = json?.objectValue ?? [:]
        self.init(
            space: object["space"]?.stringValue,
            records: (object["records"]?.arrayValue ?? []).compactMap { SpaceReadRecord(json: $0) },
            members: (object["members"]?.arrayValue ?? []).compactMap(\.stringValue),
            partial: jsTruthy(object["partial"]),
            failures: (object["failures"]?.arrayValue ?? []).compactMap { Failure(json: $0) })
    }

    /// Never fails on a JSON value: see `init(json:)`.
    public init(from decoder: any Decoder) throws {
        self.init(json: try JSONValue(from: decoder))
    }
}
