// A check-in's occurrences on their way to the host (docs/ios/port/
// 02-store.md §2.19; `src/state/trackerStore.js#enqueueOccurrence`,
// `#noteOccurrencesSeen`, `#mergedOccurrence`, `#occurrenceFlushed`): two
// devices may answer one check-in, so an occurrence is merged with the host's
// copy as it is written, never put over it.

import Foundation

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

    func isOccurrencePut(_ op: OutboxOp) -> Bool {
        op.type == .put && op.space == nil && op.collection == TrackerCollection.checkin.nsid
    }

    /// The record an occurrence's put writes: this device's merged with the
    /// host's, so another device's answers and its finish survive. A read that
    /// fails for good writes this device's as it is; one worth trying again
    /// throws, and leaves the op queued.
    func mergedOccurrence(_ op: OutboxOp) async throws -> JSONObject? {
        let server: JSONObject?
        do {
            server = try await services.getRecord(did: op.did, collection: op.collection, rkey: op.rkey)
        } catch {
            if !isRecordNotFound(error), retryable(error, online: isOnline) { throw error }
            return op.record
        }
        guard let server else { return op.record }
        let merged = OccurrenceMerge.merge(local: op.record, server: server,
                                           base: occurrencesSeen[op.rkey] ?? op.base, cal: clock.cal)
        return merged.map(LeakRule.namesSpace) == true ? op.record : merged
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
