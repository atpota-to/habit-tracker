// What is logged by hand on a tracker linked to Apple Health, and what of it is
// saved there (docs/ios/port/25-health-opt-in.md §9.5 steps 6 and 8;
// 20-healthkit.md §7.2, invariants 1, 3 to 5; C-8, C-214).
//
// ONE THAT FILLS IN TAKES NOTHING BY HAND, and says so, wherever its figures
// come from another device or Apple Health takes nothing from this one.
//
// ONE THAT BOTH FILLS IN AND SAVES, of one entry a day: what is typed goes into
// Apple Health, and the day is then Apple Health's total. Nothing typed is an
// entry of its own, or it would be counted twice. A day already logged by hand
// stays its owner's: it is edited as it always was, and saved like any other.
//
// THE GATE IS ASKED LAST. Apple Health is read before a figure is saved, and
// saving may be turned off, or the tracker linked to something else, while it
// answers: so the gate is asked again right before each save (25 §9.5 step 6).
//
// ONLY WHAT SOMEONE LOGGED IS SAVED, never an `auto` entry. A save the gate
// holds, or that fails, is made up for after the next load: the source knows
// what it has saved, so asking twice saves once.

import Foundation

/// What was typed into a day.
enum TypedFigure {
    case total(Int), add(Int)
    /// The day cleared: only what this app saved goes.
    case nothing
}

/// Where a figure logged by hand goes.
enum HealthInput {
    /// An entry, as on any tracker.
    case stored
    case throughHealth(HealthLinked)
    /// Said already.
    case refused(StoreRefusal)
}

extension TrackerStore {
    // MARK: May it be logged by hand?

    /// For a tracker of one entry a day.
    ///
    /// - Parameter isLogging: false for a day being cleared, which is refused
    ///   without a word, as a connected tracker's is. One its owner logged by
    ///   hand, before it was linked, is theirs to take out.
    func healthInput(_ tracker: RepoRecord, on day: String, isLogging: Bool = true) -> HealthInput {
        guard let linked = healthLinked(currentTracker(tracker.uri) ?? tracker), fillsIn(linked) else { return .stored }
        let isOwn = entries(for: tracker.uri).contains { $0.value["date"]?.stringValue == day && !jsTruthy($0.value["auto"]) }
        if isOwn, !isLogging { return .stored }
        guard linked.isTypedThrough, savesToHealth(linked, isAuto: false), readsHealth(linked) else {
            return .refused(isLogging ? sayFilledIn(linked.tracker) : .logsItself(linked.tracker.tracker.name))
        }
        return isOwn ? .stored : .throughHealth(linked)
    }

    /// For one that keeps each apart: nil when it takes them. Those saved to
    /// Apple Health from here do, beside what comes in.
    func refuseFilledIn(_ tracker: RepoRecord) -> StoreRefusal? {
        guard let linked = healthLinked(currentTracker(tracker.uri) ?? tracker), fillsIn(linked) else { return nil }
        if linked.isEvent, savesToHealth(linked, isAuto: false) { return nil }
        return sayFilledIn(linked.tracker)
    }

    /// `Connections.logsItself` over the link alone: a workout tracker never
    /// does (C-214).
    private func fillsIn(_ linked: HealthLinked) -> Bool { linked.reads && !linked.isWorkout }

    private func sayFilledIn(_ tracker: RepoRecord) -> StoreRefusal {
        let refusal = StoreRefusal.logsItself(tracker.tracker.name)
        toasts.push(refusal.message)
        return refusal
    }

    // MARK: Typed into Apple Health

    /// A day's figure as this device shows it, 0 for none.
    func shownValue(of uri: String, on day: String) -> Int {
        readEntries(for: uri).last { $0.value["date"]?.stringValue == day }?.entry.value ?? 0
    }

    /// Shows what was typed at once, then saves it and reads the day again. Two
    /// typed quickly are saved one after the other, each on top of what the one
    /// before it made of the day.
    @discardableResult
    func typeIntoHealth(_ linked: HealthLinked, _ typed: TypedFigure, on day: String) -> OkResult {
        let tracker = linked.tracker, uri = tracker.uri
        let total: Int? = switch typed {
        case .total(let value): value
        case .add(let value): max(0, Self.sum(shownValue(of: uri, on: day), value))
        case .nothing: nil
        }
        if let total, let refusal = refuseOutOfBounds(tracker, total) { return OkResult(ok: false, refusal: refusal) }
        let shown = shownFromHealth(uri, on: day)
        showTyped(total, of: tracker, on: day)
        let generation = generation, before = healthSession.typing[uri]
        healthSession.typing[uri] = Task {
            await before?.value
            guard generation == self.generation else { return }
            // What the one before it typed may not have been saved.
            await saveTyped(typed, linked, on: day, over: before == nil ? shown : shownFromHealth(uri, on: day))
        }
        return OkResult(ok: true)
    }

