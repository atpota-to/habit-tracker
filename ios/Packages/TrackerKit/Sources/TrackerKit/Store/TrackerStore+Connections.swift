// Trackers that count another app's records (docs/ios/port/02-store.md §1.6,
// §2.11, vectors §5.20; `src/state/trackerStore.js#syncConnectedTracker` to
// `#fetchSampleFields`, `#connectTracker`, `#disconnectTracker`): each day they
// come to is a real entry, `auto`, so it is written, kept and shown as one
// logged by hand. Only what changed is written, and a day logged by hand is
// never touched (`AutoEntryDiff`).
//
// A sync reads its source over the network and never goes through the outbox:
// what it couldn't read is counted by the next one, after the next load. It
// reads the newest records first, and at most so far: what a read that stopped
// there may change is `AutoEntryDiff.Cut`'s to say.

import Foundation

public extension TrackerStore {
    /// Counts a connected tracker again and writes what changed. Two at once
    /// for one tracker is one.
    ///
    /// - Parameters:
    ///   - history: the whole collection, for "Bring in past history", rather
    ///     than from the day it was connected.
    ///   - from: with `history`, only the days from this one on
    ///     (`importPastFrom`).
    ///   - records: the source's values, when the caller has just read the
    ///     whole collection; `capped` when that read stopped at its limit.
    @discardableResult
    func syncConnectedTracker(_ tracker: RepoRecord, history: Bool = false, from: String? = nil,
                              records given: [JSONValue]? = nil, capped givenCapped: Bool = false) async -> ConnectionSyncResult {
        guard let did else { return ConnectionSyncResult(ok: false) }
        let current = currentTracker(tracker.uri) ?? tracker
        // One that is archived, or past the free limit, waits: its days are
        // counted once it is back.
        guard current.substrate?.isConnectable == true, let connection = current.tracker.connection,
              jsTruthy(connection.raw["collection"]), !current.isReadOnly,
              syncing.insert(current.uri).inserted else {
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
        guard generation == self.generation, let held = currentTracker(current.uri), !held.isReadOnly else {
            return ConnectionSyncResult(ok: false)
        }
        let live = held.tracker.connection.flatMap { jsTruthy($0.raw["collection"]) ? $0 : nil }
        if let live, !Self.isSame(live, connection) {
            // Told to count something else meanwhile: what was read is the old
            // count. The sync that change asked for came while this one was
            // reading.
            Task {
                guard generation == self.generation else { return }
                await syncConnectedTracker(held)
            }
            return ConnectionSyncResult(ok: false)
        }
        var cut: AutoEntryDiff.Cut?
        if read.capped {
            let isRecount = recounts.contains(current.uri)
            let firstTimes = Connections.metricText(connection.raw) == "distinct" && !isRecount
            cut = AutoEntryDiff.Cut(reached: Connections.reachedDay(read.records, connection: connection, cal: clock.cal),
                                    firstTimesFrom: !firstTimes ? nil : jsTruthy(connection.raw["backfilledAt"]) ? "" : connectedDay,
                                    isRecount: isRecount)
        }
        let derived = Connections.deriveEntries(read.records, connection: connection, scale: current.tracker.scale ?? 0,
                                                since: history ? from : connectedDay, cal: clock.cal)
        var ops = AutoEntryDiff.diff(derived: derived.map { AutoEntryDiff.Derived($0, of: current.uri) },
                                     existing: entries(for: current.uri),
                                     mode: history ? .history(cut: cut, from: from) : .forward(connectedDay: connectedDay, cut: cut))
        // Disconnected meanwhile, what it counted is kept and none of it is
        // taken away: the days are the owner's now.
        if live == nil { ops.removeAll { if case .delete = $0 { true } else { false } } }
        let wasRecount = recounts.remove(current.uri) != nil
        guard !ops.isEmpty else {
            if wasRecount { persist() }
            return ConnectionSyncResult(ok: true, capped: read.capped, changed: 0)
        }

        let entry = TrackerCollection.entry
        var rows = Dictionary(entries(for: current.uri).map { ($0.rkey, $0) }, uniquingKeysWith: { _, last in last })
        var items: [BatchItem] = []
        for op in ops {
            switch op {
            case .delete(let rkey, _):
                rows[rkey] = nil
                items.append(BatchItem(type: .delete, collection: entry.nsid, rkey: rkey, space: held.spaceURI))
            case .put(let day):
                let value = connectedEntry(day, of: held, connectedDay: connectedDay)
                rows[day.rkey] = record(entry, day.rkey, value, space: held.spaceURI, author: did)
                items.append(BatchItem(type: .put, collection: entry.nsid, rkey: day.rkey, record: value))
            }
        }
        entriesByTracker[current.uri] = Array(rows.values).inEntryOrder()
        persist()
        enqueueBatch(items)
        return ConnectionSyncResult(ok: true, capped: read.capped, changed: ops.count)
    }

    /// Counts one again from the day it was connected.
    @discardableResult
    func refreshConnection(_ tracker: RepoRecord) async -> ConnectionSyncResult {
        await syncConnectedTracker(tracker)
    }

    /// A Books or Films tracker's count (D-31), from the records its page has
    /// just read, so they aren't read twice: all of them once its past was
    /// brought in, else from the day it was connected, as after every load.
    ///
    /// - Parameters:
    ///   - records: whole ones (`{ uri, cid, value }`) or their values; nil
    ///     when they couldn't be read.
    ///   - capped: the read stopped at its limit.
    @discardableResult
    func syncLibraryCount(_ tracker: RepoRecord, records: [JSONValue]?, capped: Bool = false) async -> ConnectionSyncResult {
        let current = currentTracker(tracker.uri) ?? tracker
        guard let records, !current.isReadOnly else { return ConnectionSyncResult(ok: false) }
        // The count reads values: a whole record has none of the fields it counts by.
        let values = records.map { record in
            guard let whole = record.objectValue, let value = whole["value"], jsTruthy(value), jsTruthy(whole["uri"]) else { return record }
            return value
        }
        return await syncConnectedTracker(current, history: jsTruthy(current.tracker.connection?.raw["backfilledAt"]),
                                          records: values.filter { jsTruthy($0) }, capped: capped)
    }

    // MARK: Bringing in past history

    /// Counts the whole collection, days before it was connected too, and
    /// notes when, so the days brought in are kept. Only on the connection it
    /// was for: disconnected meanwhile, that would connect it again.
    @discardableResult
    func backfillConnectedTracker(_ tracker: RepoRecord) async -> ConnectionSyncResult {
        let generation = generation
        let asked = (currentTracker(tracker.uri) ?? tracker).tracker.connection
        let result = await syncConnectedTracker(tracker, history: true)
        guard result.ok, generation == self.generation, let asked, let held = currentTracker(tracker.uri)?.tracker.connection,
              Self.isSame(held, asked) else { return result }
        var connection = held.raw
        connection["backfilledAt"] = .string(nowIso)
        updateTracker(tracker, ["connection": .set(.object(connection))])
        return result
    }

    /// Counts the days from `day` on, before it was connected too, and no
    /// earlier one: a tracker suggested from another app starts with its last
    /// 30 (`AppSuggestions`). It isn't the whole past, so nothing says that was
    /// brought in, and Bring in past history can still bring in the rest.
    @discardableResult
    func importPastFrom(_ tracker: RepoRecord, _ day: String) async -> ConnectionSyncResult {
        // Anything but a day would read as no first day at all, the whole past.
        guard day.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}/) != nil else { return ConnectionSyncResult(ok: false) }
        return await syncConnectedTracker(tracker, history: true, from: day)
    }

    /// The same, saying how it went. An import has to read its source first,
    /// so unlike a log it can't wait in the outbox: offline, it hasn't
    /// happened.
    @discardableResult
    func backfillWithFeedback(_ tracker: RepoRecord) async -> ConnectionSyncResult {
        guard !noAccount, refuseReadOnly(tracker) == nil else { return ConnectionSyncResult(ok: false) }
        let generation = generation
        let result = await backfillConnectedTracker(tracker)
        guard generation == self.generation else { return result }
        if !result.ok {
            toasts.push(isOnline ? "Couldn’t bring in past history. Try again."
                : "Bringing in past history needs a connection. Try again when you’re back online.", .error)
        } else if let days = result.changed, days > 0 {
            toasts.push("Brought in \(days) day\(days == 1 ? "" : "s")\(result.capped == true ? ", from your latest records only" : "").",
                        .success)
        } else {
            toasts.push("Nothing new to bring in.", .success)
        }
        return result
    }

    // MARK: Setting one up

    /// Counts another app's records from now on, and what there is of them
    /// since today at once.
    ///
    /// Editing a connection to the same collection keeps the day it was
    /// connected, which decides what is past, and that its past was brought in.
    func connectTracker(_ tracker: RepoRecord, connection: ConnectionConfig) async {
        let held = (currentTracker(tracker.uri) ?? tracker).tracker.connection?.raw
        let isSame = held?["collection"] == connection.raw["collection"]
        var next = connection.raw
        next["connectedAt"] = .string(nowIso)
        if isSame {
            if let day = held?["connectedAt"], jsTruthy(day) { next["connectedAt"] = day }
            if let stamp = held?["backfilledAt"], jsTruthy(stamp), !jsTruthy(next["backfilledAt"]) { next["backfilledAt"] = stamp }
        }
        if let held, jsTruthy(held["collection"]),
           ConnectionForm.definitionChanged(ConnectionConfig(raw: held), ConnectionConfig(raw: next)) {
            recounts.insert(tracker.uri)
        }
        updateTracker(tracker, ["connection": .set(.object(next))])
        await refreshConnection(tracker)
    }

    /// Stops counting. What was counted stays: they are real logs, the owner's
    /// to edit or delete, and the tracker takes logs by hand again.
    func disconnectTracker(_ tracker: RepoRecord) {
        recounts.remove(tracker.uri)
        updateTracker(tracker, ["connection": .remove])
    }

    // MARK: What the form asks (nothing is saved)

    /// What a connection would count over the whole collection; nil when it
    /// couldn't be read, or names no collection.
    func previewConnection(_ connection: ConnectionConfig, scale: Int = 0) async -> ConnectionPreview? {
        guard let did, jsTruthy(connection.raw["collection"]) else { return nil }
        return try? await services.previewConnection(did: did, connection: connection, scale: scale)
    }

    /// The collections in the account's repo; nil when they couldn't be read.
    func fetchRepoCollections() async -> [String]? {
        guard let did else { return [] }
        return await services.listRepoCollections(did: did)
    }

    /// The fields a collection's records have. Its `count` is nil when they
    /// couldn't be read.
    func fetchSampleFields(_ collection: String) async -> SampleFields {
        guard let did, !collection.isEmpty else { return SampleFields() }
        return await services.fetchSampleFields(did: did, collection: collection)
    }

    // MARK: What the account's other apps hold (D-45)

    /// The newest records of each collection `AppSuggestions` reads, by
    /// collection. Nothing is written. Straight from the account's host, and
    /// only the collections its repo has: an account with no such app costs one
    /// request. One that can't be read is left out.
    ///
    /// - Returns: nil when the repo's collections can't be listed or the
    ///   account changed meanwhile, which is never read as having none.
    func readOtherApps() async -> [String: OtherAppRead]? {
        guard let did, mayWrite(did) else { return nil }
        let generation = generation, services = services
        guard let collections = await services.listRepoCollections(did: did), generation == self.generation, mayWrite(did) else { return nil }
        let asked = AppSuggestions.reads(collections).map { read in
            Task { () -> (String, OtherAppRead)? in
                guard let answer = try? await services.listForeignRecords(did: did, collection: read.collection, maxPages: read.pages)
                else { return nil }
                return (read.collection, OtherAppRead(records: answer.records, capped: answer.capped))
            }
        }
        var reads: [String: OtherAppRead] = [:]
        for task in asked { if let (collection, read) = await task.value { reads[collection] = read } }
        guard generation == self.generation, mayWrite(did) else { return nil }
        return reads
    }
}

