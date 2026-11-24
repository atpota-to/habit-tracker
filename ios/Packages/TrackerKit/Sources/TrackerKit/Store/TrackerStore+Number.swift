import Foundation

// trackerStore.js's number entry actions (02 §1.8's number rows, §2.9's
// number shape, §2.13): one datapoint a day, at the day's own record key
// (`deterministicEntryRkey(trackerUri, date)`), so logging a day again
// writes over it and the outbox keeps one op a day.
//
// Each action refuses a tracker that is not a number tracker (a list,
// dataset, game or time tracker appends instead), and one that fills itself
// in (`Connections.logsItself`, 00 C-8): a connected tracker's next sync, or
// Apple Health, would write over a hand-logged day. A value is a scaled
// integer (`Int`, 00 §5), and the guardrail (`EntryGuardrails`) compares
// scaled integers.
//
// Synchronous, as the JS's awaits are only its outbox write (02 §3.4). So
// the counter needs no accumulator: each tap is applied to the day as the
// state holds it, which already holds the tap before (02 §2.13).

public extension TrackerStore {
    /// `logNumber(tracker, value, { op, date, note })`: the day's datapoint
    /// set to `value`, or (`op: .add`) the day's value plus `value`.
    ///
    /// `date` is the local day (nil or empty: today). Refused (`ok: false`)
    /// with no account and for a tracker that is not a number tracker (both
    /// silently); for an archived tracker; for one that fills itself in
    /// (`refusal: .connected`, with its toast); and when the day's final
    /// value is outside the tracker's `entry` bounds (`refusal: .guardrail`,
    /// its words toasted), with nothing written. The bounds, scale, unit
    /// and visibility are read from the tracker as passed (02 §2.25 #5).
    ///
    /// The record is made afresh, with a new `createdAt` each time (the
    /// counter keeps the day's first); `note` is written as it is when it is
    /// not empty. A day's stored value that is not a whole number (none the
    /// lexicon allows) is cut to one before `.add` adds to it, and the sum
    /// stops at `Int`'s ends.
    ///
    /// Until unit 3p hands the store the device's Apple Health state, only
    /// what the record holds says it fills itself in (its connection, or a
    /// Health link of its own that reads); a link this device keeps for a
    /// sensitive type is not seen.
    @discardableResult
    func logNumber(_ tracker: TrackerRef, value: Int, op: CounterOp = .set, date: String? = nil, note: String? = nil) -> OkResult {
        writeNumber(tracker, value: value, op: op, date: date, note: note, at: nil)
    }

    /// `applyPreset(tracker, preset, note)`: a tracker's quick-log preset
    /// (the `Preset` lens, 00 C-7) logged: `logNumber` with the preset's
    /// scaled `value` and its `op`, `add` or else `set`.
    ///
    /// nil when there is no preset or its `value` is missing or `null` (the
    /// JS resolves to nothing). The note is `note` trimmed when that leaves
    /// text, else the preset's own `note` when it is not empty. A `value`
    /// or `note` the lexicon does not allow (a value that is not a whole
    /// number, a note that is not text) is read from the preset's object as
    /// `Number(x)` cut to a whole number and as `String(x)`, where the JS
    /// writes it as it is.
    @discardableResult
    func applyPreset(_ tracker: TrackerRef, preset: Preset?, note: String? = nil) -> OkResult? {
        guard let raw = preset?.raw, let held = raw["value"], !held.isNull else { return nil }
        let value: Int = if case .int(let whole) = held { whole } else { jsInt(saturating: jsNumber(held)) }
        let trimmed = note.map(JSText.trim) ?? ""
        let words = trimmed.isEmpty ? jsTruthyText(raw["note"]) : trimmed
        // preset.op === 'add' ? 'add' : 'set'
        let op: CounterOp = jsStrictEquals(raw["op"], .string(CounterOp.add.rawValue)) ? .add : .set
        return logNumber(tracker, value: value, op: op, note: words)
    }

