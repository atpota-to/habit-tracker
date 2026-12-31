// A host with several accounts on it and the server beside it, for the
// deletion's tests (docs/design/account-deletion.md §16). It answers as the
// reference host does: a batch is all or nothing, one that names a record that
// is gone fails whole with a 500, no batch is over 200, and `describeRepo`
// names a collection while it holds a record.
//
// Every request is numbered from 1, the server's call too, so a test can drop,
// refuse, stop or switch at each of them.

import Foundation
import Synchronization
@testable import TrackerKit

final class DeletionHost: Sendable {
    static let alex = "did:plc:alex"
    static let blair = "did:plc:blair"
    static let ns = "app.ethogram."

    struct Call: Sendable, Hashable {
        /// Whose session it went out with.
        var did: String
        var method: String
        var collection: String?
        /// What a write named, `collection/rkey`.
        var rows: [String] = []
        var space: String?
        /// The repo it named.
        var repo: String?
        /// What a listing of spaces was narrowed to.
        var spaceType: String?, spaceDid: String?
    }

    struct State: Sendable {
        /// did → collection → keys, oldest first.
        var repos: [String: [String: [String]]] = [:]
        /// space → did → collection → keys.
        var spaces: [String: [String: [String: [String]]]] = [:]
        /// Spaces the host doesn't name in its list.
        var unlisted: Set<String> = []
        /// Answers `describeRepo` as an account elsewhere: the server's look finds these.
        var elsewhere: [String] = []
        /// Its first page of a repo's collection is empty, with a cursor to the rest.
        var startsEmpty = false
        /// Records no call may delete, `collection/rkey`.
        var stuck: Set<String> = []
        var calls: [Call] = []
        /// Accounts whose server part is done.
        var served: [String] = []
        var servedKept = false
        var answer = DeletionAnswer(support: .init())
        var limits: [RateLimit] = []
        /// This many batches from now on are done, and their answers lost.
        var losing = 0
        var servesSpaces = true
    }

    /// Runs before a request is answered; what it throws is the answer.
    typealias Meddle = @Sendable (_ n: Int, _ call: Call) async throws -> Void

    private let state: Mutex<State>
    private let meddle: Mutex<Meddle?> = Mutex(nil)

    init(_ state: State = State()) {
        self.state = Mutex(state)
    }

    /// An account with so many entries of one tracker, and a record in each of
    /// the other collections.
    static func account(entries: Int) -> [String: [String]] {
        var repo: [String: [String]] = [:]
        for collection in AccountDeletion.steps.flatMap(\.self) {
            repo[collection.nsid] = collection == .entry ? (0 ..< entries).map { "e\($0)" } : ["self"]
        }
        if entries == 0 { repo[TrackerCollection.entry.nsid] = nil }
        return repo
    }

    func edit(_ change: (inout State) -> Void) { state.withLock { change(&$0) } }
    func read<T>(_ value: (State) -> T) -> T { state.withLock { value($0) } }
    func onCall(_ meddle: @escaping Meddle) { self.meddle.withLock { $0 = meddle } }

    var calls: [Call] { read(\.calls) }
    /// What the account still has that is ours.
    func left(_ did: String = DeletionHost.alex) -> [String] {
        read { AccountDeletion.ours(Array(($0.repos[did] ?? [:]).filter { !$0.value.isEmpty }.keys)) }
    }

    func agent(_ did: String) -> Agent { Agent(host: self, did: did) }

    fileprivate func take(_ call: Call) async throws {
        let n = state.withLock { state in
            state.calls.append(call)
            return state.calls.count
        }
        if let meddle = meddle.withLock({ $0 }) { try await meddle(n, call) }
    }

    /// `POST /account/delete`: looks at the host first, as the server does.
    func server(_ did: String, recordsKept: Bool) async throws -> DeletionAnswer {
        try await take(Call(did: did, method: "account/delete"))
        return try state.withLock { state in
            let known = (state.repos[did] ?? [:]).filter { !$0.value.isEmpty && AccountDeletion.isKnown($0.key) }.keys + state.elsewhere
            if !recordsKept, !known.isEmpty {
                var error = XRPCError(status: 409, code: "RECORDS_LEFT", message: "Records are left")
                error.collections = known.sorted()
                throw error
            }
            state.served.append(did)
            state.servedKept = recordsKept
            return state.answer
        }
    }

    struct Agent: RepoAgent {
        let host: DeletionHost
        let did: String

