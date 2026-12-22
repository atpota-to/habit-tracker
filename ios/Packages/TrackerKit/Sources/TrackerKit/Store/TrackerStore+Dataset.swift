// A form's rows (docs/ios/port/02-store.md §2.12, §2.26, vectors §5.16;
// `src/state/trackerStore.js#addRow`, `#editRow`, `#editSplitRow`,
// `#deleteRow`; D-26): many a day, a workout's too, their figures in `fields`
// and never in `value`, which every sum of a tracker's values reads.
//
// A form with a private column keeps each row as two records: a public entry,
// and a part in the personal space holding the private values. The store holds
// the two joined, and splits a row again as it writes it (`FieldPrivacy`). Where
// the part can't be written, what is private stays where it was or isn't saved,
// and a toast names it: it is never put in the entry.

import Foundation

public extension TrackerStore {
    /// Logs a row. A cell with no key is left out, and a row with none left
    /// isn't logged.
    ///
    /// - Parameters:
    ///   - date: nil: today.
    ///   - images: photos already uploaded: the first four are kept.
    /// - Returns: ok when the row was saved, though a private value in it was
    ///   not and a toast says so (C-121).
    @discardableResult
    func addRow(_ tracker: RepoRecord, fields: [FieldValue], date: String? = nil, note: String? = nil,
                images: [EntryImage]? = nil) -> OkResult {
        guard let did else { return OkResult(ok: false) }
        if refuseArchived(tracker) { return OkResult(ok: false, refusal: .archived) }
        let cells = Self.cells(fields)
        guard !cells.isEmpty else { return OkResult(ok: false) }
        let current = currentTracker(tracker.uri) ?? tracker
        let split = FieldPrivacy.splitRow(current, cells)
        let rkey = ids.tid(), now = clock.now()
        var value = entryValue(tracker, .dataset, date: entryDay(date, at: now), at: now)
        value["fields"] = .array(split.entryFields)
        value["note"] = JSONValue.trimmed(note)
        value["images"] = Self.keptImages(images)
        var row = record(.entry, rkey, value, space: tracker.spaceURI)
        var part: RepoRecord?
        if !split.partFields.isEmpty {
            if let space = privatePartSpace,
               let kept = FieldPrivacy.partFor(entry: row, partFields: split.partFields, did: did,
                                               trackerURI: tracker.uri, now: now) {
                part = record(.entryPart, rkey, kept, space: space)
            } else {
                let words = PartBackstop.unsavedPrivateWords(current, keys: split.partFields.compactMap(Self.key))
                sayUnsavedPrivate(words)
                if split.entryFields.isEmpty { return OkResult(ok: false, refusal: .unsavedPrivate(words)) }
            }
        }
        if refusesPublicRow(value, prior: nil) { return OkResult(ok: false, refusal: .privateLeak) }
        var items = [BatchItem(type: .put, collection: TrackerCollection.entry.nsid, rkey: rkey, record: value)]
        if let part {
            row = FieldPrivacy.joinPart(row, part, tracker: current) ?? row
            entryParts = entryParts.with(part)
            items.append(partItem(.put, rkey, part.value, space: part.space, held: nil))
        }
        entriesByTracker[tracker.uri] = (entries(for: tracker.uri) + [row]).inEntryOrder()
        persist()
        enqueueBatch(items)
        maybeAutoShare(tracker, note: value["note"]?.stringValue)
        return OkResult(ok: true, rkey: rkey)
    }

    /// Edits a row in place. What isn't given stays, and so do its photos, its
    /// times and a workout's route; a note given blank, or as `nil`, is taken
    /// out.
    @discardableResult
    func editRow(_ tracker: RepoRecord, entry: RepoRecord, fields: [FieldValue]? = nil,
                 note: String?? = .none) -> OkResult {
        guard did != nil, !entry.rkey.isEmpty else { return OkResult(ok: false) }
        let current = currentTracker(tracker.uri) ?? tracker
        let stored = self.entry(entry.rkey, of: tracker.uri)
        let row = splitBaseRow(stored, entry)
        if row.part != nil || FieldPrivacy.hasPrivateColumns(current) {
            return editSplitRow(tracker, current, stored: stored, row: row, rkey: entry.rkey, edited: fields.map(Self.cells),
                                note: note)
        }
        var value = entry.value
        if let fields { value["fields"] = .array(Self.cells(fields)) }
        if let note { value["note"] = JSONValue.trimmed(note) }
        // An old public route may stay where it is after routes went private
        // or off. Asked before anything changes.
        let priorRoute = storedPublicRoute(stored, row: row)
        if value["route"] != nil, refusesPublicRow(value, prior: nil, priorRoute: priorRoute) {
            return OkResult(ok: false, refusal: .privateLeak)
        }
        changeEntry(entry.rkey, of: tracker.uri) { $0.value = value }
        persist()
        enqueuePut(.entry, entry.rkey, value, priorRoute: priorRoute)
        return OkResult(ok: true)
    }

