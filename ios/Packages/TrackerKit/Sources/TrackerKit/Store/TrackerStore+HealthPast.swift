// The past of the trackers Apple Health fills in, read and copied (docs/ios/
// port/26-health-history.md §5.3, §5.4): one job for the account, idle unless
// there is work, a step for each tracker in turn. What a step asks of Apple
// Health for a workout tracker is in `TrackerStore+HealthPicks`.
//
// READING ONLY SHOWS, a year at a time, newest first, each an ordinary pass of
// its tracker. COPYING IS OF WHAT IS SHOWN: fifty at a time, each lot read again
// first, so that what was deleted in Apple Health meanwhile isn't made public.
// SENDING is one entry at a time, between everything else the queue has.
//
// NOTHING IS KEPT OF WHERE IT STANDS. How far the reading has come is in the
// overlay, how far the copying has in the consent, and what waits in the outbox:
// a relaunch goes on from there.

import Foundation

extension TrackerStore {
    /// How many are copied at a time: at most so many to take back when someone
    /// stops, and the rest of the last one's day.
    static let healthPastLot = 50
}

public extension TrackerStore {
    /// Copies none of a tracker's past while a sheet about it is open: called
    /// before `healthPast`, and let go once the sheet has closed. Holds are
    /// counted.
    func holdHealthPast(_ trackerURI: String) {
        healthSession.past.holds[trackerURI, default: 0] += 1
    }

    func releaseHealthPast(_ trackerURI: String) {
        guard let holds = healthSession.past.holds[trackerURI] else { return }
        healthSession.past.holds[trackerURI] = holds > 1 ? holds - 1 : nil
        if holds <= 1 { continueHealthPast() }
    }

    /// "Stop copying earlier days", with its toast. What is copied stays, and
    /// so does the range.
    func stopHealthPast(_ trackerURI: String) {
        guard let linked = healthLinked(trackerURI), let copy = linked.entry?.receipt?.copy else { return }
        let waiting = Set(queuedPast(of: trackerURI).map(\.rkey)), stored = Set(entries(for: trackerURI).map(\.rkey)).subtracting(waiting)
        // What it was to copy from before its range, or before its link, is
        // shown still.
        let history = linked.isWorkout ? nil : historyKept(linked), picked = picksKept(linked, losing: waiting)
        health.device.update(trackerURI) {
            $0.history = history
            $0.picked = picked
            $0.receipt?.copy = HealthPast.stopped(copy, stored: stored)
        }
        purgeHealthPast(of: trackerURI)
        healthPastRevision += 1
        toasts.push(HealthWords.pastStopped(HealthPresets.preset(of: linked.link, trackerURI: trackerURI, sport: Workout.storedSportOf(linked.tracker))))
        // Workouts taken out of the queue are read again to be shown.
        continueHealthPast()
    }
}

// MARK: - The job

extension TrackerStore {
    /// Goes on with the past, unless it is running: called when the last days
    /// have been read, once a sheet has settled something or let go of a hold,
    /// and when the host's limit has room again. A tracker that got nowhere has
    /// another try.
    func continueHealthPast() {
        healthSession.past.isCalled = true
        guard healthSession.past.task == nil, mayGoOnWithPast else { return }
        let generation = generation
        healthSession.past.task = Task {
            await runHealthPast(generation)
            guard generation == self.generation else { return }
            healthSession.past.task = nil
            healthSession.past.found = [:]
        }
    }

    /// Only in front, and never for an account being deleted.
    private var mayGoOnWithPast: Bool {
        guard let did, mayWrite(did), !health.device.isHeld else { return false }
        return health.isInFront()
    }

    /// One step for each tracker in turn, until none has one.
    private func runHealthPast(_ generation: Int) async {
        var hasStepped = true
        while hasStepped || healthSession.past.isCalled {
            hasStepped = false
            // Called while one was getting nowhere, that one has its try too.
            if healthSession.past.isCalled { healthSession.past.waiting = [] }
            healthSession.past.isCalled = false
            for uri in trackersWithPast {
                guard generation == self.generation, mayGoOnWithPast else { return }
                guard !healthSession.past.waiting.contains(uri) else { continue }
                if await healthPastStep(uri) { hasStepped = true }
                guard generation == self.generation else { return }
            }
        }
    }

