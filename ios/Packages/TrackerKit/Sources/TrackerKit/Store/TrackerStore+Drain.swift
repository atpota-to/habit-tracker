// Queueing a write and sending the queue (docs/ios/port/02-store.md §1.18,
// §2.3, §2.4, §2.26, §3.5, vectors §5.18, §5.23; `src/state/trackerStore.js
// #enqueue`, `#enqueueBatch`, `#flush`, `#_drainOutbox`, `#decideRefused`).
//
// The web takes a lock around three sections: an enqueue's read, stamp and
// write; a pass's snapshot with the ops it marks taken; and a refusal's
// decision about private parts. Here each is code with no `await` in it, which
// the main actor runs whole (C-118): `addStamped`, the start of
// `drainOutbox`, and `decideRefused`. Never put an `await` in one.

import Foundation

/// One write of a batch that is queued whole or not at all.
struct BatchItem: Sendable {
    var type: OutboxOp.Kind
    var collection: String
    var rkey: String
    /// A put's.
    var record: JSONObject? = nil
    /// Where it goes. A put with none follows the record it names; a private
    /// part always says.
    var space: String? = nil
    /// An entry put's own fields as its stored entry has them: a private value
    /// already public there may stay (`refusePrivateLeak`).
    var prior: [JSONValue]? = nil
    /// The same for a workout's route.
    var priorRoute: JSONValue? = nil
    /// Queued a millisecond later: a part after its entry or folder.
    var after = false
    /// A part's: what the host has of it now; nil when the writer can't say.
    var start: PartStart? = nil
    /// `OutboxOp.origin`.
    var origin: String? = nil
    /// `OutboxOp.base`.
    var base: JSONObject? = nil
}

// MARK: - Queueing

extension TrackerStore {
    /// `enqueuePut`: queues a record's put. With no `space` it goes where the
    /// record it names is kept (`LeakRule.inferSpace`).
    ///
    /// - Parameters:
    ///   - prior: an entry's own fields, and `priorRoute` its route, as its
    ///     stored entry has them. Without them nothing private passes.
    ///   - after: queued a millisecond later: a part after its entry.
    func enqueuePut(_ collection: String, _ rkey: String, _ record: JSONObject, space: String? = nil,
                    prior: [JSONValue]? = nil, priorRoute: JSONValue? = nil, after: Bool = false) {
        enqueueBatch([BatchItem(type: .put, collection: collection, rkey: rkey, record: record, space: space,
                                prior: prior, priorRoute: priorRoute, after: after)])
    }

    func enqueuePut(_ collection: TrackerCollection, _ rkey: String, _ record: JSONObject, space: String? = nil,
                    prior: [JSONValue]? = nil, priorRoute: JSONValue? = nil, after: Bool = false) {
        enqueuePut(collection.nsid, rkey, record, space: space, prior: prior, priorRoute: priorRoute, after: after)
    }

    /// `enqueueDelete`: `space` is the record's own; a delete infers none.
    func enqueueDelete(_ collection: String, _ rkey: String, space: String? = nil) {
        enqueueDeletes(collection, [rkey], space: space)
    }

    func enqueueDelete(_ collection: TrackerCollection, _ rkey: String, space: String? = nil) {
        enqueueDeletes(collection.nsid, [rkey], space: space)
    }

    /// `enqueueDeletes`: many deletes of one collection as one write, for a
    /// tracker's entries and the sweeps.
    func enqueueDeletes(_ collection: String, _ rkeys: [String], space: String? = nil) {
        enqueueBatch(rkeys.map { BatchItem(type: .delete, collection: collection, rkey: $0, space: space) })
    }

    func enqueueDeletes(_ collection: TrackerCollection, _ rkeys: [String], space: String? = nil) {
        enqueueDeletes(collection.nsid, rkeys, space: space)
    }

