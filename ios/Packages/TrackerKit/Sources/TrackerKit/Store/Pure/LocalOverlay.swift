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
//
// A queue can hold thousands of ops (a tracker deleted offline with its
// entries, an import), over as many records: each list is walked once for all
// of them and sorted once at the end, where the web does both for each op.

import Foundation

public enum LocalOverlay {
    /// `slices` with `local` over them, for the account `did`. The rows come
    /// from their public records alone: 08's `FieldPrivacy.joinEntryParts`
    /// joins the private parts after it.
    public static func overlay(_ slices: RecordSlices, with local: LocalWrites, did: String) -> RecordSlices {
        guard !local.isEmpty else { return slices }
        let rows = local.all.stableSorted(by: { $0.op.ts < $1.op.ts }).map { Row($0, did: did) }
        let rkeys = Set(rows.map(\.op.rkey))
        var out = slices
        var trackers = Changing(slices.trackers, rkeys: rkeys), trackersMoved = false
        var lists: [ListSlice: Changing] = [:]
        var entries = ChangingEntries(slices.entriesByTracker, rows: rows, rkeys: rkeys)
        for row in rows {
            guard let collection = TrackerCollection(nsid: row.op.collection) else { continue }
            if collection.substrate != nil {
                if layTracker(row, over: &trackers) { trackersMoved = true }
            } else if collection == .entry {
                entries.lay(row)
            } else if let slice = ListSlice(collection: collection) {
                lay(row, over: &lists[slice, default: Changing(slices[slice], rkeys: rkeys)])
            } else if let slice = SingletonSlice(collection: collection), row.op.rkey == singletonRkey, row.space == nil {
                if row.isPut, row.yields(to: out[slice]) { continue }
                out[slice] = row.isPut ? row.record(over: out[slice]) : nil
            }
        }
        if trackersMoved { out.trackers = (trackers.held + trackers.added).stableSorted(by: byNewest) }
        // The web adds each new one at the front.
        for (slice, list) in lists { out[slice] = list.added.reversed() + list.held }
        out.entriesByTracker = entries.laid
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

    /// A list while the writes go over it: a record taken out leaves a gap, one
    /// that is new stands after the rest, and one an op may name is found by
    /// its rkey, so a write costs the same however long the list is.
    private struct Changing {
        private var records: [RepoRecord?]
        /// How many of `records` were there before the writes.
        private let before: Int
        private var places: [String: [Int]] = [:]

        /// `rkeys`: every one an op names.
        init(_ list: [RepoRecord], rkeys: Set<String>) {
            records = list
            before = list.count
            for (i, record) in list.enumerated() where rkeys.contains(record.rkey) {
                places[record.rkey, default: []].append(i)
            }
        }

        /// What is left of the list, in its order.
        var held: [RepoRecord] { records[..<before].compactMap(\.self) }
        /// What is new, oldest write first.
        var added: [RepoRecord] { records[before...].compactMap(\.self) }

        /// Where the record of `row` is, in order: nowhere, or once unless the
        /// host listed it twice.
        func places(of row: Row) -> [Int] {
            (places[row.op.rkey] ?? []).filter { records[$0].map(row.isIt) == true }
        }

        subscript(place: Int) -> RepoRecord? {
            get { records[place] }
            set { records[place] = newValue }
        }

        mutating func add(_ record: RepoRecord) {
            places[record.rkey, default: []].append(records.count)
            records.append(record)
        }
    }

    /// A tracker's rkey is its own in every collection; the web looks by rkey
    /// and repo alone. → whether the list is to be sorted again: not for a put
    /// that stood back.
    private static func layTracker(_ row: Row, over list: inout Changing) -> Bool {
        let place = list.places(of: row).first
        let previous = place.flatMap { list[$0] }
        let record = row.isPut ? row.record(over: previous) : nil
        if row.isPut, record == nil || row.yields(to: previous) { return false }
        if let place { list[place] = nil }
        if let record { list.add(record) }
        return true
    }

    /// A put takes the place of the record it replaces.
    private static func lay(_ row: Row, over list: inout Changing) {
        let place = list.places(of: row).first
        guard row.isPut else {
            if let place { list[place] = nil }
            return
        }
        let previous = place.flatMap { list[$0] }
        guard !row.yields(to: previous), let record = row.record(over: previous) else { return }
        if let place { list[place] = record } else { list.add(record) }
    }

    /// The entries, by tracker, while the writes go over them.
    private struct ChangingEntries {
        private let before: [String: [RepoRecord]]
        private let rkeys: Set<String>
        private var lists: [String: Changing] = [:]
        /// The trackers whose lists a put reached: those are in entry-time
        /// order after it.
        private var put: Set<String> = []
        /// The trackers holding an entry a delete may name, by its rkey.
        private var holders: [String: Set<String>] = [:]

        init(_ entries: [String: [RepoRecord]], rows: [Row], rkeys: Set<String>) {
            before = entries
            self.rkeys = rkeys
            let entry = TrackerCollection.entry.nsid
            let deleted = Set(rows.lazy.filter { !$0.isPut && $0.op.collection == entry }.map(\.op.rkey))
            guard !deleted.isEmpty else { return }
            for (tracker, list) in entries {
                for record in list where deleted.contains(record.rkey) { holders[record.rkey, default: []].insert(tracker) }
            }
        }

        /// An entry goes to the tracker it names; a delete names none, so it
        /// goes from every list that has it.
        mutating func lay(_ row: Row) {
            guard row.isPut else {
                for tracker in holders[row.op.rkey] ?? [] {
                    remove(row, from: &lists[tracker, default: Changing(before[tracker] ?? [], rkeys: rkeys)])
                }
                return
            }
            guard let tracker = row.op.record?["tracker"]?.stringValue, !tracker.isEmpty else { return }
            if add(row, to: &lists[tracker, default: Changing(before[tracker] ?? [], rkeys: rkeys)]) {
                put.insert(tracker)
                holders[row.op.rkey, default: []].insert(tracker)
            }
        }

        private func remove(_ row: Row, from list: inout Changing) {
            for place in list.places(of: row) { list[place] = nil }
        }

        /// → whether it went in, not back for the host's newer copy.
        private func add(_ row: Row, to list: inout Changing) -> Bool {
            let places = list.places(of: row)
            let previous = places.first.flatMap { list[$0] }
            guard !row.yields(to: previous), let record = row.record(over: previous) else { return false }
            for place in places { list[place] = nil }
            list.add(record)
            return true
        }

        /// Every tracker's entries, a list the writes emptied gone.
        var laid: [String: [RepoRecord]] {
            var out = before
            for (tracker, list) in lists {
                let records = list.held + list.added
                guard !records.isEmpty else {
                    if before[tracker]?.isEmpty == false { out[tracker] = nil }
                    continue
                }
                out[tracker] = put.contains(tracker) ? records.stableSorted(by: byEntryTime) : records
            }
            return out
        }
    }
}
