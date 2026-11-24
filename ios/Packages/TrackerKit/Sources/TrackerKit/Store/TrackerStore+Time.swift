import Foundation

// trackerStore.js's time sessions and the running clock (02 §1.8 time rows,
// §1.9, §2.8, §2.9's time shape).
//
// A time session is an ordinary entry with a fresh TID key (many a day),
// `trackerKind: 'time'`, `value` its length in whole seconds, the interval
// in `startedAt`/`endedAt`, and `date` the local day it started on (a
// session past midnight belongs to the day it began). The category is
// `choice`.
//
// The running clock is the `to.atpota.tracker.timer/self` singleton, so it
// carries across devices; it holds only while a clock runs, and stopping
// turns it into a session (`addTimeEntry`). A clock on a tracker in a space
// never writes the singleton: it would publish the space's URI, and no space
// type declares the timer. It lives in `runningTimer` and the snapshot only
// (`isLocalClock`), and is still the one clock: starting any clock stops it.
//
// Everything here is synchronous: the JS awaits only its outbox writes,
// which the Swift outbox makes before it returns (02 §3.4). `startClock` and
// `stopClock` take the moment they stand for (`at`, 00 §3.17), so the intent
// inbox's replay records when the person acted; nil is now.

// MARK: - Time sessions

public extension TrackerStore {
    /// `addTimeEntry(tracker, { startedAt, endedAt, category, note,
    /// durationSeconds })`: a session of a time tracker, at a new key.
    ///
    /// Refused (`ok: false`) with no account, for a tracker that is not a
    /// time tracker, for an archived one (with its toast and refusal), and
    /// when either end is no date. `value` is `durationSeconds` rounded
    /// when it is a finite number, else the seconds between the ends,
    /// rounded; never below 0. Both ends are written as ISO instants, and
    /// `date` is the local day of the start. The category and the note are
    /// written trimmed, when anything is left. The double stops are not
    /// worked out again (02 §2.25 #3).
    @discardableResult
    func addTimeEntry(_ tracker: TrackerRef, startedAt: String, endedAt: String, category: String? = nil, note: String? = nil,
                      durationSeconds: Double? = nil) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        guard tracker.substrate == .time else { return OkResult(ok: false) }
        if refuseArchived(tracker) { return OkResult(ok: false, refusal: .archived) }
        guard let start = JSDate.parse(startedAt, cal: clock.cal), let end = JSDate.parse(endedAt, cal: clock.cal) else {
            return OkResult(ok: false)
        }
        let collection = TrackerCollection.entry.nsid
        let rkey = ids.tid()
        let seconds = if let durationSeconds, durationSeconds.isFinite {
            jsMathMax(0, jsRound(durationSeconds))
        } else {
            jsMathMax(0, jsRound((JSTime.ms(end) - JSTime.ms(start)) / 1000))
        }
        let visibility = tracker.value["visibility"]
        var record: JSONObject = [
            "$type": .string(collection),
            "tracker": .string(tracker.uri),
            "trackerKind": .string(Substrate.time.rawValue),
            "date": .string(LocalDay.string(from: start, cal: clock.cal)),
            "value": Self.number(seconds),
            "startedAt": .string(ISOTime.string(start)),
            "endedAt": .string(ISOTime.string(end)),
            "visibility": jsTruthy(visibility) ? visibility ?? .null : .string(TrackerVisibility.unlisted.rawValue),
            "createdAt": .string(ISOTime.string(clock.now())),
        ]
        let pick = JSText.trim(category ?? "")
        if !pick.isEmpty { record["choice"] = .string(pick) }
        let body = JSText.trim(note ?? "")
        if !body.isEmpty { record["note"] = .string(body) }
        let list = (entriesByTracker[tracker.uri] ?? []) + [entryRow(rkey: rkey, record: record)]
        entriesByTracker[tracker.uri] = list.stableSorted(by: byEntryTime)
        persist()
        enqueuePut(collection, rkey: rkey, record: record)
        // HOOK(3o): `maybeAutoShare(tracker, { isNew: true, note: body,
        // valueScaled: value }).catch(() => {})` (trackerStore.js 1770):
        // every new session may post to Bluesky.
        return OkResult(ok: true, rkey: rkey)
    }

    /// `editTimeEntry(tracker, entry, { startedAt, endedAt, category, note })`:
    /// one session changed in place, from the record as `entry` holds it.
    ///
    /// When either end is given, both are read again (a missing one from the
    /// record: the start from `startedAt` or else `createdAt`, the end from
    /// `endedAt`, `startedAt` or `createdAt`), written as ISO instants, and
    /// `value` and `date` worked out from them; an end that is no date
    /// refuses the edit. `category` and `note` are `String??`: the argument
    /// left out, or a bare `nil` literal (which Swift reads as `.none`),
    /// keeps the value; a `String?` that is nil (`.some(nil)`) or text that
    /// trims to nothing takes it off; anything else is written trimmed. The
    /// double stops are worked out again: an edited end can settle one.
    @discardableResult
    func editTimeEntry(_ tracker: TrackerRef, entry: EntryRef, startedAt: String? = nil, endedAt: String? = nil,
                       category: String?? = .none, note: String?? = .none) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        guard !entry.rkey.isEmpty else { return OkResult(ok: false) }
        let collection = TrackerCollection.entry.nsid
        var record = entry.value
        if startedAt != nil || endedAt != nil {
            let startValue: JSONValue? = startedAt.map(JSONValue.string) ?? jsOr(record["startedAt"], record["createdAt"])
            let endValue: JSONValue? = endedAt.map(JSONValue.string)
                ?? jsOr(jsOr(record["endedAt"], record["startedAt"]), record["createdAt"])
            guard let start = jsNewDate(startValue), let end = jsNewDate(endValue) else { return OkResult(ok: false) }
            record["startedAt"] = .string(ISOTime.string(start))
            record["endedAt"] = .string(ISOTime.string(end))
            record["value"] = Self.number(jsMathMax(0, jsRound((JSTime.ms(end) - JSTime.ms(start)) / 1000)))
            record["date"] = .string(LocalDay.string(from: start, cal: clock.cal))
        }
        if case .some(let category) = category {
            let pick = JSText.trim(category ?? "")
            record["choice"] = pick.isEmpty ? nil : .string(pick)
        }
        if case .some(let note) = note {
            let body = JSText.trim(note ?? "")
            record["note"] = body.isEmpty ? nil : .string(body)
        }
        var all = entriesByTracker
        all[tracker.uri] = (all[tracker.uri] ?? []).map { row in
            guard JSText.utf8Equal(row.rkey, entry.rkey) else { return row }
            var edited = row
            edited.value = record
            return edited
        }
        entriesByTracker = all
        timerConflicts = Analytics.findSessionConflicts(all)
        persist()
        enqueuePut(collection, rkey: entry.rkey, record: record)
        return OkResult(ok: true)
    }

    /// `deleteTimeEntry(tracker, entry)`: one session taken out, here and on
    /// the PDS (in the tracker's space when it has one). The double stops
    /// are worked out again: deleting one of a pair settles it. Nothing with
    /// no account or no key.
    func deleteTimeEntry(_ tracker: TrackerRef, entry: EntryRef) {
        guard !noAccount, !entry.rkey.isEmpty else { return }
        var all = entriesByTracker
        all[tracker.uri] = (all[tracker.uri] ?? []).filter { !JSText.utf8Equal($0.rkey, entry.rkey) }
        entriesByTracker = all
        timerConflicts = Analytics.findSessionConflicts(all)
        persist()
        enqueueDelete(TrackerCollection.entry.nsid, rkey: entry.rkey, space: LeakRule.spaceOf(tracker))
    }

    /// `resolveTimerConflict(trackerUri, dropRkeys, { keep })`: a double stop
    /// settled by deleting the sessions not picked (`drop`), each that is
    /// still there, and the double stops worked out again.
    ///
    /// `ok: false` when the tracker is not held, and, deleting nothing, when
    /// `keep` (the session picked) is given and gone already (deleted
    /// meanwhile), so the last stop left is never the one dropped; the
    /// double stops are worked out again then too.
    @discardableResult
    func resolveTimerConflict(trackerUri: String, drop rkeys: [String], keep: String? = nil) -> OkResult {
        guard let tracker = currentTracker(trackerUri) else { return OkResult(ok: false) }
        if let keep, !keep.isEmpty, !(entriesByTracker[trackerUri] ?? []).contains(where: { JSText.utf8Equal($0.rkey, keep) }) {
            timerConflicts = Analytics.findSessionConflicts(entriesByTracker)
            return OkResult(ok: false)
        }
        for rkey in rkeys {
            if let entry = (entriesByTracker[trackerUri] ?? []).first(where: { JSText.utf8Equal($0.rkey, rkey) }) {
                deleteTimeEntry(tracker, entry: entry)
            }
        }
        timerConflicts = Analytics.findSessionConflicts(entriesByTracker)
        return OkResult(ok: true)
    }
}

