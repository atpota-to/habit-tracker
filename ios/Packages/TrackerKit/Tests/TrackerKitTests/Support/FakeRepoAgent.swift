import Foundation
import Synchronization
import Testing
import TrackerKit

// A `RepoAgent` over repos kept in memory (03 §3.5; 00 §4.6): what a PDS
// does for the calls the services make, without a backend or a transport.
// A helper, not a suite. `BFFClientTests+Agent.swift` holds its own cases.
//
// What it models, as the web's services use each call:
//
//   com.atproto.repo        putRecord, createRecord, deleteRecord, getRecord, listRecords, describeRepo
//   com.atproto.space       putRecord, createRecord, deleteRecord, getRecord, listRecords, listSpaces
//   com.atproto.simplespace createSpace, updateSpace, deleteSpace, getSpace, putMember, removeMember, listMembers
//   uploadBlob
//
// Any other method (`app.bsky.actor.getProfile`, a foreign lexicon's) needs
// an answer scripted with `answerNext`; without one the call records an
// issue and throws, as an unscripted request to `MockTransport` does.
//
// ```swift
// let agent = FakeRepoAgent(did: "did:plc:x")
// agent.seed(["name": "Run"], collection: "to.atpota.tracker.number", rkey: "3kaaaaaaaaaa2")
// agent.failNext("com.atproto.repo.putRecord", with: XRPCError(status: 503, code: nil, message: "later"))
// // ... the service under test reads and writes ...
// #expect(agent.calls.map(\.nsid) == ["com.atproto.repo.listRecords", "com.atproto.repo.putRecord"])
// #expect(agent.record(collection: "to.atpota.tracker.number", rkey: "3kaaaaaaaaaa2")?["name"] == "Run")
// ```

final class FakeRepoAgent: RepoAgent {
    /// One call the agent was made, as it arrived.
    struct Call: Sendable, Hashable {
        enum Kind: Sendable, Hashable { case query, queryOrdered, procedure, upload }

        var kind: Kind
        /// `uploadBlob` for an upload.
        var nsid: String
        /// A query's parameters as the proxy is sent them
        /// (`FormURLEncoding.query`): in order, a nil value left out.
        var query = ""
        /// The same by name, each value as its text.
        var params: [String: String] = [:]
        /// A procedure's input.
        var input: JSONObject?
        var atprotoProxy: String?
        /// An upload's bytes and the type it named.
        var bytes: Data?
        var encoding: String?
    }

    /// When `listRecords` and the other paged calls hand out a cursor.
    enum Cursors: Sendable {
        /// Only when records remain: a loader makes one request a page.
        case whenMore
        /// With every page that is not empty, as the reference PDS answers
        /// (the last record's rkey): a loader makes one more request, which
        /// comes back empty.
        case always
    }

    private struct Record {
        var rkey: String
        var cid: String
        /// With its key order, for `queryOrdered`.
        var value: OrderedJSON
    }

    private struct RepoKey: Hashable {
        var space: String?
        var repo: String
        var collection: String
    }

    private struct Space {
        var uri: String
        var type: String
        var readPolicy: JSONValue = ["$type": "com.atproto.simplespace.defs#memberListPolicy"]
        var writePolicy: JSONValue = ["$type": "com.atproto.simplespace.defs#memberListPolicy"]
        var appAccess: JSONValue = ["$type": "com.atproto.simplespace.defs#open"]
        var members: [SpaceMember] = []
    }

    private struct Failure {
        var nsid: String
        /// nil: a call of any collection.
        var collection: String?
        var error: any Error
        /// nil: every call, until `heal`.
        var left: Int?

        func matches(_ call: Call) -> Bool {
            guard call.nsid == nsid else { return false }
            guard let collection else { return true }
            return (call.params["collection"] ?? call.input?["collection"]?.stringValue) == collection
        }
    }

    private struct State {
        var repos: [RepoKey: [Record]] = [:]
        var spaces: [Space] = []
        var calls: [Call] = []
        var failures: [Failure] = []
        var answers: [String: [JSONValue]] = [:]
        var holds: [String: [MockGate]] = [:]
        var cursors = Cursors.whenMore
        var written = 0
    }

    /// The account the agent is signed in as: the repo a call names when a
    /// test leaves it out, and the authority of a space it creates.
    let did: String
    private let state = Mutex(State())

    init(did: String = "did:plc:x") {
        self.did = did
    }

