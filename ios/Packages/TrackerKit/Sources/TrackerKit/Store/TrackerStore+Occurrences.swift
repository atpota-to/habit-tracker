// One sitting of a check-in (docs/ios/port/02-store.md §1.15, §2.19, §3.4,
// vectors §5.9, §5.10; `src/state/trackerStore.js` "check-in occurrences"):
// which trackers were answered, which got a real no, the entries the answers
// wrote, and when it began and ended.
//
// The record is public, at `<check-in>-<day>-<n>`, and every change of it is
// written whole, so a run through a check-in is one write in the queue. The
// answers are ordinary entries, logged first; a no is never one (D-2).
//
// Two devices may answer one check-in, so an occurrence is merged with the
// host's copy as it is written, never put over it.

import Foundation

// MARK: - Answering

public extension TrackerStore {
    /// Begins a sitting, or goes on with it: one already begun comes back as it
    /// is, with its answers and when it began.
    ///
    /// Only the day's shape is looked at, so `2026-02-30` is taken here and not
    /// by `occurrenceRkey(checkinId:date:n:)`.
    ///
    /// - Parameters:
    ///   - date: the local day; today when nil.
    ///   - n: 1 for a check-in asked once a day, its slot or draw for one asked
    ///     at times, and one more than the day's others for the rest; 1 to 99.
    /// - Returns: nil when the record's key can't be made of these.
    @discardableResult
    func startOccurrence(_ checkinId: String, date: String? = nil, n: Int = 1) -> RepoRecord? {
        let date = date ?? clock.cal.dayKey(clock.now())
        guard !noAccount, isValidCheckinId(checkinId), LocalDay.isValid(date), (1 ... 99).contains(n) else { return nil }
        let rkey = "\(checkinId)-\(date)-\(n)", now = JSONValue.string(nowIso)
        return occurrence(byRkey: rkey) ?? putOccurrence(rkey, [
            "checkin": .string(checkinId), "date": .string(date), "n": .int(n), "answered": [], "skipped": [],
            "startedAt": now, "createdAt": now,
        ])
    }

    /// `trackerUri` was answered: call it once the answer is logged. An answer
    /// takes back a no, and Later.
    ///
    /// - Parameters:
    ///   - entryRkey: the entry a time, list, form or game answer wrote (or
    ///     `entryUri`, its whole URI), so the summary can change exactly that
    ///     one (D-19). A number's is found by its day.
    @discardableResult
    func answerOccurrence(_ rkey: String, trackerUri: String, entryRkey: String? = nil, entryUri: String? = nil) -> OkResult {
        guard let held = occurrence(byRkey: rkey), !trackerUri.isEmpty, SpaceURI.spaceOf(trackerUri) == nil else {
            return OkResult(ok: false)
        }
        var value = held.value
        value["answered"] = .array(Self.adding(trackerUri, to: value["answered"]))
        value["skipped"] = .array(Self.taking(trackerUri, from: value["skipped"]))
        var entries = value["entries"]?.arrayValue ?? []
        if let entry = self.entryUri(rkey: entryRkey, uri: entryUri), SpaceURI.spaceOf(entry) == nil,
           tracker(byUri: trackerUri)?.substrate?.usesTidRkey ?? true, !entries.contains(.string(entry)),
           entries.count < StoreLimits.occurrenceEntries {
            entries.append(.string(entry))
        }
        value["entries"] = entries.isEmpty ? nil : .array(entries)
        putOccurrence(rkey, value)
        noLongerLater(trackerUri, value)
        return OkResult(ok: true)
    }

    /// A real no ("No run today"): nothing is logged. A no takes back an
    /// answer, whose entries leave the occurrence; the entry itself is the
    /// caller's to delete, before or after.
    @discardableResult
    func skipOccurrence(_ rkey: String, trackerUri: String, entryRkey: String? = nil, entryUri: String? = nil) -> OkResult {
        guard let held = occurrence(byRkey: rkey), !trackerUri.isEmpty, SpaceURI.spaceOf(trackerUri) == nil else {
            return OkResult(ok: false)
        }
        var value = held.value
        value["skipped"] = .array(Self.adding(trackerUri, to: value["skipped"]))
        value["answered"] = .array(Self.taking(trackerUri, from: value["answered"]))
        value["entries"] = entries(value["entries"], without: trackerUri, and: self.entryUri(rkey: entryRkey, uri: entryUri))
        putOccurrence(rkey, value)
        noLongerLater(trackerUri, value)
        return OkResult(ok: true)
    }