// MARK: - The running clock

public extension TrackerStore {
    /// `isLocalClock(running)`: whether a clock is kept on this device only,
    /// because its tracker is in a space.
    func isLocalClock(_ running: RunningClock?) -> Bool {
        ClockResolution.isLocalClock(running)
    }

    /// `isLocalClock()`: whether the running clock is kept on this device
    /// only ("Only on this device").
    func isLocalClock() -> Bool {
        isLocalClock(runningTimer)
    }

    /// `settleLocalClock()`: before a sign-out forgets this device's
    /// snapshot (the only place a space tracker's clock lives), that clock's
    /// session is committed. True when no such clock is left running; false
    /// when it could not be (its tracker has not loaded, or is archived), so
    /// the caller can ask before it is lost.
    func settleLocalClock() -> Bool {
        guard isLocalClock() else { return true }
        stopClock()
        return !isLocalClock()
    }

    /// `startClock(tracker, { category, note })`: the one clock, started on
    /// `tracker` at `at` (nil: now).
    ///
    /// A clock already running is stopped first and its session committed
    /// (ending at `at`); when it cannot be (its tracker archived, or not
    /// loaded) it keeps running and nothing starts. So does a clock that
    /// started after a given `at` (`stopClock(at:)`): a replayed start loses
    /// to a later one, as the later start wins in a load. Answers that
    /// stop's result (nil when nothing ran, or it committed nothing), which
    /// the check-in's Undo hands to `restoreClock`. nil with no account or a
    /// tracker with no URI.
    @discardableResult
    func startClock(_ tracker: TrackerRef, category: String? = nil, note: String? = nil, at: Date? = nil) -> OkResult? {
        guard !noAccount, !tracker.uri.isEmpty else { return nil }
        let prior = runningTimer != nil ? stopClock(at: at) : nil
        if runningTimer != nil { return prior }
        let running = RunningClock(trackerUri: tracker.uri, startedAt: ISOTime.string(at ?? clock.now()), category: category, note: note)
        runningTimer = running
        persist()
        putRunningTimer(running)
        return prior
    }

