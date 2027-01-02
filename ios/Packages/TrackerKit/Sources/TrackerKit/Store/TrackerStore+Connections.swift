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
    /// for one tracker is one; a second handed its records is made when the
    /// first is over (`SourceCounts`).
    ///
    /// - Parameters:
    ///   - history: the whole collection, for "Bring in past history", rather
    ///     than from the day it was connected.
    ///   - from: with `history`, only the days from this one on
    ///     (`importPastFrom`).
    ///   - records: the source's values, when the caller has just read the
    ///     whole collection; `capped` when that read stopped at its limit.
    ///   - before: those records as they were before a save here changed them.
    ///     They may have been read hours ago, and a load have counted since
    ///     what the other app added, so only the days the save changed are
    ///     counted, and of those only the ones that still say what `before`
    ///     makes of them. The rest is for the read that follows a save.
    ///   - began: when the read `records` came by began; now without.
    @discardableResult
    func syncConnectedTracker(_ tracker: RepoRecord, history: Bool = false, from: String? = nil,
                              records given: [JSONValue]? = nil, capped givenCapped: Bool = false,
                              before: [JSONValue]? = nil, began: Date? = nil) async -> ConnectionSyncResult {
        guard let did, let current = toCount(tracker), let connection = current.tracker.connection else {
            return ConnectionSyncResult(ok: false)
        }
        let began = before == nil ? began ?? clock.now() : .distantPast
        guard !syncing.contains(current.uri) else {
            if let given {
                syncing.wait(.init(connection: connection, history: history, records: given, capped: givenCapped, before: before,
                                   began: began, saved: before.map { _ in clock.now() }), for: current.uri)
            }
            return ConnectionSyncResult(ok: false)
        }
        syncing.begin(current.uri, reading: began)
        let generation = generation
        // `forgetSession` emptied it for another account.
        defer { if generation == self.generation { syncOver(current) } }

        if let given {
            return count(current, given, capped: givenCapped, history: history, from: from, before: before, did: did)
        }
        guard let read = try? await services.listForeignRecords(
            did: did, collection: jsString(connection.raw["collection"]),
            maxPages: ConnectionService.defaultMaxPages), generation == self.generation else { return ConnectionSyncResult(ok: false) }
        return count(current, read.records, capped: read.capped, history: history, from: from, before: nil, did: did)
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
    ///   - before: the records as they were, when a save has just changed the
    ///     ones held.
    ///   - began: when the read began.
    @discardableResult
    func syncLibraryCount(_ tracker: RepoRecord, records: [JSONValue]?, capped: Bool = false, before: [JSONValue]? = nil,
                          began: Date? = nil) async -> ConnectionSyncResult {
        let current = currentTracker(tracker.uri) ?? tracker
        guard let records, !current.isReadOnly else { return ConnectionSyncResult(ok: false) }
        // The count reads values: a whole record has none of the fields it counts by.
        func values(_ records: [JSONValue]) -> [JSONValue] {
            records.map { record in
                guard let whole = record.objectValue, let value = whole["value"], jsTruthy(value), jsTruthy(whole["uri"]) else { return record }
                return value
            }.filter { jsTruthy($0) }
        }
        return await syncConnectedTracker(current, history: jsTruthy(current.tracker.connection?.raw["backfilledAt"]),
                                          records: values(records), capped: capped, before: before.map(values), began: began)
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
        let isSame = held?["collection"] == connection.raw["collection"] && held?["linkPath"] == connection.raw["linkPath"]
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
        guard let did, jsTruthy(connection.raw["collection"]), !Connections.isLinked(connection.raw) else { return nil }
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
    /// connected. Not one that is read only. A source at a time: however many
    /// trackers count it, it is read once.
    func syncAllConnections(_ trackers: [RepoRecord]) async {
        let generation = generation
        var sources: [String] = [], counting: [String: [RepoRecord]] = [:]
        for tracker in trackers {
            guard let source = Self.source(of: tracker), !tracker.isReadOnly else { continue }
            if counting[source] == nil { sources.append(source) }
            counting[source, default: []].append(tracker)
        }
        for source in sources {
            await syncSource(source, for: counting[source] ?? [])
            guard generation == self.generation else { return }
        }
    }

    /// Reads one source and counts it for every tracker of `trackers` that
    /// still counts it and isn't being counted already.
    private func syncSource(_ source: String, for trackers: [RepoRecord]) async {
        let due = trackers.compactMap(toCount).filter { Self.source(of: $0) == source && !syncing.contains($0.uri) }
        guard let did, mayWrite(did), !due.isEmpty else { return }
        let generation = generation, began = clock.now()
        for tracker in due { syncing.begin(tracker.uri, reading: began) }
        defer { if generation == self.generation { due.forEach(syncOver) } }
        guard let read = try? await services.listForeignRecords(did: did, collection: source, maxPages: ConnectionService.defaultMaxPages)
        else { return }
        for tracker in due {
            guard generation == self.generation, mayWrite(did) else { return }
            // Disconnected meanwhile: the days it has are the owner's now.
            guard let held = currentTracker(tracker.uri), Connections.hasConnection(held) else { continue }
            count(tracker, read.records, capped: read.capped, history: false, from: nil, before: nil, did: did)
            // Thousands of records to go through for each.
            await Task.yield()
        }
    }

    private static func source(of tracker: RepoRecord) -> String? {
        guard Connections.hasConnection(tracker), let connection = tracker.tracker.connection, !Connections.isLinked(connection.raw)
        else { return nil }
        return jsString(connection.raw["collection"])
    }

    /// The tracker as it is now, where its source is to be counted. One that is
    /// archived, or past the free limit, waits: its days are counted once it is
    /// back. One that counts records naming the owner is the web's to count
    /// (`Connections.isLinked`).
    private func toCount(_ tracker: RepoRecord) -> RepoRecord? {
        let current = currentTracker(tracker.uri) ?? tracker
        guard current.substrate?.isConnectable == true, jsTruthy(current.tracker.connection?.raw["collection"]),
              !Connections.isLinked(current.tracker.connection?.raw), !current.isReadOnly else { return nil }
        return current
    }

    /// A tracker's count is over: what was turned away meanwhile is made now,
    /// of what the tracker still counts. Or, told to count something else
    /// meanwhile, it is counted again: what was read is the old count.
    private func syncOver(_ current: RepoRecord) {
        let next = syncing.end(current.uri)
        guard let live = currentTracker(current.uri)?.tracker.connection, jsTruthy(live.raw["collection"]) else { return }
        if let next, Self.isSame(live, next.connection) {
            Task.immediate {
                await syncConnectedTracker(current, history: next.history, records: next.records, capped: next.capped,
                                           before: next.before, began: next.began)
            }
        } else if let counted = current.tracker.connection, !Self.isSame(live, counted) {
            Task.immediate { await syncConnectedTracker(current) }
        }
    }

    /// Writes what a read of its source changes in a tracker's days.
    ///
    /// - Parameter current: the tracker as it was when the read was asked for.
    @discardableResult
    private func count(_ current: RepoRecord, _ records: [JSONValue], capped: Bool, history: Bool, from: String?,
                       before: [JSONValue]?, did: String) -> ConnectionSyncResult {
        // Deleted while its source was read, its entries' deletes are queued,
        // and a put under one of their rkeys would bring it back.
        guard let connection = current.tracker.connection, let held = currentTracker(current.uri), !held.isReadOnly else {
            return ConnectionSyncResult(ok: false)
        }
        let live = held.tracker.connection.flatMap { jsTruthy($0.raw["collection"]) ? $0 : nil }
        // Told to count something else meanwhile (`syncOver`).
        if let live, !Self.isSame(live, connection) { return ConnectionSyncResult(ok: false) }
        let connectedDay = Connections.localDateOf(connection.raw["connectedAt"]?.stringValue, cal: clock.cal)
            ?? clock.cal.dayKey(clock.now())
        var cut: AutoEntryDiff.Cut?
        if capped {
            let isRecount = recounts.contains(current.uri)
            let firstTimes = Connections.metricText(connection.raw) == "distinct" && !isRecount
            cut = AutoEntryDiff.Cut(reached: Connections.reachedDay(records, connection: connection, cal: clock.cal),
                                    firstTimesFrom: !firstTimes ? nil : jsTruthy(connection.raw["backfilledAt"]) ? "" : connectedDay,
                                    isRecount: isRecount)
        }
        func days(_ records: [JSONValue]) -> [SyntheticEntry] {
            Connections.deriveEntries(records, connection: connection, scale: current.tracker.scale ?? 0,
                                      since: history ? from : connectedDay, cal: clock.cal)
        }
        let derived = days(records), existing = entries(for: current.uri)
        var ops = AutoEntryDiff.diff(derived: derived.map { AutoEntryDiff.Derived($0, of: current.uri) }, existing: existing,
                                     mode: history ? .history(cut: cut, from: from) : .forward(connectedDay: connectedDay, cut: cut))
        // Disconnected meanwhile, what it counted is kept and none of it is
        // taken away: the days are the owner's now.
        if live == nil { ops.removeAll { if case .delete = $0 { true } else { false } } }
        if let before {
            let changed = AutoEntryDiff.changed(from: days(before), to: derived, counted: existing)
            ops.removeAll { !changed.contains($0.date) }
        }
        let wasRecount = before == nil && recounts.remove(current.uri) != nil
        guard !ops.isEmpty else {
            if wasRecount { persist() }
            return ConnectionSyncResult(ok: true, capped: capped, changed: 0)
        }

        let entry = TrackerCollection.entry
        var rows = Dictionary(existing.map { ($0.rkey, $0) }, uniquingKeysWith: { _, last in last })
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
        return ConnectionSyncResult(ok: true, capped: capped, changed: ops.count)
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
