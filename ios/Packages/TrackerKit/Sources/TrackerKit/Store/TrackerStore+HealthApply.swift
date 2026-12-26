// What the Apple Health sheet settles on, done (docs/ios/port/
// 25-health-opt-in.md §9.5 steps 4, 5, 7 and 9; C-47, C-88, C-210, C-216).
//
// THE CONSENT GOES FIRST. It is on this device's disk before the tracker's
// record says that anything is copied, and nothing is turned on when it can't
// be: a copy must never rest on an agreement a relaunch would lose. What is
// turned off is never held up by that.
//
// STOPPING REACHES THE QUEUE. What was queued under an agreement that no
// longer holds is taken out of it, and the drain asks the gate again before
// each one it sends.

import Foundation

public extension TrackerStore {
    /// Does what the sheet settled on. The sheet says that it did; what comes
    /// later (samples removed) or goes wrong is said here.
    ///
    /// - Returns: false when it couldn't be kept on this device, and then
    ///   nothing was turned on.
    @discardableResult
    func applyHealth(_ change: HealthApply, to trackerURI: String) -> Bool {
        guard !noAccount, let tracker = currentTracker(trackerURI) else { return false }
        let before = healthLinked(tracker)
        let held = before?.source == change.linkIn || change.keepsRecord ? before?.link : nil
        let link = change.keepsRecord ? before?.link : HealthLink(settling: change, on: tracker, over: held, now: nowIso)
        guard keepHealth(change, link, of: tracker, before) else {
            toasts.push(HealthWords.notKept(health.word), .error)
            return false
        }
        // Before the link goes, which says what was copied and saved.
        let copied = change.deleteCopied ? copiedFromHealth(tracker) : []
        if !change.keepsRecord { putHealthLink(change.choice == nil || change.linkIn == .device ? nil : link, on: tracker) }

        let after = healthLinked(tracker.uri), isSameType = after?.link.metric == before?.link.metric
        let readsHere = after?.reads == true && after?.entry?.syncHere == true
        if before?.reads == true, !readsHere || !isSameType || change.stopCopying {
            purgeHealthPuts(of: tracker.uri)
        } else {
            purgeHealthPast(of: tracker.uri)
        }
        var wentRows = false
        if !readsHere || !isSameType {
            health.overlay.forget(trackerURI: tracker.uri)
            healthSession.past.forget(tracker.uri)
        } else if let after {
            wentRows = keepRange(change, after)
        }
        deleteCopied(copied, of: tracker)
        health.ledger.uncopied(Set(copied.map(\.rkey)), from: tracker.uri)
        if !readsHere || !isSameType { health.ledger.remove(tracker.uri) }
        if change.removeSaved, let before { removeSavedToHealth([before]) }
        guard after != nil else { return true }
        let generation = generation
        Task {
            guard generation == self.generation else { return }
            if readsHere, let linked = healthLinked(tracker.uri) { await syncHealth(tracker.uri, healthDueAfresh(linked, wentRows: wentRows)) }
            guard generation == self.generation else { return }
            continueHealthPast()
            saveRecentToHealth()
        }
        return true
    }

    /// Stop everything (25 §6): every tracker of this account whose link this
    /// device knows uses Apple Health no more, here and wherever its record is
    /// read. A link only another device keeps isn't known here, and stays.
    func stopHealthEverywhere(deleteCopied: Bool, removeSaved: Bool) {
        let linked = healthTrackers.compactMap(healthLinked)
        for one in linked {
            applyHealth(HealthApply(choice: nil, linkIn: one.source, stopCopying: true, deleteCopied: deleteCopied), to: one.tracker.uri)
        }
        // One whose space didn't load has no record here to write, but this
        // device reads and saves for it no more either.
        if let did {
            health.device.removeAll(did: did)
            health.overlay.removeAll(did: did)
        }
        // Said once, for all of them.
        if removeSaved { removeSavedToHealth(linked.filter(\.saves)) }
    }

    /// Takes out what this app saved to Apple Health from a tracker that is
    /// about to be deleted (25 §7).
    func removeSavedToHealth(from trackerURI: String) {
        guard !noAccount, let linked = healthLinked(trackerURI), linked.saves else { return }
        removeSavedToHealth([linked])
    }
}

extension TrackerStore {
    // MARK: On this device

