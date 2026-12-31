// Workouts written from files, and from Apple Health (docs/ios/port/02-store.md
// §1.22, §2.29, vectors §5.36; `src/state/trackerStore.js#importWorkouts`,
// `#routeWriteState`, `#heldEntryRkeys`; D-28; C-210, C-211).
//
// A workout read from a file is a row under a key made from its start and its
// source, so reading it again writes the same row over. It is split as any
// other row is: public figures in the entry, private ones in the part, and its
// route where the tracker's routes say. The full track never reaches the store:
// a caller passes only the simplified route a record may hold.
//
// What was added by hand to a row already here stays, and so does a route it
// has, where it is. One change, one snapshot and one outbox write for them all,
// and nothing said, posted or felt for a row.

import Foundation

public extension TrackerStore {
    /// `routeWriteState`: where a workout's routes are written now. `loading`:
    /// they are private and the space check hasn't settled, so an import waits;
    /// `unavailable`: private, with nowhere to keep one, so none is saved.
    ///
    /// - Returns: nil: not a workout, routes off, or a tracker in a space.
    func routeWriteState(_ t: RepoRecord?) -> RouteWriteState? {
        switch FieldPrivacy.routeVisibility(t) {
        case nil: nil
        case .public?: .public
        case .private?: privatePartSpace != nil ? .private : partsUnreachable ? .unavailable : .loading
        }
    }

    /// The same for the store's own copy.
    func routeWriteState(uri: String) -> RouteWriteState? {
        routeWriteState(currentTracker(uri))
    }

    /// `heldEntryRkeys`: every entry's rkey, and the tracker it is logged to.
    /// Rkeys are the whole repo's, so an import under one that another tracker
    /// holds is that tracker's workout. The first holder counts, in the
    /// trackers' order.
    var heldEntryRkeys: [String: String] {
        // Read even when the map is kept: a view that asks redraws when it
        // changes.
        let held = entriesByTracker
        if let heldRkeys, heldRkeys.revision == entriesRevision { return heldRkeys.map }
        let known = trackers.map(\.uri)
        var map: [String: String] = [:]
        for uri in known + Set(held.keys).subtracting(known).sorted() {
            for row in held[uri] ?? [] where !row.rkey.isEmpty && map[row.rkey] == nil { map[row.rkey] = uri }
        }
        heldRkeys = (entriesRevision, map)
        return map
    }

    /// `importWorkouts`: rows of a workout tracker, in one write.
    ///
    /// One whose rkey isn't a TID, whose start can't be read or that has none of
    /// the tracker's columns is skipped, as is one another tracker holds. A
    /// private value with nowhere to go isn't saved, and is said once.
    ///
    /// - Parameters:
    ///   - now: the import's own time, which decides what is history: a start
    ///     more than 48 hours before it. nil: the store's clock.
    ///   - visibility: a Health copy's (C-211); nil: the tracker's.
    ///   - origin: marks what it queues as Health's (C-210).
    @discardableResult
    func importWorkouts(_ t: RepoRecord, _ workouts: [ImportWorkout], now: Date? = nil, visibility: String? = nil,
                        origin: String? = nil) -> ImportResult {
        guard !noAccount, !t.uri.isEmpty, refuseReadOnly(t) == nil else { return ImportResult(ok: false) }
        let tracker = currentTracker(t.uri) ?? t
        guard Workout.isWorkout(tracker) else { return ImportResult(ok: false) }
        let state = routeWriteState(tracker)
        if state == .loading { return ImportResult(ok: false, routes: .loading) }

        let batch = ImportBatch(tracker: tracker, space: privatePartSpace, now: now ?? clock.now(), visibility: visibility,
                                rows: entries(for: tracker.uri), parts: entryParts)
        let holders = heldEntryRkeys
        var written: [ImportedRow] = []
        var skipped: [ImportSkip] = []
        var seen: Set<String> = []
        for workout in workouts {
            guard let rkey = workout.rkey, TID.isTID(rkey) else {
                skipped.append(ImportSkip(rkey: workout.rkey, reason: .invalid))
                continue
            }
            // The same workout twice in one batch is one.
            if seen.contains(rkey) { continue }
            if let holder = holders[rkey], holder != tracker.uri {
                skipped.append(ImportSkip(rkey: rkey, reason: .elsewhere, trackerUri: holder))
            } else if let row = importedRow(workout, rkey, batch) {
                seen.insert(rkey)
                written.append(row)
            } else {
                skipped.append(ImportSkip(rkey: rkey, reason: .invalid))
            }
        }

        let given = written.count { $0.routeKept != nil }
        let routes: ImportRoutes = state == .unavailable ? .unavailable
            : state != nil && given > 0 && !written.contains { $0.routeKept == false } ? .kept : .notKept
        let lost = written.flatMap(\.lost)
        if !lost.isEmpty {
            // Where the part can be written, a value is lost only while a row's
            // part waits to be read.
            sayUnsavedPrivate(PartBackstop.unsavedPrivateWords(tracker, keys: lost,
                                                               reason: batch.space == nil ? .unavailable : .loading))
        }
        guard !written.isEmpty else { return ImportResult(ok: false, skipped: skipped, routes: routes) }
        hold(written, in: tracker.uri)
        persist()
        enqueueBatch(written.flatMap { writes(of: $0, origin: origin) })
        return ImportResult(ok: true, written: written.map(\.rkey), skipped: skipped, routes: routes)
    }
}

