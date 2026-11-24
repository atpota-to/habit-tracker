import Foundation

// trackerStore.js's outbox flush (02 §1.3, §1.18, §2.4, §3.5, §3.7): how a
// change is queued (enqueue, enqueuePut, enqueueDelete, enqueueDeletes), how
// the queue drains to the PDS (flush, scheduleFlush, the drain), and what a
// write the server refused for good leaves behind: the one dropped-write
// toast, and the trackers it refused (`refused`, `wasRefused`,
// `claimRefused`).
//
// The outbox is changed on the main actor, inside the call, and is on disk
// before the call returns (`Outbox`), so an op queued here is durable and
// in the order it was made; the JS's `await outbox.addOp` disappears and
// `enqueue` is synchronous (02 §3.4). The only waits are the network writes.

// MARK: - Refused writes (02 §1.18)

public extension TrackerStore {
    /// `wasRefused(uri)`: did the server turn down a write of this tracker
    /// for good this session? False for nil.
    func wasRefused(_ uri: String?) -> Bool {
        guard let uri, !uri.isEmpty else { return false }
        return refused.contains { JSText.utf8Equal($0, uri) }
    }

    /// `claimRefused(uri)`: a screen that says itself that this tracker
    /// was not saved claims its refusal, so the dropped-write toast does
    /// not say it again. A toast already up counts one change fewer (and
    /// goes when that was the only one); a drain still running leaves it
    /// out of the toast it says. True when `uri` stands refused.
    ///
    /// A new refusal of the same tracker needs a new claim: the view that
    /// says so claims from `.onChange(of: store.refused, initial: true)`
    /// (00 C-100). When the toast has already gone, everything it counted
    /// is forgotten, not only this tracker (02 §2.25 #20).
    @discardableResult
    func claimRefused(_ uri: String?) -> Bool {
        guard let uri, wasRefused(uri) else { return false }
        claimed.insert(OutboxKey(uri))
        guard let at = dropped.uris.firstIndex(where: { JSText.utf8Equal($0, uri) }) else { return true }
        var uris = dropped.uris
        uris.remove(at: at)
        let count = dropped.count - 1
        guard toasts.isShowing(dropped.id) else {
            dropped = DroppedToast()
            return true
        }
        toasts.dismiss(dropped.id)
        dropped = count > 0 ? DroppedToast(id: toasts.push(StoreConstants.droppedWords(count), .error), count: count, uris: uris) : DroppedToast()
        return true
    }
}

extension TrackerStore {
    /// `opUri(op)`: the record's at:// URI, in the op's space when it has
    /// one; nil where a part of a space URI is empty.
    func opUri(_ op: OutboxOp) -> String? {
        if let space = op.space { return SpaceURI.buildRecord(spaceUri: space, authorDid: op.did, collection: op.collection, rkey: op.rkey) }
        return buildAtUri(did: op.did, collection: op.collection, rkey: op.rkey)
    }

    /// `noteRefused(op)`: the drain dropped `op` for good. A put of one of
    /// the six tracker collections is noted as refused (its claim, if any,
    /// no longer stands); the tracker's URI is returned. nil for anything
    /// else, and for a tracker deleted this session, which a late refusal
    /// stands for nothing.
    func noteRefused(_ op: OutboxOp) -> String? {
        guard op.type == .put, Substrate(collection: op.collection) != nil else { return nil }
        guard let uri = opUri(op), !uri.isEmpty, !deletedTrackers.contains(OutboxKey(uri)) else { return nil }
        refusedWrites.set(op.key, RefusedWrite(key: op.key, uri: uri))
        claimed.remove(OutboxKey(uri))
        publishRefused()
        return uri
    }

    /// `clearRefused(op)`: the drain wrote a put, so a refusal noted for
    /// that record no longer stands.
    func clearRefused(_ op: OutboxOp) {
        guard let noted = refusedWrites[op.key] else { return }
        refusedWrites.remove(op.key)
        claimed.remove(OutboxKey(noted.uri))
        publishRefused()
    }