        func query(_ nsid: String, params: QueryItems, atprotoProxy _: String?) async throws -> JSONValue {
            func text(_ name: String) -> String? {
                if case .string(let s)? = params.first(where: { $0.0 == name })?.1 { s } else { nil }
            }
            func number(_ name: String) -> Int? {
                if case .int(let n)? = params.first(where: { $0.0 == name })?.1 { n } else { nil }
            }
            let collection = text("collection"), repo = text("repo") ?? did
            try await host.take(Call(did: did, method: nsid, collection: collection, space: text("space"), repo: text("repo"),
                                     spaceType: text("spaceType"), spaceDid: text("spaceDid")))
            return try host.state.withLock { state in
                func page(_ keys: [String], _ row: (String) -> JSONValue) -> JSONObject {
                    let from = text("cursor").flatMap { cursor in keys.firstIndex { $0 == cursor }.map { $0 + 1 } } ?? 0
                    let part = Array(keys.dropFirst(from).prefix(number("limit") ?? 50))
                    var out: JSONObject = ["records": .array(part.map(row))]
                    if from + part.count < keys.count, let last = part.last { out["cursor"] = .string(last) }
                    return out
                }
                switch nsid {
                case "com.atproto.repo.describeRepo":
                    let held = (state.repos[repo] ?? [:]).filter { !$0.value.isEmpty }.keys.sorted()
                    return ["did": .string(repo), "collections": .array(held.map(JSONValue.string))]
                case "com.atproto.repo.listRecords":
                    let c = collection ?? ""
                    if state.startsEmpty, text("cursor") == nil { return ["records": [], "cursor": "start"] }
                    return .object(page(state.repos[repo]?[c] ?? []) { key in
                        ["uri": .string("at://\(repo)/\(c)/\(key)"), "cid": "c", "value": ["$type": .string(c)]]
                    })
                case "com.atproto.space.listSpaces":
                    guard state.servesSpaces else { throw XRPCError(status: 501, code: "MethodNotImplemented", message: "Method Not Implemented") }
                    guard let type = text("spaceType") else {
                        throw XRPCError(status: 403, code: "ScopeMissingError", message: "Missing required scope")
                    }
                    let authority = text("spaceDid")
                    guard type != SpaceType.personal.nsid || authority == did else {
                        throw XRPCError(status: 403, code: "ScopeMissingError", message: "Missing required scope")
                    }
                    let mine = state.spaces.filter { uri, repos in
                        guard let at = SpaceURI.parse(uri), at.type == type, authority == nil || at.authority == authority else { return false }
                        return !state.unlisted.contains(uri) && (repos[did] != nil || at.authority == did)
                    }.keys.sorted()
                    return ["spaces": .array(mine.map { ["space": .string($0)] })]
                case "com.atproto.space.listRecords":
                    guard let space = state.spaces[text("space") ?? ""] else {
                        throw XRPCError(status: 400, code: "SpaceNotFound", message: "Space not found")
                    }
                    let c = collection ?? ""
                    return .object(page(space[repo]?[c] ?? []) { key in
                        ["collection": .string(c), "rkey": .string(key), "cid": "c", "value": ["$type": .string(c)]]
                    })
                default: throw XRPCError(status: 501, code: "MethodNotImplemented", message: "Method Not Implemented: \(nsid)")
                }
            }
        }

        func queryOrdered(_: String, params _: QueryItems, atprotoProxy _: String?) async throws -> OrderedJSON { .null }
        func uploadBlob(_: Data, encoding _: String?) async throws -> JSONValue { .null }

        func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue {
            try await limited(nsid, input: input).output
        }

        func limited(_ nsid: String, input: JSONObject) async throws -> (output: JSONValue, limit: RateLimit?) {
            let writes = input["writes"]?.arrayValue?.compactMap(\.objectValue) ?? []
            func row(_ o: JSONObject) -> String { "\(o["collection"]?.stringValue ?? "")/\(o["rkey"]?.stringValue ?? "")" }
            let rows = writes.isEmpty ? [row(input)] : writes.map(row)
            let repo = input["repo"]?.stringValue ?? ""
            try await host.take(Call(did: did, method: nsid, collection: input["collection"]?.stringValue, rows: rows,
                                     space: input["space"]?.stringValue, repo: repo))
            return try host.state.withLock { state in
                func drop(_ row: String, from repo: inout [String: [String]]) {
                    let cut = row.split(separator: "/", maxSplits: 1).map(String.init)
                    repo[cut[0]]?.removeAll { $0 == cut[1] }
                    if repo[cut[0]]?.isEmpty == true { repo[cut[0]] = nil }
                }
                func holds(_ row: String) -> Bool {
                    let cut = row.split(separator: "/", maxSplits: 1).map(String.init)
                    return state.repos[repo]?[cut[0]]?.contains(cut[1]) == true
                }
                switch nsid {
                case "com.atproto.repo.applyWrites":
                    guard writes.count <= 200, writes.allSatisfy({ $0["$type"] == "com.atproto.repo.applyWrites#delete" }) else {
                        throw XRPCError(status: 400, code: "InvalidRequest", message: "Too many writes. Max: 200")
                    }
                    if !state.stuck.isDisjoint(with: rows) { throw XRPCError(status: 400, code: "InvalidRequest", message: "no") }
                    // Whole keys are looked for once: a page of 30,000 is not walked per row.
                    var gone: [String: Set<String>] = [:]
                    for write in writes { gone[write["collection"]?.stringValue ?? "", default: []].insert(write["rkey"]?.stringValue ?? "") }
                    for (collection, keys) in gone {
                        let before = state.repos[repo]?[collection] ?? []
                        let after = before.filter { !keys.contains($0) }
                        guard before.count - after.count == keys.count else {
                            throw XRPCError(status: 500, code: "InternalServerError", message: "Internal Server Error")
                        }
                        gone[collection] = nil
                        state.repos[repo]?[collection] = after.isEmpty ? nil : after
                    }
                case "com.atproto.repo.deleteRecord":
                    if !state.stuck.isDisjoint(with: rows) { throw XRPCError(status: 400, code: "InvalidRequest", message: "no") }
                    if holds(rows[0]) { drop(rows[0], from: &state.repos[repo]!) }
                case "com.atproto.space.deleteRecord":
                    drop(rows[0], from: &state.spaces[input["space"]?.stringValue ?? ""]![repo]!)
                case "com.atproto.space.deleteSpace":
                    guard state.spaces.removeValue(forKey: input["space"]?.stringValue ?? "") != nil else {
                        throw XRPCError(status: 400, code: "SpaceNotFound", message: "Space not found")
                    }
                default: throw XRPCError(status: 501, code: "MethodNotImplemented", message: "Method Not Implemented: \(nsid)")
                }
                if nsid == "com.atproto.repo.applyWrites", state.losing > 0 {
                    state.losing -= 1
                    throw XRPCError(status: nil, code: nil, message: "The network connection was lost.")
                }
                return ([:], state.limits.isEmpty ? nil : state.limits.removeFirst())
            }
        }
    }
}