    /// `clearDay(tracker, date)`: the day's datapoint taken out, here and on
    /// the PDS (in the tracker's space when it has one). `date` nil or empty
    /// is today.
    ///
    /// Nothing, and nothing said, with no account, for a tracker that is not
    /// a number tracker, and for one that fills itself in (its next sync
    /// would bring the day back). An archived tracker's day can be cleared
    /// (02 §2.25 #4). The tracker's list is left (empty) under its key
    /// (02 §2.25 #17).
    func clearDay(_ tracker: TrackerRef, date: String? = nil) {
        guard !noAccount, tracker.substrate.usesDayRkey else { return }
        // HOOK(3p): pass the device's Health entry for this tracker.
        guard !Connections.logsItself(currentTracker(tracker.uri) ?? tracker, device: nil) else { return }
        let day = entryDay(date)
        let rkey = deterministicEntryRkey(trackerUri: tracker.uri, date: day)
        // `_counterState.delete(key)`: no accumulator here (02 §3.4).
        entriesByTracker[tracker.uri] = (entriesByTracker[tracker.uri] ?? []).filter { !Self.isOn($0, day: day) }
        persist()
        enqueueDelete(TrackerCollection.entry.nsid, rkey: rkey, space: LeakRule.spaceOf(tracker))
    }