    /// `forgetRefused(uri)`: the tracker was deleted (`deleteTracker`), so
    /// a refusal noted for it no longer stands, and one that comes later
    /// stands for nothing. Tracker keys are TIDs, never reused, so a
    /// deleted URI cannot come back.
    func forgetRefused(_ uri: String?) {
        // A refusal is only ever noted for a URI that is not empty, so an
        // empty one (or none) forgets nothing, as in the JS.
        guard let uri, !uri.isEmpty else { return }
        deletedTrackers.insert(OutboxKey(uri))
        let keys = refusedWrites.values.filter { JSText.utf8Equal($0.uri, uri) }.map(\.key)
        guard !keys.isEmpty else { return }
        for key in keys { refusedWrites.remove(key) }
        claimed.remove(OutboxKey(uri))
        publishRefused()
    }

    /// `set({ refused: [...new Set(_refused.values())] })`: each URI once,
    /// in the order its first key was noted, as a new list.
    private func publishRefused() {
        var seen: Set<OutboxKey> = []
        refused = refusedWrites.values.map(\.uri).filter { seen.insert(OutboxKey($0)).inserted }
    }

    /// `sayDropped(n, uris)`: the one toast for the puts a drain dropped,
    /// however many (02 §2.21, "one fact, one place"). When the toast of an
    /// earlier pass is still up, its count runs on: that toast goes and one
    /// with the sum takes its place. `uris` are the refused trackers it
    /// counts, which `claimRefused` can take back out.
    func sayDropped(_ count: Int, uris: [String]) {
        guard count > 0 else { return }
        let up = dropped.id != 0 && toasts.isShowing(dropped.id)
        let total = (up ? dropped.count : 0) + count
        if up { toasts.dismiss(dropped.id) }
        dropped = DroppedToast(id: toasts.push(StoreConstants.droppedWords(total), .error), count: total,
                               uris: (up ? dropped.uris : []) + uris)
    }
}

// MARK: - Queueing (02 §1.3, §2.3)

extension TrackerStore {
    /// `enqueue(op)`: queues one write and asks for a flush.
    ///
    /// An op with no account is dropped (signed out). One with no id gets
    /// one (`ids.opId()`), so the drain can tell the op it wrote from a newer
    /// one under the same key. It is journaled before it is stored, so a
    /// load landing meanwhile keeps it; when the outbox cannot store it,
    /// the journal forgets it (it will never sync) and a toast says so.
    func enqueue(_ op: OutboxOp) {
        guard !op.did.isEmpty else { return }
        var op = op
        if op.id?.isEmpty ?? true { op.id = ids.opId() }
        journal.write(op)
        do {
            try outbox.add(op)
        } catch {
            journal.forget(op)
            log(.error, "outbox: couldn’t queue \(op.type.rawValue) \(op.collection)/\(op.rkey): \(error)")
            toasts.push("Couldn’t queue an offline change.", .error)
            return
        }
        bumpPending()
        scheduleFlush()
    }

    /// `enqueuePut(collection, rkey, record, space)`: a put of `record` at
    /// `collection/rkey` of the bound account.
    ///
    /// Its destination is `space` when one is given, else inferred from the
    /// parent the record names (`LeakRule.inferSpace`: an entry follows its
    /// tracker into a space whose type declares entries). The space is part
    /// of the op's key: a record in a space and one under the same key in
    /// the public repo are two records.
    func enqueuePut(_ collection: String, rkey: String, record: JSONObject, space: String? = nil) {
        guard let did else { return }
        let destination = space.flatMap { $0.isEmpty ? nil : $0 } ?? LeakRule.inferSpace(collection: collection, record: record)
        enqueue(.put(did: did, collection: collection, rkey: rkey, record: record, space: destination, ts: nowMs()))
    }

    /// `enqueueDelete(collection, rkey, space)`: a delete, in `space` when
    /// one is given. Nothing is inferred: a delete names no parent.
    func enqueueDelete(_ collection: String, rkey: String, space: String? = nil) {
        guard let did else { return }
        enqueue(.delete(did: did, collection: collection, rkey: rkey, space: space, ts: nowMs()))
    }