    /// Those that fill in here, and whichever has a past copy queued: one that
    /// may not go any more is taken out by the gate.
    private var trackersWithPast: [String] {
        guard let did else { return [] }
        let reading = trackers.filter { health.device.entry($0.uri)?.syncHere == true }.map(\.uri)
        var seen = Set(reading)
        return reading + DrainOrder.split(outbox.ops(for: did)).past.compactMap { $0.record?["tracker"]?.stringValue }
            .filter { seen.insert($0).inserted }
    }

    /// The first step that applies: sending one copy that waits, reading,
    /// copying.
    ///
    /// - Returns: false when there was none, or it got nowhere.
    private func healthPastStep(_ uri: String) async -> Bool {
        let queued = queuedPast(of: uri)
        // What the load reads now wouldn't have it.
        if let copy = queued.first, mayCopyPast(uri), isOnline, !journal.isLoading {
            if let hasRead = await readWaiting(queued, of: uri) { return hasRead }
            return await sendPast(copy, of: uri)
        }
        guard let linked = healthLinked(uri), readsHealth(linked) else { return false }
        if followHealth(linked) {
            await syncHealth(uri, healthDueAfresh(linked, wentRows: true))
            return true
        }
        if let hasRead = linked.isWorkout ? await bringInPicked(linked) : await readPastDays(linked) { return hasRead }
        guard queued.isEmpty, mayCopyPast(uri), let now = healthLinked(uri), readsHealth(now), hasReadEntries(of: now.tracker),
              let copy = now.entry?.receipt?.copy else { return false }
        return now.isWorkout ? await copyPastWorkouts(now, copy) : await copyPastDays(now, copy)
    }

    /// It got nowhere: it has another try the next time the job is called.
    func leavePast(_ uri: String) -> Bool {
        healthSession.past.waiting.insert(uri)
        return false
    }

    /// Its copies that wait in the outbox, newest day first, so that what a
    /// stop takes out is always the oldest of them.
    func queuedPast(of uri: String) -> [OutboxOp] {
        guard let did else { return [] }
        return DrainOrder.split(outbox.ops(for: did)).past
            .filter { $0.isPastCopy && $0.record?["tracker"]?.stringValue == uri }
            .sorted { a, b in
                let first = a.day ?? "", second = b.day ?? ""
                return first == second ? Analytics.precedes(b.rkey, a.rkey) : Analytics.precedes(second, first)
            }
    }

    /// None is queued or sent while a sheet about the tracker is open, during a
    /// pause, or once the host has turned one down for good.
    func mayCopyPast(_ uri: String) -> Bool {
        healthSession.past.holds[uri] == nil && healthSession.past.pause == nil && !healthPastRefused.contains(uri)
    }

    // MARK: What waits

    /// Has Apple Health been asked, since the app was opened and since anything
    /// changed there, for what these copies are of?
    func hasReadWaiting(_ waiting: [OutboxOp], of uri: String) -> Bool {
        // Whatever isn't read here is for the gate to take out.
        guard let linked = healthLinked(uri), readsHealth(linked) else { return true }
        guard !linked.isWorkout else { return healthSession.past.given[uri]?.isSuperset(of: waiting.map(\.rkey)) == true }
        return healthSession.past.read[uri]?.isSuperset(of: waiting.compactMap(\.day)) == true
    }