    /// This device's side of it: what it syncs, a link that never leaves it,
    /// and what was agreed. False when something was to be turned on and it
    /// isn't on disk.
    private func keepHealth(_ change: HealthApply, _ link: HealthLink?, of tracker: RepoRecord, _ before: HealthLinked?) -> Bool {
        let uri = tracker.uri
        guard change.choice != nil, let link else {
            if health.device.entry(uri) != nil { health.device.remove(uri) }
            return true
        }
        let isLocal = change.linkIn == .device, isSaveTaken = isSaveTaken(link), isWorkout = Workout.isWorkout(tracker)
        let reads = link.direction == .read || link.direction == .both, isFilledIn = before?.reads == true
        let today = healthToday, cal = clock.cal, kept = before.map(historyKept)
        // Stopped, what waits isn't copied, and what was may be taken back.
        let losing = change.stopCopying ? Set(queuedPast(of: uri).map(\.rkey) + (change.deleteCopied ? health.ledger.entry(uri).copied : [])) : []
        let keptPicks = change.stopCopying ? before.flatMap { picksKept($0, losing: losing) } : before?.entry?.picked
        let write: (inout HealthDeviceEntry) -> Void = { entry in
            let isSameType = entry.metric == link.metric
            // Before its receipt is replaced, which says when an entry of an
            // earlier version was first read (26 §2.2).
            if !reads {
                entry.history = nil
                entry.picked = nil
            } else if !isFilledIn || !entry.syncHere || !isSameType {
                entry.history = isWorkout ? nil : .standard(today: today, cal: cal)
                entry.picked = nil
            } else if isWorkout {
                entry.picked = keptPicks
            } else {
                entry.history = change.stopCopying ? kept : HealthPast.history(of: entry, linkedAt: before?.link.linkedAt, today: today, cal: cal)
            }
            entry.syncHere = true
            entry.metric = link.metric
            entry.savesHere = isSaveTaken
            entry.localLink = isLocal ? link.raw : nil
            // One for another type is none.
            var copy = change.stopCopying || !isSameType ? nil : entry.receipt?.copy
            if let consent = change.consent { copy = consent }
            if let past = change.past, reads {
                switch past {
                case .days(let history): entry.history = history
                case .workouts(let picked): entry.picked = picked.isEmpty ? nil : picked
                }
                copy = copy.map { HealthPast.cut($0, to: past) }
            }
            if var asked = change.receiptRequest {
                asked.copy = copy
                entry.receipt = asked
                entry.limitedFrom = change.limitedFrom
            } else {
                if !isSameType { entry.limitedFrom = nil }
                if let first = change.limitedFrom { entry.limitedFrom = first }
                if entry.receipt == nil, let copy { entry.receipt = HealthReceipt(wordsVersion: copy.wordsVersion) }
                entry.receipt?.copy = copy
            }
        }
        let after = HealthLinked(tracker: tracker, link: link, source: change.linkIn, entry: nil)
        let turnsOn = before?.entry?.syncHere != true || change.consent != nil || before?.link.metric != link.metric
            || after.reads && before?.reads != true || after.saves && before?.saves != true
        if turnsOn { return health.device.updateOnDisk(uri, write) }
        health.device.update(uri, write)
        return true
    }

    /// Takes out of what this device shows what is outside the range just
    /// settled (26 §6.1). A day typed through Apple Health is read again, being
    /// the person's own whatever the range is.
    ///
    /// - Returns: whether any row went.
    private func keepRange(_ change: HealthApply, _ linked: HealthLinked) -> Bool {
        let uri = linked.tracker.uri, overlay = health.overlay, first = healthFirstDay(linked)
        func isInRange(_ row: EntryRef) -> Bool { !Analytics.precedes(row.value["date"]?.stringValue ?? "", first) }
        guard linked.isWorkout else {
            guard change.past != nil else { return false }
            if let from = overlay.readFrom[uri], Analytics.precedes(from, first) { overlay.setReadFrom(uri, first) }
            return overlay.keepRows(of: uri, where: isInRange)
        }
        guard change.past != nil || change.receiptRequest != nil else { return false }
        healthSession.past.found[uri] = nil
        healthSession.past.unanswered[uri] = nil
        // Asked again, Apple Health may share a column or a route that it
        // didn't: those from before the window are brought in once more.
        let picked = change.receiptRequest == nil ? linked.entry?.picked ?? [] : []
        return overlay.keepRows(of: uri) { isInRange($0) || picked.contains($0.rkey) }
    }

    // MARK: In the record

    private func putHealthLink(_ link: HealthLink?, on tracker: RepoRecord) {
        guard tracker.value["health"] != link.map({ .object($0.raw) }) else { return }
        updateTracker(tracker, ["health": link.map { .set(.object($0.raw)) } ?? .remove])
    }

    // MARK: Stopping