    /// `enqueueDeletes(collection, rkeys, space)`: many deletes as one write
    /// to the outbox (a tracker's entries when it is deleted): all of them,
    /// or (when the outbox cannot store them) none, with one toast. Nothing
    /// with no keys or no account.
    func enqueueDeletes(_ collection: String, rkeys: [String], space: String? = nil) {
        guard !rkeys.isEmpty, let did else { return }
        let ts = nowMs()
        let ops = rkeys.map { OutboxOp.delete(did: did, collection: collection, rkey: $0, space: space, ts: ts, id: ids.opId()) }
        for op in ops { journal.write(op) }
        do {
            try outbox.add(ops)
        } catch {
            for op in ops { journal.forget(op) }
            log(.error, "outbox: couldn’t queue \(ops.count) deletes of \(collection): \(error)")
            toasts.push("Couldn’t queue an offline change.", .error)
            return
        }
        bumpPending()
        scheduleFlush()
    }

    /// `bumpPending()`: the sync words' count of queued writes.
    func bumpPending() {
        guard let did else { return }
        sync.set(pending: outbox.count(for: did))
    }

    /// `Date.now()`, as an op's `ts`.
    func nowMs() -> Int {
        Int(JSTime.ms(clock.now()))
    }
}

// MARK: - The flush (02 §1.3, §2.4)

public extension TrackerStore {
    /// `flush()`: drains the outbox to the PDS, and returns once that drain
    /// is over. A drain already running is the one waited for (a re-entrant
    /// caller really waits: `resync()` flushes before it loads, so a clock
    /// just started is on the PDS before its record is read back). Signed
    /// out there is nothing to drain.
    func flush() async {
        await drained()
    }
}

extension TrackerStore {
    /// `await flush()`, and whether it resolved: false when the drain
    /// waited for could not take a refused write out of the outbox, where
    /// the JS's drain (and so `flush()`) rejects. True with no account.
    @discardableResult
    func drained() async -> Bool {
        guard let drain = startFlush() else { return true }
        return await drain.value
    }

    /// `flush()` without the wait: the drain running, or a new one. nil
    /// with no account. The task answers `drainOutbox`'s result.
    @discardableResult
    func startFlush() -> Task<Bool, Never>? {
        guard did != nil else { return nil }
        if let drainTask { return drainTask.task }
        drainCount += 1
        let id = drainCount
        let gen = sessionGen
        let task = Task { @MainActor in
            let resolved = await self.drainOutbox(gen: gen)
            if self.drainTask?.id == id { self.drainTask = nil }
            return resolved
        }
        drainTask = (id, task)
        return task
    }

    /// `scheduleFlush()`: a flush in `StoreConstants.flushDebounce` (200 ms),
    /// unless one is already set to come.
    func scheduleFlush() {
        guard flushTimer == nil else { return }
        flushTimer = timers.after(StoreConstants.flushDebounce) { [weak self] in
            guard let self else { return }
            self.flushTimer = nil
            self.startFlush()
        }
    }