    /// `stopClock()`: the running clock stopped at `at` (nil: now) and its
    /// session committed. Answers `addTimeEntry`'s result, or nil.
    ///
    /// - A given `at` before the clock's start (00 §3.17's replay, after a
    ///   load brought in a clock started later, on another device): that
    ///   stop was for an earlier clock, so this one keeps running and
    ///   nothing is queued or said. Not in the JS, which always stops now.
    /// - Under a second (a 499 ms blip; 500 ms rounds up and commits): the
    ///   clock is let go with nothing committed. With no `at`, a clock that
    ///   started after now (another device's clock ahead) is one too, as in
    ///   the JS.
    /// - Its tracker not held: a clock kept on this device whose tracker is
    ///   gone for good (the store `ready`, `localClockOrphaned`) is let go
    ///   with a toast; one whose tracker has not loaded keeps running, with
    ///   a toast. A public clock is let go once the store is `ready` (the
    ///   tracker is really gone), and kept before then.
    /// - Its tracker archived: it keeps running and a toast says to
    ///   unarchive (`addTimeEntry` would refuse, and the time be lost).
    /// - Otherwise the session is committed, and the clock let go only when
    ///   it was.
    ///
    /// The JS stops once at a time (`stopping`): a second stop while one
    /// runs shares it. Here a stop runs to its end before anything else, so
    /// the flag only refuses a stop made from inside one.
    @discardableResult
    func stopClock(at: Date? = nil) -> OkResult? {
        guard !stopping, runningTimer != nil else { return nil }
        stopping = true
        defer { stopping = false }
        return doStopClock(at: at)
    }

    /// `cancelClock()`: the running clock let go with nothing committed.
    func cancelClock() {
        guard runningTimer != nil else { return }
        clearRunningTimer()
    }

