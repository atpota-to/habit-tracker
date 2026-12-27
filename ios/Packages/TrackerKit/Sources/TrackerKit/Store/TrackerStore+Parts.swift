// The private parts of form rows and areas (docs/ios/port/02-store.md §1.20,
// §2.26, §3.4; `src/state/trackerStore.js#privatePartSpace`,
// `#partsUnreachable`, `#getPartsState`, `#goalHeld`, `#refusePrivateLeak`,
// `#holdSentPart`, `#unholdDroppedPart`, `#deleteParts`; D-26, D-27): where a
// part goes, whether the parts can be read, what may be queued, and what the
// store holds of them. The rules are 08's `FieldPrivacy`; the store only
// routes.

import Foundation

public extension TrackerStore {
    /// Where a private part goes: the account's personal space, or nil where
    /// it can't be written (spaces off here, or none made yet). The store
    /// never makes the space; settings and New tracker do.
    var privatePartSpace: String? {
        guard let did, spaces.supported, let space = SpaceURI.parse(spaces.personal), space.collection == nil,
              FieldPrivacy.isPersonalSpaceURI(space.spaceUri, did: did) else { return nil }
        return space.spaceUri
    }

    /// What figures over private columns may assume.
    var partsState: PartsState {
        PartsState(read: partsAt != nil, reachable: privatePartSpace != nil || !partsUnreachable)
    }

    /// Whether a tracker's goal waits for its private parts; nil when it can be
    /// worked out. `entries`: the store's own when nil.
    func goalHeld(_ tracker: RepoRecord, entries: [RepoRecord]? = nil) -> PartsHold? {
        ProjectModel.goalPartsHold(tracker, entries: entries ?? entriesByTracker[tracker.uri], partsState: partsState)
    }
}

extension TrackerStore {
    /// Spaces are known not to work here, or to hold no personal space. A
    /// probe still out, or one with no answer, is not a no.
    var partsUnreachable: Bool {
        switch spaces.status {
        case .unsupported: spaces.reason != nil
        case .ready: spaces.supported && spaces.personal == nil && spaces.error == nil
        case .idle, .checking: false
        }
    }

    // MARK: What may be queued

    /// The backstop at enqueue, so nothing private is ever queued for the
    /// public repo. → refused, and said in a toast.
    ///
    /// - A part goes only where its writer says, the personal space; an
    ///   area's also has to name that account's folder of its own rkey.
    /// - A public folder never names a space.
    /// - A public form row carries no private column's value, and no route it
    ///   may not, unless its stored entry already did (`prior`, `priorRoute`).
    ///
    /// - Parameters:
    ///   - space: where the writer says it goes.
    ///   - dest: where it will go: `space`, else what the record names.
    func refusePrivateLeak(_ collection: String, _ record: JSONObject, space: String?, dest: String?, rkey: String?,
                           prior: [JSONValue]?, priorRoute: JSONValue?) -> Bool {
        let refused = switch TrackerCollection(nsid: collection) {
        case .entryPart?: !FieldPrivacy.isPersonalSpaceURI(space, did: did)
        case .folderPart?: !PartBackstop.isFolderPartRecordFor(record, space: space, rkey: rkey, did: did ?? "")
        case .folder?: dest == nil && LeakRule.namesSpace(record)
        case .entry? where dest == nil:
            carriesPrivateValue(record, prior: prior) || carriesRefusedRoute(record, prior: priorRoute)
        default: false
        }
        if refused { toasts.push(StoreRefusal.privateLeak.message, .error) }
        return refused
    }

    /// The same, asked by a row's writer before it changes anything: a refused
    /// record kept in the state would be the `prior` its retry is measured
    /// against, and would pass.
    func refusesPublicRow(_ record: JSONObject, prior: [JSONValue]?, priorRoute: JSONValue? = nil) -> Bool {
        let entry = TrackerCollection.entry.nsid
        return refusePrivateLeak(entry, record, space: nil, dest: LeakRule.inferSpace(collection: entry, record: record),
                                 rkey: nil, prior: prior, priorRoute: priorRoute)
    }