    /// Deletes a row, and its private part when the store holds it. A part this
    /// device hasn't seen is never deleted blind, as an Undo couldn't put it
    /// back: it stays, private and read by nothing, until its tracker goes.
    func deleteRow(_ tracker: RepoRecord, entry: RepoRecord) {
        guard let did, !entry.rkey.isEmpty else { return }
        let current = currentTracker(tracker.uri) ?? tracker
        let stored = self.entry(entry.rkey, of: tracker.uri)
        let part = knownPart(tracker.uri, row: stored?.part != nil ? stored : entry)
        // Only a row the store held, or one carrying its part, says what was
        // stored. One with a public route is remembered too, for its Undo after
        // routes went private or off.
        if let held = stored ?? (entry.part != nil ? entry : nil),
           part != nil || FieldPrivacy.hasPrivateColumns(current) || FieldPrivacy.routeVisibility(current) == .private
            || held.value["route"] != nil {
            let whole = held.part == nil ? part.flatMap { FieldPrivacy.joinPart(held, $0, tracker: current) } : nil
            rememberDeletedRow(tracker.uri, row: whole ?? held)
        }
        dropEntries(of: tracker.uri) { $0.rkey == entry.rkey }
        if let part { entryParts = entryParts.without(entry.rkey, in: part.spaceURI) }
        persist()
        var items = [BatchItem(type: .delete, collection: TrackerCollection.entry.nsid, rkey: entry.rkey,
                               space: tracker.spaceURI)]
        if let part, FieldPrivacy.isPersonalSpaceURI(part.spaceURI, did: did) {
            items.append(partItem(.delete, entry.rkey, nil, space: part.spaceURI, held: part.value))
        }
        enqueueBatch(items)
    }
}

private extension TrackerStore {
    /// An edit of a row with a part, or of a form with a private column. It
    /// starts from the stored public record, never the joined row, and is split
    /// by the columns as they are now: the part is put only when its values
    /// changed, and deleted when the edit leaves none. Where it can't be written
    /// every private value stays exactly where it was.
    func editSplitRow(_ tracker: RepoRecord, _ current: RepoRecord, stored: RepoRecord?, row: RepoRecord, rkey: String,
                      edited: [JSONValue]?, note: String??) -> OkResult {
        let space = privatePartSpace
        let held = joinedPart(row)
        let publicRecord = FieldPrivacy.publicValue(of: row) ?? [:]
        var split = FieldPrivacy.resplitRow(current, edited, row: row,
                                            writable: space != nil && (held != nil || partsAt != nil))
        var part = split.part == .delete || split.part == .noPart ? nil : held
        var put: RepoRecord?
        // A refusal let go of the part the host may have, so this edit says it
        // again whether or not it changed.
        let decidedAway = partsDecidedAway.remove("\(TrackerCollection.entryPart.nsid)::\(rkey)") != nil
        if split.part == .put, let space, decidedAway || held?.value["fields"] != .array(split.partFields) {
            var publicRow = row
            publicRow.part = nil
            publicRow.value = publicRecord
            if let next = FieldPrivacy.partFor(entry: publicRow, partFields: split.partFields, did: did,
                                               trackerURI: tracker.uri, now: clock.now(), prior: held?.value) {
                put = record(.entryPart, rkey, next, space: space, cid: held?.cid)
                part = put
            } else {
                // It can't name its public entry, so nothing private moves.
                split = FieldPrivacy.resplitRow(current, edited, row: row, writable: false)
                part = held
            }
        }
        var value = publicRecord
        if edited != nil { value["fields"] = split.entryFields.map(JSONValue.array) }
        if let note { value["note"] = JSONValue.trimmed(note) }
        // Asked before anything changes: a refused edit leaves the row as it was.
        let prior = storedPublicFields(stored, row: row), priorRoute = storedPublicRoute(stored, row: row)
        if refusesPublicRow(value, prior: prior, priorRoute: priorRoute) {
            return OkResult(ok: false, refusal: .privateLeak)
        }
        let lost = PartBackstop.unsavedPrivateKeys(current, edited: edited, record: value, part: part?.value, row: row)
        if !lost.isEmpty {
            sayUnsavedPrivate(PartBackstop.unsavedPrivateWords(current, keys: lost, reason: space == nil ? .unavailable : .loading))
        }
        let dropped = split.part == .delete ? held?.spaceURI : nil
        changeEntry(rkey, of: tracker.uri) {
            $0.part = nil
            $0.value = value
            if let part, let whole = FieldPrivacy.joinPart($0, part, tracker: current) { $0 = whole }
        }
        if let put {
            entryParts = entryParts.with(put)
        } else if let dropped {
            entryParts = entryParts.without(rkey, in: dropped)
        }
        persist()
        // A part put still queued, when this edit leaves the part as it was,
        // stays queued: it goes after this entry however old it is.
        var items = [BatchItem(type: .put, collection: TrackerCollection.entry.nsid, rkey: rkey, record: value,
                               prior: prior, priorRoute: priorRoute)]
        if let put {
            items.append(partItem(.put, rkey, put.value, space: space, held: held?.value))
        } else if let dropped, FieldPrivacy.isPersonalSpaceURI(dropped, did: did) {
            items.append(partItem(.delete, rkey, nil, space: dropped, held: held?.value))
        }
        enqueueBatch(items)
        return OkResult(ok: true)
    }

    /// A row's part, queued with its entry and sent after it.
    ///
    /// - Parameter held: the part as the store held it before, which is the
    ///   host's; nil: the host has none.
    func partItem(_ type: OutboxOp.Kind, _ rkey: String, _ value: JSONObject?, space: String?, held: JSONObject?) -> BatchItem {
        BatchItem(type: type, collection: TrackerCollection.entryPart.nsid, rkey: rkey, record: value, space: space,
                  after: true, start: held.map(PartStart.hostHas) ?? .hostHasNone)
    }

    /// The cells that name their column.
    static func cells(_ fields: [FieldValue]) -> [JSONValue] {
        fields.map { .object($0.raw) }.filter { !Units.isNullish($0.objectValue?["key"]) }
    }

    static func key(_ cell: JSONValue) -> String? {
        cell.objectValue?["key"]?.stringValue
    }
}