    /// `enqueueBatch`: the ops of one action in one outbox write (a row's entry
    /// and its part, an area's folder and its part, an import's rows), so a
    /// pass sees all of them or none, and a part is stamped with the write it
    /// rides with. A put that would make private data public is refused, with
    /// its toast, and so is the part riding with it.
    func enqueueBatch(_ items: [BatchItem]) {
        guard let did, !items.isEmpty, mayWrite(did) else { return }
        let now = nowMs
        var ops: [OutboxOp] = []
        var starts: [String: PartStart] = [:]
        var refused: Set<String> = []
        ops.reserveCapacity(items.count)
        for item in items {
            let parent = PartBackstop.parent(of: item.collection)
            if let parent, refused.contains("\(parent.nsid)::\(item.rkey)") { continue }
            var space = item.space.flatMap { $0.isEmpty ? nil : $0 }
            var record: JSONObject?
            if item.type == .put {
                let value = item.record ?? [:]
                let dest = space ?? LeakRule.inferSpace(collection: item.collection, record: value)
                if refusePrivateLeak(item.collection, value, space: space, dest: dest, rkey: item.rkey,
                                     prior: item.prior, priorRoute: item.priorRoute) {
                    refused.insert("\(item.collection)::\(item.rkey)")
                    continue
                }
                space = dest
                record = value
            }
            let op = OutboxOp(id: ids.opId(), did: did, type: item.type, collection: item.collection, rkey: item.rkey,
                              record: record, space: space, ts: now + (item.after ? 1 : 0), base: item.base, origin: item.origin)
            if parent != nil, let start = item.start { starts[op.id] = start }
            ops.append(op)
        }
        enqueue(ops, starts: starts)
        noteForHealth(items)
    }

    /// `enqueue(op)`: built ops, queued and journaled, and a flush on its way.
    func enqueue(_ ops: [OutboxOp], starts: [String: PartStart] = [:]) {
        guard !ops.isEmpty, let did, mayWrite(did) else { return }
        unstoredAnswered = false
        saidUnstored = false
        do {
            let queued = try addStamped(ops, starts: starts)
            for op in queued { journal.write(op) }
        } catch {
            sayUnstored()
            return
        }
        // Online it is on its way whatever the disk says; if it can't be sent
        // either, the pass says so.
        if !isOnline, !outbox.store() { sayUnstored() }
        bumpPending()
        scheduleFlush()
    }

    /// A change is on this phone's screen and nowhere else.
    private func sayUnstored() {
        guard !unstoredAnswered, !saidUnstored else { return }
        saidUnstored = true
        toasts.push("Couldn’t queue an offline change.", .error)
    }

    /// Stamps the ops from what is queued now and queues them. One section:
    /// no pass can take an op between the read that stamped a write and the
    /// write.
    private func addStamped(_ ops: [OutboxOp], starts: [String: PartStart]) throws -> [OutboxOp] {
        var ops = ops
        if ops.contains(where: WriteLedger.isStamped) {
            var queued: [String: OutboxOp] = [:]
            for op in ops {
                // Its private part's too, whose stamps this one has to follow
                // even when the clock was set back since.
                let part = PartBackstop.part(of: op.collection).map {
                    OutboxOp.key(did: op.did, collection: $0.nsid, rkey: op.rkey, space: PartBackstop.personalSpace(of: op.did))
                }
                for key in [op.key, part].compactMap(\.self) { queued[key] = outbox.op(forKey: key) }
            }
            partsDropped.subtract(ledger.stamp(&ops, queued: queued, starts: starts))
        }
        try outbox.add(ops)
        return ops
    }

    /// `bumpPending`. A past copy of Apple Health's isn't a change that waits
    /// (26-health-history.md §5.4).
    func bumpPending() {
        guard let did else { return }
        sync.set(pending: outbox.pending(for: did))
    }

    /// `scheduleFlush`: sends the queue shortly, once for a burst of edits.
    func scheduleFlush() {
        guard flushTimer == nil else { return }
        flushTimer = timers.after(StoreLimits.flushDelay) { [weak self] in
            guard let self else { return }
            flushTimer = nil
            Task { await self.flush() }
        }
    }
}

// MARK: - Sending

