import Foundation
import Testing
@testable import TrackerKit

/// Reads `js-store-entries-steps.json`: trackerStore.js's entry actions run
/// step by step by `ios/Tools/trackerkit-data/store-entries.mjs`
/// (Fixtures/README.md), with what each answered and what the store did and
/// held after it. Not a suite; `EntryWriterTests` (in
/// `EntryWriterTests+JS.swift`) runs every sequence.
enum JSStoreEntriesFixture {
    /// The folder a larger run of the same exporter was written to, when
    /// the environment names one (`store-entries.mjs#build`).
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_STORE_ENTRIES_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func load() throws -> Steps {
        guard let override else { return try JSCoreFixture.load("js-store-entries-steps") }
        let url = URL(fileURLWithPath: override).appendingPathComponent("js-store-entries-steps.json")
        return try JSONDecoder().decode(Steps.self, from: Data(contentsOf: url))
    }

    struct Steps: Decodable {
        var did: String
        var start: String
        /// The account's trackers by the name the steps use.
        var trackers: [String: Tracker]
        /// The account's entries, as the PDS holds them.
        var entries: [Seed]
        /// The record keys `generateRkey` hands out, in order.
        var tids: [String]
        /// The double stops every sequence starts with.
        var loadedConflicts: [SessionConflict]
        var sequences: [Sequence]
    }

    struct Tracker: Decodable {
        var substrate: String
        var rkey: String
        var uri: String
        var collection: String
        var space: String?
        /// false: the store does not hold it; the steps hand it in as it is.
        var loaded: Bool?
        var value: JSONObject

        /// The record the PDS holds (`cid` as the fake agent answers it), or
        /// the one handed in when it is not loaded.
        var record: RepoRecord {
            RepoRecord(uri: uri, rkey: rkey, cid: loaded == false ? nil : "bafy\(rkey)", collection: collection, space: space, value: value)
        }
    }

    struct Seed: Decodable {
        var uri: String
        var rkey: String
        var value: JSONObject

        var record: RepoRecord {
            RepoRecord(uri: uri, rkey: rkey, cid: "bafy\(rkey)", collection: TrackerCollection.entry.nsid, value: value)
        }
    }

    struct Sequence: Decodable {
        var name: String
        var steps: [Step]
    }

    /// One step: the action and its arguments, as store-entries.mjs spells
    /// them, then what followed.
    struct Step: Decodable {
        var `do`: String
        var tracker: String?
        /// Keys of the tracker's value this call hands in otherwise.
        var passed: JSONObject?
        var value: Int?
        var delta: Int?
        var date: String?
        var index: Int?
        var ms: Int?
        var visibility: String?
        /// `{ op, date, note }`, as the JS's `opts`.
        var opts: JSONObject?
        /// The object argument of the list, dataset and game writers.
        var fields: JSONObject?
        var round: JSONObject?
        var preset: JSONObject?
        var note: String?
        /// `setGameResult`'s and `setGameOpponent`'s argument (null and
        /// left out both read nil, as both do in the JS; a result word that
        /// is not one reads nil too, which clears as the JS does).
        var result: String?
        var opponent: String?
        /// The entry handed in, as the store held it or as the step spelled
        /// it whole.
        var entry: Entry?
        var session: String?

        // What followed.
        var answer: JSONValue?
        var rows: Rows
        var ops: [Op]
        var queued: Int
        var toasts: [Toast]
        var haptics: [String]
        var conflicts: [SessionConflict]?
    }

    struct Entry: Decodable {
        var rkey: String
        var value: JSONObject
    }

    struct Rows: Decodable {
        /// The tracker's keys in order; nil when the store holds no list for
        /// it.
        var order: [String]?
        /// The rows whose value the step made or changed, by key.
        var set: [String: JSONObject]
    }

    struct Op: Decodable, Equatable {
        var key: String
        var type: String
        var space: String?
        /// A put's record, or the string `row` for the value `set` holds.
        var record: JSONValue?
    }

    struct Toast: Decodable, Equatable {
        var message: String
        var kind: String
    }

    /// `opts`/`fields`[key] as a `String??`: left out is `.none`, `null` is
    /// `.some(nil)`, a string is itself.
    static func given(_ object: JSONObject?, _ key: String) -> String?? {
        guard let value = object?[key] else { return .none }
        if case .string(let text) = value { return .some(text) }
        return .some(nil)
    }

    /// The same flattened: left out and `null` are both nil.
    static func string(_ object: JSONObject?, _ key: String) -> String? {
        object?[key]?.stringValue
    }

    /// A list of objects (rounds, a row's cells).
    static func objects(_ object: JSONObject?, _ key: String) throws -> [JSONObject] {
        try (object?[key]?.arrayValue ?? []).map { try #require($0.objectValue, "\(key) holds an item that is no object") }
    }

    /// `fields.images` as photos: nil when it is left out, else each item
    /// an object (the exporter hands in no other).
    static func images(_ object: JSONObject?) throws -> [EntryImage]? {
        guard object?["images"] != nil else { return nil }
        return try objects(object, "images").map(EntryImage.init(raw:))
    }

    /// `fields.result` for `endGameSession` and `logGameSession`: nil when
    /// it is left out or `null` (both derive, as in the JS), else one of the
    /// three words (the exporter hands in no other: 00 C-7).
    static func result(_ object: JSONObject?) -> GameResult? {
        guard let word = string(object, "result") else { return nil }
        if let result = GameResult(rawValue: word) { return result }
        Issue.record("result \(word) is no GameResult")
        return nil
    }
}