    private func carriesPrivateValue(_ record: JSONObject, prior: [JSONValue]?) -> Bool {
        guard record["fields"] != nil, let tracker = record["tracker"]?.stringValue else { return false }
        return PartBackstop.carriesPrivateValue(record, prior: prior, tracker: currentTracker(tracker))
    }

    private func carriesRefusedRoute(_ record: JSONObject, prior: JSONValue?) -> Bool {
        guard record["route"] != nil else { return false }
        return FieldPrivacy.refusesEntryRoute(record["tracker"]?.stringValue.flatMap(currentTracker), record: record,
                                              prior: prior)
    }

    /// Says once, while it shows, which private values an edit couldn't keep:
    /// a check-in logged again edits each of its rows.
    func sayUnsavedPrivate(_ words: String) {
        if let unsavedToast, unsavedToast.words == words, toasts.isShowing(unsavedToast.id) { return }
        unsavedToast = (toasts.push(words, .error), words)
    }

    /// A row's or an area's part, queued with its entry or folder and sent
    /// after it.
    ///
    /// - Parameter held: the part as the store held it before, which is the
    ///   host's; nil: the host has none.
    func partItem(_ type: OutboxOp.Kind, of collection: TrackerCollection, _ rkey: String, _ value: JSONObject?,
                  space: String?, held: JSONObject?) -> BatchItem {
        BatchItem(type: type, collection: collection.nsid, rkey: rkey, record: value, space: space, after: true,
                  start: held.map(PartStart.hostHas) ?? .hostHasNone)
    }

    // MARK: The parts held

    /// `knownPart`: the part a row is known to have, joined in or in the list.
    func knownPart(_ trackerUri: String, row: RepoRecord?) -> RepoRecord? {
        guard let row else { return nil }
        return joinedPart(row) ?? entryParts.first {
            $0.value["tracker"]?.stringValue == trackerUri && PartBackstop.rkey(of: $0) == row.rkey
        }
    }

    /// The part joined into a row, as the record it is.
    func joinedPart(_ row: RepoRecord) -> RepoRecord? {
        row.part.map {
            RepoRecord(uri: $0.uri, rkey: $0.rkey, cid: $0.cid, collection: TrackerCollection.entryPart.nsid,
                       space: $0.space, value: $0.value)
        }
    }

    /// `storedPublicFields`: a row's public fields as stored, from the store's
    /// own row, else from one that carries its part. nil when neither says: a
    /// bare row the store doesn't hold proves nothing.
    func storedPublicFields(_ stored: RepoRecord?, row: RepoRecord? = nil) -> [JSONValue]? {
        guard let from = stored ?? (row?.part != nil ? row : nil) else { return nil }
        return FieldPrivacy.publicValue(of: from)?["fields"]?.arrayValue ?? []
    }

    /// `storedPublicRoute`: the route its public entry carries, `.null` when it
    /// carries none; nil when neither row says.
    func storedPublicRoute(_ stored: RepoRecord?, row: RepoRecord? = nil) -> JSONValue? {
        guard let from = stored ?? (row?.part != nil ? row : nil) else { return nil }
        return FieldPrivacy.publicValue(of: from)?["route"] ?? .null
    }

    /// `splitBaseRow`: the row an edit starts from. The store's own when it
    /// carries the part, else the caller's when that does, so a screen's stale
    /// copy never decides what a private column holds.
    func splitBaseRow(_ stored: RepoRecord?, _ entry: RepoRecord) -> RepoRecord {
        if let stored, stored.part != nil { return stored }
        return entry.part != nil ? entry : stored ?? entry
    }