public extension TrackerStore {
    /// Sends what is queued. While a pass is under way this waits for that one:
    /// `refresh` reads only once the writes before it have landed, so a clock
    /// just started isn't read back as absent and stopped.
    ///
    /// Past copies of Apple Health's stay queued: `sendPastCopy` sends those
    /// one at a time, and a pass waits for one that is on its way, never more.
    func flush() async {
        guard let did, mayWrite(did) else { return }
        if let drain { return await drain.task.value }
        lastDrainId += 1
        let id = lastDrainId, generation = generation, left = leftPasses[did], copy = healthSession.past.sending?.task
        let task = Task {
            // Signed out and in again: the pass left ends with the request it
            // has out, which must not reach the host after a newer write of
            // the same record.
            if let left {
                await left.value
                if generation == self.generation { leftPasses[did] = nil }
            }
            await copy?.value
            if generation == self.generation, !(await sessionStands()) {
                // Nothing is taken: the ops wait as they are for a sign-in.
                if generation == self.generation { retryLater(XRPCError.sessionEnded) }
            } else {
                await drainOutbox(did: did, generation: generation)
            }
            if drain?.id == id { drain = nil }
        }
        drain = (id, task)
        await task.value
    }
}

extension OutboxOp {
    /// `SENT_MARKED`: an entry or a folder, in any repo. Its private part's
    /// fate hangs on whether this write may have landed.
    fileprivate var isMarked: Bool { PartBackstop.part(of: collection) != nil }

    /// `partCollectionOf`: the part that rides with this write, when it is to
    /// the public repo.
    fileprivate var part: TrackerCollection? { space == nil ? PartBackstop.part(of: collection) : nil }

    /// `partOpsOf`: is this a queued write of the part riding with `write`?
    func isPart(of write: OutboxOp) -> Bool {
        guard let part = write.part else { return false }
        return collection == part.nsid && rkey == write.rkey && did == write.did
            && FieldPrivacy.isPersonalSpaceURI(space, did: did)
    }
}

/// What a pass has thrown away so far, said when it ends.
private struct Losses {
    /// Each put dropped: the tracker it wrote, nil when it wrote none.
    var dropped: [String?] = []
    /// A write would have published a space.
    var leaked = false
    /// The state shows something the host doesn't have.
    var reload = false
}

/// A copy of Apple Health's that was stopped, or replaced by hand, while the
/// drain looked at what it would be written over.
private struct CopyWithdrawn: Error {}

/// The entry a copy was to be taken out of the account for is the person's now.
private struct CopyTaken: Error {}

/// How a pass ended, for the job that sends past copies.
struct PassEnd: Sendable {
    /// The host turned a write down for good.
    var isRefused = false
    /// Something was left for a later pass.
    var isWaiting = false
    /// The answer that ended it, worth trying again.
    var error: (any Error)?
}

/// What a refusal decided about the private part riding with the write.
private enum PartFate {
    /// A newer write of the record is queued: the part waits for that one.
    case superseded
    /// No part is queued, or it stays as it is.
    case unchanged
    case dropped(OutboxOp)
    case replaced(OutboxOp, by: OutboxOp)
}

extension TrackerStore {
    /// Sends one past copy, with the private part that goes with it, by itself
    /// and with a pass's own checks (26-health-history.md §5.4). It waits for a
    /// pass under way, and one asked for meanwhile waits for it.
    ///
    /// - Returns: nil when it wasn't sent for: taken out, edited or held since,
    ///   as by a sheet that opened during the wait.
    func sendPastCopy(_ copy: OutboxOp, of trackerURI: String) async -> PassEnd? {
        guard let did, copy.did == did else { return nil }
        let generation = generation
        // A pass of an earlier session's that is still out is waited for there.
        if leftPasses[did] != nil { await flush() }
        while generation == self.generation, let drain { await drain.task.value }
        guard generation == self.generation, mayWrite(did), mayCopyPast(trackerURI), outbox.op(forKey: copy.key)?.id == copy.id,
              hasReadWaiting([copy], of: trackerURI) else { return nil }
        let pass = Task { await drainOutbox(did: did, generation: generation, only: copy) }
        healthSession.past.sending = (trackerURI, Task { _ = await pass.value })
        let end = await pass.value
        if generation == self.generation { healthSession.past.sending = nil }
        return end
    }

    /// Where the account's limit at its host stands, after any write: past
    /// copies leave a tenth of it to the person.
    func noteHostLimit(_ limit: RateLimit?) {
        if let wait = AccountDeletion.roomWait(limit) { pauseHealthPast(for: wait) }
    }
}