    /// `editDay(tracker, date, value, { note })`: a day already logged
    /// written again in place (the log-history editor), at its own key.
    ///
    /// Keeps the held entry's `createdAt` and `visibility` (else the
    /// tracker's, else `unlisted`) and its `backfill` flag; `auto` is
    /// dropped (an edited day is the person's now). `note`: left out (or a
    /// bare `nil`) keeps the held note; given, it is written trimmed, and a
    /// `String?` that is nil (`.some(nil)`) or text that trims to nothing
    /// takes it off (02 §2.25 #22: no JS caller hands it a `null`, which
    /// `String(null)` would write as the text `null`). No archived check
    /// (02 §2.25 #4).
    ///
    /// Refused (`ok: false`) with no account or for a tracker that is not a
    /// number tracker; for one that fills itself in (`.connected`, with its
    /// toast); and when `value` is outside the tracker's bounds
    /// (`.guardrail`, its words toasted). No auto-share: an edit is not a new
    /// datapoint.
    @discardableResult
    func editDay(_ tracker: TrackerRef, date: String, value: Int, note: String?? = .none) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        guard tracker.substrate.usesDayRkey else { return OkResult(ok: false) }
        // HOOK(3p): pass the device's Health entry for this tracker.
        if Connections.logsItself(currentTracker(tracker.uri) ?? tracker, device: nil) {
            toasts.push(StoreRefusal.connected.message)
            return OkResult(ok: false, refusal: .connected)
        }
        let collection = TrackerCollection.entry.nsid
        let rkey = deterministicEntryRkey(trackerUri: tracker.uri, date: date)
        let existing = (entriesByTracker[tracker.uri] ?? []).first { Self.isOn($0, day: date) }?.value
        if let refusal = guardrail(tracker, value) {
            toasts.push(refusal.message)
            return OkResult(ok: false, refusal: refusal)
        }
        let heldVisibility = existing?["visibility"]
        let heldCreatedAt = existing?["createdAt"]
        var record: JSONObject = [
            "$type": .string(collection),
            "tracker": .string(tracker.uri),
            "trackerKind": .string(Substrate.number.rawValue),
            "date": .string(date),
            "value": .int(value),
            "visibility": jsTruthy(heldVisibility) ? heldVisibility ?? .null : Self.entryVisibility(tracker.value),
            "createdAt": jsTruthy(heldCreatedAt) ? heldCreatedAt ?? .null : .string(ISOTime.string(clock.now())),
        ]
        // opts.note !== undefined ? String(opts.note).trim() : existing?.value?.note
        let words: JSONValue? = switch note {
        case .none: existing?["note"]
        case .some(let given): .string(JSText.trim(given ?? ""))
        }
        if let words, jsTruthy(words) { record["note"] = words }
        if jsTruthy(existing?["backfill"]) { record["backfill"] = .bool(true) }
        upsertDay(tracker, rkey: rkey, record: record, day: date)
        return OkResult(ok: true)
    }

    /// `tapToggle(tracker, entries, { note })`: a yes / no tracker's one
    /// tap. A day already done (its value at least 1 in `entries`) is
    /// cleared (`clearDay`, answering nil); a day not done is logged as 1
    /// (`logNumber`, answering its result). The haptic fires first: `medium`
    /// for done, `light` for undone (completing feels weightier).
    ///
    /// The day's value is the last entry's on it in `entries`, compared as
    /// the JS compares it (`(v || 0) >= 1`): a value no writer of this app
    /// stores but a hand-written record can (`"1"`, `true`, `[1]`) counts
    /// as done, and the tap clears the day, though 04's readers (04 §6
    /// question 6) show such a day as not done.
    ///
    /// `date` is the day (nil or empty: the day of `at`); `at` is the moment
    /// the person tapped (nil: now), which a replayed intent passes (00
    /// §3.17): it picks the day and stamps the entry's `createdAt`. With no
    /// account: `ok: false`, and no haptic.
    @discardableResult
    func tapToggle(_ tracker: TrackerRef, entries: [EntryRef], note: String? = nil, date: String? = nil, at: Date? = nil) -> OkResult? {
        guard !noAccount else { return OkResult(ok: false) }
        let day = entryDay(date, at: at)
        // const today = todayValueScaled(entries) || 0 (on the day asked
        // for); today >= 1.
        let held = Self.dayValue(entries, day: day)
        let done = jsOrder(jsTruthy(held) ? held ?? .null : .int(0), .int(1)).atLeast
        haptic(done ? .light : .medium)
        if done {
            clearDay(tracker, date: day)
            return nil
        }
        return writeNumber(tracker, value: 1, op: .set, date: day, note: note, at: at)
    }

    /// `untapToggle(tracker, entries)`: the day's toggle cleared
    /// (`clearDay`). `entries` is kept for the same call as `tapToggle`;
    /// `date` nil or empty is today (00 §3.17).
    func untapToggle(_ tracker: TrackerRef, entries: [EntryRef], date: String? = nil) {
        clearDay(tracker, date: date)
    }

    /// `stepCounter(tracker, delta, { date, note })`: a counter's tap, the
    /// day's value moved by `delta` and never below 0.
    ///
    /// Each tap is applied to the day as the state holds it, which already
    /// holds the tap before, so N rapid taps come to `max(0, base + Σdelta)`
    /// held at 0 at each step, in one coalesced op (02 §2.13). The sum
    /// stops at `Int`'s ends. The day's first write stamps `createdAt` and
    /// later taps keep it; `visibility` is the tracker's as the store holds
    /// it now (02 §2.25 #5); `note` is written when it is not empty. The
    /// guardrail is not asked (02 §2.25 #14).
    ///
    /// Refused (`ok: false`) with no account, for a tracker that is not a
    /// number tracker, for an archived one (toasted), and for one that fills
    /// itself in (toasted). Otherwise the haptic `light`, and `{ ok, value }`
    /// with the day's new value.
    @discardableResult
    func stepCounter(_ tracker: TrackerRef, delta: Int = 1, date: String? = nil, note: String? = nil) -> CounterResult {
        guard !noAccount else { return CounterResult(ok: false) }
        guard tracker.substrate.usesDayRkey else { return CounterResult(ok: false) }
        if refuseArchived(tracker) { return CounterResult(ok: false) }
        // HOOK(3p): pass the device's Health entry for this tracker.
        if Connections.logsItself(currentTracker(tracker.uri) ?? tracker, device: nil) {
            toasts.push(StoreRefusal.connected.message)
            return CounterResult(ok: false)
        }
        haptic(.light)
        let day = entryDay(date)
        let existing = (entriesByTracker[tracker.uri] ?? []).first { Self.isOn($0, day: day) }?.value
        let base = jsInt(saturating: jsNumberOrZero(existing?["value"]))
        let (sum, overflow) = base.addingReportingOverflow(delta)
        let next = max(0, overflow ? (delta > 0 ? Int.max : Int.min) : sum)

        // _writeCounter
        let collection = TrackerCollection.entry.nsid
        let rkey = deterministicEntryRkey(trackerUri: tracker.uri, date: day)
        let current = currentTracker(tracker.uri) ?? tracker
        let heldCreatedAt = existing?["createdAt"]
        var record: JSONObject = [
            "$type": .string(collection),
            "tracker": .string(tracker.uri),
            "trackerKind": .string(Substrate.number.rawValue),
            "date": .string(day),
            "value": .int(next),
            "visibility": Self.entryVisibility(current.value),
            "createdAt": jsTruthy(heldCreatedAt) ? heldCreatedAt ?? .null : .string(ISOTime.string(clock.now())),
        ]
        if let note, !note.isEmpty { record["note"] = .string(note) }
        upsertDay(tracker, rkey: rkey, record: record, day: day)
        // HOOK(3o): on a new day only (`existing == nil` before this write),
        // `maybeAutoShare(tracker, { isNew: true, note: opts.note,
        // valueScaled: value, prevMaxScaled })` (trackerStore.js 1690), where
        // `prevMaxScaled` is `allTimeMaxScaled` of the tracker's list as it
        // was before the write, without that day's entry.
        return CounterResult(ok: true, value: next)
    }
}

