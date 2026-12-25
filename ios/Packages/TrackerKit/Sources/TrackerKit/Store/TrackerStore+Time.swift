// Time sessions and the one running clock (docs/ios/port/02-store.md §2.8,
// §2.12, vectors §5.16, §5.17; `src/state/trackerStore.js#addTimeEntry` to
// `#resolveTimerConflict`).
//
// A session is an entry like any other, many a day, whose value is its length
// in whole seconds. The clock is one for the account: the `…timer/self` record,
// put when it starts and deleted when it stops, so another device can go on
// with it. A clock on a tracker in a space never writes that public record
// (it would name the space): it lives on this device alone.

import Foundation

public extension TrackerStore {
    /// Logs a session: one a clock timed, or one added by hand. It belongs
    /// whole to the local day it started on.
    @discardableResult
    func addTimeEntry(_ tracker: RepoRecord, startedAt: String, endedAt: String, category: String? = nil,
                      note: String? = nil, durationSeconds: Double? = nil) -> OkResult {
        guard did != nil, tracker.substrate == .time else { return OkResult(ok: false) }
        if refuseArchived(tracker) { return OkResult(ok: false, refusal: .archived) }
        if let refusal = refuseFilledIn(tracker) { return OkResult(ok: false, refusal: refusal) }
        return logSession(tracker, startedAt: startedAt, endedAt: endedAt, category: category, note: note,
                          durationSeconds: durationSeconds)
    }

    /// Edits a session in place. A new start or end recomputes its length and
    /// its day; a category or a note given blank, or as `nil`, is taken out.
    @discardableResult
    func editTimeEntry(_ tracker: RepoRecord, entry: RepoRecord, startedAt: String? = nil, endedAt: String? = nil,
                       category: String?? = .none, note: String?? = .none) -> OkResult {
        guard did != nil, !entry.rkey.isEmpty, let entry = heldEntry(entry, of: tracker.uri) else { return OkResult(ok: false) }
        var value = entry.value
        if startedAt != nil || endedAt != nil {
            func held(_ keys: String...) -> String { jsString(keys.compactMap { value[$0] }.first { jsTruthy($0) }) }
            guard let times = SessionTimes(startedAt ?? held("startedAt", "createdAt"),
                                           endedAt ?? held("endedAt", "startedAt", "createdAt"), cal: clock.cal)
            else { return OkResult(ok: false) }
            times.write(to: &value)
        }
        if let category { value["choice"] = JSONValue.trimmed(category) }
        if let note { value["note"] = JSONValue.trimmed(note) }
        changeEntry(entry.rkey, of: tracker.uri) { $0.value = value }
        // A new start or end can settle a double stop.
        findTimerConflicts()
        persist()
        enqueuePut(.entry, entry.rkey, value)
        return OkResult(ok: true)
    }

    func deleteTimeEntry(_ tracker: RepoRecord, entry: RepoRecord) {
        guard did != nil, !entry.rkey.isEmpty, heldEntry(entry, of: tracker.uri) != nil else { return }
        dropEntries(of: tracker.uri) { $0.rkey == entry.rkey }
        findTimerConflicts()
        persist()
        enqueueDelete(.entry, entry.rkey, space: tracker.spaceURI)
    }

    /// Keeps one session of a double stop and deletes the others. With `keep`
    /// gone already nothing is deleted, so the last one left is never the one
    /// dropped.
    @discardableResult
    func resolveTimerConflict(trackerUri: String, drop rkeys: [String], keep: String? = nil) -> OkResult {
        guard let tracker = currentTracker(trackerUri) else { return OkResult(ok: false) }
        if let keep, !keep.isEmpty, entry(keep, of: trackerUri) == nil {
            findTimerConflicts()
            return OkResult(ok: false)
        }
        for rkey in rkeys {
            if let entry = entry(rkey, of: trackerUri) { deleteTimeEntry(tracker, entry: entry) }
        }
        findTimerConflicts()
        return OkResult(ok: true)
    }
}

// MARK: - The clock