    /// `restoreClock(running)`: a clock `startClock` stopped put back as it
    /// was (the check-in's Undo after "Start the clock" stopped another
    /// tracker's). Refused while a clock runs, for a clock with no tracker,
    /// and for a start that is no date.
    @discardableResult
    func restoreClock(_ running: RunningClock) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        guard runningTimer == nil, !running.trackerUri.isEmpty, JSDate.parse(running.startedAt, cal: clock.cal) != nil else {
            return OkResult(ok: false)
        }
        let next = RunningClock(trackerUri: running.trackerUri, startedAt: running.startedAt, category: running.category,
                                note: running.note)
        runningTimer = next
        persist()
        putRunningTimer(next)
        return OkResult(ok: true)
    }

    /// `setClockCategory(category)`: the running clock's category changed
    /// mid-session, and the singleton written again so other devices see
    /// it. Nothing when no clock runs.
    func setClockCategory(_ category: String?) {
        guard var running = runningTimer else { return }
        running.category = category
        runningTimer = running
        persist()
        putRunningTimer(running)
    }

    /// `setClockNote(note)`: as `setClockCategory`, for the note.
    func setClockNote(_ note: String?) {
        guard var running = runningTimer else { return }
        running.note = note
        runningTimer = running
        persist()
        putRunningTimer(running)
    }
}

extension TrackerStore {
    /// `doStopClock()`.
    private func doStopClock(at: Date?) -> OkResult? {
        guard let running = runningTimer else { return nil }
        let now = at ?? clock.now()
        // NaN for a start that is no date, which is not under a second: the
        // stop goes on, and addTimeEntry refuses it.
        let started = JSDate.parse(running.startedAt, cal: clock.cal).map(JSTime.ms) ?? .nan
        // 00 §3.17: a replayed stop from before this clock began was for an
        // earlier clock. Without the check the negative length would read as
        // a blip and let a later clock go, with a delete of the singleton.
        if at != nil, started > JSTime.ms(now) {
            log(.info, "clock: a stop at \(ISOTime.string(now)) came before the running clock's start; it keeps running")
            return nil
        }
        let seconds = jsRound((JSTime.ms(now) - started) / 1000)
        if seconds < 1 {
            clearRunningTimer()
            return nil
        }
        guard let tracker = currentTracker(running.trackerUri) else {
            if isLocalClock(running) {
                if status == .ready, localClockOrphaned(running) {
                    clearRunningTimer()
                    toasts.push(StoreRefusal.clockOrphaned.message, .info, ttl: .milliseconds(4000))
                    return nil
                }
                toasts.push(StoreRefusal.clockNotLoaded.message, .info, ttl: .milliseconds(4000))
                return nil
            }
            // Before the store has loaded, the tracker may only be unread:
            // the session is kept, so a reload does not lose it.
            if status == .ready { clearRunningTimer() }
            return nil
        }
        if jsTruthy(tracker.value["archivedAt"]) {
            toasts.push(StoreRefusal.clockArchived.message, .info, ttl: .milliseconds(4000))
            return nil
        }
        let result = addTimeEntry(tracker, startedAt: running.startedAt, endedAt: ISOTime.string(now), category: running.category,
                                  note: running.note)
        if result.ok { clearRunningTimer() }
        return result
    }

    /// `putRunningTimer(running)`: the singleton written from the clock (its
    /// category and note when they are not empty). A clock kept on this
    /// device writes nothing. Either way the clock's epoch moves, so a load
    /// in flight keeps this clock.
    func putRunningTimer(_ running: RunningClock) {
        timerEpoch += 1
        if isLocalClock(running) { return }
        let collection = TrackerCollection.timer.nsid
        var record: JSONObject = [
            "$type": .string(collection),
            "tracker": .string(running.trackerUri),
            "startedAt": .string(running.startedAt),
            "createdAt": .string(running.startedAt),
        ]
        if let category = running.category, !category.isEmpty { record["category"] = .string(category) }
        if let note = running.note, !note.isEmpty { record["note"] = .string(note) }
        enqueuePut(collection, rkey: "self", record: record)
    }

    /// `clearRunningTimer()`: no clock runs, here and (for a public clock)
    /// on the PDS. A clock kept on this device never wrote the singleton,
    /// so it deletes nothing: the public record, if any, is another
    /// device's clock. A start and a stop before a flush come to one delete
    /// (they share the `timer/self` key).
    func clearRunningTimer() {
        let local = isLocalClock(runningTimer)
        timerEpoch += 1
        runningTimer = nil
        persist()
        if !local { enqueueDelete(TrackerCollection.timer.nsid, rkey: "self") }
    }