/// What every row of one import is read against, looked up once.
private struct ImportBatch {
    let tracker: RepoRecord
    /// Where a private part goes; nil where it can't be written.
    let space: String?
    let now: Date
    let nowMs: Double
    let visibility: String?
    /// The columns the tracker has on.
    let columns: Set<CodeUnits>
    /// The tracker's rows and their parts, by rkey.
    let rows: [String: RepoRecord]
    let parts: [String: RepoRecord]

    init(tracker: RepoRecord, space: String?, now: Date, visibility: String?, rows: [RepoRecord], parts: [RepoRecord]) {
        self.tracker = tracker
        self.space = space
        self.now = now
        nowMs = Double(JSEpoch.ms(now))
        self.visibility = visibility
        columns = Set(Workout.orderedColumns(tracker).compactMap { $0["key"]?.stringValue }.filter { !$0.isEmpty }.map(CodeUnits.init))
        self.rows = Dictionary(rows.map { ($0.rkey, $0) }) { first, _ in first }
        self.parts = Dictionary(parts.lazy.filter { $0.value["tracker"]?.stringValue == tracker.uri }
            .compactMap { part in PartBackstop.rkey(of: part).map { ($0, part) } }) { first, _ in first }
    }
}

/// One workout, as it will be written.
private struct ImportedRow {
    let rkey: String
    let record: JSONObject
    /// The row the store holds: the entry, joined with its part.
    let row: RepoRecord
    /// The part to put.
    let part: RepoRecord?
    /// The space a part it held goes from.
    let dropped: String?
    /// The part held before, which is the host's.
    let held: JSONObject?
    /// What the stored entry had, for the backstop at enqueue.
    let prior: [JSONValue]?
    let priorRoute: JSONValue?
    /// The columns whose private value isn't saved.
    let lost: [String]
    /// Whether the row holds a route; nil when the file gave none.
    let routeKept: Bool?
}

private extension TrackerStore {
    /// One workout's row, split; nil when nothing of it can be written.
    func importedRow(_ workout: ImportWorkout, _ rkey: String, _ batch: ImportBatch) -> ImportedRow? {
        let cells = Self.importCells(workout.fields, batch.columns)
        guard !cells.isEmpty, let times = WorkoutRoute.importTimes(startedAt: workout.startedAt, endedAt: workout.endedAt,
                                                                   nowMs: batch.nowMs, cal: clock.cal),
              let started = JSDate.parse(times.createdAt, cal: clock.cal) else { return nil }
        let row = batch.rows[rkey]
        let held = row.flatMap(joinedPart) ?? batch.parts[rkey]
        // A route already written stays where it is, wherever the tracker's
        // routes go now; the file's is placed only for a row with none. A row
        // whose part may be on the host unread may have one: no route is placed
        // for it, and its part is neither put nor deleted.
        let publicRoute = storedPublicRoute(row).flatMap { jsTruthy($0) ? $0 : nil }
        let partRoute = held?.value["route"].flatMap { WorkoutRoute.isRouteShape($0) ? $0 : nil }
        let partUnread = row != nil && held == nil && partsAt == nil && !partsUnreachable
        let placesRoute = publicRoute == nil && partRoute == nil && !partUnread
        let split = FieldPrivacy.splitRow(batch.tracker, cells, route: placesRoute ? workout.route.map(JSONValue.object) : nil,
                                          partWritable: batch.space != nil)

        let record = importedValue(workout, times, split.entryFields, route: publicRoute ?? split.entryRoute.map { .object($0.raw) },
                                   over: row, batch)
        var part: RepoRecord?
        if let space = batch.space, !partUnread, !split.partFields.isEmpty || split.partRoute != nil || partRoute != nil {
            // A new part is dated as its workout; one put again keeps its
            // `createdAt` and is stamped with the import's time.
            let route: PartRouteChoice = partRoute != nil ? .keepPrior : split.partRoute.map { .put(.object($0.raw)) } ?? .drop
            part = FieldPrivacy.partFor(entry: self.record(.entry, rkey, record), partFields: split.partFields, did: did,
                                        trackerURI: batch.tracker.uri, now: held == nil ? started : batch.now, prior: held?.value,
                                        route: route)
                .map { self.record(.entryPart, rkey, $0, space: space, cid: SpaceURI.sameRepo(held?.spaceURI, space) ? held?.cid : nil) }
        }
        let dropped = part == nil ? partGoing(held, holdsRoute: partRoute != nil, batch) : nil
        let kept = part == nil && dropped == nil ? held : nil
        guard !split.entryFields.isEmpty || part != nil || record["route"] != nil || kept != nil else { return nil }
        // Asked before anything changes: the batch writes only what passes.
        let prior = storedPublicFields(row), priorRoute = storedPublicRoute(row)
        if refusesPublicRow(record, prior: prior, priorRoute: priorRoute) { return nil }

        var next = FieldPrivacy.publicRow(row) ?? self.record(.entry, rkey, record)
        next.value = record
        if let joined = part ?? kept { next = FieldPrivacy.joinPart(next, joined, tracker: batch.tracker) ?? next }
        return ImportedRow(rkey: rkey, record: record, row: next, part: part, dropped: dropped, held: held?.value, prior: prior,
                           priorRoute: priorRoute, lost: part == nil ? Self.unheld(split.partFields, in: kept) : [],
                           routeKept: workout.route.map { _ in record["route"] != nil || part?.value["route"] != nil })
    }

