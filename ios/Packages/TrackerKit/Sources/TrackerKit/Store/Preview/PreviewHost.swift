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
    }

    private let state = Mutex(State())
    let faults: Faults
    let ids: any IDSource

    init(faults: Faults = Faults(), ids: any IDSource = SystemIDSource()) {
        self.faults = faults
        self.ids = ids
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
        let uri = repo.space.flatMap {
            SpaceURI.buildRecord(spaceUri: $0, authorDid: repo.did, collection: collection, rkey: rkey)
        } ?? buildAtUri(did: repo.did, collection: collection, rkey: rkey)
        ZZWrites.say("put", uri, value)
        return state.withLock { state in
            state.written += 1
            let record = RepoRecord(uri: uri, rkey: rkey, cid: Self.cid(uri, version: state.written), collection: collection,
                                    space: repo.space, value: value)
            state.repos[repo, default: [:]][collection, default: [:]][rkey] = record
            return record
        }
    }

    func remove(_ repo: Repo, _ collection: String, _ rkey: String) {
        ZZWrites.say("delete", (repo.space ?? repo.did) + "/" + collection + "/" + rkey, [:])
        state.withLock { $0.repos[repo]?[collection]?[rkey] = nil }
    }

    /// One collection's records, the newest key first, as a host lists them.
    func records(_ repo: Repo, _ collection: String) -> [RepoRecord] {
        state.withLock { $0.repos[repo]?[collection] ?? [:] }.sorted { $0.key > $1.key }.map(\.value)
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

    func members(of space: String) -> [SpaceMember] {
        state.withLock { $0.members[space] ?? [] }
    }

    func close(_ space: String) {
        state.withLock { state in
            state.spaces.removeAll { $0.uri == space }
            state.members[space] = nil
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

enum ZZWrites {
    nonisolated(unsafe) static var folder: String?
    static func say(_ verb: String, _ uri: String, _ value: JSONObject) {
        let args = ProcessInfo.processInfo.arguments
        guard let at = folder ?? args.firstIndex(of: "-drive").flatMap({ args.indices.contains($0 + 1) ? args[$0 + 1] : nil }) else { return }
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let line = verb + " " + uri + " " + ((try? e.encode(JSONValue.object(value))).flatMap { String(data: $0, encoding: .utf8) } ?? "?") + "\n"
        let url = URL(filePath: at).appending(path: "writes.jsonl")
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() } else { try? Data(line.utf8).write(to: url) }
    }
}