    /// `localClockOrphaned(running)`: whether a clock kept on this device
    /// has lost its tracker for good, rather than not loaded it yet.
    ///
    /// Not while the spaces probe has no answer. Yes once spaces are known
    /// not to work here (with a reason), once its space is no longer one of
    /// the account's (the space store `ready`), or once the last load read
    /// the tracker's collection in that space and it was not there. A read
    /// that failed is no absence.
    func localClockOrphaned(_ running: RunningClock) -> Bool {
        guard let parsed = SpaceURI.parse(running.trackerUri) else { return false }
        let space = parsed.spaceUri
        guard spaces.status != .idle, spaces.status != .checking else { return false }
        if !spaces.supported { return spaces.reason != nil }
        if !spaces.allSpaceUris.contains(where: { JSText.utf8Equal($0, space) }) { return spaces.status == .ready }
        guard let collection = parsed.collection, !collection.isEmpty else { return false }
        return spaceTrackerReads[space]?.contains(collection) ?? false
    }

    /// The optimistic row of an entry the store has just made: the JS's
    /// `{ rkey, value }`, with the URI built where the entry goes (its
    /// tracker's space, when the tracker is in one).
    func entryRow(rkey: String, record: JSONObject) -> EntryRef {
        let collection = TrackerCollection.entry.nsid
        let did = did ?? ""
        let space = LeakRule.inferSpace(collection: collection, record: record)
        let uri = space.flatMap { SpaceURI.buildRecord(spaceUri: $0, authorDid: did, collection: collection, rkey: rkey) }
            ?? buildAtUri(did: did, collection: collection, rkey: rkey)
        return RepoRecord(uri: uri, rkey: rkey, collection: collection, space: space, value: record)
    }

    /// A whole number of seconds as a record holds it: an integer, or the
    /// double JSON would write for one past what an `Int` holds.
    static func number(_ value: Double) -> JSONValue {
        if let whole = Int(exactly: value) { return .int(whole) }
        return .double(value)
    }

    /// JS `a || b` over a record's values: `a` when it is truthy, else `b`
    /// (nil standing for `undefined`).
    private func jsOr(_ a: JSONValue?, _ b: JSONValue?) -> JSONValue? {
        jsTruthy(a) ? a : b
    }

    /// JS `new Date(x)` of a record's value: a string as `JSDate.parse` reads
    /// it (a list through its text), a number or a boolean as milliseconds
    /// (TimeClip), `null` as 1970, and a missing value or an object as no
    /// date.
    private func jsNewDate(_ x: JSONValue?) -> Date? {
        guard let x else { return nil }
        switch x {
        case .string(let text): return JSDate.parse(text, cal: clock.cal)
        case .array: return JSDate.parse(jsString(x), cal: clock.cal)
        case .int, .double, .bool, .null:
            let ms = jsNumber(x)
            guard ms.isFinite, abs(ms) <= JSTime.maxMs else { return nil }
            return JSTime.date(ms: ms.rounded(.towardZero) + 0)
        case .object: return nil
        }
    }
}

// MARK: - Entry helpers the later entry actions share

extension TrackerStore {
    // MOVE(3l): belongs in Store/TrackerStore+Selectors.swift, beside
    // `tracker(byUri:)` (02 §3.1).
    /// `currentTracker(uri)`: the tracker the store holds now under `uri`,
    /// by code unit.
    func currentTracker(_ uri: String?) -> TrackerRef? {
        guard let uri else { return nil }
        return trackers.first { JSText.utf8Equal($0.uri, uri) }
    }

    // MOVE(3l): belongs in Store/TrackerStore+Entries.swift, where the
    // entry actions that refuse an archived tracker share it (02 §3.1).
    /// `refuseArchived(tracker)`: true, with the toast, when the tracker (as
    /// the store holds it now, else as passed) is archived: no new
    /// datapoint for a retired tracker.
    func refuseArchived(_ tracker: TrackerRef) -> Bool {
        guard jsTruthy((currentTracker(tracker.uri) ?? tracker).value["archivedAt"]) else { return false }
        toasts.push(StoreRefusal.archived.message)
        return true
    }
}