    private func shownFromHealth(_ uri: String, on day: String) -> [RepoRecord] {
        (health.overlay.entriesByTracker[uri] ?? []).filter { $0.value["date"]?.stringValue == day }
    }

    private func showTyped(_ total: Int?, of tracker: RepoRecord, on day: String) {
        let derived = total.map { AutoEntryDiff.Derived(rkey: deterministicEntryRkey(trackerUri: tracker.uri, date: day), date: day, fields: ["value": .int($0)]) }
        show(derived.map { [record(.entry, $0.rkey, HealthDerivation.record($0, of: tracker), space: tracker.spaceURI)] } ?? [], of: tracker.uri, on: day)
    }

    private func show(_ entries: [RepoRecord], of uri: String, on day: String) {
        let kept = (health.overlay.entriesByTracker[uri] ?? []).filter { $0.value["date"]?.stringValue != day }
        health.overlay.replace(trackerURI: uri, entries: kept + entries, knownFrom: health.overlay.knownFrom[uri])
    }

    /// Is what was typed, or logged, on `linked` still to be saved as things
    /// are now?
    private func stillSaves(_ linked: HealthLinked) -> Bool {
        guard let now = healthLinked(linked.tracker.uri) else { return false }
        return now.isTypedThrough && now.isMeasured(as: linked) && savesToHealth(now, isAuto: false)
    }

    /// The day as it was before it was typed over, where this device still
    /// reads the same of it.
    private func putBack(_ shown: [RepoRecord], _ linked: HealthLinked, on day: String) {
        guard let now = healthLinked(linked.tracker.uri), now.isMeasured(as: linked), readsHealth(now) else { return }
        show(shown, of: linked.tracker.uri, on: day)
    }

    private func saveTyped(_ typed: TypedFigure, _ linked: HealthLinked, on day: String, over shown: [RepoRecord]) async {
        let generation = generation, tracker = linked.tracker, link = linked.link, uri = tracker.uri
        /// Saving was turned off, or it is linked to something else.
        func givenUp() async {
            putBack(shown, linked, on: day)
            await syncHealth(uri, HealthDue(days: [day], force: true))
        }
        guard let source = health.source, stillSaves(linked) else { return await givenUp() }
        var holdsMore = false
        do {
            let sample: Int?
            if case .nothing = typed {
                sample = 0
            } else {
                let read = try await source.dailyValues(link, of: tracker, days: [day], cal: clock.cal).first { $0.day == day }
                let now = read.flatMap { HealthDerivation.stored($0.value, link, of: tracker) } ?? 0
                let total: Int = if case .add(let value) = typed { max(0, Self.sum(now, value)) } else if case .total(let value) = typed { value } else { 0 }
                sample = try await contribution(source, linked, typed: total, day: day, now: now)
            }
            guard generation == self.generation else { return }
            guard stillSaves(linked) else { return await givenUp() }
            if let sample {
                try await source.save(dayEntry(sample, of: tracker, on: day), of: tracker, link: link, editedAt: clock.now())
            } else {
                holdsMore = true
            }
            guard generation == self.generation else { return }
        } catch {
            guard generation == self.generation else { return }
            guard stillSaves(linked) else { return await givenUp() }
            putBack(shown, linked, on: day)
            toasts.push(HealthWords.notSaved, .error)
        }
        await syncHealth(uri, HealthDue(days: [day], vouched: [day], force: true))
        guard generation == self.generation, stillSaves(linked) else { return }
        if case .nothing = typed, HealthDerivation.addsUp(link), shownValue(of: uri, on: day) > 0 { holdsMore = true }
        if holdsMore { toasts.push(HealthWords.holdsMore(tracker.tracker.name)) }
    }

    /// What this app's own sample of a day must hold for it to come to
    /// `typed`; nil when others alone come to more.
    private func contribution(_ source: any HealthSource, _ linked: HealthLinked, typed: Int, day: String, now: Int) async throws -> Int? {
        let raw = try await source.contribution(linked.link, of: linked.tracker, day: day, cal: clock.cal)
        return HealthDerivation.contribution(typed: typed, day: now, ours: HealthDerivation.stored(raw, linked.link, of: linked.tracker) ?? 0,
                                             addsUp: HealthDerivation.addsUp(linked.link))
    }

    /// The day as an entry someone logged, for the source to save.
    private func dayEntry(_ value: Int, of tracker: RepoRecord, on day: String) -> RepoRecord {
        var entry = entryValue(tracker, .number, date: day)
        entry["value"] = .int(value)
        return record(.entry, deterministicEntryRkey(trackerUri: tracker.uri, date: day), entry, space: tracker.spaceURI)
    }

    // MARK: Saving what was logged