    /// Undo: `trackerUri` is unasked again, and its entries leave the
    /// occurrence.
    ///
    /// - Parameter reopen: the undo came after the last card, so the check-in
    ///   isn't finished any more.
    @discardableResult
    func unanswerOccurrence(_ rkey: String, trackerUri: String, entryRkey: String? = nil, entryUri: String? = nil,
                            reopen: Bool = false) -> OkResult {
        guard let held = occurrence(byRkey: rkey), !trackerUri.isEmpty else { return OkResult(ok: false) }
        var value = held.value
        value["answered"] = .array(Self.taking(trackerUri, from: value["answered"]))
        value["skipped"] = .array(Self.taking(trackerUri, from: value["skipped"]))
        value["entries"] = entries(value["entries"], without: trackerUri, and: self.entryUri(rkey: entryRkey, uri: entryUri))
        if reopen { value["finishedAt"] = nil }
        putOccurrence(rkey, value)
        return OkResult(ok: true)
    }

    /// The last card was answered or skipped. One already finished keeps when
    /// it first was: an answer changed from the summary isn't another check-in.
    @discardableResult
    func finishOccurrence(_ rkey: String) -> OkResult {
        guard let held = occurrence(byRkey: rkey) else { return OkResult(ok: false) }
        if jsTruthy(held.value["finishedAt"]) { return OkResult(ok: true) }
        var value = held.value
        value["finishedAt"] = .string(nowIso)
        putOccurrence(rkey, value)
        return OkResult(ok: true)
    }
}

extension TrackerStore {
    /// Every occurrence write: in its place in the state, saved and queued.
    @discardableResult
    private func putOccurrence(_ rkey: String, _ changed: JSONObject) -> RepoRecord {
        let collection = TrackerCollection.checkin
        var value = changed
        value["$type"] = .string(collection.nsid)
        value["updatedAt"] = .string(nowIso)
        let at = checkinRecords.firstIndex { $0.rkey == rkey }
        let row = record(collection, rkey, value, cid: at.flatMap { checkinRecords[$0].cid })
        if let at {
            checkinRecords[at] = row
        } else {
            checkinRecords = (checkinRecords + [row]).inOccurrenceOrder()
        }
        persist()
        enqueueOccurrence(rkey, value)
        return row
    }

    private static func adding(_ uri: String, to list: JSONValue?) -> [JSONValue] {
        let list = list?.arrayValue ?? []
        return list.contains(.string(uri)) ? list : list + [.string(uri)]
    }

    private static func taking(_ uri: String, from list: JSONValue?) -> [JSONValue] {
        (list?.arrayValue ?? []).filter { $0 != .string(uri) }
    }

    private func entryUri(rkey: String?, uri: String?) -> String? {
        if let uri, !uri.isEmpty { return uri }
        guard let did, let rkey, !rkey.isEmpty else { return nil }
        return buildAtUri(did: did, collection: TrackerCollection.entry.nsid, rkey: rkey)
    }

    /// An occurrence's entries less `trackerUri`'s own and `named`; nil for
    /// none. `named` may be deleted already, so it can't be looked up.
    private func entries(_ listed: JSONValue?, without trackerUri: String, and named: String?) -> JSONValue? {
        let listed = listed?.arrayValue ?? []
        guard let did, !listed.isEmpty else { return nil }
        // The occurrence lists a few; the tracker may hold years of them.
        let rkeys = Set(listed.compactMap { SpaceURI.rkeyOf($0.stringValue) })
        var gone: Set<JSONValue> = named.map { [.string($0)] } ?? []
        for entry in entries(for: trackerUri) where rkeys.contains(entry.rkey) {
            gone.insert(.string(entry.uri))
            gone.insert(.string(buildAtUri(did: did, collection: TrackerCollection.entry.nsid, rkey: entry.rkey)))
        }
        let kept = listed.filter { !gone.contains($0) }
        return kept.isEmpty ? nil : .array(kept)
    }

    /// Answered or not, it isn't waiting on this device any more.
    private func noLongerLater(_ trackerUri: String, _ occurrence: JSONObject) {
        device.setLater(occurrence["checkin"]?.stringValue ?? "", date: occurrence["date"]?.stringValue ?? "",
                        trackerUri: trackerUri, on: false)
    }
}

// MARK: - On its way to the host

extension TrackerStore {
    /// Queues an occurrence with `base`, the host's copy this device built it
    /// from, so a drain after a restart can still merge.
    func enqueueOccurrence(_ rkey: String, _ record: JSONObject) {
        guard let did else { return }
        let collection = TrackerCollection.checkin.nsid
        let key = OutboxOp.key(did: did, collection: collection, rkey: rkey)
        let base = occurrencesSeen[rkey] ?? journal.op(forKey: key)?.base ?? outbox.op(forKey: key)?.base
        enqueue([OutboxOp(id: ids.opId(), did: did, type: .put, collection: collection, rkey: rkey, record: record,
                          ts: nowMs, base: base)])
    }