extension TrackerStore {
    /// `logNumber`, with the moment the person logged (`at`, nil: now): the
    /// day's default and the entry's `createdAt`. `tapToggle` hands its own
    /// `at` through (00 §3.17).
    func writeNumber(_ tracker: TrackerRef, value: Int, op: CounterOp, date: String?, note: String?, at: Date?) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        guard tracker.substrate.usesDayRkey else { return OkResult(ok: false) }
        if refuseArchived(tracker) { return OkResult(ok: false, refusal: .archived) }
        // Connected trackers fill themselves in; a log by hand would be
        // written over by the next sync. HOOK(3p): pass the device's Health
        // entry for this tracker.
        if Connections.logsItself(currentTracker(tracker.uri) ?? tracker, device: nil) {
            toasts.push(StoreRefusal.connected.message)
            return OkResult(ok: false, refusal: .connected)
        }
        let day = entryDay(date, at: at)
        let collection = TrackerCollection.entry.nsid
        let rkey = deterministicEntryRkey(trackerUri: tracker.uri, date: day)
        var next = value
        if op == .add {
            let existing = (entriesByTracker[tracker.uri] ?? []).first { Self.isOn($0, day: day) }
            // (Number(existing?.value?.value) || 0) + value
            let base = jsInt(saturating: jsNumberOrZero(existing?.value["value"]))
            let (sum, overflow) = base.addingReportingOverflow(value)
            next = overflow ? (value > 0 ? Int.max : Int.min) : sum
        }
        if let refusal = guardrail(tracker, next) {
            toasts.push(refusal.message)
            return OkResult(ok: false, refusal: refusal)
        }
        var record: JSONObject = [
            "$type": .string(collection),
            "tracker": .string(tracker.uri),
            "trackerKind": .string(Substrate.number.rawValue),
            "date": .string(day),
            "value": .int(next),
            "visibility": Self.entryVisibility(tracker.value),
            "createdAt": .string(ISOTime.string(at ?? clock.now())),
        ]
        if let note, !note.isEmpty { record["note"] = .string(note) }
        upsertDay(tracker, rkey: rkey, record: record, day: day)
        // HOOK(3o): `maybeAutoShare(tracker, { isNew: isNewDay, note:
        // opts.note, valueScaled: next, prevMaxScaled }).catch(() => {})`
        // (trackerStore.js 1566), where `isNewDay` (no entry on that day) and
        // `prevMaxScaled` (`allTimeMaxScaled` of the tracker's list) are both
        // read from the list as it was before this write.
        return OkResult(ok: true)
    }

    /// `checkGuardrail(tracker.value?.entry, value, tracker.value?.scale ||
    /// 0, tracker.value?.unit)` as a refusal, nil when the value passes.
    /// The bounds are the passed tracker's (02 §2.25 #5).
    func guardrail(_ tracker: TrackerRef, _ value: Int) -> StoreRefusal? {
        let config = tracker.value["entry"]?.objectValue.map(EntryConfig.init(raw:))
        let check = EntryGuardrails.check(config, finalScaled: value, scale: Scale.clamp(tracker.value["scale"]),
                                          unit: jsTruthyText(tracker.value["unit"]) ?? "", locale: clock.locale)
        guard !check.ok else { return nil }
        return .guardrail(check.message ?? "")
    }

    /// `upsertEntryByDate`: the tracker's list with every entry on `day`
    /// replaced by the one at `rkey`, sorted `byEntryTime`; then the
    /// snapshot and the put.
    func upsertDay(_ tracker: TrackerRef, rkey: String, record: JSONObject, day: String) {
        let others = (entriesByTracker[tracker.uri] ?? []).filter { !Self.isOn($0, day: day) }
        entriesByTracker[tracker.uri] = (others + [entryRow(rkey: rkey, record: record)]).stableSorted(by: byEntryTime)
        persist()
        enqueuePut(TrackerCollection.entry.nsid, rkey: rkey, record: record)
    }

    /// `valuesByDate(entries)[day]`: the raw `value` of the last entry in
    /// `entries` whose `date` is there, not `null`, and is `day` as an
    /// object key reads it (`String(date)`, by code unit); nil when none
    /// is.
    static func dayValue(_ entries: [EntryRef], day: String) -> JSONValue? {
        guard let entry = entries.last(where: { entry in
            guard let date = entry.value["date"], !date.isNull else { return false }
            return JSText.utf8Equal(jsString(date), day)
        }) else { return nil }
        return entry.value["value"]
    }

    /// `x.value?.date === day`: an entry on that day, compared by code unit.
    static func isOn(_ entry: EntryRef, day: String) -> Bool {
        guard case .string(let date)? = entry.value["date"] else { return false }
        return JSText.utf8Equal(date, day)
    }
}