    // MARK: The repos

    /// Puts a record in a repo, as if it had been written before the test
    /// began. `repo` nil is the agent's own; `space` names a permissioned
    /// repo.
    func seed(_ value: JSONObject, repo: String? = nil, collection: String, rkey: String, space: String? = nil) {
        seed(ordered: OrderedJSON(.object(value)), repo: repo, collection: collection, rkey: rkey, space: space)
    }

    /// The same with the record's key order given, for what reads a sample
    /// record through `queryOrdered`.
    func seed(ordered value: OrderedJSON, repo: String? = nil, collection: String, rkey: String, space: String? = nil) {
        state.withLock { held -> Void in
            FakeRepoAgent.put(value, at: rkey, in: RepoKey(space: space, repo: repo ?? did, collection: collection), &held)
        }
    }

    /// A record as the repo holds it now; nil when it is not there.
    func record(repo: String? = nil, collection: String, rkey: String, space: String? = nil) -> JSONObject? {
        state.withLock { held in
            held.repos[RepoKey(space: space, repo: repo ?? did, collection: collection)]?.first { $0.rkey.utf8.elementsEqual(rkey.utf8) }?
                .value.json.objectValue
        }
    }

    /// The rkeys of a collection, oldest first (in code-unit order, as TIDs
    /// sort).
    func rkeys(repo: String? = nil, collection: String, space: String? = nil) -> [String] {
        state.withLock { ($0.repos[RepoKey(space: space, repo: repo ?? did, collection: collection)] ?? []).map(\.rkey) }
    }

    /// A space that exists already, with its members. Records can be
    /// seeded and written under any space URI; only a space that was
    /// seeded here or created through the agent is listed, described or
    /// has members.
    func seedSpace(_ uri: String, members: [SpaceMember] = []) {
        state.withLock { held in
            held.spaces.removeAll { $0.uri == uri }
            held.spaces.append(Space(uri: uri, type: SpaceURI.parse(uri)?.type ?? "", members: members))
        }
    }

    /// The spaces the agent knows, in the order they were made.
    var spaces: [String] {
        state.withLock { $0.spaces.map(\.uri) }
    }

    func members(of space: String) -> [SpaceMember] {
        state.withLock { $0.spaces.first { $0.uri == space }?.members ?? [] }
    }

    /// How the paged calls hand out a cursor. `.whenMore` to begin with.
    var cursors: Cursors {
        get { state.withLock { $0.cursors } }
        set { state.withLock { $0.cursors = newValue } }
    }

    // MARK: The script

    /// The next `times` calls of `nsid` throw `error` and change nothing.
    /// With `collection`, only the calls that name that collection: one
    /// substrate's read among six made at once.
    func failNext(_ nsid: String, collection: String? = nil, with error: any Error, times: Int = 1) {
        state.withLock { $0.failures.append(Failure(nsid: nsid, collection: collection, error: error, left: times)) }
    }

    /// Every call of `nsid` (of `collection`, when it names one) throws
    /// `error`, until `heal`.
    func fail(_ nsid: String, collection: String? = nil, with error: any Error) {
        state.withLock { $0.failures.append(Failure(nsid: nsid, collection: collection, error: error, left: nil)) }
    }

    /// Takes back every failure scripted for `nsid` (nil: for every method).
    func heal(_ nsid: String? = nil) {
        state.withLock { held in held.failures.removeAll { nsid == nil || $0.nsid == nsid } }
    }

    /// The next call of `nsid` answers `data` as it is, and the repos are
    /// not touched: for a method the fake does not model, or an answer a
    /// real host would not give.
    func answerNext(_ nsid: String, with data: JSONValue) {
        state.withLock { $0.answers[nsid, default: []].append(data) }
    }

    /// The next call of `nsid` waits at `gate` before it does anything. It
    /// is in `calls` from the moment it arrives.
    func hold(_ nsid: String, at gate: MockGate) {
        state.withLock { $0.holds[nsid, default: []].append(gate) }
    }

    // MARK: The log

    /// Every call, in the order they arrived.
    var calls: [Call] {
        state.withLock { $0.calls }
    }

    func calls(of nsid: String) -> [Call] {
        calls.filter { $0.nsid == nsid }
    }

    func clearCalls() {
        state.withLock { $0.calls = [] }
    }

    // MARK: RepoAgent

