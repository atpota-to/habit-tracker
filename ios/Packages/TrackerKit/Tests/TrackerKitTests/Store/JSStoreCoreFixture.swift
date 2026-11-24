import Foundation
import Testing
import TrackerKit

/// Reads `js-store-core-drain.json`: trackerStore.js's queue and drain run
/// step by step by `ios/Tools/trackerkit-data/store-core.mjs`
/// (Fixtures/README.md), with what the store did and held after each step.
/// Not a suite; `DrainLoadTests` (in `DrainLoadTests+JS.swift`) runs every
/// sequence.
enum JSStoreCoreFixture {
    /// The folder a larger run of the same exporter was written to, when
    /// the environment names one (`store-core.mjs#build`).
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_STORE_CORE_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func load() throws -> Drain {
        guard let override else { return try JSCoreFixture.load("js-store-core-drain") }
        let url = URL(fileURLWithPath: override).appendingPathComponent("js-store-core-drain.json")
        return try JSONDecoder().decode(Drain.self, from: Data(contentsOf: url))
    }

    struct Drain: Decodable {
        var did: String
        var start: String
        var flushDebounceMs: Int
        var sequences: [Sequence]
    }

    struct Sequence: Decodable {
        var name: String
        var steps: [Step]
    }

    /// One step and what the JS store did and held after it.
    struct Step: Decodable {
        // What is done.
        var `do`: String
        var collection: String?
        var rkey: String?
        var record: JSONObject?
        var space: String?
        var rkeys: [String]?
        /// Each write's answer: "ok", or `{ status, code }`.
        var answers: [JSONValue]?
        /// `claim`, `wasRefused`, `forget`: may be null (or empty).
        var uri: String?
        var ms: Int?

        // What followed.
        var calls: [Call]
        var toasts: [Toast]
        var refused: [String]
        var queued: [Queued]
        var sync: Sync
        var timer: Bool
        /// The loads the step started. The load is TrackerStore+Load.swift's.
        var loads: Int
        var result: Bool?
    }

    struct Call: Decodable, Equatable {
        var kind: String
        var collection: String
        var rkey: String
        var space: String?
        var record: JSONObject?
    }

    struct Toast: Decodable, Equatable {
        var message: String
        var kind: String
    }

    struct Queued: Decodable, Equatable {
        var key: String
        var type: String
    }

    struct Sync: Decodable, Equatable {
        var online: Bool
        var pending: Int
        var syncing: Bool
    }

    /// An answer as the drain's write gets it: nil lands; `{ status, code }`
    /// is the error the fake agent throws (a key left out is one it lacks).
    static func error(_ answer: JSONValue) throws -> (any Error)? {
        if answer.stringValue == "ok" { return nil }
        let object = try #require(answer.objectValue, "an answer is \"ok\" or an object")
        return XRPCError(status: object["status"]?.intValue, code: object["code"]?.stringValue, message: "refused")
    }
}
