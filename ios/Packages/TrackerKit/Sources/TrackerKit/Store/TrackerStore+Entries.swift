// What every entry's writers share, an Undo and one entry's visibility
// (docs/ios/port/02-store.md §2.12, §2.13, §2.26; `src/state/trackerStore.js
// #restoreEntry`, `#restoreSplitRow`, `#setEntryVisibility`, `#upsertEntryByDate`,
// `#currentSession`).
//
// An entry is one collection whatever it logs: its tracker's rows are kept in
// entry-time order, a write changes them, saves and queues, and it follows its
// tracker into the repo that tracker is kept in. A joined form row is never
// written as it is held: its public record and its private part are two writes.

import Foundation

public extension TrackerStore {
    /// Undoes a delete: the same entry under the same rkey, as it was stored.
    /// A delete still queued becomes the put, so the entry never leaves the
    /// host. Nothing when it is there already.
    func restoreEntry(_ tracker: RepoRecord, entry: RepoRecord) {
        guard did != nil, !entry.rkey.isEmpty, !entry.value.isEmpty, self.entry(entry.rkey, of: tracker.uri) == nil
        else { return }
        let remembered = rememberedRow(tracker.uri, rkey: entry.rkey)
        let kind = entry.value["trackerKind"]?.stringValue
        if entry.part != nil || remembered?.part != nil
            || kind == Substrate.dataset.rawValue && FieldPrivacy.hasPrivateColumns(currentTracker(tracker.uri) ?? tracker) {
            return restoreSplitRow(tracker, entry, remembered: remembered)
        }
        // A public route comes back as it was stored, after routes went
        // private or off too.
        let priorRoute = storedPublicRoute(remembered, row: entry)
        if entry.value["route"] != nil, refusesPublicRow(entry.value, prior: nil, priorRoute: priorRoute) { return }
        putBack(entry, in: tracker.uri)
        // A session may bring a double stop back.
        if kind == Substrate.time.rawValue { findTimerConflicts() }
        persist()
        enqueuePut(.entry, entry.rkey, entry.value, priorRoute: priorRoute)
    }

    /// Takes one entry off the feeds and public profiles, or puts it back. The
    /// tracker's other entries stay as they are, and so does a form row's
    /// private part.
    @discardableResult
    func setEntryVisibility(_ tracker: RepoRecord, entry: RepoRecord, visibility: TrackerVisibility) -> OkResult {
        guard did != nil, !entry.rkey.isEmpty, !entry.value.isEmpty else { return OkResult(ok: false) }
        let stored = self.entry(entry.rkey, of: tracker.uri)
        let row = splitBaseRow(stored, entry)
        let split = row.part != nil || FieldPrivacy.hasPrivateColumns(currentTracker(tracker.uri) ?? tracker)
        var value = split ? FieldPrivacy.publicValue(of: row) ?? [:] : entry.value
        let held = value["visibility"]
        if (jsTruthy(held) ? held : .string(TrackerVisibility.unlisted.rawValue)) == .string(visibility.rawValue) {
            return OkResult(ok: true)
        }
        value["visibility"] = .string(visibility.rawValue)
        let prior = split ? storedPublicFields(stored, row: row) : nil
        let priorRoute = storedPublicRoute(stored, row: row)
        if split || value["route"] != nil, refusesPublicRow(value, prior: prior, priorRoute: priorRoute) {
            return OkResult(ok: false, refusal: .privateLeak)
        }
        changeEntry(entry.rkey, of: tracker.uri) {
            if split { $0.value["visibility"] = value["visibility"] } else { $0.value = value }
        }
        persist()
        enqueuePut(.entry, entry.rkey, value, prior: prior, priorRoute: priorRoute)
        return OkResult(ok: true)
    }
}

// MARK: - What the writers share

extension TrackerStore {
    /// An entry as the store holds it.
    func entry(_ rkey: String, of trackerUri: String) -> RepoRecord? {
        entriesByTracker[trackerUri]?.first { $0.rkey == rkey }
    }

    /// `opts.date || todayLocalDate()`.
    ///
    /// - Parameter at: when it happened, for one logged while the app was
    ///   closed; nil: now.
    func entryDay(_ date: String?, at: Date? = nil) -> String {
        if let date, !date.isEmpty { return date }
        return clock.cal.dayKey(at ?? clock.now())
    }

    /// The members every entry's record has. A new one is as visible as its
    /// tracker, off your profile when that doesn't say.
    func entryValue(_ tracker: RepoRecord, _ kind: Substrate, date: String, at: Date? = nil) -> JSONObject {
        let visibility = tracker.value["visibility"]
        return ["$type": .string(TrackerCollection.entry.nsid),
                "tracker": .string(tracker.uri),
                "trackerKind": .string(kind.rawValue),
                "date": .string(date),
                "visibility": jsTruthy(visibility) ? visibility ?? .null : .string(TrackerVisibility.unlisted.rawValue),
                "createdAt": .string(ISOTime.string(at ?? clock.now()))]
    }

    /// A new entry of a tracker, or its row of that rkey written over: in time
    /// order, saved and queued.
    func putEntry(_ tracker: RepoRecord, _ rkey: String, _ value: JSONObject) {
        var rows = entries(for: tracker.uri)
        let row = record(.entry, rkey, value, space: tracker.spaceURI)
        if let i = rows.firstIndex(where: { $0.rkey == rkey }) { rows[i] = row } else { rows.append(row) }
        entriesByTracker[tracker.uri] = rows.inEntryOrder()
        persist()
        enqueuePut(.entry, rkey, value)
    }