    func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue {
        try await answer(Call(kind: .query, nsid: nsid, query: FormURLEncoding.query(items: params), params: FakeRepoAgent.named(params),
                              atprotoProxy: atprotoProxy)).json
    }

    func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON {
        try await answer(Call(kind: .queryOrdered, nsid: nsid, query: FormURLEncoding.query(items: params),
                              params: FakeRepoAgent.named(params), atprotoProxy: atprotoProxy))
    }

    func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue {
        try await answer(Call(kind: .procedure, nsid: nsid, input: input)).json
    }

    func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue {
        try await answer(Call(kind: .upload, nsid: "uploadBlob", bytes: bytes, encoding: encoding)).json
    }

    // MARK: Private

    /// A call nothing answers: the proxy's own words for it.
    struct Unscripted: Error, CustomStringConvertible {
        var nsid: String
        var description: String { "FakeRepoAgent does not model \(nsid) and has no answer scripted for it" }
    }

    private func answer(_ call: Call) async throws -> OrderedJSON {
        let gate = state.withLock { held -> MockGate? in
            held.calls.append(call)
            guard var waiting = held.holds[call.nsid], !waiting.isEmpty else { return nil }
            let gate = waiting.removeFirst()
            held.holds[call.nsid] = waiting
            return gate
        }
        await gate?.wait()
        return try state.withLock { held in
            if let place = held.failures.firstIndex(where: { $0.matches(call) }) {
                let error = held.failures[place].error
                if let left = held.failures[place].left {
                    if left <= 1 { held.failures.remove(at: place) } else { held.failures[place].left = left - 1 }
                }
                throw error
            }
            if var scripted = held.answers[call.nsid], !scripted.isEmpty {
                let data = scripted.removeFirst()
                held.answers[call.nsid] = scripted
                return OrderedJSON(data)
            }
            return try FakeRepoAgent.run(call, did: did, &held)
        }
    }

    private static func named(_ params: QueryItems) -> [String: String] {
        var out: [String: String] = [:]
        for (name, value) in params {
            guard let value else { continue }
            switch value {
            case .string(let text): out[name] = text
            case .int(let number): out[name] = String(number)
            case .bool(let flag): out[name] = flag ? "true" : "false"
            case .list(let items): out[name] = items.joined(separator: ",")
            }
        }
        return out
    }

    private static func invalid(_ message: String) -> XRPCError {
        XRPCError(status: 400, code: "InvalidRequest", message: message)
    }

    /// A PDS's answer for a record that is not there, as the proxy forwards
    /// it (03 §2.3).
    private static func notFound(_ key: RepoKey, _ rkey: String) -> XRPCError {
        XRPCError(status: 400, code: "RecordNotFound", message: "Could not locate record: at://\(key.repo)/\(key.collection)/\(rkey)")
    }

    @discardableResult
    private static func put(_ value: OrderedJSON, at rkey: String, in key: RepoKey, _ held: inout State) -> String {
        held.written += 1
        let cid = "bafyfake\(held.written)"
        var records = held.repos[key] ?? []
        records.removeAll { $0.rkey.utf8.elementsEqual(rkey.utf8) }
        records.append(Record(rkey: rkey, cid: cid, value: value))
        records.sort { $0.rkey.utf8.lexicographicallyPrecedes($1.rkey.utf8) }
        held.repos[key] = records
        return cid
    }

    /// One page of `items`, which are in the order they are listed in:
    /// those after `cursor` (an item's own key), `limit` at most, and the
    /// cursor for the next page. A cursor that names no item gives an
    /// empty page: the spaces and the members are listed in the order they
    /// were made, which no key sorts. The repos' listings filter by their
    /// cursor first and pass none.
    private static func slice<Item>(_ items: [Item], limit: Int, cursor: String?, cursors: Cursors,
                                    key: (Item) -> String) -> (items: [Item], cursor: String?) {
        var rest = items[...]
        if let cursor, let place = items.firstIndex(where: { key($0).utf8.elementsEqual(cursor.utf8) }) {
            rest = items[(place + 1)...]
        } else if cursor != nil {
            rest = []
        }
        let taken = Array(rest.prefix(max(limit, 0)))
        let more = rest.count > taken.count
        let next = taken.last.map(key)
        return (taken, cursors == .always || more ? next : nil)
    }

