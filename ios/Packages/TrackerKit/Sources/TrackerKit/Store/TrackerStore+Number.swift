// Logging a number (docs/ios/port/02-store.md §2.11, vectors §5.16;
// `src/state/trackerStore.js#logNumber`, `#applyPreset`, `#clearDay`,
// `#editDay`, `#tapToggle`, `#untapToggle`, `#stepCounter`): one entry a day,
// under that day's own rkey, so every write of a day is one record and one op.
//
// The web keeps a running value and a chain of promises for a counter's taps,
// as its rkey takes a digest it has to wait for. Here a tap is one run of the
// main actor: the day in the state is always the last tap's, so taps never lose
// one another.

import Foundation

public extension TrackerStore {
    /// Logs a day: over what it holds, or on top of it with `.add`. `value` is
    /// stored, at the tracker's scale.
    ///
    /// - Parameters:
    ///   - date: nil: the day of `at`.
    ///   - note: kept as given, over the day's own. A day logged again with none
    ///     keeps the one it has.
    ///   - presetNote: a quick pick's own, for a day that has none.
    ///   - at: when it happened, for one logged while the app was closed; nil:
    ///     now.
    @discardableResult
    func logNumber(_ tracker: RepoRecord, value: Int, op: CounterOp = .set, date: String? = nil, note: String? = nil,
                   presetNote: String? = nil, at: Date? = nil) -> OkResult {
        guard did != nil, tracker.substrate?.usesDayRkey == true else { return OkResult(ok: false) }
        if let refusal = refuseReadOnly(tracker) { return OkResult(ok: false, refusal: refusal) }
        if refuseConnected(tracker) { return OkResult(ok: false, refusal: .connected) }
        let date = entryDay(date, at: at)
        switch healthInput(tracker, on: date) {
        case .refused(let refusal): return OkResult(ok: false, refusal: refusal)
        case .throughHealth(let linked):
            return typeIntoHealth(linked, op == .add ? .add(value) : .total(value), on: date)
        case .stored: break
        }
        let next = op == .add ? Self.sum(storedValue(of: tracker.uri, on: date), value) : value
        if let refusal = refuseOutOfBounds(tracker, next) { return OkResult(ok: false, refusal: refusal) }
        var entry = entryValue(tracker, .number, date: date, at: at)
        entry["value"] = .int(next)
        let held = self.entry(on: date, of: tracker.uri)
        // A past day logged again keeps when it was first written: written
        // late, it would lose its XP (`XPWeights.lateDays`).
        if date != entryDay(nil), let written = held?.value["createdAt"], jsTruthy(written) { entry["createdAt"] = written }
        let words = note.flatMap { $0.isEmpty ? nil : $0 } ?? (Self.note(of: held) == nil ? presetNote : nil)
        entry["note"] = words.flatMap { $0.isEmpty ? nil : .string($0) } ?? Self.note(of: held)
        putDay(tracker, date, entry)
        // A day logged again, or added to, is no new day to share.
        if held == nil { maybeAutoShare(tracker, entry: deterministicEntryRkey(trackerUri: tracker.uri, date: date)) }
        didLog?(tracker, next)
        return OkResult(ok: true)
    }

    /// Logs one of the tracker's own one-tap values. `note` replaces the day's;
    /// the preset's own doesn't. nil when the preset has no value.
    @discardableResult
    func applyPreset(_ tracker: RepoRecord, preset: Preset?, note: String? = nil) -> OkResult? {
        guard let preset, let value = preset.value else { return nil }
        return logNumber(tracker, value: value, op: preset.op == .add ? .add : .set, note: JSText.trim(note ?? ""),
                         presetNote: preset.note)
    }