public extension TrackerStore {
    /// Starts the clock on a tracker, stopping and logging the one that runs.
    /// One that couldn't be logged (its tracker is archived, or hasn't loaded)
    /// goes on instead, and this one doesn't start.
    ///
    /// - Parameter at: when it was started, for one asked for while the app
    ///   was closed; nil: now. Before the clock that runs began, it is a clock
    ///   that ended there: its session is logged and that one goes on, as when
    ///   a load finds two (`ClockResolution`).
    /// - Returns: what stopping the other said; nil when none ran, or when it
    ///   had nothing to log.
    @discardableResult
    func startClock(_ tracker: RepoRecord, category: String? = nil, note: String? = nil, at: Date? = nil) -> OkResult? {
        guard did != nil, !tracker.uri.isEmpty else { return nil }
        if let refusal = refuseFilledIn(tracker) { return OkResult(ok: false, refusal: refusal) }
        let next = RunningClock(trackerUri: tracker.uri, startedAt: ISOTime.string(at ?? clock.now()), category: category,
                                note: note)
        if let running = runningTimer, began(running, after: at) {
            commitClock(next, endedAt: running.startedAt)
            return nil
        }
        let prior = stopClock(at: at)
        guard runningTimer == nil else { return prior }
        run(next)
        return prior
    }

    /// Stops the clock and logs its session. A clock under a second logs
    /// nothing. One whose tracker is archived, or hasn't loaded, goes on, and a
    /// toast says why; one whose tracker is gone for good is let go.
    ///
    /// - Parameter at: when it was stopped; nil: now. Before the clock that
    ///   runs began, it was another that was stopped, and this one goes on.
    /// - Returns: nil when nothing was logged and nothing went wrong with it.
    @discardableResult
    func stopClock(at: Date? = nil) -> OkResult? {
        // A stop never runs inside another, whatever logging one sets off.
        guard !isStoppingClock, let running = runningTimer, !began(running, after: at) else { return nil }
        isStoppingClock = true
        defer { isStoppingClock = false }
        let end = at ?? clock.now()
        if let start = JSDate.parseMs(running.startedAt, cal: clock.cal),
           jsRound((Double(JSEpoch.ms(end)) - start) / 1000) < 1 {
            endClock()
            return nil
        }
        guard let tracker = currentTracker(running.trackerUri) else {
            settleGoneTracker(of: running)
            return nil
        }
        if tracker.tracker.isArchived {
            // Logging it would be refused and the time lost: it can be stopped
            // once the tracker is back.
            sayClock(.clockArchived)
            return nil
        }
        // One that ran before its tracker began to fill in is logged all the same.
        let result = logSession(tracker, startedAt: running.startedAt, endedAt: ISOTime.string(end),
                                category: running.category, note: running.note)
        if result.ok { endClock() }
        return result
    }

    /// Abandons the clock: nothing is logged.
    func cancelClock() {
        guard runningTimer != nil else { return }
        endClock()
    }

    /// Puts back a clock `startClock` stopped, as it was: the check-in's Undo.
    /// Only while none runs.
    @discardableResult
    func restoreClock(_ running: RunningClock) -> OkResult {
        guard did != nil, runningTimer == nil, !running.trackerUri.isEmpty,
              JSDate.parseMs(running.startedAt, cal: clock.cal) != nil else { return OkResult(ok: false) }
        run(running)
        return OkResult(ok: true)
    }

    /// The running clock's category, on every device.
    func setClockCategory(_ category: String?) {
        guard var running = runningTimer else { return }
        running.category = category
        run(running)
    }

    /// The running clock's note.
    func setClockNote(_ note: String?) {
        guard var running = runningTimer else { return }
        running.note = note
        run(running)
    }

    /// Signing out forgets this device, the only place a clock on a space
    /// tracker lives, so its session is logged first.
    ///
    /// - Returns: false when one is still running (its tracker hasn't loaded,
    ///   or is archived), so that the screen can ask before it is lost.
    func settleLocalClock() -> Bool {
        guard isLocalClock() else { return true }
        stopClock()
        return !isLocalClock()
    }
}

extension TrackerStore {
    /// `addTimeEntry`, once the tracker is known to take one.
    @discardableResult
    func logSession(_ tracker: RepoRecord, startedAt: String, endedAt: String, category: String?, note: String?,
                    durationSeconds: Double? = nil) -> OkResult {
        guard tracker.substrate == .time, let times = SessionTimes(startedAt, endedAt, cal: clock.cal) else { return OkResult(ok: false) }
        let rkey = ids.tid()
        var value = entryValue(tracker, .time, date: "")
        times.write(to: &value)
        if let durationSeconds, durationSeconds.isFinite { value["value"] = SessionTimes.seconds(durationSeconds) }
        value["choice"] = JSONValue.trimmed(category)
        value["note"] = JSONValue.trimmed(note)
        putEntry(tracker, rkey, value)
        maybeAutoShare(tracker, note: value["note"]?.stringValue)
        return OkResult(ok: true, rkey: rkey)
    }