    private static func run(_ call: Call, did: String, _ held: inout State) throws -> OrderedJSON {
        let input = call.input ?? [:]
        func text(_ name: String) throws -> String {
            guard let value = call.kind == .procedure ? input[name]?.stringValue : call.params[name] else {
                throw invalid("\(call.nsid) needs \(name)")
            }
            return value
        }
        func limit(_ fallback: Int) -> Int {
            min(call.params["limit"].flatMap { Int($0) } ?? fallback, 100)
        }
        func repoKey(space: String?) throws -> RepoKey {
            RepoKey(space: space, repo: try text("repo"), collection: try text("collection"))
        }
        func index(of uri: String) throws -> Int {
            guard let place = held.spaces.firstIndex(where: { $0.uri == uri }) else {
                throw XRPCError(status: 400, code: "SpaceNotFound", message: "Space not found: \(uri)")
            }
            return place
        }
        func written(space: String?) throws -> OrderedJSON {
            let key = try repoKey(space: space)
            guard let record = input["record"], record.objectValue != nil else { throw invalid("\(call.nsid) needs a record") }
            let rkey: String
            if let named = input["rkey"]?.stringValue {
                rkey = named
            } else if call.nsid.hasSuffix(".createRecord") {
                rkey = TID.encode(micros: 1_790_000_000_000_000 + UInt64(held.written), clockId: 0)
            } else {
                throw invalid("\(call.nsid) needs rkey")
            }
            let cid = put(OrderedJSON(record), at: rkey, in: key, &held)
            var answer: JSONObject = ["cid": .string(cid), "validationStatus": "unknown"]
            if space == nil { answer["uri"] = .string("at://\(key.repo)/\(key.collection)/\(rkey)") }
            return OrderedJSON(.object(answer))
        }
        func listed(space: String?) throws -> OrderedJSON {
            let key = try repoKey(space: space)
            // Newest first, as a PDS lists a collection. A cursor names a
            // place, not a record: the page goes on with the rkeys that sort
            // below it, by their bytes (the reference PDS's `rkey < cursor`,
            // and scripts/preview/socialNet.mjs#listRecords), so a record
            // deleted between two pages stops nothing.
            var newestFirst = Array((held.repos[key] ?? []).reversed())
            if let cursor = call.params["cursor"] {
                newestFirst = newestFirst.filter { $0.rkey.utf8.lexicographicallyPrecedes(cursor.utf8) }
            }
            let page = slice(newestFirst, limit: limit(50), cursor: nil, cursors: held.cursors) { $0.rkey }
            let rows = page.items.map { record -> OrderedJSON in
                let address: OrderedJSON.Member = space == nil
                    ? .init("uri", .string("at://\(key.repo)/\(key.collection)/\(record.rkey)"))
                    : .init("rkey", .string(record.rkey))
                return .object([address, .init("cid", .string(record.cid)), .init("value", record.value)])
            }
            var answer: [OrderedJSON.Member] = [.init("records", .array(rows))]
            if let cursor = page.cursor { answer.append(.init("cursor", .string(cursor))) }
            return .object(answer)
        }

        switch call.nsid {
        case "com.atproto.repo.putRecord", "com.atproto.repo.createRecord":
            return try written(space: nil)
        case "com.atproto.space.putRecord", "com.atproto.space.createRecord":
            return try written(space: try text("space"))
        case "com.atproto.repo.deleteRecord", "com.atproto.space.deleteRecord":
            let key = try repoKey(space: call.nsid.hasPrefix("com.atproto.space.") ? try text("space") : nil)
            let rkey = try text("rkey")
            // Deleting what is not there is no error to a PDS.
            held.repos[key]?.removeAll { $0.rkey.utf8.elementsEqual(rkey.utf8) }
            return .object([])
        case "com.atproto.repo.getRecord", "com.atproto.space.getRecord":
            let inSpace = call.nsid.hasPrefix("com.atproto.space.")
            let key = try repoKey(space: inSpace ? try text("space") : nil)
            let rkey = try text("rkey")
            guard let record = held.repos[key]?.first(where: { $0.rkey.utf8.elementsEqual(rkey.utf8) }) else { throw notFound(key, rkey) }
            let address: [OrderedJSON.Member] = inSpace ? [] : [.init("uri", .string("at://\(key.repo)/\(key.collection)/\(rkey)"))]
            return .object(address + [.init("cid", .string(record.cid)), .init("value", record.value)])
        case "com.atproto.repo.listRecords":
            return try listed(space: nil)
        case "com.atproto.space.listRecords":
            return try listed(space: try text("space"))
        case "com.atproto.repo.describeRepo":
            let repo = try text("repo")
            let collections = Set(held.repos.filter { $0.key.space == nil && $0.key.repo == repo && !$0.value.isEmpty }.map(\.key.collection))
            return OrderedJSON(["handle": "fake.test", "did": .string(repo), "didDoc": [:], "handleIsCorrect": true,
                                "collections": .array(collections.sorted().map(JSONValue.string))])
        case "com.atproto.space.listSpaces":
            let wanted = call.params["type"]
            let all = held.spaces.filter { wanted == nil || $0.type == wanted }
            let page = slice(all, limit: limit(50), cursor: call.params["cursor"], cursors: held.cursors) { $0.uri }
            var answer: JSONObject = ["spaces": .array(page.items.map { ["uri": .string($0.uri)] })]
            if let cursor = page.cursor { answer["cursor"] = .string(cursor) }
            return OrderedJSON(.object(answer))
        case "com.atproto.simplespace.createSpace":
            let type = try text("type")
            let skey = input["skey"]?.stringValue ?? TID.encode(micros: 1_790_000_000_000_000 + UInt64(held.spaces.count), clockId: 1)
            let uri = "at://\(did)/space/\(type)/\(skey)"
            if held.spaces.contains(where: { $0.uri == uri }) {
                throw XRPCError(status: 400, code: "SpaceAlreadyExists", message: "Space already exists: \(uri)")
            }
            var made = Space(uri: uri, type: type)
            if let policy = input["readPolicy"] { made.readPolicy = policy }
            if let policy = input["writePolicy"] { made.writePolicy = policy }
            if let access = input["appAccess"] { made.appAccess = access }
            held.spaces.append(made)
            return OrderedJSON(["uri": .string(uri)])
        case "com.atproto.simplespace.updateSpace":
            let place = try index(of: try text("space"))
            if let policy = input["readPolicy"] { held.spaces[place].readPolicy = policy }
            if let policy = input["writePolicy"] { held.spaces[place].writePolicy = policy }
            if let access = input["appAccess"] { held.spaces[place].appAccess = access }
            return .object([])
        case "com.atproto.simplespace.deleteSpace":
            let uri = try text("space")
            held.spaces.remove(at: try index(of: uri))
            held.repos = held.repos.filter { $0.key.space != uri }
            return .object([])
        case "com.atproto.simplespace.getSpace":
            let found = held.spaces[try index(of: try text("space"))]
            return OrderedJSON(["uri": .string(found.uri), "readPolicy": found.readPolicy, "writePolicy": found.writePolicy,
                                "appAccess": found.appAccess])
        case "com.atproto.simplespace.putMember":
            let place = try index(of: try text("space"))
            let member = SpaceMember(did: try text("did"), read: input["read"] == .bool(true), write: input["write"] == .bool(true))
            if let at = held.spaces[place].members.firstIndex(where: { $0.did == member.did }) {
                held.spaces[place].members[at] = member
            } else {
                held.spaces[place].members.append(member)
            }
            return .object([])
        case "com.atproto.simplespace.removeMember":
            let place = try index(of: try text("space"))
            let gone = try text("did")
            held.spaces[place].members.removeAll { $0.did == gone }
            return .object([])
        case "com.atproto.simplespace.listMembers":
            let all = held.spaces[try index(of: try text("space"))].members
            let page = slice(all, limit: limit(50), cursor: call.params["cursor"], cursors: held.cursors) { $0.did }
            var answer: JSONObject = ["members": .array(page.items.map { ["did": .string($0.did), "read": .bool($0.read), "write": .bool($0.write)] })]
            if let cursor = page.cursor { answer["cursor"] = .string(cursor) }
            return OrderedJSON(.object(answer))
        case "uploadBlob":
            held.written += 1
            let type = call.encoding.flatMap { $0.isEmpty ? nil : $0 } ?? "application/octet-stream"
            return OrderedJSON(["blob": ["$type": "blob", "ref": ["$link": .string("bafkfake\(held.written)")], "mimeType": .string(type),
                                         "size": .int(call.bytes?.count ?? 0)]])
        default:
            let unscripted = Unscripted(nsid: call.nsid)
            Issue.record("\(unscripted)")
            throw unscripted
        }
    }
}
