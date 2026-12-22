// The local writes laid over a load's records (docs/ios/port/02-store.md
// §2.6, vectors §5.5; C-43; `src/state/trackerStore.js#overlayLocalWrites`),
// oldest first: a put replaces its record or adds it, a delete takes it out.
//
// An op still queued always wins, since the drain will write it over the
// host's anyway. One that reached the host after the load began yields to a
// copy there with a newer `updatedAt`: another device edited it since. A
// record without one (an entry, a follow, a like) never yields.
//
// The app also lays the queue over a painted snapshot (C-43), so an offline
// launch never shows a record as it was before its last edit.

import Foundation

public enum LocalOverlay {
    /// `slices` with `local` over them, for the account `did`. The rows come
    /// from their public records alone: 08's `FieldPrivacy.joinEntryParts`
    /// joins the private parts after it.
    public static func overlay(_ slices: RecordSlices, with local: LocalWrites, did: String) -> RecordSlices {
        guard !local.isEmpty else { return slices }
        var out = slices
        var trackersMoved = false
        for write in local.all.stableSorted(by: { $0.op.ts < $1.op.ts }) {
            if lay(Row(write, did: did), over: &out) { trackersMoved = true }
        }
        if trackersMoved { out.trackers = out.trackers.stableSorted(by: byNewest) }
        out.checkinRecords = out.checkinRecords.stableSorted(by: byOccurrence)
        return out
    }

    /// One write as the record it makes.
    private struct Row {
        let op: OutboxOp
        let queued: Bool
        let space: String?
        let uri: String?

        init(_ write: LocalWrite, did: String) {
            op = write.op
            queued = write.queued
            space = op.space?.isEmpty == false ? op.space : nil
            uri = if let space {
                SpaceURI.buildRecord(spaceUri: space, authorDid: did, collection: op.collection, rkey: op.rkey)
            } else {
                buildAtUri(did: did, collection: op.collection, rkey: op.rkey)
            }
        }

        var isPut: Bool { op.type == .put }

        /// Is `record` the one the op writes? The same rkey in the same repo.
        func isIt(_ record: RepoRecord) -> Bool {
            JSText.utf8Equal(record.rkey, op.rkey) && SpaceURI.sameRepo(record.spaceURI, space)
        }

        /// Does a put that has left stand back for the host's newer copy?
        func yields(to record: RepoRecord?) -> Bool {
            guard !queued, let record else { return false }
            return updatedAt(op.record ?? [:]).lexicographicallyPrecedes(updatedAt(record.value))
        }

        /// `String(value.updatedAt || '')`, compared as JS compares strings.
        private func updatedAt(_ value: JSONObject) -> String.UTF16View {
            (jsTruthy(value["updatedAt"]) ? jsString(value["updatedAt"]) : "").utf16
        }

        /// The record the put makes, with the `cid` of the one it replaces.
        func record(over previous: RepoRecord?) -> RepoRecord? {
            uri.map {
                RepoRecord(uri: $0, rkey: op.rkey, cid: previous?.cid, collection: op.collection, space: space,
                           value: op.record ?? [:])
            }
        }
    }

    /// Lays one write. → whether it moved a tracker.
    private static func lay(_ row: Row, over slices: inout RecordSlices) -> Bool {
        guard let collection = TrackerCollection(nsid: row.op.collection) else { return false }
        if collection.substrate != nil {
            // A tracker's rkey is its own in every collection; the web looks
            // by rkey and repo alone.
            let i = slices.trackers.firstIndex(where: row.isIt)
            let previous = i.map { slices.trackers[$0] }
            let record = row.isPut ? row.record(over: previous) : nil
            if row.isPut, record == nil || row.yields(to: previous) { return false }
            if let i { slices.trackers.remove(at: i) }
            if let record { slices.trackers.append(record) }
            return true
        }
        if collection == .entry {
            layEntry(row, over: &slices.entriesByTracker)
        } else if let slice = ListSlice(collection: collection) {
            let i = slices[slice].firstIndex(where: row.isIt)
            if !row.isPut {
                if let i { slices[slice].remove(at: i) }
                return false
            }
            let previous = i.map { slices[slice][$0] }
            guard !row.yields(to: previous), let record = row.record(over: previous) else { return false }
            if let i { slices[slice][i] = record } else { slices[slice].insert(record, at: 0) }
        } else if let slice = SingletonSlice(collection: collection), row.op.rkey == singletonRkey, row.space == nil {
            if row.isPut, row.yields(to: slices[slice]) { return false }
            slices[slice] = row.isPut ? row.record(over: slices[slice]) : nil
        }
        return false
    }

    /// An entry goes to the tracker it names; a delete names none, so it is
    /// looked for in every list, and a list left empty goes.
    private static func layEntry(_ row: Row, over entries: inout [String: [RepoRecord]]) {
        if row.isPut {
            guard let tracker = row.op.record?["tracker"]?.stringValue, !tracker.isEmpty else { return }
            let list = entries[tracker] ?? []
            let previous = list.first(where: row.isIt)
            guard !row.yields(to: previous), let record = row.record(over: previous) else { return }
            entries[tracker] = (list.filter { !row.isIt($0) } + [record]).stableSorted(by: byEntryTime)
        } else {
            for (tracker, list) in entries where list.contains(where: row.isIt) {
                let rest = list.filter { !row.isIt($0) }
                entries[tracker] = rest.isEmpty ? nil : rest
            }
        }
    }
}