    /// Takes a day out: every record of it, whichever app wrote it (D-59), or
    /// the next load would bring back what another app had put beside this
    /// one's.
    ///
    /// - Parameters:
    ///   - date: nil: today.
    ///   - own: only the record this app keeps for the day, for taking back
    ///     what this app wrote and nothing else; what it stood in front of is
    ///     back in view.
    /// - Returns: the entries it deleted, for an Undo (`restoreEntry` each).
    @discardableResult
    func clearDay(_ tracker: RepoRecord, date: String? = nil, own: Bool = false) -> [RepoRecord] {
        guard did != nil, tracker.substrate?.usesDayRkey == true, !isConnected(tracker) else { return [] }
        let date = entryDay(date)
        switch healthInput(tracker, on: date, isLogging: false) {
        case .refused: return []
        case .throughHealth(let linked):
            typeIntoHealth(linked, .nothing, on: date)
            return []
        case .stored: break
        }
        let rkey = deterministicEntryRkey(trackerUri: tracker.uri, date: date)
        let held = entries(for: tracker.uri).filter { $0.value["date"]?.stringValue == date }
        let behind = dayRest.removeValue(forKey: TrackerDay(tracker: tracker.uri, day: date)) ?? []
        let day = held + behind.filter { rest in !held.contains { $0.rkey == rest.rkey } }
        let gone = own ? day.filter { $0.rkey == rkey } : day
        dropEntries(of: tracker.uri) { $0.value["date"]?.stringValue == date }
        let left = day.filter { !gone.contains($0) }
        if !left.isEmpty { entriesByTracker[tracker.uri] = (entries(for: tracker.uri) + left).inEntryOrder() }
        persist()
        // This app's own record goes whether or not one is held here.
        enqueueDeletes(.entry, [rkey] + gone.map(\.rkey).filter { $0 != rkey && !$0.isEmpty }, space: tracker.spaceURI)
        // What was saved of it to Apple Health would come back as the day's.
        if case .throughHealth(let linked) = healthInput(tracker, on: date, isLogging: false) { typeIntoHealth(linked, .nothing, on: date) }
        return gone
    }

    /// Edits a day in place: its value, and its note when one is given (`nil`
    /// or blank clears it). It keeps its day, when it was made and who sees it.
    /// The entry is the owner's own from now on: not a connection's (`auto`),
    /// though an imported day stays one the feeds leave out (`backfill`).
    @discardableResult
    func editDay(_ tracker: RepoRecord, date: String, value: Int, note: String?? = .none) -> OkResult {
        guard did != nil, tracker.substrate?.usesDayRkey == true else { return OkResult(ok: false) }
        if refuseConnected(tracker) { return OkResult(ok: false, refusal: .connected) }
        // A day with nothing on it: a log, not an edit.
        if entry(on: date, of: tracker.uri) == nil, let refusal = refuseReadOnly(tracker) { return OkResult(ok: false, refusal: refusal) }
        switch healthInput(tracker, on: date) {
        case .refused(let refusal): return OkResult(ok: false, refusal: refusal)
        case .throughHealth(let linked): return typeIntoHealth(linked, .total(value), on: date)
        case .stored: break
        }
        let held = entry(on: date, of: tracker.uri)?.value
        if let refusal = refuseOutOfBounds(tracker, value) { return OkResult(ok: false, refusal: refusal) }
        var entry = entryValue(tracker, .number, date: date)
        entry["value"] = .int(value)
        for key in ["visibility", "createdAt"] {
            if let kept = held?[key], jsTruthy(kept) { entry[key] = kept }
        }
        if let note {
            entry["note"] = JSONValue.trimmed(note)
        } else if let kept = held?["note"], jsTruthy(kept) {
            entry["note"] = kept
        }
        if jsTruthy(held?["backfill"]) { entry["backfill"] = .bool(true) }
        putDay(tracker, date, entry)
        return OkResult(ok: true)
    }

    /// A yes or no tapped: done when it wasn't, undone when it was. Doing it
    /// is felt more than undoing it.
    ///
    /// - Parameters:
    ///   - entries: the tracker's, as its row draws them.
    ///   - date: the day it is about; nil: the day of `at`.
    /// - Returns: what logging it said; nil for an undo.
    @discardableResult
    func tapToggle(_ tracker: RepoRecord, entries: [RepoRecord], note: String? = nil, date: String? = nil,
                   at: Date? = nil) -> OkResult? {
        guard did != nil else { return OkResult(ok: false) }
        let date = entryDay(date, at: at)
        let done = (entries.last { $0.value["date"]?.stringValue == date }?.dayValue.value ?? 0) >= 1
        haptic(done ? .light : .medium)
        guard done else { return logNumber(tracker, value: 1, date: date, note: note, at: at) }
        clearDay(tracker, date: date)
        return nil
    }

    /// Undoes a yes or no. `date` nil: today's.
    func untapToggle(_ tracker: RepoRecord, entries: [RepoRecord], date: String? = nil) {
        clearDay(tracker, date: date)
    }

