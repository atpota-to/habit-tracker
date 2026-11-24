import Foundation
import Testing
import TrackerKit

/// Reads the `js-store-outbox*.json` fixtures: the web's own outbox.js, the
/// journal of trackerStore.js and its small tables, run step by step by
/// `ios/Tools/trackerkit-data/store-outbox.mjs` (Fixtures/README.md). Not a
/// suite; `OutboxTests`, `LoadJournalTests`, `RetryableTests` and
/// `StoreTypesTests` run every row, with `Mismatches`.
enum JSStoreOutboxFixture {
    /// The folder a larger run of the same exporter was written to, when
    /// the environment names one (`store-outbox.mjs#build`).
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_STORE_OUTBOX_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        guard let override else { return try JSCoreFixture.load(name) }
        let url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    /// The pool's ops, read as the outbox log reads one.
    static func ops(_ pool: [JSONObject]) throws -> [OutboxOp] {
        try pool.map { try OutboxOp(json: $0) }
    }

    // MARK: js-store-outbox

    struct Outbox: Decodable {
        var keys: [KeyRow]
        var pool: [JSONObject]
        var sequences: [Sequence]

        /// `opKey(...args)`: the space is the fourth argument, null or left
        /// out for none.
        struct KeyRow: Decodable {
            var args: [String?]
            var key: String
        }

        struct Sequence: Decodable {
            var name: String
            var steps: [Step]
            /// `getOps` of each account after the last step, as places.
            var end: [String: [Int]]
        }

        /// `do` is `add` (`op`), `adds` (`ops`), `delete` (`key`),
        /// `deleteIf` (`key`, `op`), `get` (`key`; `answer` the place or
        /// null), `ops` (`did`; `answer` the places) or `count` (`did`;
        /// `answer` the number).
        struct Step: Decodable {
            var `do`: String
            var op: Int?
            var ops: [Int]?
            var key: String?
            var did: String?
            var answer: JSONValue?
        }
    }

    // MARK: js-store-outbox-journal

    struct Journal: Decodable {
        var pool: [JSONObject]
        var sequences: [Sequence]

        struct Sequence: Decodable {
            var name: String
            var steps: [Step]
        }

        /// `do` is `write`, `flushed` (`dropped` when it is), `forget` (each
        /// with `op`), `begin` (`answer` the token), `end` (`token`),
        /// `local` (`token`, `queued`; `answer` the `[op, queued]` pairs) or
        /// `reset`. `journal` is `[op, done]` for each entry after the step,
        /// `done` null while queued; `clock` is `writeClock`.
        struct Step: Decodable {
            var `do`: String
            var op: Int?
            var dropped: Bool?
            var token: Int?
            var queued: [Int]?
            var answer: JSONValue?
            var journal: [[JSONValue]]
            var clock: Int
        }
    }

    // MARK: js-store-outbox-store

    struct Store: Decodable {
        var retryable: [RetryRow]
        var slices: Slices
        var words: Words
        var constants: [String: Int]

        /// An error is `{ status, code }`, a key left out where the JS
        /// error lacks it; `error` null is no error.
        struct RetryRow: Decodable {
            var online: Bool
            var error: JSONObject?
            var retry: Bool
        }

        /// Each map as `[key, value]` pairs, in the JS object's order.
        struct Slices: Decodable {
            var list: [[String]]
            var singleton: [[String]]
            var substrate: [[String]]
        }

        struct Words: Decodable {
            var leak: [[String]]
            var notLoaded: [[String]]
            var dropped: [Dropped]
            var toasts: [String]

            struct Dropped: Decodable {
                var n: Int
                var words: String
            }
        }
    }
}