    /// Changes a row where it stands: an edit never moves it.
    func changeEntry(_ rkey: String, of trackerUri: String, _ change: (inout RepoRecord) -> Void) {
        guard let i = entriesByTracker[trackerUri]?.firstIndex(where: { $0.rkey == rkey }) else { return }
        change(&entriesByTracker[trackerUri]![i])
    }

    /// Takes a tracker's rows out of the state.
    func dropEntries(of trackerUri: String, where gone: (RepoRecord) -> Bool) {
        entriesByTracker[trackerUri] = entries(for: trackerUri).filter { !gone($0) }
    }

    /// Deletes one entry by its rkey: `deleteListEntry`, `deleteGameSession`
    /// and the rest, where the entry is all there is to it.
    func deleteEntry(_ tracker: RepoRecord, _ rkey: String) {
        dropEntries(of: tracker.uri) { $0.rkey == rkey }
        persist()
        enqueueDelete(.entry, rkey, space: tracker.spaceURI)
    }

    /// The double stops, from the sessions as they stand now.
    func findTimerConflicts() {
        timerConflicts = Analytics.findSessionConflicts(entriesByTracker)
    }

    /// The order an Undo leaves a tracker's rows in: by when each was made.
    private func putBack(_ row: RepoRecord, in trackerUri: String) {
        let keyed = (entries(for: trackerUri) + [row]).map { held in
            let made = held.value["createdAt"]
            return (key: jsTruthy(made) ? jsString(made) : held.rkey, row: held)
        }
        entriesByTracker[trackerUri] = keyed.stableSorted { jsLocaleCompare($0.key, $1.key) < 0 }.map(\.row)
    }
}

// MARK: - A form row's two records

private extension TrackerStore {
    /// `restoreSplitRow`: a row with a private part comes back as the two
    /// records it was stored as, never split again.
    func restoreSplitRow(_ tracker: RepoRecord, _ entry: RepoRecord, remembered: RepoRecord?) {
        // The row as it was held when it was deleted, only when that is the
        // version put back. A check-in's revert of an edit deletes the edited
        // row and restores the one before it, which is `entry`.
        var row = entry
        if entry.part == nil, let remembered, isVersion(entry, of: remembered) { row = remembered }
        // What was stored is what comes back: its own public fields when it
        // carries its part, else those of the row the store last held.
        var from = row.part != nil ? row : remembered
        if refusesPublicRow(FieldPrivacy.publicValue(of: row) ?? [:], prior: storedPublicFields(from, row: row),
                            priorRoute: storedPublicRoute(from, row: row)) {
            // That version would publish a private value, so the row the store
            // last held comes back instead: a refused Undo never loses it.
            guard let remembered, row != remembered else { return }
            row = remembered
            from = remembered
        }
        let part = joinedPart(row)
        putBack(row, in: tracker.uri)
        if let part, let space = part.spaceURI, FieldPrivacy.isPersonalSpaceURI(space, did: did) {
            entryParts = entryParts.with(record(.entryPart, entry.rkey, part.value, space: space, cid: part.cid))
        }
        persist()
        var items = [BatchItem(type: .put, collection: TrackerCollection.entry.nsid, rkey: entry.rkey,
                               record: FieldPrivacy.publicValue(of: row), prior: storedPublicFields(from, row: row),
                               priorRoute: storedPublicRoute(from, row: row))]
        if let part {
            // With its delete still queued the part's versions go on from that
            // op; else the host has none.
            items.append(BatchItem(type: .put, collection: TrackerCollection.entryPart.nsid, rkey: entry.rkey,
                                   record: part.value, space: part.spaceURI, after: true, start: .hostHasNone))
        }
        enqueueBatch(items)
    }

    /// `isRememberedVersion`: is `entry` the row as it was held, joined or as
    /// its public record alone?
    func isVersion(_ entry: RepoRecord, of remembered: RepoRecord) -> Bool {
        remembered.value == entry.value || FieldPrivacy.publicValue(of: remembered) == entry.value
    }
}

extension JSONValue {
    /// `String(text || '').trim()`: nil when nothing is left, which leaves the
    /// member out of a record, or takes it out.
    static func trimmed(_ text: String?) -> JSONValue? {
        let words = JSText.trim(text ?? "")
        return words.isEmpty ? nil : .string(words)
    }
}

/// `EntryActions.deleteEntry`'s calls (05 §2.19).
extension TrackerStore: EntryDeleteActions {
    public func deleteTimeEntry(_ t: TrackerRef, _ e: EntryRef) { deleteTimeEntry(t, entry: e) }
    public func deleteListEntry(_ t: TrackerRef, _ e: EntryRef) { deleteListEntry(t, entry: e) }
    public func deleteRow(_ t: TrackerRef, _ e: EntryRef) { deleteRow(t, entry: e) }
    public func deleteGameSession(_ t: TrackerRef, _ e: EntryRef) { deleteGameSession(t, session: e) }
    public func restoreEntry(_ t: TrackerRef, _ e: EntryRef) { restoreEntry(t, entry: e) }
    public func toggleMilestone(_ t: TrackerRef, _ id: String) { toggleMilestone(t, id: id) }
}