    /// Reads again what waits to be sent, before the first of it goes: it may
    /// have waited for days, or through a relaunch, and what was deleted or
    /// changed in Apple Health since isn't to be made public as it was.
    ///
    /// - Returns: nil when they may go; else whether that got anywhere.
    private func readWaiting(_ waiting: [OutboxOp], of uri: String) async -> Bool? {
        guard !hasReadWaiting(waiting, of: uri), let linked = healthLinked(uri) else { return nil }
        let generation = generation, limit = linked.entry?.limitedFrom ?? ""
        // One from a day that isn't shared any more can't be.
        let hidden = Set(waiting.filter { !HealthGate.isOnOrAfter($0.day ?? "", limit) }.map(\.rkey))
        guard hidden.isEmpty else {
            purgeHealthPuts(of: uri, isDone: true) { $0.isPastCopy && hidden.contains($0.rkey) }
            return queuedPast(of: uri).contains { hidden.contains($0.rkey) } ? leavePast(uri) : true
        }
        if linked.isWorkout {
            guard await readWaitingWorkouts(waiting, linked) else { return generation == self.generation ? leavePast(uri) : false }
        } else {
            await syncHealth(uri, HealthDue(past: Set(waiting.compactMap(\.day))))
        }
        guard generation == self.generation else { return false }
        return hasReadWaiting(queuedPast(of: uri), of: uri) ? true : leavePast(uri)
    }

    /// Some days of a tracker of days or sessions were read: a copy of one of
    /// them that waits is of what is shown there now, or goes with it.
    func followWaiting(_ linked: HealthLinked, on days: Set<String>) {
        let uri = linked.tracker.uri, waiting = queuedPast(of: uri).filter { days.contains($0.day ?? "") }
        guard !waiting.isEmpty else { return }
        let shown = Dictionary((health.overlay.entriesByTracker[uri] ?? []).map { ($0.rkey, $0) }, uniquingKeysWith: { _, last in last })
        let gone = Set(waiting.lazy.map(\.rkey).filter { shown[$0] == nil })
        let changed = waiting.compactMap { op in shown[op.rkey].map { (op, Self.pastCopy(of: $0)) } }.filter { $0.record != $1.value }
        if !changed.isEmpty { keepCopies(changed.map(\.1), of: linked.tracker) }
        // A figure that comes there later is only shown (§1.7).
        if !gone.isEmpty { purgeHealthPuts(of: uri, isDone: true) { $0.isPastCopy && gone.contains($0.rkey) } }
    }

    /// A load read the account's entries. A past copy never goes over one, so
    /// what waits under the key of an entry that is there already is done with.
    func dropWritten(_ read: [String: [RepoRecord]], spacesRead: Set<String>, did: String) {
        let past = DrainOrder.split(outbox.ops(for: did)).past, waiting = past.filter(\.isPastCopy)
        guard !waiting.isEmpty else { return }
        let rkeys = Set(waiting.map(\.rkey)), entry = TrackerCollection.entry.nsid
        let there = Set(read.values.joined().lazy.filter { rkeys.contains($0.rkey) }.map {
            OutboxOp.key(did: did, collection: entry, rkey: $0.rkey, space: $0.spaceURI)
        })
        for op in waiting where there.contains(op.key) && op.space.map(spacesRead.contains) ?? true {
            dropWritten(op, parts: past.filter { $0.isPart(of: op) })
        }
        if outbox.pending(for: did) > 0 { scheduleFlush() }
    }

    /// The host has an entry under a copy's key: a day logged by hand
    /// elsewhere, another device's copy, or this one, its answer lost. Its
    /// private part goes only where that may be this one, and is a change that
    /// waits, now that it goes by itself.
    ///
    /// - Returns: the keys of the parts that don't.
    @discardableResult func dropWritten(_ op: OutboxOp, parts: [OutboxOp]) -> [String] {
        let gone = ledger.mayHaveLanded(op) ? [] : dropParts(parts)
        try? outbox.deleteIf(key: op.key, matching: op)
        journal.flushed(op, dropped: true)
        bumpPending()
        return gone
    }

    /// What is written of a row shown here, from before the consent day.
    private static func pastCopy(of row: EntryRef) -> (rkey: String, value: JSONObject) {
        var value = row.value
        value["backfill"] = true
        return (row.rkey, value)
    }

    // MARK: Reading

