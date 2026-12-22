// A `RepoAgent` that answers each call through a closure (docs/ios/port/
// 03-services.md §3.5), for what `FakeRepoAgent`'s memory can't say: an answer
// of the wrong shape, one that comes late, pages past counting. A helper, not
// a suite.
//
//     let host = ScriptedRepoAgent { call in call.nsid.hasSuffix("listRecords") ? ["records": []] : [:] }

import Foundation
import Synchronization
@testable import TrackerKit

final class ScriptedRepoAgent: RepoAgent {
    typealias Call = FakeRepoAgent.Call

    private let log = Mutex<[Call]>([])
    private let answer: @Sendable (Call) async throws -> JSONValue

    init(_ answer: @escaping @Sendable (Call) async throws -> JSONValue) {
        self.answer = answer
    }

    /// A host that pages `row` for ever, each page naming the next of
    /// `cursors` and the last the first again. It gives up on a reader that doesn't.
    static func circling(_ cursors: [String], _ key: String, _ row: JSONValue) -> ScriptedRepoAgent {
        let asked = Mutex(0)
        return ScriptedRepoAgent { _ in
            let page = asked.withLock { $0 += 1; return $0 - 1 }
            guard page < 60 else { throw XRPCError(status: 599, code: nil, message: "still reading") }
            return .object([key: [row], "cursor": .string(cursors[page % cursors.count])])
        }
    }

    /// Every call, in the order made.
    var calls: [Call] { log.withLock { $0 } }

    private func ask(_ nsid: String, _ input: JSONObject) async throws -> JSONValue {
        let call = Call(nsid: nsid, input: input)
        log.withLock { $0.append(call) }
        return try await answer(call)
    }

    func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue {
        try await ask(nsid, FakeRepoAgent.input(params))
    }

    func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON {
        OrderedJSON(try await ask(nsid, FakeRepoAgent.input(params)))
    }

    func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue {
        try await ask(nsid, input)
    }

    func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue {
        try await ask("uploadBlob", ["size": .int(bytes.count), "mimeType": .string(encoding ?? "")])
    }
}
