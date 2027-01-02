// An account's repo in memory (docs/ios/port/03-services.md §3.5): `RepoAgent`
// for the tests of what reads and writes one. A helper, not a suite.
//
//     let repo = FakeRepoAgent(did: "did:plc:a")
//     repo.put("app.ethogram.entry", "3k…", ["date": "2026-10-18"])
//     repo.fail("com.atproto.repo.putRecord", with: XRPCError(status: 503, code: nil, message: "down"))
//
// Records come back as a PDS lists them, the newest record key first, a page
// at a time with a cursor. Spaces keep their own records and members.

import Foundation
import Synchronization
@testable import TrackerKit

final class FakeRepoAgent: RepoAgent {
    /// One call, in order: a query's params or a procedure's input.
    struct Call: Sendable, Hashable {
        var nsid: String
        var input: JSONObject

        /// Whom it lets into a space, or puts out of one.
        var people: [String] { FakeRepoAgent.people(input) }
    }

    static func people(_ input: JSONObject) -> [String] {
        ((input["members"]?.arrayValue ?? []).map { $0.objectValue?["did"] } + (input["dids"]?.arrayValue ?? [])).compactMap { $0?.stringValue }
    }

    private struct State {
        /// By where they are (`""` the public repo, else a space's address), then by collection and record key.
        var records: [String: [String: [String: JSONObject]]] = [:]
        var spaces: [String: JSONObject] = [:]
        var members: [String: [String: SpaceMember]] = [:]
        var calls: [Call] = []
        var failures: [String: [any Error]] = [:]
        var gates: [String: FakeStoreServices.Gate] = [:]
        var written = 0
    }

    let did: String
    private let state = Mutex(State())

    init(did: String) {
        self.did = did
    }

    // MARK: Setting it up

    /// Puts a record in without a call.
    func put(_ collection: String, _ rkey: String, _ record: JSONObject, space: String = "") {
        state.withLock { $0.records[space, default: [:]][collection, default: [:]][rkey] = record }
    }

    /// Takes one away without a call, as another device would have.
    func remove(_ collection: String, _ rkey: String) {
        state.withLock { $0.records[""]?[collection]?[rkey] = nil }
    }

    /// A space there already, with who is in it. A host tells only its owner:
    /// nobody, for one who isn't.
    func has(space: String, members: [String] = []) {
        state.withLock { s in
            s.spaces[space] = ["space": .string(space)]
            s.members[space] = Dictionary(uniqueKeysWithValues: members.map { ($0, SpaceMember(did: $0, read: true, write: true)) })
        }
    }

    /// The next call of `nsid` throws; one after another when given more.
    /// `nsid:collection` is only the next one about that collection, and
    /// `nsid:did` the next one about that person.
    func fail(_ nsid: String, with errors: any Error...) {
        state.withLock { $0.failures[nsid, default: []] += errors }
    }

    /// What `fail` has left of `nsid` isn't to come.
    func mend(_ nsid: String) { state.withLock { $0.failures[nsid] = nil } }

    /// Every procedure `nsid` waits until the gate is opened.
    func hold(_ nsid: String) -> FakeStoreServices.Gate {
        let gate = FakeStoreServices.Gate()
        state.withLock { $0.gates[nsid] = gate }
        return gate
    }

    var calls: [Call] { state.withLock { $0.calls } }
    /// The public collections that hold a record.
    var held: [String] { state.withLock { ($0.records[""] ?? [:]).filter { !$0.value.isEmpty }.keys.sorted() } }

    func record(_ collection: String, _ rkey: String, space: String = "") -> JSONObject? {
        state.withLock { $0.records[space]?[collection]?[rkey] }
    }

    // MARK: RepoAgent

    func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue {
        try answer(nsid, Self.input(params))
    }

    /// A query's params as a call's input.
    static func input(_ params: QueryItems) -> JSONObject {
        var input: JSONObject = [:]
        for case let (name, value?) in params {
            input[name] = switch value {
            case .string(let s): .string(s)
            case .int(let n): .int(n)
            case .bool(let b): .bool(b)
            case .list(let items): .array(items.map(JSONValue.string))
            }
        }
        return input
    }

    func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON {
        OrderedJSON(try await query(nsid, params: params, atprotoProxy: atprotoProxy))
    }

    func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue {
        let gate = state.withLock { $0.gates[nsid] }
        try await gate?.wait()
        return try answer(nsid, input)
    }

    func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue {
        try answer("uploadBlob", ["size": .int(bytes.count), "mimeType": .string(encoding ?? "application/octet-stream")])
    }

    // MARK: The host

    private func answer(_ nsid: String, _ input: JSONObject) throws -> JSONValue {
        try state.withLock { s in
            s.calls.append(Call(nsid: nsid, input: input))
            let about = ([input["collection"], input["spaceType"]].compactMap { $0?.stringValue } + Self.people(input)).map { "\(nsid):\($0)" }
            for key in about + [nsid] {
                guard let error = s.failures[key]?.first else { continue }
                s.failures[key]?.removeFirst()
                throw error
            }
            return try reply(nsid, input, &s)
        }
    }

