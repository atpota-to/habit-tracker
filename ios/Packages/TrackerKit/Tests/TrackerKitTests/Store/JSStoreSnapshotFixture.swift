import Foundation
import Testing
import TrackerKit

/// Reads `js-store-snapshot.json`: what trackerStore.js's `initTrackers`
/// paints from a cached text and what `persist()` writes straight after,
/// run by `ios/Tools/trackerkit-data/store-snapshot.mjs` (Fixtures/README.md).
/// Not a suite; `SnapshotTests` runs every case.
enum JSStoreSnapshotFixture {
    /// The folder a larger run of the same exporter was written to, when
    /// the environment names one (`store-snapshot.mjs#build`).
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_STORE_SNAPSHOT_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func load() throws -> Fixture {
        guard let override else { return try JSCoreFixture.load("js-store-snapshot") }
        let url = URL(fileURLWithPath: override).appendingPathComponent("js-store-snapshot.json")
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    struct Fixture: Decodable {
        var did: String
        var cases: [Case]
        var preview: [Preview]
    }

    /// `text` is what localStorage held (nil: no key). `paints` is whether
    /// initTrackers painted; `threw` its message when it threw instead.
    /// When it painted, `persisted` is what persist() wrote then, parsed,
    /// and `known` the store's `[...known]`.
    struct Case: Decodable {
        var name: String
        var text: String?
        var paints: Bool
        var threw: String?
        var persisted: JSONObject?
        var known: [JSONValue]?
    }

    /// One of preview-london-2026-10-18T2020.json's snapshots, painted with
    /// `known` added; persist() wrote it back as it was, with `knownAfter`.
    struct Preview: Decodable {
        var variant: String
        var did: String
        var known: [String]
        var knownAfter: [String]
        var trackers: Int
        var entries: Int
        var checkinRecords: Int
    }

    // MARK: - What the port keeps

    /// The keys `persist()` writes, in its order.
    static let persistKeys = [
        "trackers", "entriesByTracker", "folders", "challenges", "participations", "follows", "likes", "blocks", "dashboards",
        "widgets", "preferences", "progress", "referral", "profile", "runningTimer", "checkins", "checkinRecords", "known",
    ]

    static let listSlices: [String: String] = [
        "folders": TrackerCollection.folder.nsid, "challenges": TrackerCollection.challenge.nsid,
        "participations": TrackerCollection.challengeParticipant.nsid, "follows": TrackerCollection.follow.nsid,
        "likes": TrackerCollection.like.nsid, "blocks": TrackerCollection.block.nsid, "dashboards": TrackerCollection.dashboard.nsid,
        "widgets": TrackerCollection.dashboardWidget.nsid, "checkinRecords": TrackerCollection.checkin.nsid,
    ]

    static let singletons: [String: String] = [
        "preferences": TrackerCollection.preferences.nsid, "progress": TrackerCollection.progress.nsid,
        "referral": TrackerCollection.referral.nsid, "profile": TrackerCollection.profile.nsid,
        "checkins": TrackerCollection.checkins.nsid,
    ]

    /// What `StoreSnapshot.painted?.json` should be, worked out from what
    /// the JS painted (`state`, the object persist() wrote, or for a case
    /// whose paint threw, the cached object itself), by the rules
    /// `StoreSnapshot.init(json:did:)` gives (its doc comment):
    /// - a slice that is no list paints empty, a singleton or a clock that
    ///   is no object paints none;
    /// - a row is what `RepoRecord.init(persisted:defaultCollection:did:)`
    ///   (01, tested on its own) makes of it with the slice's collection,
    ///   or nothing when it makes none (a tracker with no collection
    ///   included); an entry with no URI and no space is in its tracker's;
    /// - the clock has its four keys; `known` the slice names, each once.
    static func expectedPaint(of state: JSONObject, known: [JSONValue], did: String) -> JSONObject {
        func record(_ row: JSONValue, _ collection: String?, space: String? = nil) -> JSONValue? {
            guard var envelope = row.objectValue else { return nil }
            func text(_ key: String) -> String? {
                guard let text = envelope[key]?.stringValue, !text.isEmpty else { return nil }
                return text
            }
            if let space, text("uri") == nil, text("space") == nil { envelope["space"] = .string(space) }
            guard let record = try? RepoRecord(persisted: envelope, defaultCollection: collection ?? "", did: did),
                  !record.collection.isEmpty
            else { return nil }
            return .object(record.persisted)
        }
        func rows(_ value: JSONValue?, _ collection: String?, space: String? = nil) -> JSONValue {
            .array((value?.arrayValue ?? []).compactMap { record($0, collection, space: space) })
        }
        var out: JSONObject = [:]
        out["trackers"] = rows(state["trackers"], nil)
        var byTracker: JSONObject = [:]
        for (uri, list) in state["entriesByTracker"]?.objectValue ?? [:] where list.arrayValue != nil {
            byTracker[uri] = rows(list, TrackerCollection.entry.nsid, space: SpaceURI.spaceOf(uri))
        }
        out["entriesByTracker"] = .object(byTracker)
        for (slice, collection) in listSlices {
            out[slice] = rows(state[slice], collection)
        }
        for (slice, collection) in singletons {
            out[slice] = state[slice].flatMap { record($0, collection) } ?? .null
        }
        if let clock = state["runningTimer"]?.objectValue, let trackerUri = clock["trackerUri"]?.stringValue,
           let startedAt = clock["startedAt"]?.stringValue {
            out["runningTimer"] = .object(RunningClock(trackerUri: trackerUri, startedAt: startedAt, category: clock["category"]?.stringValue,
                                                       note: clock["note"]?.stringValue).json)
        } else {
            out["runningTimer"] = .null
        }
        var seen: Set<String> = []
        out["known"] = .array(known.compactMap { name in
            guard let name = name.stringValue, SingletonSlice(rawValue: name) != nil, seen.insert(name).inserted else { return nil }
            return .string(name)
        })
        return out
    }
}
