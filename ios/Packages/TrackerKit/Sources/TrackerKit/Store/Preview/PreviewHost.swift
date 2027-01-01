// The one place a preview's records are kept (docs/ios/README.md A4.3). Both
// ways to the network read and write it: `PreviewStoreServices`, which the
// store calls, and `PreviewTransport`, under every other service, so a
// tracker made in the store is on its page's public address at once. What
// goes wrong on purpose (`PreviewArguments`) goes wrong here for both.

#if DEBUG
import Foundation
import Synchronization

final class PreviewHost: Sendable {
    /// An account's repo: the public one, or its own in a space.
    struct Repo: Hashable, Sendable {
        var did: String
        var space: String?
    }

    struct Space: Sendable, Hashable {
        var uri: String
        var type: String
        var skey: String
        var policy: JSONObject

        /// nil: a space's own policy, the one the app makes its type with.
        init(uri: String, type: String, skey: String, policy: JSONObject? = nil) {
            (self.uri, self.type, self.skey) = (uri, type, skey)
            self.policy = policy ?? (type == SpaceType.personal.nsid ? SpacePolicy.personal : SpacePolicy.member())
        }
    }

    struct Blob: Sendable, Hashable {
        var type: String
        var data: Data
    }

    /// What goes wrong, and for whom.
    struct Faults: Sendable {
        /// Whose first load `firstLoad` is.
        var account: String?
        var firstLoad: PreviewArguments.FirstLoad?
        var booting = false
        /// The account's Bluesky profile, `-bsky-profile hold|error`.
        var bskyProfile: PreviewArguments.HostMode?
        var people: PreviewArguments.HostMode?
        /// The one person `people` is, and the one read; nil for every one.
        var person: String?
        var method: String?
        /// A group's settings and its invites, `-groups hold|error`.
        var groups: PreviewArguments.HostMode?
        var deletion = PreviewDeletion()
    }

    private struct State {
        var repos: [Repo: [String: [String: RepoRecord]]] = [:]
        var spaces: [Space] = []
        var members: [String: [SpaceMember]] = [:]
        var blobs: [String: Blob] = [:]
        var written = 0
        var isOffline = false
        /// The collections whose first read has failed.
        var failed: Set<String> = []
        /// How many records a deletion has taken, and those it won't let go of.
        var gone = 0
        var refused: Set<String> = []
        /// The accounts whose data the backend was told to let go of.
        var erased: Set<String> = []
        var contact = Contact()
    }

    private let state = Mutex(State())
    let faults: Faults
    let ids: any IDSource
    private let kept: PreviewKept?

    init(faults: Faults = Faults(), ids: any IDSource = SystemIDSource(), kept: PreviewKept? = nil) {
        self.faults = faults
        self.ids = ids
        self.kept = kept
    }

    // MARK: Records

    /// Fixture rows as they are, in one go.
    func seed(_ rows: [PreviewRow]) {
        state.withLock { state in
            for row in rows {
                state.repos[Repo(did: row.did, space: row.space), default: [:]][row.collection, default: [:]][row.rkey] =
                    RepoRecord(uri: row.uri, rkey: row.rkey, cid: Self.cid(row.uri), collection: row.collection, space: row.space, value: row.value)
            }
        }
    }

    @discardableResult
    func put(_ value: JSONObject, in repo: Repo, _ collection: String, _ rkey: String) -> RepoRecord {
        state.withLock { Self.keep(value, in: repo, collection, rkey, &$0) }
    }

    /// The same, refused where the host holds another version than `swap`
    /// names.
    @discardableResult
    func put(_ value: JSONObject, in repo: Repo, _ collection: String, _ rkey: String, swap: SwapRecord?) throws -> RepoRecord {
        try state.withLock { state in
            let held = state.repos[repo]?[collection]?[rkey]?.cid
            if let swap, swap != held.map(SwapRecord.version) ?? .absent {
                throw XRPCError(status: 400, code: "InvalidSwap", message: "Record was at \(held ?? "null")")
            }
            return Self.keep(value, in: repo, collection, rkey, &state)
        }
    }

    private static func keep(_ value: JSONObject, in repo: Repo, _ collection: String, _ rkey: String,
                             _ state: inout State) -> RepoRecord {
        let uri = repo.space.flatMap {
            SpaceURI.buildRecord(spaceUri: $0, authorDid: repo.did, collection: collection, rkey: rkey)
        } ?? buildAtUri(did: repo.did, collection: collection, rkey: rkey)
        state.written += 1
        let record = RepoRecord(uri: uri, rkey: rkey, cid: cid(uri, version: state.written), collection: collection,
                                space: repo.space, value: value)
        state.repos[repo, default: [:]][collection, default: [:]][rkey] = record
        return record
    }