    /// Entries just queued: those of a tracker that saves are saved too, a
    /// burst of them together.
    func noteForHealth(_ items: [BatchItem]) {
        guard health.source != nil, !health.device.state.trackers.isEmpty else { return }
        var changed: Set<String> = [], gone: Set<String> = []
        for item in items where item.collection == TrackerCollection.entry.nsid && item.origin != Self.healthOrigin {
            guard item.type == .put else {
                healthSession.sawDelete = true
                gone.insert(item.rkey)
                continue
            }
            guard let uri = item.record?["tracker"]?.stringValue, health.device.entry(uri) != nil else { continue }
            healthSession.unsaved[uri, default: []].insert(item.rkey)
            changed.insert(uri)
        }
        // A workout shown here may be the one just logged, or imported.
        changed.forEach(pairHealthWorkouts)
        keepDeleted(gone)
        saveToHealthSoon()
    }

    /// What was logged on the last days, and what was deleted, while nothing
    /// could be saved: another device's entries too.
    func saveRecentToHealth() {
        guard loadedAt != nil, health.source != nil else { return }
        let days = healthDays(Self.healthWindow)
        for tracker in trackers {
            guard let linked = healthLinked(tracker), savesToHealth(linked, isAuto: false) else { continue }
            let since = linked.link.linkedAt.flatMap { JSDate.parse($0, cal: clock.cal) }.map { clock.cal.dayKey($0) } ?? ""
            let recent = entries(for: tracker.uri).filter {
                guard let day = $0.value["date"]?.stringValue, days.contains(day) else { return false }
                return HealthGate.isOnOrAfter(day, since) && !jsTruthy($0.value["auto"])
            }
            if !recent.isEmpty { healthSession.unsaved[tracker.uri, default: []].formUnion(recent.map(\.rkey)) }
            healthSession.sawDelete = true
        }
        saveToHealthSoon()
    }

    private func saveToHealthSoon() {
        guard healthSession.saving == nil, healthSession.sawDelete || !healthSession.unsaved.isEmpty else { return }
        let generation = generation
        healthSession.saving = Task {
            while generation == self.generation, healthSession.sawDelete || !healthSession.unsaved.isEmpty {
                let unsaved = healthSession.unsaved, sawDelete = healthSession.sawDelete
                healthSession.unsaved = [:]
                healthSession.sawDelete = false
                for (uri, rkeys) in unsaved { await saveToHealth(uri, rkeys) }
                if sawDelete { await deleteGoneFromHealth() }
            }
            if generation == self.generation { healthSession.saving = nil }
        }
    }

    private func saveToHealth(_ uri: String, _ rkeys: Set<String>) async {
        let generation = generation
        for rkey in rkeys.sorted(by: Analytics.precedes) {
            guard generation == self.generation, let source = health.source, let linked = healthLinked(uri),
                  let entry = entry(rkey, of: uri), savesToHealth(linked, isAuto: jsTruthy(entry.value["auto"])) else { continue }
            do {
                guard linked.isTypedThrough, let day = entry.value["date"]?.stringValue else {
                    try await source.save(entry, of: linked.tracker, link: linked.link, editedAt: clock.now())
                    continue
                }
                // Its day is the total, others' samples among it.
                let read = try await source.dailyValues(linked.link, of: linked.tracker, days: [day], cal: clock.cal).first { $0.day == day }
                let now = read.flatMap { HealthDerivation.stored($0.value, linked.link, of: linked.tracker) } ?? 0
                if let sample = try await contribution(source, linked, typed: entry.entry.value ?? 0, day: day, now: now) {
                    // One edited or deleted meanwhile has been noted again.
                    guard generation == self.generation, stillSaves(linked), self.entry(rkey, of: uri) == entry else { continue }
                    // Its own entry, with its own `createdAt`: that is how the
                    // source knows it for the one it saved before.
                    var own = entry
                    own.value["value"] = .int(sample)
                    try await source.save(own, of: linked.tracker, link: linked.link, editedAt: clock.now())
                }
            } catch {
                health.log(.info, "health: an entry not saved, tried again after a load")
            }
        }
    }

    /// Takes out of Apple Health what was saved for entries that are gone. Only
    /// after a whole load: an entry not read isn't one deleted, nor is one in
    /// a space that didn't give its entries. A day typed through has no entry
    /// to miss.
    private func deleteGoneFromHealth() async {
        let generation = generation
        for uri in trackers.map(\.uri) {
            guard generation == self.generation, let source = health.source, let linked = healthLinked(uri), !linked.isTypedThrough,
                  savesToHealth(linked, isAuto: false), hasReadEntries(of: linked.tracker) else { continue }
            do {
                for saved in try await source.saved(for: linked.tracker, link: linked.link) {
                    guard generation == self.generation else { return }
                    guard entry(saved.rkey, of: uri) == nil, hasReadEntries(of: linked.tracker) else { continue }
                    try await source.delete(saved, of: linked.tracker, link: linked.link)
                }
            } catch {
                health.log(.info, "health: saved entries not read, tried again after a load")
            }
        }
    }
}
