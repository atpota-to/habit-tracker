import Foundation
import Synchronization
import TrackerKit

/// A `RepoAgent` that replays an exporter's script (services-repo.mjs,
/// services-post.mjs): the answers each `"<nsid> <collection>"` pair gives,
/// in turn (`"uploadBlob undefined"` for an upload, `"… undefined"` for a
/// call that names no collection). `{ data }` is the answer's data (none:
/// `null`), read with its key order when the script was; `{ error }` is
/// thrown as the `XRPCError` the backend client makes of it. A call is kept
/// as the fixtures write one: `{ nsid, params }`, an upload `{ nsid:
/// "uploadBlob", size, encoding }`.
///
/// The answers are the JS's own, odd ones included (an empty cid, a value
/// that is no object, a page that fails part way), in the order the JS was
/// handed them, which a repo kept in memory (`FakeRepoAgent`) would not
/// give. TrackerServiceTests, ConnectionServiceTests and PostServiceTests
/// replay their fixtures with it. A helper, not a suite.
final class ScriptReplayAgent: RepoAgent {
    struct Unscripted: Error, CustomStringConvertible {
        var key: String
        var description: String { "no answer scripted for \(key)" }
    }

    private struct State {
        var left: [String: [OrderedJSON]]
        var calls: [JSONValue] = []
    }

    private let state: Mutex<State>

    /// The agent for a script read without its key order (a fixture read
    /// as `JSONValue`): an answer's members come in the order `OrderedJSON`
    /// gives a `JSONObject`'s.
    convenience init(script: JSONObject) {
        self.init(left: script.mapValues { ($0.arrayValue ?? []).map { OrderedJSON($0) } })
    }

    /// The agent for a fixture row read with its key order: its `script`.
    convenience init(row: OrderedJSON) throws {
        guard case .object(let pairs)? = Self.member(row, "script") else { throw Unscripted(key: "the row's script") }
        var left: [String: [OrderedJSON]] = [:]
        for pair in pairs {
            guard case .array(let answers) = pair.value else { throw Unscripted(key: pair.key) }
            left[pair.key] = answers
        }
        self.init(left: left)
    }

    private init(left: [String: [OrderedJSON]]) {
        state = Mutex(State(left: left))
    }

    /// The calls, in the order they were made.
    var calls: [JSONValue] {
        state.withLock { $0.calls }
    }

    /// The pairs with answers no call took.
    var unused: [String] {
        state.withLock { held in held.left.filter { !$0.value.isEmpty }.map(\.key).sorted() }
    }

    func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue {
        try await queryOrdered(nsid, params: params, atprotoProxy: atprotoProxy).json
    }

    func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON {
        var object: JSONObject = [:]
        for (name, value) in params {
            switch value {
            case nil: continue
            case .string(let text)?: object[name] = .string(text)
            case .int(let number)?: object[name] = .int(number)
            case .bool(let flag)?: object[name] = .bool(flag)
            case .list(let items)?: object[name] = .array(items.map(JSONValue.string))
            }
        }
        return try answer(key: "\(nsid) \(object["collection"]?.stringValue ?? "undefined")", call: ["nsid": .string(nsid), "params": .object(object)])
    }

    func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue {
        try answer(key: "\(nsid) \(input["collection"]?.stringValue ?? "undefined")", call: ["nsid": .string(nsid), "params": .object(input)]).json
    }

    func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue {
        var call: JSONObject = ["nsid": "uploadBlob", "size": .int(bytes.count)]
        if let encoding { call["encoding"] = .string(encoding) }
        return try answer(key: "uploadBlob undefined", call: .object(call)).json
    }

    private func answer(key: String, call: JSONValue) throws -> OrderedJSON {
        let next = state.withLock { held -> OrderedJSON? in
            held.calls.append(call)
            guard var answers = held.left[key], !answers.isEmpty else { return nil }
            let next = answers.removeFirst()
            held.left[key] = answers
            return next
        }
        guard let next, case .object = next else { throw Unscripted(key: key) }
        if let error = Self.member(next, "error")?.json.objectValue {
            throw XRPCError(status: error["status"]?.intValue, code: error["code"]?.stringValue, message: error["message"]?.stringValue ?? "")
        }
        return Self.member(next, "data") ?? .null
    }

    /// An object's member by key, by code unit.
    static func member(_ value: OrderedJSON, _ key: String) -> OrderedJSON? {
        guard case .object(let members) = value else { return nil }
        return members.first { $0.key.utf8.elementsEqual(key.utf8) }?.value
    }
}