    /// `clearRunningTimer`. A clock of this device's alone deletes nothing: the
    /// public record, if there is one, is another device's running clock.
    func endClock() {
        let local = isLocalClock()
        timerEpoch += 1
        runningTimer = nil
        persist()
        if !local { enqueueDelete(.timer, "self") }
    }
}

private extension TrackerStore {
    /// Whether a clock started after the moment something was asked for, by a
    /// request that waited while the app was closed.
    func began(_ running: RunningClock, after at: Date?) -> Bool {
        guard let at, let start = JSDate.parseMs(running.startedAt, cal: clock.cal) else { return false }
        return start > Double(JSEpoch.ms(at))
    }

    /// `putRunningTimer`, with the state: `running` runs from now on, and other
    /// devices hear of it unless it is this one's alone.
    func run(_ running: RunningClock) {
        runningTimer = running
        persist()
        timerEpoch += 1
        guard !isLocalClock(running) else { return }
        var value: JSONObject = ["$type": .string(TrackerCollection.timer.nsid), "tracker": .string(running.trackerUri),
                                 "startedAt": .string(running.startedAt), "createdAt": .string(running.startedAt)]
        if let category = running.category, !category.isEmpty { value["category"] = .string(category) }
        if let note = running.note, !note.isEmpty { value["note"] = .string(note) }
        enqueuePut(.timer, "self", value)
    }

    /// A clock whose tracker isn't here. It is let go only once the tracker is
    /// known to be gone, and kept while it may only not have loaded.
    func settleGoneTracker(of running: RunningClock) {
        guard isLocalClock(running) else {
            if status == .ready { endClock() }
            return
        }
        if status == .ready, isOrphaned(running) {
            endClock()
            sayClock(.clockOrphaned)
        } else {
            sayClock(.clockNotLoaded)
        }
    }

    /// `localClockOrphaned`: is a space clock's tracker gone for good? Yes once
    /// spaces are known not to work, once its space is no longer one of the
    /// account's, or once the last load read the tracker's collection there
    /// without it. Not while the spaces have no answer, and not when that read
    /// failed: a failed read is not an absence.
    func isOrphaned(_ running: RunningClock) -> Bool {
        guard let uri = SpaceURI.parse(running.trackerUri), spaces.status != .idle, spaces.status != .checking
        else { return false }
        if !spaces.supported { return spaces.reason != nil }
        if !spaces.allSpaceUris.contains(uri.spaceUri) { return spaces.status == .ready }
        return uri.collection.map { spaceTrackerReads[uri.spaceUri]?.contains($0) == true } ?? false
    }

    func sayClock(_ refusal: StoreRefusal) {
        toasts.push(refusal.message, .info, ttl: .seconds(4))
    }
}

/// A session's start and end, read as the web reads them and written whole.
private struct SessionTimes {
    let start: Double
    let end: Double
    let startedAt: String
    let endedAt: String
    let date: String

    init?(_ from: String, _ to: String, cal: JSCalendar) {
        guard let start = JSDate.parseMs(from, cal: cal), let end = JSDate.parseMs(to, cal: cal),
              let startedAt = ISOTime.string(ms: start), let endedAt = ISOTime.string(ms: end) else { return nil }
        self.start = start
        self.end = end
        self.startedAt = startedAt
        self.endedAt = endedAt
        date = cal.dayKey(JSEpoch.date(ms: Int(start)))
    }

    /// Its times, its length and the local day it started on.
    func write(to value: inout JSONObject) {
        value["startedAt"] = .string(startedAt)
        value["endedAt"] = .string(endedAt)
        value["value"] = Self.seconds((end - start) / 1000)
        value["date"] = .string(date)
    }

    /// Whole seconds, never under 0.
    static func seconds(_ length: Double) -> JSONValue {
        .int(Int(min(max(0, jsRound(length)), 9_007_199_254_740_991)))
    }
}
