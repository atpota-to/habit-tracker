// How far back Apple Health fills this account's trackers in (docs/ios/port/
// 26-health-history.md §5.3, §6.1): what the "How far back?" step is asked
// with, and the past being read and copied.
//
// THE CONTRACT FIRST (§6.1). Nothing is asked here, and no past is read or
// copied by it yet: `applyHealth`'s first read and `copyHealthPast` do what they
// did.

import Foundation

public extension TrackerStore {
    /// What the step opens with; nil when Apple Health couldn't be asked, or
    /// didn't answer in three seconds. `first` is nil when it shares nothing
    /// before the start.
    func healthPast(_ choice: HealthChoice, for tracker: TrackerRef) async -> HealthPastStep? {
        guard let preset = HealthPresets.preset(choice.preset), let source = health.source else { return nil }
        let cal = clock.cal, today = cal.dayKey(clock.now()), at = healthStanding(tracker)
        let sport = preset.sport.flatMap(SportID.init(rawValue:))
        do {
            let first = try await source.firstDay(metric: preset.metric, sport: sport, cal: cal)
            let limit = await askHealth(read: [preset.metric], save: []).limitedFrom
            let was: HealthPastStep.Was? = at.isUsedHere ? .init(
                firstDay: at.entry?.history?.firstDay ?? today, picked: at.entry?.picked ?? [], stored: [],
                copiedDays: entries(for: tracker.uri).filter { jsTruthy($0.value["auto"]) }.compactMap(\.entry.date),
                shownDays: readEntries(for: tracker.uri).filter { jsTruthy($0.value["auto"]) }.compactMap(\.entry.date).filter { $0 < today }) : nil
            return HealthPastStep(start: today, first: first.flatMap { $0 < today ? $0 : nil }, limitedFrom: limit, sport: preset.sport, was: was, today: today, cal: cal)
        } catch { return nil }
    }

    /// The workouts from before the start; nil when they couldn't be read.
    func healthPastWorkouts(for tracker: TrackerRef) async -> [HealthPastWorkout]? {
        guard let source = health.source, let sport = tracker.tracker.sport else { return nil }
        let cal = clock.cal, now = clock.now(), today = cal.dayKey(now)
        guard let found = try? await source.workouts(sport: sport, since: .distantPast, until: cal.startOfDay(now), cal: cal) else { return nil }
        let words = DateWords(locale: clock.locale, cal: cal)
        return HealthPast.workouts(found, tracker: tracker, start: today, rows: entries(for: tracker.uri), held: heldEntryRkeys, ledger: .init(),
                                   picked: [], trackerNames: [:], now: now, dates: Dates(cal: cal, words: words), viewer: unitsViewer)
    }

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

    /// "Stop copying earlier days", with its toast.
    func stopHealthPast(_ trackerURI: String) {}
}

// MARK: - The job

extension TrackerStore {
    /// Goes on with the past, unless it is running: called when the last days
    /// have been read, once a sheet has settled something or let go of a hold,
    /// and when the host's limit has room again. A tracker that got nowhere has
    /// another try.
    func continueHealthPast() {
        healthSession.past.waiting = []
        healthSession.past.isCalled = true
        guard healthSession.past.task == nil, mayGoOnWithPast else { return }
        let generation = generation
        healthSession.past.task = Task {
            await runHealthPast(generation)
            if generation == self.generation { healthSession.past.task = nil }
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
        if let copy = queuedPast(of: uri).first {
            guard mayCopyPast(uri) else { return false }
            return await sendPast(copy, of: uri)
        }
        return false
    }

    /// Its copies that wait in the outbox, newest day first, so that what a
    /// stop takes out is always the oldest of them.
    private func queuedPast(of uri: String) -> [OutboxOp] {
        guard let did else { return [] }
        return DrainOrder.split(outbox.ops(for: did)).past
            .filter { $0.isPastCopy && $0.record?["tracker"]?.stringValue == uri }
            .sorted { a, b in
                let first = a.record?["date"]?.stringValue ?? "", second = b.record?["date"]?.stringValue ?? ""
                return first == second ? Analytics.precedes(b.rkey, a.rkey) : Analytics.precedes(second, first)
            }
    }

    /// None is queued or sent while a sheet about the tracker is open, during a
    /// pause, or once the host has turned one down for good.
    private func mayCopyPast(_ uri: String) -> Bool {
        healthSession.past.holds[uri] == nil && healthSession.past.pause == nil && !healthPastRefused.contains(uri)
    }

    // MARK: Sending

    private func sendPast(_ copy: OutboxOp, of uri: String) async -> Bool {
        // What the load reads now wouldn't have it.
        guard isOnline, !journal.isLoading else { return false }
        // What was agreed to may be less than when it was queued: all of those
        // go at once.
        if case .drop? = healthHold(copy) {
            purgeHealthPuts(of: uri, held: true)
            guard outbox.op(forKey: copy.key)?.id == copy.id else { return true }
            healthSession.past.waiting.insert(uri)
            return false
        }
        let generation = generation
        // The tracker itself goes before anything of it.
        let key = currentTracker(uri).map { OutboxOp.key(did: copy.did, collection: $0.collection, rkey: $0.rkey, space: $0.spaceURI) }
        if let key, outbox.op(forKey: key) != nil {
            await flush()
            guard generation == self.generation else { return false }
            guard outbox.op(forKey: key) == nil else {
                healthSession.past.waiting.insert(uri)
                return false
            }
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
        if end.isWaiting { healthSession.past.waiting.insert(uri) }
        return !end.isWaiting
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