    /// `rememberDeletedRow`: a form row deleted here, as it was held, so an
    /// Undo puts back exactly what was stored, its part too.
    func rememberDeletedRow(_ trackerUri: String, row: RepoRecord) {
        let key = "\(trackerUri)::\(row.rkey)"
        deletedRows.removeAll { $0.key == key }
        deletedRows.append((key, row))
        if deletedRows.count > StoreLimits.deletedRows { deletedRows.removeFirst(deletedRows.count - StoreLimits.deletedRows) }
    }

    /// `_deletedRows.get(…)`.
    func rememberedRow(_ trackerUri: String, rkey: String) -> RepoRecord? {
        let key = "\(trackerUri)::\(rkey)"
        return deletedRows.first { $0.key == key }?.row
    }

    // MARK: After a refusal

    /// A refusal rewrote a queued part: what the store holds, and joins, is the
    /// part on its way, not the one it held.
    func holdSentPart(_ op: OutboxOp, record: JSONObject) {
        guard let space = op.space else { return }
        switch PartBackstop.parent(of: op.collection) {
        case .entry?:
            let part = self.record(.entryPart, op.rkey, record, space: space)
            entryParts = entryParts.with(part)
            for (uri, rows) in entriesByTracker {
                guard let i = rows.firstIndex(where: { $0.rkey == op.rkey }) else { continue }
                if let row = FieldPrivacy.joinPart(rows[i], part, tracker: currentTracker(uri)) {
                    entriesByTracker[uri]?[i] = row
                }
            }
        case .folder?:
            guard folders.contains(where: { $0.rkey == op.rkey }) else { break }
            folderParts = folderParts.with(self.record(.folderPart, op.rkey, record, space: space))
        default: break
        }
        persist()
    }

    /// A refusal dropped a row's queued part: the host keeps the one it had, so
    /// the one held, which may lack a value the refused write moved into its
    /// entry, is let go. The row stays painted whole until the reload. An
    /// area's part stays: its page reads only that copy.
    func unholdDroppedPart(_ op: OutboxOp) {
        guard op.collection == TrackerCollection.entryPart.nsid else { return }
        partsDropped.insert(op.rkey)
        let kept = entryParts.without(op.rkey, in: op.space)
        guard kept.count != entryParts.count else { return }
        entryParts = kept
        persist()
    }

    // MARK: Sweeps

    /// `deleteParts`: the parts of trackers that are gone, each once a session:
    /// a delete the host turns down is dropped without a word, and asking
    /// again on every load would only ask again.
    func deleteParts(_ parts: [RepoRecord]) {
        sweep(parts, of: .entryPart, \.partsSwept)
    }

    /// `deleteFolderParts`: the same for areas'.
    func deleteFolderParts(_ parts: [RepoRecord]) {
        sweep(parts, of: .folderPart, \.folderPartsSwept)
    }

    private func sweep(_ parts: [RepoRecord], of collection: TrackerCollection,
                       _ swept: ReferenceWritableKeyPath<TrackerStore, Set<String>>) {
        guard let did else { return }
        var items: [BatchItem] = []
        for part in parts {
            guard let space = part.spaceURI, let rkey = PartBackstop.rkey(of: part), !rkey.isEmpty,
                  FieldPrivacy.isPersonalSpaceURI(space, did: did),
                  self[keyPath: swept].insert(OutboxOp.key(did: did, collection: collection.nsid, rkey: rkey,
                                                           space: space)).inserted else { continue }
            items.append(BatchItem(type: .delete, collection: collection.nsid, rkey: rkey, space: space))
        }
        enqueueBatch(items)
    }
}

extension [RepoRecord] {
    /// `withPartRow`: `part` first, in place of the one it takes over from.
    func with(_ part: RepoRecord) -> [RepoRecord] {
        [part] + without(part.rkey, in: part.space)
    }

    /// `withoutPartRow`.
    func without(_ rkey: String, in space: String?) -> [RepoRecord] {
        filter { PartBackstop.rkey(of: $0) != rkey || !SpaceURI.sameRepo($0.spaceURI, space) }
    }
}