    /// The entry's record. What was added by hand to the row it goes over
    /// stays, and never comes from the file, whose name for a workout can name
    /// a place.
    func importedValue(_ workout: ImportWorkout, _ times: ImportTimes, _ fields: [JSONValue], route: JSONValue?,
                       over row: RepoRecord?, _ batch: ImportBatch) -> JSONObject {
        let stored = FieldPrivacy.publicValue(of: row)
        var value = entryValue(batch.tracker, .dataset, date: times.date)
        value["createdAt"] = .string(times.createdAt)
        value["startedAt"] = .string(times.startedAt)
        value["endedAt"] = times.endedAt.map(JSONValue.string)
        value["fields"] = .array(fields)
        value["route"] = route
        if let visibility = batch.visibility { value["visibility"] = .string(visibility) }
        value["auto"] = true
        let isHistory = stored.map { $0["backfill"] == .bool(true) } ?? (workout.backfill == true || times.backfill)
        if isHistory { value["backfill"] = true }
        for key in ["note", "title"] where jsTruthy(stored?[key]) { value[key] = stored?[key] }
        if let images = stored?["images"]?.arrayValue, !images.isEmpty { value["images"] = .array(images) }
        return value
    }

    /// The space a part that isn't rewritten is deleted from: only one the
    /// store holds, where parts can be written, and never one holding a route.
    func partGoing(_ held: RepoRecord?, holdsRoute: Bool, _ batch: ImportBatch) -> String? {
        guard batch.space != nil, !holdsRoute, let space = held?.spaceURI,
              FieldPrivacy.isPersonalSpaceURI(space, did: did) else { return nil }
        return space
    }

    /// The import, in the state: every row in its place, and the parts put or
    /// gone.
    func hold(_ written: [ImportedRow], in trackerUri: String) {
        let rkeys = Set(written.map(\.rkey))
        entriesByTracker[trackerUri] = (entries(for: trackerUri).filter { !rkeys.contains($0.rkey) } + written.map(\.row)).inEntryOrder()
        let replaced = Dictionary(written.compactMap { row in (row.part?.spaceURI ?? row.dropped).map { (row.rkey, $0) } }) { first, _ in first }
        guard !replaced.isEmpty else { return }
        entryParts = written.reversed().compactMap(\.part) + entryParts.filter { part in
            guard let space = PartBackstop.rkey(of: part).flatMap({ replaced[$0] }) else { return true }
            return !SpaceURI.sameRepo(part.spaceURI, space)
        }
    }

    /// The entry, then its part: put, or deleted when it held one that isn't
    /// written again.
    func writes(of row: ImportedRow, origin: String?) -> [BatchItem] {
        var items = [BatchItem(type: .put, collection: TrackerCollection.entry.nsid, rkey: row.rkey, record: row.record,
                               prior: row.prior, priorRoute: row.priorRoute)]
        if let part = row.part {
            items.append(partItem(.put, of: .entryPart, row.rkey, part.value, space: part.spaceURI, held: row.held))
        } else if let space = row.dropped {
            items.append(partItem(.delete, of: .entryPart, row.rkey, nil, space: space, held: row.held))
        }
        return items.map { item in
            var item = item
            item.origin = origin
            return item
        }
    }

    /// `importCell`: the cells a workout column stores, the first of each: a
    /// whole number at its scale, and nothing else of what was given.
    static func importCells(_ fields: [JSONValue], _ columns: Set<CodeUnits>) -> [JSONValue] {
        var seen: Set<CodeUnits> = []
        return fields.compactMap { cell in
            guard let key = cell.objectValue?["key"]?.stringValue, columns.contains(CodeUnits(key)),
                  let value = cell.objectValue?["value"]?.intValue, (-TID.maxMicros ... TID.maxMicros).contains(value),
                  seen.insert(CodeUnits(key)).inserted else { return nil }
            return ["key": .string(key), "value": .int(value)]
        }
    }

    /// The keys of the private values that a part left as it is doesn't hold
    /// as read.
    static func unheld(_ fields: [JSONValue], in part: RepoRecord?) -> [String] {
        let kept = part?.value["fields"]?.arrayValue ?? []
        return fields.compactMap { field in
            guard let key = field.objectValue?["key"]?.stringValue else { return nil }
            let holds = kept.contains {
                $0.objectValue?["key"]?.stringValue.map { JSText.utf8Equal($0, key) } == true && PartBackstop.cell($0) == PartBackstop.cell(field)
            }
            return holds ? nil : key
        }
    }
}