private extension TrackerStore {
    /// One pass over the queue, oldest first. It stops at a write worth trying
    /// again, leaving it and the rest queued.
    ///
    /// - Parameter copy: a past copy to send, it and its part alone; nil:
    ///   everything but those. Nothing is said of one while it goes.
    @discardableResult
    func drainOutbox(did: String, generation: Int, only copy: OutboxOp? = nil) async -> PassEnd {
        var end = PassEnd()
        guard generation == self.generation else { return end }
        guard isOnline else {
            sync.set(online: false)
            end.isWaiting = true
            return end
        }
        // This is the next try.
        if copy == nil { stopRetrying() }
        guard await mayStillSend(did, generation: generation), generation == self.generation, mayWrite(did) else {
            end.isWaiting = true
            return end
        }
        // The pass sends what it reads here, even an op an edit replaces
        // meanwhile, so each is marked taken: an edit over it starts a stamp
        // of its own.
        // Those left without a clear answer go last.
        let split = DrainOrder.split(outbox.ops(for: did))
        let queued = copy.map { copy in split.past.filter { $0.id == copy.id || $0.isPart(of: copy) } } ?? split.now
        let byId = Dictionary(queued.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        let last = unclearOps.compactMap { byId[$0] }, unclearIds = Set(unclearOps)
        // A copy's own pass says nothing of the others'.
        if copy == nil { unclearOps = last.map(\.id) }
        var ops = DrainOrder.order(queued.filter { !unclearIds.contains($0.id) } + last)
        for op in ops where op.isMarked { ledger.sent[op.key] = op.id }
        if copy == nil { sync.set(online: true, pending: ops.count, syncing: !ops.isEmpty) }

        var losses = Losses()
        /// Keys of parts this pass won't send.
        var skipped: Set<String> = []
        /// The ids of ops left queued for a later pass: for a load to say
        /// whether they may go, one still changing on the host, or one it gave
        /// no clear answer.
        var waiting: Set<String> = []
        /// Those of them a load lets go, which no other try does.
        var heldForLoad: Set<String> = []
        /// The last answer that said nothing.
        var heldBy: (any Error)?
        /// Answers in a row that said nothing (`isUnclear`).
        var unclear = 0
        for i in ops.indices {
            let op = ops[i]
            if skipped.contains(op.key) { continue }
            if let leak = leak(in: op) {
                try? outbox.deleteIf(key: op.key, matching: op)
                journal.flushed(op, dropped: true)
                losses.reload = true
                if leak { losses.leaked = true }
                continue
            }
            // A figure of Apple Health's goes only while its owner still says so.
            if let held = healthHold(op) {
                let parts = ops[(i + 1)...].filter { $0.isPart(of: op) }
                switch held {
                case .drop(let reason):
                    skipped.formUnion(dropHealthPut(op, reason, parts: parts))
                    losses.reload = true
                case .wait:
                    skipped.formUnion(parts.map(\.key))
                    heldForLoad.formUnion(([op] + parts).map(\.id))
                    waiting.formUnion(heldForLoad)
                    for unsent in [op] + parts where ledger.sent[unsent.key] == unsent.id { ledger.sent[unsent.key] = nil }
                    healthSession.heldForLoad = true
                }
                continue
            }
            // Once a request leaves it may land whatever comes back.
            if op.isMarked { ledger.tried[op.key] = op.id }
            do {
                // A clock's write may give way to another device's first, and a
                // change to the clock goes only over the one it was chosen for.
                let clockWrite = try await settleClock(op, generation: generation)
                guard generation == self.generation else { return end }
                switch clockWrite {
                case .toSend, .written: break
                case .waits:
                    waiting.insert(op.id)
                    continue
                case .yielded:
                    try outbox.deleteIf(key: op.key, matching: op)
                    journal.flushed(op, dropped: true)
                    losses.reload = true
                    continue
                }
                if op.isTimer, op.type == .delete { clockSent = nil }
                let isOccurrence = isOccurrencePut(op)
                var record = op.record
                if isOccurrence {
                    record = try await putMergedOccurrence(op, generation: generation)
                    if record == nil {
                        guard generation == self.generation else { return end }
                        // Nothing queued needs this one first, so the rest goes on.
                        waiting.insert(op.id)
                        continue
                    }
                } else if clockWrite == .toSend {
                    let limit = try await send(op)
                    if generation == self.generation { noteHostLimit(limit) }
                }
                guard generation == self.generation else {
                    // Another account is bound. The write landed, so its op
                    // goes, and nothing else of it touches this session.
                    try? outbox.deleteIf(key: op.key, matching: op)
                    return end
                }
                unclear = 0
                unclearOps.removeAll { $0 == op.id }
                writeLanded()
                if op.isTimer { clockSent = op.record?["startedAt"]?.stringValue }
                if op.part != nil { ledger.landed.insert(WriteLedger.tagKey(op.key, WriteLedger.sinceOf(op))) }
                try outbox.deleteIf(key: op.key, matching: op)
                journal.flushed(op)
                if op.type == .put {
                    refusedWrites.clear(op)
                    refusedChanged()
                }
                if isOccurrence, let record { occurrenceFlushed(op, written: record) }
                sync.set(pending: outbox.pending(for: did))
            } catch where generation == self.generation && error is CopyWithdrawn {
                // The next pass sees what became of it.
                unclear = 0
            } catch where generation == self.generation && (error is CopyTaken || op.isHealthCopy && isSwapRefused(error)) {
                // There is an entry under its key that isn't its to replace or
                // to take out, and that one stays.
                unclear = 0
                unclearOps.removeAll { $0 == op.id }
                skipped.formUnion(dropWritten(op, parts: ops[(i + 1)...].filter { $0.isPart(of: op) }))
                losses.reload = true
            } catch {
                guard generation == self.generation else { return end }
                noteHostLimit(XRPCError(error).limit)
                // A host that doesn't serve spaces never will for this op, and
                // holding it would hold everything queued behind it. The names
                // come as the host gave them: no SDK reads a space's answer.
                let isFinal = op.space != nil && (notImplemented(error) || XRPCError(error).code == "XRPCNotSupported")
                // No clear answer: the host may be away, or only this write
                // turned back on its way there. It waits, with the parts that
                // follow it, and the rest goes on; a few such answers in a row
                // and the pass ends, since the host is away.
                if !isFinal, isOnline, isUnclear(error) {
                    if op.isMarked { ledger.ambiguous.insert(op.id) }
                    unclearOps.removeAll { $0 == op.id }
                    unclearOps.append(op.id)
                    let parts = ops[(i + 1)...].filter { DrainOrder.partFollows($0).contains(op.key) }
                    skipped.formUnion(parts.map(\.key))
                    waiting.formUnion(([op] + parts).map(\.id))
                    unclear += 1
                    heldBy = error
                    if unclear < StoreLimits.unclearAnswers { continue }
                    return stop(ops[(i + 1)...], losses, copy: copy, error)
                }
                if !isFinal, retryable(error, online: isOnline) {
                    if op.isMarked { ledger.ambiguous.insert(op.id) }
                    return stop(ops[(i + 1)...], losses, copy: copy, error)
                }
                end.isRefused = true
                unclear = 0
                unclearOps.removeAll { $0 == op.id }
                if op.part != nil {
                    if !ledger.mayHaveLanded(op) {
                        ledger.refusedSince.insert(WriteLedger.tagKey(op.key, WriteLedger.sinceOf(op)))
                    }
                    // The parts held may no longer be the host's: none is
                    // written from them until a whole read.
                    if op.collection == TrackerCollection.folder.nsid {
                        folderPartsAt = nil
                        areaPartsTaken = [:]
                    } else {
                        partsAt = nil
                    }
                }
                let fate: PartFate
                do {
                    fate = try decideRefused(op)
                } catch {
                    return stop(ops[i...], losses, copy: copy, error)
                }
                switch fate {
                case .unchanged: break
                case .superseded:
                    skipped.formUnion(ops.lazy.filter { $0.isPart(of: op) }.map(\.key))
                case .dropped(let part):
                    losses.reload = true
                    partsDecidedAway.insert("\(part.collection)::\(part.rkey)")
                    unholdDroppedPart(part)
                    skipped.formUnion(ops.lazy.filter { $0.isPart(of: op) }.map(\.key))
                    journal.flushed(part, dropped: true)
                case .replaced(let part, let next):
                    losses.reload = true
                    partsDecidedAway.insert("\(part.collection)::\(part.rkey)")
                    if next.type == .put, let record = next.record { holdSentPart(part, record: record) }
                    journal.write(next)
                    // It goes in this pass, in its place.
                    for j in ops.indices[(i + 1)...] where ops[j].key == next.key { ops[j] = next }
                }
                journal.flushed(op, dropped: true)
                if op.type == .put {
                    losses.reload = true
                    losses.dropped.append(refusedWrites.note(op))
                    refusedChanged()
                }
            }
        }
        end.isWaiting = !waiting.isEmpty
        guard copy == nil else {
            outbox.store()
            settle(losses)
            return end
        }
        // On a full disk, or the next launch sends older versions again.
        if !outbox.store(), !waiting.isEmpty { sayUnstored() }
        let left = outbox.pending(for: did)
        sync.set(online: true, pending: left, syncing: false)
        settle(losses)
        // Queued or replaced while the pass ran; the flush it scheduled may
        // have come and only joined this one.
        // Not at once for one this pass left on purpose, which is what didn't
        // work.
        guard left > 0 else { return end }
        if DrainOrder.split(outbox.ops(for: did)).now.contains(where: { !waiting.contains($0.id) }) {
            scheduleFlush()
        } else if !waiting.isSubset(of: heldForLoad) {
            retryLater(heldBy)
        }
        return end
    }

    /// The pass ends early. The ops it never sent are no longer taken; the one
    /// it stopped at stays so, since it may have landed.
    func stop(_ unsent: ArraySlice<OutboxOp>, _ losses: Losses, copy: OutboxOp?, _ error: any Error) -> PassEnd {
        for op in unsent where ledger.sent[op.key] == op.id { ledger.sent[op.key] = nil }
        if !outbox.store(), copy == nil { sayUnstored() }
        if copy == nil { sync.set(online: isOnline, syncing: false) }
        settle(losses)
        if copy == nil { retryLater(error) }
        return PassEnd(isRefused: !losses.dropped.isEmpty, isWaiting: true, error: error)
    }

    /// Says what the pass threw away, then reads the host's copy back.
    func settle(_ losses: Losses) {
        refusedWrites.say(losses.dropped, in: toasts)
        if losses.leaked { toasts.push(StoreRefusal.privateLeak.message, .error) }
        if losses.reload {
            let generation = generation
            Task {
                guard generation == self.generation else { return }
                await load()
            }
        }
    }

    /// The last backstop, for an op queued before its writer learned the rule:
    /// nil when it may go; else true for a write that would have published a
    /// space or a private value. Such an op is dropped, never cut down to
    /// what may go: half a record is worse than the last good one.
    func leak(in op: OutboxOp) -> Bool? {
        if op.type == .put, op.space == nil, let record = op.record, LeakRule.namesSpace(record) { return true }
        if PartBackstop.parent(of: op.collection) != nil, !FieldPrivacy.isPersonalSpaceURI(op.space, did: op.did) {
            return op.type == .put
        }
        return nil
    }

    func send(_ op: OutboxOp) async throws -> RateLimit? {
        switch (op.type, op.space) {
        case (.put, let space?):
            // No swap there: what it would go over is looked at just before.
            if op.isHealthCopy, let held = try await heldNow(op), op.isNewCopy || !jsTruthy(held.value["auto"]) { throw CopyTaken() }
            return try await services.spacePutRecord(space: space, did: op.did, collection: op.collection, rkey: op.rkey,
                                                     record: op.record ?? [:])
        case (.put, nil):
            return try await services.putRecord(did: op.did, collection: op.collection, rkey: op.rkey, record: op.record ?? [:],
                                                swap: op.isHealthCopy ? try await replaced(by: op) : nil)
        case (.delete, let space?):
            try await checkTakesACopy(op)
            try await services.spaceDeleteRecord(space: space, did: op.did, collection: op.collection, rkey: op.rkey)
            return nil
        case (.delete, nil):
            try await checkTakesACopy(op)
            try await services.deleteRecord(did: op.did, collection: op.collection, rkey: op.rkey)
            return nil
        }
    }

    /// What a copy of Apple Health's may be written over, for a day may have
    /// been logged by hand, or its copy corrected, since this device last
    /// looked: nothing, or for a day's figure the copy the host has now. nil
    /// where the host gave that no cid.
    func replaced(by op: OutboxOp) async throws -> SwapRecord? {
        guard !op.isNewCopy else { return .absent }
        guard let held = try await heldNow(op), jsTruthy(held.value["auto"]) else { return .absent }
        return held.cid.flatMap { $0.isEmpty ? nil : .version($0) }
    }

    /// A pass's delete is of the copy, never of what someone made of it since.
    private func checkTakesACopy(_ op: OutboxOp) async throws {
        guard op.origin == Self.healthOrigin, op.base != nil, let held = try await heldNow(op) else { return }
        if !Self.isOnlyACopy(held) { throw CopyTaken() }
    }

    /// The entry the host has now where a copy goes or is taken out; nil for
    /// none, or where it won't say.
    private func heldNow(_ op: OutboxOp) async throws -> RepoRecord? {
        let generation = generation
        var held: RepoRecord?
        do {
            held = if let space = op.space {
                try await services.spaceGetRecord(space: space, did: op.did, collection: op.collection, rkey: op.rkey)
            } else {
                try await services.getRecord(did: op.did, collection: op.collection, rkey: op.rkey)
            }
        } catch where isRecordNotFound(error) || !retryable(error, online: isOnline) {}
        // Copying may have been stopped, or the day logged here, meanwhile.
        guard generation == self.generation, outbox.op(forKey: op.key)?.id == op.id, healthHold(op) == nil else { throw CopyWithdrawn() }
        return held
    }

    /// `decideRefused`: what the host turning `op` down for good leaves of the
    /// part riding with it, then `op` itself deleted. One section, so a run
    /// stopped part-way leaves `op` queued, to be refused and decided again.
    /// The rule is never to lose a private value: a stale part or an orphaned
    /// one is the accepted cost (`WriteLedger.refusedPartOp`).
    func decideRefused(_ op: OutboxOp) throws -> PartFate {
        var fate = PartFate.unchanged
        if let part = op.part,
           let live = outbox.op(forKey: OutboxOp.key(did: op.did, collection: part.nsid, rkey: op.rkey,
                                                     space: PartBackstop.personalSpace(of: op.did))) {
            if let current = outbox.op(forKey: op.key), current.id != op.id { return .superseded }
            switch ledger.refusedPartOp(live: live, refused: op, newId: ids.opId()) {
            case .leave: break
            case .dropLive:
                try outbox.deleteIf(key: live.key, matching: live)
                fate = .dropped(live)
            case .replace(let next):
                try outbox.add(next)
                fate = .replaced(live, by: next)
            }
        }
        try outbox.deleteIf(key: op.key, matching: op)
        return fate
    }
}

// MARK: - Refused writes

extension TrackerStore {
    /// `state.refused`, after any change to `refusedWrites`.
    func refusedChanged() {
        if refused != refusedWrites.uris { refused = refusedWrites.uris }
    }

    /// `_deletedTrackers.add(uri)` and what goes with it: a tracker deleted
    /// here is gone, not refused, whatever its last write is answered.
    func forgetRefused(_ uri: String) {
        refusedWrites.forget(uri)
        refusedChanged()
    }
}

public extension TrackerStore {
    /// Did the host refuse this tracker's last write for good this session? Its
    /// page then says it wasn't saved, not that it is gone.
    func wasRefused(_ uri: String?) -> Bool {
        uri.map(refused.contains) == true
    }

    /// A page says itself that this tracker wasn't saved, so the toast stops
    /// counting it. → whether it stands refused.
    @discardableResult func claimRefused(_ uri: String?) -> Bool {
        guard let uri else { return false }
        return refusedWrites.claim(uri, in: toasts)
    }
}