    /// `_drainOutbox()` (02 §2.4): writes the account's queued ops to the
    /// PDS, oldest first, one at a time.
    ///
    /// - Offline it writes nothing and says so (`sync.online` false).
    /// - It works on the ops queued when it starts; one queued meanwhile
    ///   waits for the next pass, which this pass asks for when any are
    ///   left.
    /// - A public put whose record names a space anywhere is dropped
    ///   unsent: it would publish the space (the leak rule's backstop). The
    ///   pass then reloads and says so once.
    /// - A write that lands is taken out of the outbox only while it is
    ///   still the op written (an edit made meanwhile replaced it and stays
    ///   queued), and a refusal noted for its record no longer stands.
    /// - A failure that may pass (`retryable`: offline, no answer, 5xx,
    ///   408, 429, the session codes) stops the pass with that op and the
    ///   rest queued.
    /// - Any other failure drops the op for good. A dropped put reloads (the
    ///   PDS copy comes back), is counted in the pass's one dropped-write
    ///   toast, and a tracker's is noted as refused. A dropped delete is
    ///   silent.
    /// - What the pass dropped is said, less what a screen claimed
    ///   meanwhile, when it ends, also when a retryable failure stopped it.
    /// - A sign-out (`reset`) at any `await` stops the pass with nothing
    ///   more done.
    ///
    /// Answers false where the JS's drain rejects: a dropped op the outbox
    /// could not take out stops the pass there, with nothing more done (no
    /// toast, no reload), and the resync that waited for it does not load.
    /// True otherwise.
    @discardableResult
    func drainOutbox(gen: Int) async -> Bool {
        guard gen == sessionGen, let did else { return true }
        guard connectivity.isOnline else {
            sync.set(online: false)
            return true
        }
        let ops = outbox.ops(for: did)
        sync.set(online: true, pending: ops.count, syncing: !ops.isEmpty)
        var reload = false
        var leaked = false
        // A dropped put each: a refused tracker's URI, else nil.
        var droppedPuts: [String?] = []
        // What this pass threw away (less what a screen claimed meanwhile),
        // then the reload that puts the PDS copy back.
        func settle() {
            let said = droppedPuts.filter { uri in uri.map { !claimed.contains(OutboxKey($0)) } ?? true }
            sayDropped(said.count, uris: said.compactMap(\.self))
            if leaked { toasts.push("A change that would have made private space data public wasn’t saved.", .error) }
            // The reload that puts the PDS copy back, not waited for.
            if reload { spawn { await self.load() } }
        }
        for op in ops {
            guard gen == sessionGen else { return true }
            // The leak rule's backstop. Dropped, never stripped: a record
            // without a field it needs is worse than the last good copy.
            if op.type == .put, op.space == nil, op.record.map(LeakRule.namesSpace) ?? false {
                try? outbox.deleteIf(key: op.key, matching: op)
                journal.flushed(op, dropped: true)
                log(.warning, "drain: dropped a public put of \(op.collection)/\(op.rkey) that names a space")
                reload = true
                leaked = true
                continue
            }
            do {
                // HOOK(3n): a check-in occurrence put is merged with the PDS
                // copy first (trackerStore.js#_drainOutbox 1145-1146:
                // `isOccurrencePut(op)`, `await mergedOccurrence(op)`, then
                // `if (gen !== sessionGen) return`), and the merged record is
                // what is put.
                // HOOK(3p): the drain's re-check of an `auto` put Apple Health
                // derived (00 §3.17, 25 §9.5) before it is written.
                try await write(op, did: did)
                try outbox.deleteIf(key: op.key, matching: op)
                // The JS goes on without asking; a sign-out while the write
                // was out stops the pass here (02 §3.7).
                guard gen == sessionGen else { return true }
                journal.flushed(op)
                if op.type == .put { clearRefused(op) }
                // HOOK(3n): `if (occurrence) occurrenceFlushed(op, record)`
                // (trackerStore.js 1164).
                sync.set(pending: outbox.count(for: did))
            } catch {
                guard gen == sessionGen else { return true }
                if retryable(error, online: connectivity.isOnline) {
                    sync.set(online: connectivity.isOnline, syncing: false)
                    settle()
                    return true
                }
                // Dropped for good. When the outbox cannot take it out, the
                // JS's drain rejects there, with nothing more done.
                do {
                    try outbox.deleteIf(key: op.key, matching: op)
                } catch {
                    log(.error, "drain: could not take a dropped \(op.collection)/\(op.rkey) out of the outbox: \(error)")
                    return false
                }
                journal.flushed(op, dropped: true)
                log(.warning, "drain: dropped \(op.type.rawValue) \(op.collection)/\(op.rkey): \(error)")
                if op.type == .put {
                    reload = true
                    droppedPuts.append(noteRefused(op))
                }
            }
        }
        let left = outbox.count(for: did)
        guard gen == sessionGen else { return true }
        sync.set(online: true, pending: left, syncing: false)
        settle()
        // Every op this pass read was written or dropped, so what is left
        // was queued (or replaced) while it ran. The flush its enqueue asked
        // for may have fired mid-drain and only joined this one, so nothing
        // else would pick it up: drain again.
        if left > 0 { scheduleFlush() }
        return true
    }

    /// One op's write: a put or a delete, in the public repo or in the op's
    /// space.
    private func write(_ op: OutboxOp, did: String) async throws {
        switch (op.type, op.space) {
        case (.put, let space?):
            try await services.spacePutRecord(space: space, did: did, collection: op.collection, rkey: op.rkey, record: op.record ?? [:])
        case (.put, nil):
            try await services.putRecord(did: did, collection: op.collection, rkey: op.rkey, record: op.record ?? [:])
        case (.delete, let space?):
            try await services.spaceDeleteRecord(space: space, did: did, collection: op.collection, rkey: op.rkey)
        case (.delete, nil):
            try await services.deleteRecord(did: did, collection: op.collection, rkey: op.rkey)
        }
    }
}
