import Foundation
import Observation

// state/spaceStore.js (02 §1.17, §2.23, §3.8): which permissioned spaces
// this account can reach, and who is in the ones it owns.
//
// It is not part of the tracker store on purpose. Spaces are something most
// hosts do not serve yet, so every surface has to be able to ask "can I
// even?" and fall back to the public network. This store reads the space
// service and nothing of the tracker store, which observes it (`onChange`).
//
// For now this file holds the store's state half (unit 3h): the state, the
// device's cache of it, the observers, `allSpaceUris` and `reset`. K3.6
// (unit 3o) adds the network half here: `initialize(did:)`, `refresh`, the
// personal space, groups, labels and members, each over the space service,
// and `gateInput` for 06's `SpaceGateInput`. What is here for it:
// - `set(...)` is the JS's `set(patch)`: each `set({ … })` of spaceStore.js
//   is one call of it, and each `writeCache()` one of `writeCache()`;
// - `bind(did:)` is `initSpaces` up to its `await refreshSpaces()`, so
//   `initialize(did:)` is `bind` and then that refresh;
// - `gen` is there to be read before each `await` and checked after;
// - `reset` does not yet forget the service's cached probe
//   (`spaces.resetSupportCache()`), because the service is not built.

/// `{ status, supported, reason, personal, groups, membersBySpace,
/// labelsBySpace, busy, error, errorStatus }`.
@MainActor @Observable public final class SpaceStore {
    public enum Status: String, Sendable {
        case idle, checking, ready, unsupported
    }

    /// Why spaces are not supported: the backend asked for no `space:`
    /// grant, or the host does not serve spaces. No reason is "not known":
    /// offline, or an error that says nothing either way.
    public enum Reason: String, Sendable {
        case backend, pds
    }

    /// A group space this account holds a repo in. `mine` is whether this
    /// account is its authority.
    public struct Group: Codable, Sendable, Hashable {
        public var uri: String
        public var authority: String
        public var skey: String
        public var mine: Bool

        public init(uri: String, authority: String, skey: String, mine: Bool) {
            self.uri = uri
            self.authority = authority
            self.skey = skey
            self.mine = mine
        }
    }

    public struct Member: Codable, Sendable, Hashable {
        public var did: String
        public var read: Bool
        public var write: Bool

        public init(did: String, read: Bool, write: Bool) {
            self.did = did
            self.read = read
            self.write = write
        }
    }

    public private(set) var status: Status = .idle
    public private(set) var supported = false
    public private(set) var reason: Reason?
    /// The account's own private space, once it has one.
    public private(set) var personal: String?
    public private(set) var groups: [Group] = []
    public private(set) var membersBySpace: [String: [Member]] = [:]
    /// A group's name, from its descriptor record. A key with no name is a
    /// read in flight or a group that has none (the JS's `null`); a key
    /// that is absent has not been read.
    public private(set) var labelsBySpace: [String: String?] = [:]
    public private(set) var busy = false
    public private(set) var error: String?
    /// The HTTP status of the last failed probe or listing, when it had
    /// one: a 401 or 403 there is a refusal, which signing out and back in
    /// can fix.
    public private(set) var errorStatus: Int?

    @ObservationIgnored private let kv: any KeyValueStore
    @ObservationIgnored private var observers: [@MainActor () -> Void] = []

    /// The account the store is bound to. The JS also keeps `agent`,
    /// `oauthClient` and `loadedFor`; here the services are handed in once,
    /// so being bound is all three.
    @ObservationIgnored private(set) var did: String?
    /// Bumped by `reset`, so a probe or a listing still in flight for the
    /// account before cannot land in the next one's state: every async
    /// path reads it before an `await` and drops its result if it moved.
    @ObservationIgnored private(set) var gen = 0

    public init(kv: any KeyValueStore) {
        self.kv = kv
    }

    /// `allSpaceUris`: every space the app knows of, the personal one
    /// first.
    public var allSpaceUris: [String] {
        ([personal] + groups.map(\.uri)).compactMap { $0 }.filter { !$0.isEmpty }
    }

    /// `subscribeSpaces`: `fn` is called after each change of state, before
    /// the call that made the change returns. The tracker store registers
    /// once, to fold the spaces' records in.
    public func onChange(_ fn: @escaping @MainActor () -> Void) {
        observers.append(fn)
    }

    /// `resetSpaces`: forgets the account (sign-out). Anything in flight
    /// for it is dropped when it lands. `forgetCache` also removes this
    /// device's cache of the account's spaces: their URIs, and the group
    /// names read from inside them.
    public func reset(forgetCache: Bool = false) {
        if forgetCache, let did {
            kv.setString(nil, forKey: Self.cacheKey(did: did))
        }
        gen += 1
        did = nil
        set(status: .idle, supported: false, reason: .some(nil), personal: .some(nil), groups: [], membersBySpace: [:], labelsBySpace: [:],
            busy: false, error: .some(nil), errorStatus: .some(nil))
    }