    /// Takes its queued copies out of the queue, each with its private part.
    /// One the drain has already sent can't be called back.
    ///
    /// - Parameter isMeant: which of them; nil: all.
    func purgeHealthPuts(of uri: String, where isMeant: ((OutboxOp) -> Bool)? = nil) {
        guard let did else { return }
        // Of one that is gone, only what the pass queued.
        let isWorkout = currentTracker(uri).map(Workout.isWorkout) ?? true, queued = outbox.ops(for: did)
        let puts = queued.filter { op in
            guard isHealthPut(op, isWorkout: isWorkout), op.record?["tracker"]?.stringValue == uri else { return false }
            return isMeant?(op) ?? true
        }
        guard !puts.isEmpty else { return }
        let parts = queued.filter { op in puts.contains { op.isPart(of: $0) } }
        let gone = Set((puts + parts).map(\.id))
        do {
            try outbox.removeQueued { gone.contains($0.id) }
        } catch {
            // The drain asks the gate before it sends any of them.
            return health.log(.warning, "health: queued copies not removed")
        }
        for op in puts { journal.flushed(op, dropped: true) }
        for part in parts { dropHeldPart(part) }
        health.ledger.uncopied(Set(puts.map(\.rkey)), from: uri)
        pastTakenOut(puts, of: uri)
        // A past copy was never anything but new, so without it there is no row.
        let past = Set(puts.filter(\.isPastCopy).map(\.rkey))
        if !past.isEmpty {
            dropEntries(of: uri) { past.contains($0.rkey) }
            persist()
        }
        bumpPending()
        health.log(.info, "health: \(puts.count) queued copies removed")
        reloadSoon()
    }

    /// Past copies taken out of the queue unsent weren't made after all: their
    /// days may be copied again, and those done with begin after them (26
    /// §4.5). A workout's key in the ledger says the same.
    private func pastTakenOut(_ puts: [OutboxOp], of uri: String) {
        let days = puts.filter(\.isPastCopy).compactMap { $0.record?["date"]?.stringValue }, cal = clock.cal
        guard !days.isEmpty, let copy = health.device.entry(uri)?.receipt?.copy else { return }
        let left = HealthPast.unsent(copy, days, cal: cal)
        if left != copy { health.device.update(uri) { $0.receipt?.copy = left } }
    }

    /// The private part of a write that isn't sent: this device's copy of it
    /// says no more what the host has.
    private func dropHeldPart(_ part: OutboxOp) {
        journal.flushed(part, dropped: true)
        partsDecidedAway.insert("\(part.collection)::\(part.rkey)")
        unholdDroppedPart(part)
    }

    /// The state shows what the host doesn't have.
    private func reloadSoon() {
        let generation = generation
        Task {
            guard generation == self.generation else { return }
            await load()
        }
    }

    /// The stored entries that came from Apple Health; a workout tracker's are
    /// the ones this device copied, since a file's rows are `auto` too.
    func copiedFromHealth(_ tracker: RepoRecord) -> [RepoRecord] {
        let rows = entries(for: tracker.uri)
        guard Workout.isWorkout(tracker) else { return rows.filter { jsTruthy($0.value["auto"]) } }
        let copied = Set(health.ledger.entry(tracker.uri).copied)
        return rows.filter { copied.contains($0.rkey) }
    }

    private func deleteCopied(_ copied: [RepoRecord], of tracker: RepoRecord) {
        guard !copied.isEmpty else { return }
        // A row's private part goes with it.
        if tracker.substrate == .dataset { return copied.forEach { deleteRow(tracker, entry: $0) } }
        let gone = Set(copied.map(\.rkey))
        dropEntries(of: tracker.uri) { gone.contains($0.rkey) }
        if tracker.substrate == .time { findTimerConflicts() }
        persist()
        enqueueBatch(copied.map {
            BatchItem(type: .delete, collection: TrackerCollection.entry.nsid, rkey: $0.rkey, space: tracker.spaceURI,
                      origin: Self.healthOrigin)
        })
    }

    // MARK: The drain asks again

    /// What the drain does with a queued copy that it may not send now.
    enum HealthHold: Equatable {
        /// Never: it is dropped.
        case drop(HoldReason)
        /// Its tracker hasn't been read yet, which says nothing about it.
        case wait
    }

    /// Is this a figure copied from Apple Health? On a workout tracker a file's
    /// rows and an edited one are `auto` too, so only what the pass queued is.
    private func isHealthPut(_ op: OutboxOp, isWorkout: Bool) -> Bool {
        guard op.type == .put, op.collection == TrackerCollection.entry.nsid, let record = op.record, jsTruthy(record["auto"]) else { return false }
        return !isWorkout || op.origin == Self.healthOrigin
    }