    private func reply(_ nsid: String, _ input: JSONObject, _ s: inout State) throws -> JSONValue {
        func text(_ key: String) -> String { input[key]?.stringValue ?? "" }
        let (space, collection, rkey) = (text("space"), text("collection"), text("rkey"))
        func uri(_ rkey: String) -> String {
            space.isEmpty ? "at://\(did)/\(collection)/\(rkey)" : "\(space)/\(did)/\(collection)/\(rkey)"
        }
        switch nsid {
        case "com.atproto.repo.createRecord", "com.atproto.repo.putRecord", "com.atproto.space.putRecord":
            s.written += 1
            let key = rkey.isEmpty ? "3new\(s.written)" : rkey
            s.records[space, default: [:]][collection, default: [:]][key] = input["record"]?.objectValue ?? [:]
            return ["uri": .string(uri(key)), "cid": .string("cid\(s.written)")]
        case "com.atproto.repo.deleteRecord", "com.atproto.space.deleteRecord":
            s.records[space]?[collection]?[rkey] = nil
            return [:]
        case "com.atproto.repo.applyWrites":
            for case .object(let write) in input["writes"]?.arrayValue ?? [] {
                guard let collection = write["collection"]?.stringValue, let rkey = write["rkey"]?.stringValue else { continue }
                s.records[""]?[collection]?[rkey] = nil
            }
            return [:]
        case "com.atproto.repo.getRecord", "com.atproto.space.getRecord":
            guard let record = s.records[space]?[collection]?[rkey] else {
                throw XRPCError(status: 400, code: "RecordNotFound", message: "Could not locate record: \(uri(rkey))")
            }
            return ["uri": .string(uri(rkey)), "value": .object(record)]
        case "com.atproto.repo.listRecords", "com.atproto.space.listRecords":
            let all = (s.records[space]?[collection] ?? [:]).sorted { $0.key > $1.key }
            let (rows, cursor) = page(all, input) { $0.key }
            var out: JSONObject = ["records": .array(rows.map { key, record in
                space.isEmpty ? ["uri": .string(uri(key)), "cid": .string("cid-\(key)"), "value": .object(record)]
                    : ["collection": .string(collection), "rkey": .string(key), "cid": .string("cid-\(key)"), "value": .object(record)]
            })]
            out["cursor"] = cursor.map(JSONValue.string)
            return .object(out)
        case "com.atproto.repo.describeRepo":
            let held = (s.records[""] ?? [:]).filter { !$0.value.isEmpty }.keys.sorted()
            return ["did": .string(did), "collections": .array(held.map(JSONValue.string))]
        case "com.atproto.space.listSpaces":
            let (type, authority) = (text("spaceType"), text("spaceDid"))
            // A listing the sign-in's grants don't cover: of every type, or of anyone's personal space.
            guard !type.isEmpty, type != SpaceType.personal.nsid || authority == did else { throw XRPCError(status: 403, code: "ScopeMissingError", message: "Missing required scope") }
            let all = s.spaces.keys.sorted(by: >).filter { uri in
                let at = SpaceURI.parse(uri)
                return at?.type == type && (authority.isEmpty || at?.authority == authority)
            }
            let (rows, cursor) = page(all, input) { $0 }
            var out: JSONObject = ["spaces": .array(rows.map { ["space": .string($0)] })]
            out["cursor"] = cursor.map(JSONValue.string)
            return .object(out)
        case "com.atproto.space.createSpace":
            guard let policy = input["policy"]?.objectValue, policy["$type"]?.stringValue?.isEmpty == false else {
                throw XRPCError(status: 400, code: "InvalidRequest", message: "policy is required")
            }
            s.written += 1
            let made = "at:space/\(did)/\(text("spaceType"))/\(text("skey").isEmpty ? "3space\(s.written)" : text("skey"))"
            guard s.spaces[made] == nil else { throw XRPCError(status: 400, code: "SpaceAlreadyExists", message: "Space already exists") }
            s.spaces[made] = ["space": .string(made), "policy": .object(policy)]
            return ["space": .string(made)]
        case "com.atproto.space.updateSpace":
            s.spaces[space]?["policy"] = input["policy"]
            return [:]
        case "com.atproto.space.deleteSpace":
            s.spaces[space] = nil
            s.members[space] = nil
            s.records[space] = nil
            return [:]
        case "com.atproto.space.getSpace":
            guard let found = s.spaces[space] else { throw XRPCError(status: 400, code: "SpaceNotFound", message: "Space not found") }
            return .object(found)
        case "com.atproto.memberspace.putMembers":
            for case .object(let member) in input["members"]?.arrayValue ?? [] {
                let did = member["did"]?.stringValue ?? ""
                s.members[space, default: [:]][did] = SpaceMember(did: did, read: member["read"] == true, write: member["write"] == true)
            }
            return [:]
        case "com.atproto.memberspace.removeMembers":
            for did in input["dids"]?.arrayValue ?? [] { s.members[space]?[did.stringValue ?? ""] = nil }
            return [:]
        case "com.atproto.memberspace.listMembers":
            let all = (s.members[space] ?? [:]).values.sorted { $0.did > $1.did }
            let (rows, cursor) = page(all, input) { $0.did }
            var out: JSONObject = ["members": .array(rows.map {
                ["did": .string($0.did), "read": .bool($0.read), "write": .bool($0.write)]
            })]
            out["cursor"] = cursor.map(JSONValue.string)
            return .object(out)
        case "uploadBlob":
            s.written += 1
            return ["blob": ["$type": "blob", "ref": ["$link": .string("blob\(s.written)")], "mimeType": input["mimeType"]!, "size": input["size"]!]]
        default:
            throw XRPCError(status: 500, code: nil, message: "Unknown XRPC method: \(nsid)")
        }
    }

    /// The rows after the cursor (descending), and the next one while there are more.
    private func page<Row>(_ all: [Row], _ input: JSONObject, key: (Row) -> String) -> ([Row], String?) {
        let rest = input["cursor"]?.stringValue.map { after in all.filter { key($0) < after } } ?? all
        let rows = Array(rest.prefix(input["limit"]?.intValue ?? 50))
        return (rows, rows.count < rest.count ? rows.last.map(key) : nil)
    }
}
