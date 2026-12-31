// Net/BFF/BFFGroupModels.swift (owner 03; docs/ios/port/03-services.md
// §2.4.15, §3.4; `backend/api/groups/[action].js`): what `/groups/*` takes and
// answers. Read as every body of the backend's is: a missing or wrong-typed
// member is its default.

import Foundation

/// `ACT_METHODS`: what the app may do as a group. The group's host checks each
/// one against the person's roles.
public enum GroupActMethod: String, Sendable, CaseIterable {
    case createRecord = "com.atproto.space.createRecord"
    case putRecord = "com.atproto.space.putRecord"
    case deleteRecord = "com.atproto.space.deleteRecord"
    case applyWrites = "com.atproto.space.applyWrites"
    case createSpace = "com.atproto.space.createSpace"
    case updateSpace = "com.atproto.space.updateSpace"
    case deleteSpace = "com.atproto.space.deleteSpace"
    case getSpace = "com.atproto.space.getSpace"
    case getRecord = "com.atproto.space.getRecord"
    case listRecords = "com.atproto.space.listRecords"
    case listJoinRequests = "org.atgrp.listJoinRequests"
    case denyJoinRequest = "org.atgrp.denyJoinRequest"
    case getSession = "com.atproto.server.getSession"
    // Its public repo, for its declaration alone.
    case getPublicRecord = "com.atproto.repo.getRecord"
    case putPublicRecord = "com.atproto.repo.putRecord"
    case deletePublicRecord = "com.atproto.repo.deleteRecord"
}

/// `RPC_METHODS`: what someone asks a group's host as themselves, through
/// their own. The `internal` ones are group-host's: another host may not have
/// them.
public enum GroupRPCMethod: String, Sendable, CaseIterable {
    case requestJoin = "org.atgrp.requestJoin"
    case cancelJoinRequest = "org.atgrp.cancelJoinRequest"
    case leaveGroup = "org.atgrp.leaveGroup"
    case getJoinRequest = "org.atgrp.internal.getJoinRequest"
    case getGroup = "org.atgrp.internal.getGroup"
    case listInvites = "org.atgrp.internal.listInvites"
    case declineInvite = "org.atgrp.internal.declineInvite"
    case deleteGroup = "org.atgrp.internal.deleteGroup"
    // Asked of the app's own group host, not a group's.
    case createGroup = "org.atgrp.internal.createGroup"
    case getActorInvites = "org.atgrp.internal.getActorInvites"
}

/// The host New group starts groups on.
public struct AtGroupHost: Sendable, Hashable {
    public var url: String
    /// Its name, as New group says it.
    public var host: String
    public var did: String?
    /// What a group's address may end in, the first the one offered.
    public var domains: [String]

    public init(url: String, host: String, did: String? = nil, domains: [String] = []) {
        self.url = url
        self.host = host
        self.did = did
        self.domains = domains
    }

    /// nil where the backend names none.
    init?(json: JSONValue?) {
        guard let o = json?.objectValue, let url = AtGroupIdentity.text(o["url"]) else { return nil }
        self.init(url: url, host: AtGroupIdentity.text(o["host"]) ?? URL(string: url)?.host() ?? url, did: AtGroupIdentity.text(o["did"]),
                  domains: o["domains"]?.arrayValue?.compactMap(AtGroupIdentity.text) ?? [])
    }
}

/// Who a group is, found by its handle or DID.
public struct AtGroupIdentity: Sendable, Hashable {
    public var did: String
    public var handle: String?
    /// The host it lives on, and that host's own DID; nil when it didn't say.
    public var host: String?
    public var hostDid: String?

    public init(did: String, handle: String? = nil, host: String? = nil, hostDid: String? = nil) {
        self.did = did
        self.handle = handle
        self.host = host
        self.hostDid = hostDid
    }

    /// nil without a DID.
    init?(json: JSONValue?) {
        guard let o = json?.objectValue, let did = Self.text(o["did"]), AtGroups.isDID(did) else { return nil }
        self.init(did: did, handle: Self.text(o["handle"]), host: Self.text(o["host"]), hostDid: Self.text(o["hostDid"]))
    }

    fileprivate static func text(_ value: JSONValue?) -> String? {
        value?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
    }
}

/// This person's own session as a group. It is the server's: the app holds
/// none of it, and asks.
public struct AtGroupSession: Sendable, Hashable {
    public var isSignedIn: Bool
    /// What the host let it do.
    public var scope: String?

    public init(isSignedIn: Bool, scope: String? = nil) {
        self.isSignedIn = isSignedIn
        self.scope = scope
    }

    public static let signedOut = AtGroupSession(isSignedIn: false)

    /// nil for a body that doesn't say, which is no answer rather than a no.
    init?(json: JSONValue?) {
        guard let o = json?.objectValue, let signedIn = o["signedIn"]?.boolValue else { return nil }
        self.init(isSignedIn: signedIn, scope: o["scope"]?.stringValue)
    }
}

/// A picture out of a group's space.
public struct AtGroupPicture: Sendable, Hashable {
    public var data: Data
    /// `image/…`, as its host said.
    public var type: String

    public init(data: Data, type: String) {
        self.data = data
        self.type = type
    }
}

/// How a trip to a group's host ended (`AuthSession.signInAsGroup`).
public enum AtGroupSignIn: Sendable, Hashable {
    /// The server holds a session as the group for this person.
    case signedIn
    /// It doesn't: the host's words, or the backend's, on one line; "" when
    /// nobody said why.
    case refused(String)
    /// The person closed the sheet, the trip was given up or overtaken, or the
    /// app is in another account by now: nothing to say.
    case cancelled
    /// Nobody answered, at either end of the trip.
    case failed(XRPCError)
}

/// Where a trip to a group's host starts, and the group the backend took it for.
struct AtGroupTrip: Sendable, Hashable {
    var url: URL
    var group: String

    /// What the page a sheet came back from said was wrong; "" for nothing.
    /// It is a hint: any page the sheet passed through can write an address,
    /// so only the server is asked whether the trip worked. Whatever else is
    /// on the address, a `session` or a `did` among it, is never read.
    static func problem(of back: URL) -> String {
        let query = URLComponents(url: back, resolvingAgainstBaseURL: false)?.percentEncodedQuery ?? ""
        let pairs = FormURLEncoding.decodeForm(query)
        func first(_ name: String) -> String? { pairs.first { JSText.utf8Equal($0.0, name) }?.1 }
        guard first("group-signin") == "failed" else { return "" }
        return JSText.trim(JSONValue.foreignLine(first("error") ?? ""))
    }
}