    /// A counter's − or +: `delta` on top of the day's stored value, never
    /// under 0. The day keeps when it was first logged, so a climbing count
    /// never moves up a timeline, and its note when none is given.
    @discardableResult
    func stepCounter(_ tracker: RepoRecord, delta: Int = 1, date: String? = nil, note: String? = nil) -> CounterResult {
        guard did != nil, tracker.substrate?.usesDayRkey == true, refuseReadOnly(tracker) == nil, !refuseConnected(tracker)
        else { return CounterResult(ok: false) }
        let date = entryDay(date)
        switch healthInput(tracker, on: date) {
        case .refused: return CounterResult(ok: false)
        case .throughHealth(let linked):
            haptic(.light)
            let next = max(0, Self.sum(shownValue(of: tracker.uri, on: date), delta))
            return CounterResult(ok: typeIntoHealth(linked, .add(delta), on: date).ok, value: next)
        case .stored: break
        }
        haptic(.light)
        let next = max(0, Self.sum(storedValue(of: tracker.uri, on: date), delta))
        var entry = entryValue(currentTracker(tracker.uri) ?? tracker, .number, date: date)
        entry["value"] = .int(next)
        let held = self.entry(on: date, of: tracker.uri)
        if let made = held?.value["createdAt"], jsTruthy(made) { entry["createdAt"] = made }
        entry["note"] = note.flatMap { $0.isEmpty ? nil : .string($0) } ?? Self.note(of: held)
        putDay(tracker, date, entry)
        // Only the day's first tap: a climbing count shares once.
        if held == nil { maybeAutoShare(tracker, entry: deterministicEntryRkey(trackerUri: tracker.uri, date: date)) }
        didLog?(tracker, next)
        return CounterResult(ok: true, value: next)
    }
}

extension TrackerStore {
    /// One day of one tracker.
    struct TrackerDay: Hashable {
        var tracker: String, day: String
    }

    /// `a + b`, stopping at the ends of `Int`: a stored number can be any size.
    static func sum(_ a: Int, _ b: Int) -> Int { JSEpoch.sum(a, b) }

    func isConnected(_ tracker: RepoRecord) -> Bool {
        Connections.hasConnection(currentTracker(tracker.uri) ?? tracker)
    }

    /// A day outside the tracker's own bounds is never saved.
    func refuseOutOfBounds(_ tracker: RepoRecord, _ value: Int) -> StoreRefusal? {
        let config = tracker.tracker
        guard let words = EntryGuardrails.check(config.entryConfig, finalScaled: value, scale: config.effectiveScale,
                                                unit: config.unit, tracker: tracker, viewer: unitsViewer,
                                                locale: clock.locale).message else { return nil }
        toasts.push(words)
        return .guardrail(words)
    }
}

private extension TrackerStore {
    /// A tracker that logs itself takes nothing by hand, and says so: the next
    /// sync would write over it.
    func refuseConnected(_ tracker: RepoRecord) -> Bool {
        guard isConnected(tracker) else { return false }
        toasts.push(StoreRefusal.connected.message)
        return true
    }

    func entry(on date: String, of trackerUri: String) -> RepoRecord? {
        entriesByTracker[trackerUri]?.first { $0.value["date"]?.stringValue == date }
    }

    /// What an entry says beside its number, or nil.
    static func note(of entry: RepoRecord?) -> JSONValue? {
        entry?.value["note"].flatMap { jsTruthy($0) ? $0 : nil }
    }

    /// The day's stored number, 0 for a day not logged (C-52).
    func storedValue(of trackerUri: String, on date: String) -> Int {
        entry(on: date, of: trackerUri)?.entry.value ?? 0
    }

    /// `upsertEntryByDate`, saved and queued: the day's one entry, in place of
    /// whatever the day held. Another app can have written the day too, under
    /// an rkey of its own: that record leaves the screen, not the host, so it
    /// is kept in mind for clearing the day (`dayRest`).
    func putDay(_ tracker: RepoRecord, _ date: String, _ value: JSONObject) {
        let rkey = deterministicEntryRkey(trackerUri: tracker.uri, date: date)
        let day = TrackerDay(tracker: tracker.uri, day: date)
        let rest = entries(for: tracker.uri).filter { $0.value["date"]?.stringValue == date && $0.rkey != rkey && !$0.rkey.isEmpty }
        if !rest.isEmpty {
            dayRest[day] = (dayRest[day] ?? []).filter { kept in !rest.contains { $0.rkey == kept.rkey } } + rest
        }
        let others = entries(for: tracker.uri).filter { $0.value["date"]?.stringValue != date }
        entriesByTracker[tracker.uri] = (others + [record(.entry, rkey, value, space: tracker.spaceURI)]).inEntryOrder()
        persist()
        enqueuePut(.entry, rkey, value)
    }
}