    /// What a load saw on the host, for every occurrence with nothing local
    /// still to lay over it.
    func noteOccurrencesSeen(_ records: [RepoRecord], local: LocalWrites) {
        guard let did else { return }
        func isPending(_ rkey: String) -> Bool {
            local[OutboxOp.key(did: did, collection: TrackerCollection.checkin.nsid, rkey: rkey)] != nil
        }
        var seen: Set<String> = []
        for record in records where !record.rkey.isEmpty {
            seen.insert(record.rkey)
            if !isPending(record.rkey) { occurrencesSeen[record.rkey] = record.value }
        }
        occurrencesSeen = occurrencesSeen.filter { seen.contains($0.key) || isPending($0.key) }
    }

    /// The snapshot's occurrences are what an earlier launch last saw, but for
    /// one with a write of its own still queued. An edit made before this one
    /// has read the host builds on them: taken for this device's own answers,
    /// they would undo what another device changed since.
    func noteOccurrencesHeld() {
        guard let did else { return }
        for record in checkinRecords where !record.rkey.isEmpty {
            let key = OutboxOp.key(did: did, collection: TrackerCollection.checkin.nsid, rkey: record.rkey)
            if outbox.op(forKey: key) == nil { occurrencesSeen[record.rkey] = record.value }
        }
    }

    func isOccurrencePut(_ op: OutboxOp) -> Bool {
        op.type == .put && op.space == nil && op.collection == TrackerCollection.checkin.nsid
    }

    /// How many times one pass reads, merges and writes an occurrence that
    /// keeps changing on the host between the read and the put.
    private static let occurrenceTries = 5

    /// Writes an occurrence over the version it was merged from, never over one
    /// that landed since: then it is read and merged again.
    ///
    /// - Returns: the record written; nil when it wasn't, because another
    ///   account is bound or it was still changing after the last try.
    func putMergedOccurrence(_ op: OutboxOp, generation: Int) async throws -> JSONObject? {
        for _ in 0 ..< Self.occurrenceTries {
            let (record, swap) = try await mergedOccurrence(op)
            guard generation == self.generation else { return nil }
            do {
                let limit = try await services.putRecord(did: op.did, collection: op.collection, rkey: op.rkey, record: record, swap: swap)
                if generation == self.generation { noteHostLimit(limit) }
                return record
            } catch where generation == self.generation && isSwapRefused(error) {
                continue
            }
        }
        return nil
    }

    /// The record an occurrence's put writes: this device's merged with the
    /// host's, so another device's answers and its finish survive. `swap` is
    /// the version it was merged from, nil where the host gave no cid, and
    /// `.absent` for no record, so one the read didn't show is never written
    /// over. A read worth trying again throws, and leaves the op queued.
    private func mergedOccurrence(_ op: OutboxOp) async throws -> (record: JSONObject, swap: SwapRecord?) {
        let ours = op.record ?? [:]
        let held: RepoRecord?
        do {
            held = try await services.getRecord(did: op.did, collection: op.collection, rkey: op.rkey)
        } catch {
            if !isRecordNotFound(error), worthReading(error, online: isOnline) { throw error }
            held = nil
        }
        guard let held else { return (ours, .absent) }
        let swap = held.cid.flatMap { $0.isEmpty ? nil : SwapRecord.version($0) }
        let merged = OccurrenceMerge.merge(local: op.record, server: held.value,
                                           base: occurrencesSeen[op.rkey] ?? op.base, cal: clock.cal)
        guard let merged, !LeakRule.namesSpace(merged) else { return (ours, swap) }
        return (merged, swap)
    }

    /// An occurrence's put landed: the host holds `written`. With a newer edit
    /// queued, that edit was built from this op's record, so that is its base;
    /// otherwise the merged copy is shown here too.
    func occurrenceFlushed(_ op: OutboxOp, written: JSONObject) {
        let journaled = journal.op(forKey: op.key)
        let isNewer = journaled.map { $0.id != op.id } == true
        occurrencesSeen[op.rkey] = isNewer ? op.record : written
        guard !isNewer, written != op.record, !OccurrenceMerge.same(written, op.record) else { return }
        journal.rewrite(op, record: written)
        if let i = checkinRecords.firstIndex(where: { $0.rkey == op.rkey }) { checkinRecords[i].value = written }
        persist()
    }
}