    func remove(_ repo: Repo, _ collection: String, _ rkey: String) {
        state.withLock { $0.repos[repo]?[collection]?[rkey] = nil }
    }

    // MARK: A deletion

    /// `applyWrites`, all of it or none.
    func removeAll(_ rows: [(collection: String, rkey: String)], of repo: Repo) -> PreviewDeletion.Answer {
        let answer: PreviewDeletion.Answer = state.withLock { state in
            let deletion = faults.deletion, answer = deletion.batch(gone: state.gone)
            switch answer {
            case .never, .fails: return answer
            case .goes:
                state.isOffline = true
                return answer
            case .works: break
            }
            if deletion.refuses {
                for row in rows where state.refused.count < PreviewDeletion.refusals { state.refused.insert("\(row.collection)/\(row.rkey)") }
                if rows.contains(where: { state.refused.contains("\($0.collection)/\($0.rkey)") }) { return .fails(status: 400, code: "InvalidRequest") }
            }
            for row in rows { state.repos[repo]?[row.collection]?[row.rkey] = nil }
            state.gone += rows.count
            if deletion.state == .busy {
                // Something else saves as fast as they go.
                let nsid = TrackerCollection.like.nsid
                _ = Self.keep(["$type": .string(nsid)], in: repo, nsid, "saved\(state.written)", &state)
            }
            return answer
        }
        if case .works = answer { keepGone(rows, of: repo) }
        return answer
    }

    /// `deleteRecord`, by the deletion or by the store. False: it won't.
    func removeOne(_ repo: Repo, _ collection: String, _ rkey: String) -> Bool {
        let isGone = state.withLock { state in
            guard !state.refused.contains("\(collection)/\(rkey)") else { return false }
            state.repos[repo]?[collection]?[rkey] = nil
            return true
        }
        if isGone { keepGone([(collection, rkey)], of: repo) }
        return isGone
    }

    private func keepGone(_ rows: [(collection: String, rkey: String)], of repo: Repo) {
        guard let kept else { return }
        kept.setGone(kept.gone.union(rows.map { buildAtUri(did: repo.did, collection: $0.collection, rkey: $0.rkey) }))
    }

    /// How many records a deletion has taken.
    var gone: Int { state.withLock { $0.gone } }

    /// What the backend was told of the terms and the email choices, over what
    /// the launch says; nil: nothing yet.
    struct Contact: Sendable {
        var accepted: Int?
        var news: Bool?
        var notifications: Bool?
    }

    var contact: Contact {
        get { state.withLock { $0.contact } }
        set { state.withLock { $0.contact = newValue } }
    }

    /// `POST /account/delete` worked.
    func erase(_ did: String) { state.withLock { _ = $0.erased.insert(did) } }
    func isErased(_ did: String) -> Bool { state.withLock { $0.erased.contains(did) } }

    // MARK: Reading

    /// One collection's records, the newest key first, as a host lists them.
    func records(_ repo: Repo, _ collection: String) -> [RepoRecord] {
        state.withLock { $0.repos[repo]?[collection] ?? [:] }.sorted { $0.key > $1.key }.map(\.value)
    }

    /// One collection of an account's in every space of a type.
    func records(of did: String, in spaceType: String, _ collection: String) -> [RepoRecord] {
        let repos = state.withLock { $0.repos.keys.filter { $0.did == did } }
        return repos.filter { SpaceURI.parse($0.space)?.type == spaceType }.sorted { ($0.space ?? "") < ($1.space ?? "") }
            .flatMap { records($0, collection) }
    }

    func record(_ repo: Repo, _ collection: String, _ rkey: String) -> RepoRecord? {
        state.withLock { $0.repos[repo]?[collection]?[rkey] }
    }

    /// The collections with a record in them, in order of their names.
    func collections(_ repo: Repo) -> [String] {
        state.withLock { $0.repos[repo] ?? [:] }.filter { !$0.value.isEmpty }.keys.sorted()
    }

    /// How many writes it has taken.
    var written: Int { state.withLock { $0.written } }

