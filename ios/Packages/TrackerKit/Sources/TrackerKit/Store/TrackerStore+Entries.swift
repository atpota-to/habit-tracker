import Foundation

// trackerStore.js's entry actions that work on any substrate (02 §1.8's
// `restoreEntry` and `setEntryVisibility` rows, §2.9), and what every entry
// writer shares: the archived refusal, the day an entry is for, its
// visibility, and the three ways an entry list changes (a row appended, a
// row replaced by its key, a row dropped).
//
// An entry is one record of `to.atpota.tracker.entry` whatever its tracker:
// a number tracker's at its day's own key, the others' at a TID each. Every
// put names its tracker, so `enqueuePut` sends it where the tracker lives
// (`LeakRule.inferSpace`); a delete names no tracker, so it is sent to the
// tracker's space by hand (`LeakRule.spaceOf`).
//
// The actions here, like every entry action, are synchronous: the JS awaits
// only its outbox write, which the Swift outbox makes before it returns
// (02 §3.4).

// MARK: - Restore and visibility

public extension TrackerStore {
    /// `restoreEntry(tracker, entry)`: an entry just deleted put back as it
    /// was (Undo): the same key, the same record, queued as a put again. A
    /// restore made before the delete was flushed takes the delete's place
    /// in the outbox (one key), so the record is never deleted at all.
    ///
    /// Nothing with no account, for an entry with no key, or when the key
    /// is already in the list. The list is then sorted by `createdAt` (the
    /// record key for an entry with none), not as a load sorts it (02 §2.25
    /// #2). Restoring a time session works the double stops out again: it
    /// may bring one back.
    func restoreEntry(_ tracker: TrackerRef, entry: EntryRef) {
        guard !noAccount, !entry.rkey.isEmpty else { return }
        let list = entriesByTracker[tracker.uri] ?? []
        if list.contains(where: { JSText.utf8Equal($0.rkey, entry.rkey) }) { return }
        // String(a.value?.createdAt || a.rkey).localeCompare(...)
        let restored = (list + [entry]).stableSorted { a, b in
            jsLocaleCompare(jsTruthyText(a.value["createdAt"]) ?? a.rkey, jsTruthyText(b.value["createdAt"]) ?? b.rkey) < 0
        }
        var all = entriesByTracker
        all[tracker.uri] = restored
        entriesByTracker = all
        if jsStrictEquals(entry.value["trackerKind"], .string(Substrate.time.rawValue)) {
            timerConflicts = Analytics.findSessionConflicts(all)
        }
        persist()
        enqueuePut(TrackerCollection.entry.nsid, rkey: entry.rkey, record: entry.value)
    }

    /// `setEntryVisibility(tracker, entry, visibility)`: one entry kept off
    /// the broadcast surfaces (`unlisted`), or put back on them (`public`),
    /// without touching the tracker's other entries. The lexicon's enum
    /// (00 C-7): the JS reads any word but `public` as `unlisted`, and a
    /// caller holding a word maps it the same way.
    ///
    /// `ok: false` with no account or for an entry with no key; `ok: true`
    /// and no write when the entry already has that visibility (none reads
    /// as `unlisted`). The record is the one `entry` holds with only its
    /// visibility changed (no `updatedAt`, 01 correction 10).
    @discardableResult
    func setEntryVisibility(_ tracker: TrackerRef, entry: EntryRef, visibility next: TrackerVisibility) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        guard !entry.rkey.isEmpty else { return OkResult(ok: false) }
        // (entry.value.visibility || 'unlisted') === vis
        let held = entry.value["visibility"]
        if jsStrictEquals(jsTruthy(held) ? held : .string(TrackerVisibility.unlisted.rawValue), .string(next.rawValue)) {
            return OkResult(ok: true)
        }
        var record = entry.value
        record["visibility"] = .string(next.rawValue)
        replaceEntry(tracker, rkey: entry.rkey, record: record)
        return OkResult(ok: true)
    }
}

// MARK: - What the entry writers share

extension TrackerStore {
    /// `images.slice(0, 4)`: the photos a list or dataset entry keeps, the
    /// entry lexicon's `images` `maxLength`.
    static let maxEntryImages = 4

    /// `images.slice(0, 4)` as the record holds them: each photo's object as
    /// it came (the server's blob ref and the alt text).
    static func firstImages(_ images: [EntryImage]) -> JSONValue {
        .array(images.prefix(maxEntryImages).map(\.json))
    }

    /// `refuseArchived(tracker)`: true, with the toast, when the tracker (as
    /// the store holds it now, else as passed) is archived: no new
    /// datapoint for a retired tracker. Only the actions that add one ask
    /// (02 §2.25 #4).
    func refuseArchived(_ tracker: TrackerRef) -> Bool {
        guard jsTruthy((currentTracker(tracker.uri) ?? tracker).value["archivedAt"]) else { return false }
        toasts.push(StoreRefusal.archived.message)
        return true
    }

    /// The day an entry is for: `date` when it is given and not empty (JS
    /// `date || todayLocalDate()`), else the local day of `at`, or of now.
    func entryDay(_ date: String?, at: Date? = nil) -> String {
        if let date, !date.isEmpty { return date }
        return LocalDay.string(from: at ?? clock.now(), cal: clock.cal)
    }

    /// `tracker.value?.visibility || 'unlisted'`: what a new entry's
    /// `visibility` is, the tracker's own value as it is held when it is
    /// truthy.
    static func entryVisibility(_ value: JSONObject) -> JSONValue {
        let held = value["visibility"]
        if let held, jsTruthy(held) { return held }
        return .string(TrackerVisibility.unlisted.rawValue)
    }

    /// The tracker's list with a new entry at `rkey` appended and the list
    /// sorted `byEntryTime`, then the snapshot and the put: what
    /// `addListEntry` and `addRow` do.
    func appendEntry(_ tracker: TrackerRef, rkey: String, record: JSONObject) {
        let list = (entriesByTracker[tracker.uri] ?? []) + [entryRow(rkey: rkey, record: record)]
        entriesByTracker[tracker.uri] = list.stableSorted(by: byEntryTime)
        persist()
        enqueuePut(TrackerCollection.entry.nsid, rkey: rkey, record: record)
    }

    /// The row at `rkey` given `record` as its value (keeping its URI and
    /// CID), the list's order kept, then the snapshot and the put: an edit
    /// in place (`{ ...e, value: record }`). A key that is not in the list
    /// changes no row and is still put.
    func replaceEntry(_ tracker: TrackerRef, rkey: String, record: JSONObject) {
        entriesByTracker[tracker.uri] = (entriesByTracker[tracker.uri] ?? []).map { row in
            guard JSText.utf8Equal(row.rkey, rkey) else { return row }
            var edited = row
            edited.value = record
            return edited
        }
        persist()
        enqueuePut(TrackerCollection.entry.nsid, rkey: rkey, record: record)
    }

    /// The row at `rkey` taken out, then the snapshot and the delete, in the
    /// tracker's space when it has one. The list is left (empty) under the
    /// tracker's key, as the JS leaves it (02 §2.25 #17).
    func dropEntry(_ tracker: TrackerRef, rkey: String) {
        entriesByTracker[tracker.uri] = (entriesByTracker[tracker.uri] ?? []).filter { !JSText.utf8Equal($0.rkey, rkey) }
        persist()
        enqueueDelete(TrackerCollection.entry.nsid, rkey: rkey, space: LeakRule.spaceOf(tracker))
    }
}