    /// The next slice of a tracker's days or sessions.
    ///
    /// - Returns: nil when all of its range has been read.
    private func readPastDays(_ linked: HealthLinked) async -> Bool? {
        let uri = linked.tracker.uri, first = healthFirstDay(linked), from = health.overlay.readFrom[uri], generation = generation
        guard let slice = HealthPast.slice(first: first, readFrom: from, today: healthToday, cal: clock.cal), let last = slice.last else { return nil }
        let shared = try? await firstSharedDay(linked)
        guard generation == self.generation else { return false }
        // It may have been refused: nothing counts as read until it gives a day.
        guard let shared else { return leavePast(uri) }
        guard let now = healthLinked(uri), linked.isSame(as: now), health.overlay.readFrom[uri] == from else { return true }
        if Analytics.precedes(last, shared) {
            // There is nothing earlier to ask for.
            health.overlay.setReadFrom(uri, first)
            healthPastRevision += 1
            return true
        }
        await syncHealth(uri, HealthDue(past: Set(slice)))
        guard generation == self.generation else { return false }
        healthPastRevision += 1
        return health.overlay.readFrom[uri] == from ? leavePast(uri) : true
    }

    // MARK: Copying

    /// The next lot of a tracker's days or sessions, once each is known to be in
    /// Apple Health still.
    private func copyPastDays(_ linked: HealthLinked, _ copy: CopyConsent) async -> Bool {
        let uri = linked.tracker.uri, generation = generation
        guard copy.copyPast, copy.pastCopiedAt == nil, let first = copy.pastFrom,
              publishesHealth(linked, healthFacts(linked.tracker), day: first, .copyPast) != nil else { return false }
        let lot = pastToCopy(linked, copy, limit: Self.healthPastLot), days = Set(lot.compactMap { $0.value["date"]?.stringValue })
        guard let oldest = days.min(by: Analytics.precedes) else {
            // What it was copied from may be before its range.
            healthPastCopied(uri, copy)
            return true
        }
        healthSession.past.read[uri] = nil
        await syncHealth(uri, HealthDue(past: days))
        guard generation == self.generation else { return false }
        guard mayCopyPast(uri), healthSession.past.read[uri]?.isSuperset(of: days) == true, let now = healthLinked(uri), readsHealth(now),
              linked.isSame(as: now), hasReadEntries(of: now.tracker), now.entry?.receipt?.copy == copy else { return leavePast(uri) }
        let rows = pastToCopy(now, copy, limit: .max).filter { !Analytics.precedes($0.value["date"]?.stringValue ?? "", oldest) }
        // None of them is there now, or here either: the next lot.
        guard !rows.isEmpty else { return true }
        keepCopies(rows.map(Self.pastCopy), of: now.tracker)
        // Once they are queued: what is done with is never copied again.
        health.device.update(uri) { if $0.receipt?.copy == copy { $0.receipt?.copy?.pastDone = oldest } }
        healthPastRevision += 1
        return true
    }

    /// What this device shows of a tracker that was agreed to be copied and
    /// isn't yet, newest first: `limit` of them and the rest of the last one's
    /// day.
    func pastToCopy(_ linked: HealthLinked, _ copy: CopyConsent, limit: Int) -> [EntryRef] {
        let uri = linked.tracker.uri, facts = healthFacts(linked.tracker), isWorkout = linked.isWorkout, shared = linked.entry?.limitedFrom ?? ""
        return HealthPast.toCopy(readEntries(for: uri), held: Set(entries(for: uri).map(\.rkey)),
                                 before: isWorkout ? copy.from : copy.pastDone ?? copy.from, limit: limit) { day, rkey in
            // One that reached Apple Health once the rest was copied is only
            // shown, unless it was agreed to by its key.
            guard !isWorkout || copy.pastCopiedAt == nil || copy.picked?.contains(rkey) == true else { return false }
            // One that isn't shared any more can't be read again first.
            guard HealthGate.isOnOrAfter(day, shared), copy.pastDeleted?.contains(rkey) != true else { return false }
            return publishesHealth(linked, facts, day: day, rkey: rkey, .copyPast) != nil
        }
    }

    /// How many `pastToCopy` would give. What it is worked out from is what the
    /// view of the entries is, which keeps it: ten years of days are counted
    /// again only when one of those changes, not each time a screen is drawn.
    func countPastToCopy(_ linked: HealthLinked, _ copy: CopyConsent) -> Int {
        let uri = linked.tracker.uri
        // Every one of them is only shown.
        guard !readEntries(for: uri).isEmpty, health.overlay.entriesByTracker[uri]?.isEmpty == false else { return 0 }
        if let count = lastHealthView?.toCopy[uri] { return count }
        let count = pastToCopy(linked, copy, limit: .max).count
        lastHealthView?.toCopy[uri] = count
        return count
    }

