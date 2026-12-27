// A record page's at:// URI, and why there is none yet
// (docs/ios/port/11-screens-home-checkin.md §2.2; `src/hooks/useRecordUri.js`,
// `useResolvedDid.js#useResolvedActor`). `RecordUriState` (the app) runs the
// lookup and holds Try again; what each answer means is here, so a handle that
// doesn't resolve is said instead of loading for ever.

import Foundation

/// Where turning an address's actor (a handle or a DID) into a DID stands.
public enum ActorLookup: Sendable, Hashable {
    case ready(did: String)
    case resolving
    /// An answer of no: no account has the handle.
    case missing
    /// No connection; the lookup runs again when it is back.
    case offline
    /// Nothing answered; Try again asks once more.
    case failed

    public var status: RecordUriFacts.Status {
        switch self {
        case .ready: .ready
        case .resolving: .resolving
        case .missing: .missing
        case .offline: .offline
        case .failed: .failed
        }
    }

    public var did: String? {
        if case .ready(let did) = self { did } else { nil }
    }
}

/// A record page's address, read.
public struct RecordUriFacts: Sendable, Hashable {
    public enum Status: String, Sendable, Hashable, CaseIterable { case ready, resolving, missing, offline, failed }

    /// Set exactly when `status` is `ready`.
    public let uri: String?
    public let status: Status

    public init(uri: String?, status: Status) {
        self.uri = uri
        self.status = status
    }
}

public enum RecordUriRule {
    /// The actor as it is looked up: trimmed, one leading `@` dropped.
    public static func actor(_ raw: String?) -> String {
        let text = JSText.trim(raw ?? "").utf8
        return String(decoding: text.first == UInt8(ascii: "@") ? text.dropFirst() : text[...], as: UTF8.self)
    }

    /// What a resolved handle is kept under for the session, and what two
    /// lookups at once share.
    public static func cacheKey(_ actor: String) -> String { GoalText.jsLowerCase(actor) }

    /// Before any lookup. `.resolving` is the one answer that asks for one.
    /// `cachedDid`: what an earlier lookup of this handle found.
    public static func start(actor raw: String?, cachedDid: String?, online: Bool) -> ActorLookup {
        let actor = actor(raw)
        if actor.isEmpty { return .missing }
        if SignInIdentity.isDid(actor) { return .ready(did: actor) }
        if let cachedDid, !cachedDid.isEmpty { return .ready(did: cachedDid) }
        return online ? .resolving : .offline
    }

    /// The lookup answered.
    public static func answered(_ did: String?) -> ActorLookup {
        if let did, SignInIdentity.isDid(did) { .ready(did: did) } else { .missing }
    }

    /// The lookup threw. `why` is `TrackerPage.remoteReadFailure`'s reading.
    public static func threw(_ why: RemoteReadFailure, online: Bool) -> ActorLookup {
        if why == .missing { return .missing }
        return online ? .failed : .offline
    }

    /// The page's URI. A space's address names its author's DID, so nothing is
    /// looked up; any other waits for `lookup`, and its key is decoded here (the
    /// route keeps it as written, the router's params don't). A profile's
    /// address names no record, and neither does one whose parts hold a slash:
    /// its URI would read as another record's.
    public static func facts(_ route: RecordRoute, lookup: ActorLookup) -> RecordUriFacts {
        switch route {
        case .profile: return RecordUriFacts(uri: nil, status: lookup.did == nil ? lookup.status : .missing)
        case .record(let actor, let nsid, let rkey, let space, _), .recordEdit(let actor, let nsid, let rkey, let space, _):
            let author = space == nil ? lookup.did : actor
            if let author {
                let key = space == nil ? URIComponent.decode(rkey) ?? rkey : rkey
                let uri = Permalinks.recordUri(actor: author, nsid: nsid, rkey: key, space: space)
                if Permalinks.splitAtUri(uri) == SplitURI(did: author, collection: nsid, rkey: key, space: space) {
                    return RecordUriFacts(uri: uri, status: .ready)
                }
            }
            return RecordUriFacts(uri: nil, status: space != nil || lookup.did != nil ? .missing : lookup.status)
        }
    }
}