extension TrackerStore {
    /// Counts the ones just made that count another app's records, now rather
    /// than at the next load; nothing waits for them. `past` is how far back
    /// each starts, by its URI, brought in with no toast; from today without.
    func startConnections(_ made: [RepoRecord], past: [String: SeedPast] = [:]) {
        let generation = generation
        for tracker in made where Connections.hasConnection(tracker) {
            Task {
                guard generation == self.generation else { return }
                guard let past = past[tracker.uri] else {
                    await refreshConnection(tracker)
                    return
                }
                await onceFree(tracker.uri)
                guard generation == self.generation else { return }
                switch past {
                case .all: await backfillConnectedTracker(tracker)
                case .from(let day): await importPastFrom(tracker, day)
                }
            }
        }
    }

    /// A count already reading this tracker (a load's own, landing just after
    /// it was made) would turn an import away: waits it out, ten seconds at most.
    private func onceFree(_ uri: String) async {
        let generation = generation
        for _ in 0 ..< 40 where generation == self.generation && syncing.contains(uri) {
            await withCheckedContinuation { done in _ = timers.after(.milliseconds(250)) { done.resume() } }
        }
    }

    /// Two connections that count the same from the same day on.
    private static func isSame(_ a: ConnectionConfig, _ b: ConnectionConfig) -> Bool {
        !ConnectionForm.definitionChanged(a, b) && a.raw["connectedAt"] == b.raw["connectedAt"]
    }

    /// After every load: each connected tracker, from the day it was
    /// connected. Not one that is read only.
    func syncAllConnections(_ trackers: [RepoRecord]) async {
        let generation = generation
        for tracker in trackers where Connections.hasConnection(tracker) && !tracker.isReadOnly {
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
