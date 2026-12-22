// Trackers that count another app's records (docs/ios/port/02-store.md §2.11,
// vectors §5.20; `src/state/trackerStore.js#syncConnectedTracker`,
// `#syncAllConnections`): each day they come to is a real entry, `auto`, so it
// is written, kept and shared as one logged by hand. Only what changed is
// written, and a day logged by hand is never touched (`AutoEntryDiff`).

import Foundation

public extension TrackerStore {
    /// Counts a connected tracker again and writes what changed. Two at once
    /// for one tracker is one.
    ///
    /// - Parameters:
    ///   - history: the whole collection, for "Bring in past history", rather
    ///     than from the day it was connected.
    ///   - records: the source's values, when the caller has just read the
    ///     whole collection; `capped` when that read stopped at its limit.
    @discardableResult
    func syncConnectedTracker(_ tracker: RepoRecord, history: Bool = false, records given: [JSONValue]? = nil,
                              capped givenCapped: Bool = false) async -> ConnectionSyncResult {
        guard let did else { return ConnectionSyncResult(ok: false) }
        let current = currentTracker(tracker.uri) ?? tracker
        guard current.substrate?.isConnectable == true, let connection = current.tracker.connection,
              jsTruthy(connection.raw["collection"]), syncing.insert(current.uri).inserted else {
            return ConnectionSyncResult(ok: false)
        }
        let generation = generation
        // `forgetSession` emptied it for another account.
        defer { if generation == self.generation { syncing.remove(current.uri) } }

        let connectedDay = Connections.localDateOf(connection.raw["connectedAt"]?.stringValue, cal: clock.cal)
            ?? clock.cal.dayKey(clock.now())
        let read: (records: [JSONValue], capped: Bool)
        if let given {
            read = (given, givenCapped)
        } else {
            guard let answer = try? await services.listForeignRecords(
                did: did, collection: jsString(connection.raw["collection"]),
                maxPages: ConnectionService.defaultMaxPages) else { return ConnectionSyncResult(ok: false) }
            read = answer
        }
        // Deleted while its source was read, its entries' deletes are queued,
        // and a put under one of their rkeys would bring it back.
        guard generation == self.generation, currentTracker(current.uri) != nil else {
            return ConnectionSyncResult(ok: false)
        }
        let derived = Connections.deriveEntries(read.records, connection: connection, scale: current.tracker.scale ?? 0,
                                                since: history ? nil : connectedDay, cal: clock.cal)
        let ops = AutoEntryDiff.diff(derived: derived.map { AutoEntryDiff.Derived($0, of: current.uri) },
                                     existing: entries(for: current.uri),
                                     mode: history ? .history(capped: read.capped) : .forward(connectedDay: connectedDay))
        guard !ops.isEmpty else { return ConnectionSyncResult(ok: true, capped: read.capped, changed: 0) }

        let entry = TrackerCollection.entry
        var rows = Dictionary(entries(for: current.uri).map { ($0.rkey, $0) }, uniquingKeysWith: { _, last in last })
        var items: [BatchItem] = []
        for op in ops {
            switch op {
            case .delete(let rkey, _):
                rows[rkey] = nil
                items.append(BatchItem(type: .delete, collection: entry.nsid, rkey: rkey, space: current.spaceURI))
            case .put(let day):
                let value = connectedEntry(day, of: current, connectedDay: connectedDay)
                rows[day.rkey] = record(entry, day.rkey, value, space: current.spaceURI, author: did)
                items.append(BatchItem(type: .put, collection: entry.nsid, rkey: day.rkey, record: value))
            }
        }
        entriesByTracker[current.uri] = Array(rows.values).inEntryOrder()
        persist()
        enqueueBatch(items)
        return ConnectionSyncResult(ok: true, capped: read.capped, changed: ops.count)
    }
}

extension TrackerStore {
    /// After every load: each connected tracker, from the day it was
    /// connected.
    func syncAllConnections(_ trackers: [RepoRecord]) async {
        let generation = generation
        for tracker in trackers where Connections.hasConnection(tracker) {
            await syncConnectedTracker(tracker)
            guard generation == self.generation else { return }
        }
    }

    /// The entry a connection writes for one day: `createdAt` is that day's
    /// noon, so timelines place it by its day and not by when it was counted.
    private func connectedEntry(_ day: AutoEntryDiff.Derived, of tracker: RepoRecord, connectedDay: String) -> JSONObject {
        let visibility = tracker.value["visibility"]
        var value: JSONObject = [
            "$type": .string(TrackerCollection.entry.nsid),
            "tracker": .string(tracker.uri),
            "trackerKind": .string(Substrate.number.rawValue),
            "date": .string(day.date),
            "visibility": jsTruthy(visibility) ? visibility ?? .null : .string("unlisted"),
            "auto": .bool(true),
            "createdAt": .string("\(day.date)T12:00:00.000Z"),
        ]
        value.merge(day.fields) { _, counted in counted }
        if Analytics.precedes(day.date, connectedDay) { value["backfill"] = .bool(true) }
        return value
    }
}