/// A runner over a `DeletionHost`, with a clock that costs nothing.
final class DeletionRig: Sendable {
    let host: DeletionHost
    let kv: MemoryKeyValueStore
    let flags: DeletionFlags
    let runner: AccountDeletionRunner
    /// Every wait, in seconds.
    let waits: Waits
    let stages: Stages

    final class Waits: Sendable {
        private let state = Mutex<(waits: [Duration], onWait: (@Sendable (Duration) async -> Void)?)>(([], nil))
        var seconds: [Int] { state.withLock { $0.waits.map { Int($0.components.seconds) } } }
        func onWait(_ body: @escaping @Sendable (Duration) async -> Void) { state.withLock { $0.onWait = body } }
        func sleep(_ duration: Duration) async {
            let hook = state.withLock { state in
                state.waits.append(duration)
                return state.onWait
            }
            await hook?(duration)
        }
    }

    final class Stages: Sendable {
        private let state = Mutex<[(stage: DeletionStage, deleted: Int)]>([])
        var all: [DeletionStage] { state.withLock { $0.map(\.stage) } }
        var figures: [Int] { state.withLock { $0.map(\.deleted) } }
        func add(_ stage: DeletionStage, _ deleted: Int) { state.withLock { $0.append((stage, deleted)) } }
    }

    final class Online: Sendable {
        private let state = Mutex(true)
        var now: Bool {
            get { state.withLock { $0 } }
            set { state.withLock { $0 = newValue } }
        }
    }

    let online = Online()
    static let now = BFFRig.now

    init(_ host: DeletionHost, flag: DeletionFlag? = DeletionFlag(handle: "b.example", total: 10), known: [String] = [],
         session: DeletionSession? = DeletionSession(spaces: true), clockOff: TimeInterval = 0) {
        self.host = host
        let kv = MemoryKeyValueStore(), waits = Waits(), stages = Stages(), online = online
        let flags = DeletionFlags(kv: kv), did = DeletionHost.alex
        (self.kv, self.flags, self.waits, self.stages) = (kv, flags, waits, stages)
        if let flag { _ = flags.begin(did, flag) }
        let device = BFFRig.Device(offline: false, now: Self.now)
        let agent = host.agent(did)
        let spaces = SpaceService(agent: agent, client: BFFRig().client, cache: SpaceSupportCache(kv: MemoryKeyValueStore()) { device.now() },
                                  ids: SequenceIDSource(), clock: device)
        runner = AccountDeletionRunner(.init(
            did: did, agent: agent, spaces: spaces, session: { session }, knownSpaces: { known },
            server: { try await host.server(did, recordsKept: $0) }, host: { "bsky.social" }, flags: flags,
            isOnline: { online.now }, sleep: { await waits.sleep($0) }, now: { Self.now + clockOff }
        )) { stages.add($0, $1) }
    }

    /// Presses Try again until it is over, as a person would, at most `times`.
    func finish(_ times: Int = 4) async -> DeletionOutcome {
        var outcome = await runner.run()
        for _ in 0 ..< times {
            guard case .halted(let halt) = outcome else { return outcome }
            outcome = await runner.run(halt == .server ? .serverAgain : .everything)
        }
        return outcome
    }
}