    // MARK: Binding an account

    /// `initSpaces` up to its `await refreshSpaces()`: binds the account
    /// and paints what this device cached for it, so a cold start knows
    /// whether to draw the spaces surfaces before the probe has answered.
    /// With no cache the status is `checking`.
    ///
    /// False with no DID, or when the store is already bound to this one:
    /// the JS returns there without refreshing. Binding another account
    /// without a `reset` between keeps what the cache does not paint, as in
    /// the JS.
    func bind(did: String) -> Bool {
        guard !did.isEmpty, self.did != did else { return false }
        self.did = did
        if let cached = readCache(did) {
            // A cache that is not an object (`true`, a number) paints as
            // unsupported, with nothing.
            let cache = cached.objectValue ?? [:]
            let isSupported = jsTruthy(cache["supported"])
            set(status: isSupported ? .ready : .unsupported,
                supported: isSupported,
                personal: .some(cache["personal"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }),
                groups: (cache["groups"]?.arrayValue ?? []).compactMap(Group.init(cached:)),
                labelsBySpace: (cache["labelsBySpace"]?.objectValue ?? [:]).mapValues(\.stringValue))
        } else {
            set(status: .checking)
        }
        return true
    }

    // MARK: The cache

    /// `tracker-spaces-<did>`: `{ supported, personal, groups, labelsBySpace }`.
    static func cacheKey(did: String) -> String {
        "tracker-spaces-\(did)"
    }

    /// The account's cache when it holds something truthy, as the JS asks
    /// (`if (cached)`): nil for no text, a text that is not JSON, and
    /// `null`, `false`, `0` and `""`.
    private func readCache(_ did: String) -> JSONValue? {
        guard let text = kv.string(forKey: Self.cacheKey(did: did)), !text.isEmpty,
              let cached = try? TrackerJSON.decode(Data(text.utf8)), jsTruthy(cached)
        else { return nil }
        return cached
    }

    /// `writeCache`: what a cold start paints from. Nothing with no account
    /// bound.
    func writeCache() {
        guard let did else { return }
        let cache: JSONObject = [
            "supported": .bool(supported),
            "personal": personal.map(JSONValue.string) ?? .null,
            "groups": .array(groups.map(\.cached)),
            "labelsBySpace": .object(labelsBySpace.mapValues { $0.map(JSONValue.string) ?? .null }),
        ]
        guard let text = try? TrackerJSON.encode(.object(cache)) else { return }
        kv.setString(String(decoding: text, as: UTF8.self), forKey: Self.cacheKey(did: did))
    }

    // MARK: Changing the state

    /// The JS's `set(patch)`: an argument left out is a key the patch does
    /// not have, and for a key the JS can set to `null` the argument is
    /// `.some(nil)`. A property is written only when its value changes, so
    /// a view is told of what did; the observers are called once, after the
    /// whole patch, whether or not anything changed, as the JS calls its
    /// listeners.
    private func set(status: Status? = nil, supported: Bool? = nil, reason: Reason?? = nil, personal: String?? = nil,
                     groups: [Group]? = nil, membersBySpace: [String: [Member]]? = nil, labelsBySpace: [String: String?]? = nil,
                     busy: Bool? = nil, error: String?? = nil, errorStatus: Int?? = nil) {
        if let status, status != self.status { self.status = status }
        if let supported, supported != self.supported { self.supported = supported }
        if let reason, reason != self.reason { self.reason = reason }
        if let personal, personal != self.personal { self.personal = personal }
        if let groups, groups != self.groups { self.groups = groups }
        if let membersBySpace, membersBySpace != self.membersBySpace { self.membersBySpace = membersBySpace }
        if let labelsBySpace, labelsBySpace != self.labelsBySpace { self.labelsBySpace = labelsBySpace }
        if let busy, busy != self.busy { self.busy = busy }
        if let error, error != self.error { self.error = error }
        if let errorStatus, errorStatus != self.errorStatus { self.errorStatus = errorStatus }
        for observer in observers {
            observer()
        }
    }
}

private extension SpaceStore.Group {
    /// A group as the cache holds it. Only this store writes the cache, so
    /// what it could not have written is read loosely: an entry that is not
    /// an object or has no `uri` is left out (the JS keeps it, and has a
    /// group no one can open), and a missing `authority`, `skey` or `mine`
    /// is empty or false.
    init?(cached: JSONValue) {
        guard let group = cached.objectValue, let uri = group["uri"]?.stringValue else { return nil }
        self.init(uri: uri, authority: group["authority"]?.stringValue ?? "", skey: group["skey"]?.stringValue ?? "",
                  mine: jsTruthy(group["mine"]))
    }

    var cached: JSONValue {
        ["uri": .string(uri), "authority": .string(authority), "skey": .string(skey), "mine": .bool(mine)]
    }
}