    /// Says it is done, here and in the link, unless something else was agreed
    /// since.
    func healthPastCopied(_ uri: String, _ copy: CopyConsent) {
        let now = nowIso
        guard healthLinked(uri)?.entry?.receipt?.copy == copy else { return }
        health.device.update(uri) { if $0.receipt?.copy == copy { $0.receipt?.copy?.pastCopiedAt = now } }
        healthPastRevision += 1
        guard let tracker = currentTracker(uri), var link = tracker.tracker.health else { return }
        link.backfilledAt = now
        updateTracker(tracker, ["health": .set(.object(link.raw))])
    }

    /// Takes the past copies out of the queue that no longer may go.
    func purgeHealthPast(of uri: String) {
        purgeHealthPuts(of: uri) { op in
            guard op.isPastCopy, case .drop? = self.healthHold(op) else { return false }
            return true
        }
    }

    /// Entries were deleted by hand. A day of the past that is still to be
    /// copied, or whose copy may be taken out of the queue again, may have had
    /// one of them: it isn't copied another time (§4.5).
    func keepDeleted(_ rkeys: Set<String>) {
        guard let did, !rkeys.isEmpty else { return }
        for (uri, entry) in health.device.state.trackers where HealthDeviceState.isOwn(uri, did) {
            guard let copy = entry.receipt?.copy, copy.sport == nil, copy.copyPast, copy.pastCopiedAt == nil else { continue }
            let gone = Set((health.overlay.entriesByTracker[uri] ?? []).lazy.map(\.rkey).filter(rkeys.contains))
            guard !gone.isEmpty else { continue }
            health.device.update(uri) { $0.receipt?.copy?.pastDeleted = gone.union(copy.pastDeleted ?? []) }
        }
    }

    // MARK: Sending

    private func sendPast(_ copy: OutboxOp, of uri: String) async -> Bool {
        // What was agreed to may be less than when it was queued: all of those
        // go at once.
        if case .drop? = healthHold(copy) {
            purgeHealthPast(of: uri)
            return outbox.op(forKey: copy.key)?.id == copy.id ? leavePast(uri) : true
        }
        let generation = generation
        // The tracker itself goes before anything of it.
        let key = currentTracker(uri).map { OutboxOp.key(did: copy.did, collection: $0.collection, rkey: $0.rkey, space: $0.spaceURI) }
        if let key, outbox.op(forKey: key) != nil {
            await flush()
            guard generation == self.generation else { return false }
            guard outbox.op(forKey: key) == nil else { return leavePast(uri) }
        }
        let end = await sendPastCopy(copy, of: uri)
        guard generation == self.generation else { return false }
        guard let end else { return true }
        if end.isRefused {
            healthPastRefused.insert(uri)
            healthPastRevision += 1
        }
        if let error = end.error.map(XRPCError.init), error.status == 429 {
            healthSession.past.limited += 1
            pauseHealthPast(for: AccountDeletion.limitWait(error.retryAfter, times: healthSession.past.limited))
        } else if !end.isWaiting {
            healthSession.past.limited = 0
        }
        healthPastRevision += 1
        return end.isWaiting ? leavePast(uri) : true
    }

    /// No past copy goes for so many seconds. A longer pause stands.
    func pauseHealthPast(for seconds: Int) {
        let ends = timers.now + .seconds(seconds)
        if let pause = healthSession.past.pause {
            guard pause.ends < ends else { return }
            pause.timer.cancel()
        }
        let timer = timers.after(.seconds(seconds)) { [weak self] in
            guard let self else { return }
            healthSession.past.pause = nil
            healthPastRevision += 1
            continueHealthPast()
        }
        healthPastRevision += 1
        healthSession.past.pause = (clock.now().addingTimeInterval(TimeInterval(seconds)), ends, timer)
    }
}