    /// A record's CID, the same at every launch until it is written again.
    /// Nothing reads one but to tell two versions apart.
    static func cid(_ uri: String, version: Int = 0) -> String {
        let digits = Array("abcdefghijklmnopqrstuvwxyz234567")
        var out = "bafyreipreview"
        // Two FNV-1a hashes: a real one's SHA-256 over every row is a second
        // of a debug build's launch.
        for basis in [0xCBF2_9CE4_8422_2325 as UInt64, 0x8422_2325_CBF2_9CE4] {
            var hash = basis ^ UInt64(version)
            for byte in uri.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01B3 }
            for _ in 0 ..< 13 {
                out.append(digits[Int(hash & 31)])
                hash >>= 5
            }
        }
        return out
    }

    // MARK: Spaces

    func open(_ spaces: [Space], members: [String: [SpaceMember]]) {
        state.withLock { state in
            state.spaces += spaces
            state.members.merge(members) { _, new in new }
        }
    }

    var spaces: [Space] { state.withLock { $0.spaces } }

    func policy(of space: String) -> JSONObject? {
        spaces.first { $0.uri == space }?.policy
    }

    func setPolicy(_ policy: JSONObject, of space: String) {
        state.withLock { state in
            guard let at = state.spaces.firstIndex(where: { $0.uri == space }) else { return }
            state.spaces[at].policy = policy
        }
    }

    func members(of space: String) -> [SpaceMember] {
        state.withLock { $0.members[space] ?? [] }
    }

    /// A space the sample account writes into for the first time is one of its
    /// own from then on: a host lists those it holds a repo in.
    func joined(_ space: String) {
        state.withLock { state in
            guard !state.spaces.contains(where: { $0.uri == space }), let at = SpaceURI.parse(space) else { return }
            state.spaces.append(Space(uri: space, type: at.type, skey: at.skey))
        }
    }

    /// Everyone's records in it go too.
    func close(_ space: String) {
        state.withLock { state in
            state.spaces.removeAll { $0.uri == space }
            state.members[space] = nil
            state.repos = state.repos.filter { $0.key.space != space }
        }
    }

    func setMember(_ member: SpaceMember, of space: String) {
        state.withLock { state in
            if let at = state.members[space]?.firstIndex(where: { $0.did == member.did }) {
                state.members[space]?[at] = member
            } else {
                state.members[space, default: []].append(member)
            }
        }
    }

    func removeMember(_ did: String, of space: String) {
        state.withLock { $0.members[space]?.removeAll { $0.did == did } }
    }

    /// The accounts with a repo in a space.
    func authors(in space: String) -> [String] {
        state.withLock { $0.repos.keys.filter { $0.space == space }.map(\.did) }.sorted()
    }

    // MARK: Blobs

    /// Keeps what was uploaded, and names it.
    func upload(_ blob: Blob) -> String {
        state.withLock { state in
            state.written += 1
            let name = "bafkreipreview\(String(state.written, radix: 36))"
            state.blobs[name] = blob
            return name
        }
    }

    /// The same, under a name of a CID's length and letters: `/groups/blob`
    /// takes no other.
    func upload(_ blob: Blob, to did: String) -> String {
        state.withLock { state in
            state.written += 1
            let name = "bafkrei" + Self.cid(did, version: state.written).dropFirst("bafyrei".count)
            state.blobs[name] = blob
            return name
        }
    }

    func blob(_ cid: String) -> Blob? {
        state.withLock { $0.blobs[cid] }
    }

    // MARK: What goes wrong

    var isOffline: Bool { state.withLock { $0.isOffline } }

    func goOffline() {
        state.withLock { $0.isOffline = true }
    }

    enum Outcome: Sendable, Equatable { case answers, fails, holds }

    /// `flags.mjs#firstLoadAction`, for a list of the account's own records.
    func firstLoad(of collection: String, in did: String) -> Outcome {
        guard let mode = faults.firstLoad, did == faults.account else { return .answers }
        if mode == .hold { return .holds }
        return state.withLock { $0.failed.insert(collection).inserted } ? .fails : .answers
    }

    /// `socialNet.mjs#fails`: a read of someone's repo on the people's host.
    func peopleRead(of did: String?, _ method: String) -> Outcome {
        guard let mode = faults.people, faults.method == nil || faults.method == method,
              faults.person == nil || faults.person == did else { return .answers }
        return mode == .hold ? .holds : .fails
    }

    /// `firstLoadFailure()`'s words.
    static let firstLoadFailure = "The PDS did not answer (preview --first-load fail)"

    /// Never answers, until the caller gives up.
    static func hold() async throws -> Never {
        while true { try await Task.sleep(for: .seconds(3600)) }
    }
}

/// Keys for what is made in a preview: from its own moment on, the same ones
/// at every launch.
final class PreviewIDSource: IDSource {
    private let micros: Mutex<Int>

    init(now: Date) {
        micros = Mutex(JSEpoch.ms(now) * 1000)
    }

    private func next() -> Int {
        micros.withLock { micros in
            micros += 1
            return micros
        }
    }

    func tid() -> String { TID.encode(micros: UInt64(max(0, next())), clockId: 0) }
    func opId() -> String { "preview-\(String(next(), radix: 36))" }
}
#endif