    /// The gate's answer for a queued write as things are now; nil when it may
    /// go. Deletes always may.
    func healthHold(_ op: OutboxOp) -> HealthHold? {
        guard op.type == .put, op.collection == TrackerCollection.entry.nsid, let record = op.record, jsTruthy(record["auto"]),
              let uri = record["tracker"]?.stringValue else { return nil }
        let isOurs = op.origin == Self.healthOrigin
        guard let tracker = currentTracker(uri) else {
            guard isOurs else { return nil }
            return trackersReady ? .drop(.notLinked) : .wait
        }
        guard isHealthPut(op, isWorkout: Workout.isWorkout(tracker)) else { return nil }
        guard let linked = healthLinked(tracker) else { return isOurs ? .drop(.notLinked) : nil }
        // Its own connection's, on a tracker whose link only saves.
        guard isOurs || linked.reads else { return nil }
        let decision = HealthGate.publish(link: linked.link, source: linked.source, entry: linked.entry, tracker: healthFacts(tracker),
                                          day: record["date"]?.stringValue ?? "", mode: jsTruthy(record["backfill"]) ? .copyPast : .forward,
                                          rkey: op.rkey, flags: health.flags)
        if case .hold(let reason) = decision { return .drop(reason) }
        return isWithinSettings(op, of: tracker) ? nil : .drop(.widened)
    }

    /// Whether a queued copy of a workout goes no further than its tracker says
    /// now. A column turned off or made private while it waited, or the routes,
    /// takes it back, and the next pass copies it as the settings are.
    private func isWithinSettings(_ op: OutboxOp, of tracker: RepoRecord) -> Bool {
        guard let now = HealthCopyScope.of(tracker: tracker) else { return true }
        let copied = HealthCopyScope.copied(sport: Workout.storedSportOf(tracker) ?? "")
        func columns(_ record: JSONObject?) -> [String] {
            let held = Set((record?["fields"]?.arrayValue ?? []).compactMap { $0.objectValue?["key"]?.stringValue })
            return copied.filter(held.contains)
        }
        let part = op.space == nil ? privatePartSpace.flatMap {
            outbox.op(forKey: OutboxOp.key(did: op.did, collection: TrackerCollection.entryPart.nsid, rkey: op.rkey, space: $0))?.record
        } : nil
        let route: HealthCopyRoute = jsTruthy(op.record?["route"]) ? .entry : jsTruthy(part?["route"]) ? .part : .off
        return now.covers(HealthCopyScope(entry: columns(op.record), part: columns(part), route: route))
    }

    /// Drops a copy the drain may no longer send, and its private part.
    ///
    /// - Returns: the keys of the parts dropped.
    func dropHealthPut(_ op: OutboxOp, _ reason: HoldReason, parts: [OutboxOp]) -> [String] {
        // An edit since, or a stop, has taken it out already.
        guard outbox.op(forKey: op.key)?.id == op.id else { return parts.map(\.key) }
        health.log(.info, "health: a queued copy dropped (\(reason.rawValue))")
        for part in parts {
            try? outbox.deleteIf(key: part.key, matching: part)
            dropHeldPart(part)
        }
        try? outbox.deleteIf(key: op.key, matching: op)
        journal.flushed(op, dropped: true)
        if let uri = op.record?["tracker"]?.stringValue {
            health.ledger.uncopied([op.rkey], from: uri)
            pastTakenOut([op], of: uri)
        }
        return parts.map(\.key)
    }

    // MARK: What was saved to Apple Health

    /// Takes out all of it, and says once how that went. They were the links
    /// before that saved it.
    private func removeSavedToHealth(_ linked: [HealthLinked]) {
        guard let source = health.source, !linked.isEmpty else { return }
        let generation = generation, uris = linked.map(\.tracker.uri)
        for uri in uris { healthSession.unsaved[uri] = nil }
        let saving = healthSession.saving, typing = uris.compactMap { healthSession.typing[$0] }
        Task {
            // One being saved now, logged or typed, is one more to take out.
            await saving?.value
            for task in typing { await task.value }
            var count = 0, failed = false
            for one in linked {
                do {
                    count += try await source.deleteAll(savedFor: one.tracker, link: one.link)
                } catch {
                    failed = true
                }
            }
            guard generation == self.generation else { return }
            if count > 0 { toasts.push(JSText.trim(HealthWords.removedSamples(count, locale: clock.locale)), .success) }
            if failed { toasts.push(HealthWords.removeFailed, .error) }
        }
    }

    /// An account leaves this device, or is forgotten here (C-47, C-216).
    public func forgetHealth(did: String) {
        health.device.removeAll(did: did)
        health.overlay.removeAll(did: did)
        health.ledger.removeAll(did: did)
        // Figures of its past that wait to be copied are as much of it, and
        // nobody was told that they wait.
        let past = Set(DrainOrder.split(outbox.ops(for: did)).past.map(\.id))
        _ = try? outbox.removeQueued { past.contains($0.id) }
    }

    /// The same for an account whose data was deleted
    /// (docs/design/account-deletion.md §8.2); whether it is gone from the
    /// disk. `isAlone`: no other account is on this device.
    public func eraseHealth(did: String, isAlone: Bool) -> Bool {
        let went = [health.device.eraseAll(did: did, isAlone: isAlone), health.overlay.eraseAll(did: did),
                    health.ledger.eraseAll(did: did, isAlone: isAlone)]
        return !went.contains(false)
    }
}
