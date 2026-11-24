import Foundation
import Testing
@testable import TrackerKit

/// Reads `js-store-load-steps.json`: trackerStore.js's load, time sessions
/// and running clock run step by step by
/// `ios/Tools/trackerkit-data/store-load.mjs` (Fixtures/README.md), with what
/// the store held after each step. Not a suite; `DrainLoadTests` (in
/// `DrainLoadTests+LoadJS.swift`) runs every sequence.
///
/// The steps are read as JSON values, as they are written: a step's
/// arguments are its own keys, and what followed it is under `after` (on a
/// later step of a sequence, only what changed).
enum JSStoreLoadFixture {
    /// The folder a larger run of the same exporter was written to, when
    /// the environment names one (`store-load.mjs#build`).
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_STORE_LOAD_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    struct Steps {
        var did: String
        var start: String
        /// The TIDs each sequence hands out, in order.
        var tids: [String]
        var sequences: [(name: String, steps: [JSONObject])]
    }

    static func load() throws -> Steps {
        let url: URL
        if let override {
            url = URL(fileURLWithPath: override).appendingPathComponent("js-store-load-steps.json")
        } else {
            url = try #require(Bundle.module.url(forResource: "js-store-load-steps", withExtension: "json", subdirectory: "Fixtures"),
                               "js-store-load-steps.json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        }
        let root = try #require(try TrackerJSON.decode(Data(contentsOf: url)).objectValue)
        let sequences = try (root["sequences"]?.arrayValue ?? []).map { sequence in
            let object = try #require(sequence.objectValue)
            return (name: object["name"]?.stringValue ?? "", steps: (object["steps"]?.arrayValue ?? []).compactMap(\.objectValue))
        }
        return Steps(did: try #require(root["did"]?.stringValue), start: try #require(root["start"]?.stringValue),
                     tids: (root["tids"]?.arrayValue ?? []).compactMap(\.stringValue), sequences: sequences)
    }

    /// The read a step's `collection` names, as `PreviewStoreServices`
    /// records it: a tracker substrate's, the entries, a singleton (the
    /// clock's too), or one of the other own collections.
    static func read(_ collection: String) -> PreviewStoreServices.Match {
        if Substrate(collection: collection) != nil { return .call(.loadTrackers, collection: collection) }
        if collection == TrackerCollection.entry.nsid { return .call(.loadEntriesByTracker) }
        if SingletonSlice(nsid: collection) != nil || collection == TrackerCollection.timer.nsid {
            return .call(.loadSingleton, collection: collection)
        }
        return .call(.loadOwnCollection, collection: collection)
    }

    /// `{ status, code, message }`, as the fake agent throws it.
    static func error(_ value: JSONValue?) throws -> XRPCError {
        let object = try #require(value?.objectValue, "an error is an object")
        return XRPCError(status: object["status"]?.intValue, code: object["code"]?.stringValue,
                         message: object["message"]?.stringValue ?? "")
    }

    /// A number as the JS writes it in JSON: a whole one as an integer.
    static func number(_ value: Double) -> JSONValue {
        Int(exactly: value).map(JSONValue.int) ?? .double(value)
    }

    /// A store action's answer as the exporter writes it: `{ ok, rkey }`
    /// (the refusal is the Swift's own), or null.
    static func answer(_ result: OkResult?) -> JSONValue {
        guard let result else { return .null }
        var object: JSONObject = ["ok": .bool(result.ok)]
        if let rkey = result.rkey { object["rkey"] = .string(rkey) }
        return .object(object)
    }

    /// What the store holds, as the exporter's `observe` writes it.
    @MainActor static func observe(_ rig: StoreRig) -> JSONObject {
        let store = rig.store
        func row(_ record: RepoRecord?) -> JSONValue {
            guard let record else { return .null }
            return ["uri": .string(record.uri), "cid": record.cid.map(JSONValue.string) ?? .null, "value": .object(record.value)]
        }
        let entries = store.entriesByTracker.mapValues { list in
            JSONValue.array(list.map { ["rkey": .string($0.rkey), "value": .object($0.value)] })
        }
        let conflicts = store.timerConflicts
            .stableSorted { $0.trackerUri.utf8.lexicographicallyPrecedes($1.trackerUri.utf8) }
            .map { conflict -> JSONValue in
                ["trackerUri": .string(conflict.trackerUri), "startedAt": .string(conflict.startedAt),
                 "sessions": .array(conflict.sessions.map {
                     ["rkey": .string($0.rkey), "endedAt": .string($0.endedAt), "seconds": number($0.seconds)]
                 })]
            }
        let queued = rig.outbox.ops(for: StoreRig.me).map { op -> JSONValue in
            var object: JSONObject = ["key": .string(op.key), "type": .string(op.type.rawValue)]
            if op.type == .put { object["record"] = .object(op.record ?? [:]) }
            return .object(object)
        }
        let calls = rig.services.writes.map { write -> JSONValue in
            let put = write.kind == .putRecord || write.kind == .spacePutRecord
            var object: JSONObject = ["kind": .string(put ? "put" : "delete"), "collection": .string(write.collection ?? ""),
                                      "rkey": .string(write.rkey ?? "")]
            if let space = write.space { object["space"] = .string(space) }
            return .object(object)
        }
        return [
            "status": .string(store.status.rawValue),
            "retrying": .bool(store.retrying),
            "error": store.error.map(JSONValue.string) ?? .null,
            "loadedAt": store.loadedAt.map { .string(ISOTime.string($0)) } ?? .null,
            "settledAt": store.settledAt.map { .string(ISOTime.string($0)) } ?? .null,
            "trackers": .array(store.trackers.map { .string($0.uri) }),
            "entries": .object(entries),
            "folders": .array(store.folders.map { .string($0.uri) }),
            "preferences": row(store.preferences),
            "progress": row(store.progress),
            "known": .array(store.known.map(\.rawValue).sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }.map(JSONValue.string)),
            "running": store.runningTimer.map { .object($0.json) } ?? .null,
            "conflicts": .array(conflicts),
            "queued": .array(queued),
            "toasts": .array(rig.toasts.toasts.map { ["message": .string($0.message), "kind": .string($0.kind.rawValue)] }),
            "calls": .array(calls),
            "loads": .int(rig.services.count(.loadEntriesByTracker)),
        ]
    }
}
