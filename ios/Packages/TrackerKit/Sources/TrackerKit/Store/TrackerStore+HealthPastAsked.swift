// What the "How far back?" step opens with, its list of past workouts, and where
// a tracker's past stands (docs/ios/port/26-health-history.md §1.4, §3.3, §3.4,
// §6.1).

import Foundation

public extension TrackerStore {
    /// What the step opens with; nil when Apple Health couldn't be asked, or
    /// didn't answer in three seconds. `first` is nil when it shares nothing
    /// before the start.
    func healthPast(_ choice: HealthChoice, for tracker: TrackerRef) async -> HealthPastStep? {
        guard let preset = HealthPresets.preset(choice.preset), let source = health.source, health.isAvailable else { return nil }
        let uri = tracker.uri, generation = generation
        // A copy on its way counts as made; no other goes while the sheet holds
        // them.
        if let sending = healthSession.past.sending, sending.uri == uri { await sending.task.value }
        guard generation == self.generation else { return nil }
        let linked = healthLinked(currentTracker(uri) ?? tracker).flatMap { JSText.utf8Equal($0.link.metric ?? "", preset.metric) ? $0 : nil }
        // Only one that is filled in here already has something to change.
        let filled = linked.flatMap { $0.reads && $0.entry?.syncHere == true ? $0 : nil }
        let access = health.access, cal = clock.cal
        let answer = await inThreeSeconds {
            let first = try await source.firstDay(metric: preset.metric, sport: preset.sport.flatMap(SportID.init(rawValue:)), cal: cal)
            let limit = await access?.limitedFrom([preset.metric], cal: cal)[preset.metric]
            // Days typed through Apple Health stay, whatever the range.
            let typed = if let filled, filled.isTypedThrough { (try? await source.saved(for: filled.tracker, link: filled.link)) ?? [] } else { [EntryRef]() }
            return HealthPastAnswer(first: first, limitedFrom: limit, typed: Set(typed.compactMap { $0.value["date"]?.stringValue }))
        }
        guard let answer, generation == self.generation else { return nil }
        let today = healthToday, start = preset.sport == nil ? today : linked.map(healthFirstDay) ?? today
        let first = answer.first.map { day in answer.limitedFrom.map { HealthPast.later(day, $0) } ?? day }
        return HealthPastStep(start: start, first: first.flatMap { Analytics.precedes($0, start) ? $0 : nil }, limitedFrom: answer.limitedFrom,
                              sport: preset.sport, was: filled.map { pastAsItIs($0, start: start, typed: answer.typed) }, today: today, cal: cal)
    }

    /// The workouts from before the start; nil when they couldn't be read.
    func healthPastWorkouts(for tracker: TrackerRef) async -> [HealthPastWorkout]? {
        let tracker = currentTracker(tracker.uri) ?? tracker, uri = tracker.uri, cal = clock.cal, generation = generation
        let linked = healthLinked(tracker), start = linked.map(healthFirstDay) ?? healthToday
        guard let source = health.source, health.isAvailable, !health.ledger.isHeld, let sport = healthSport(tracker),
              let since = JSDate.parse("\(HealthHistory.dawn)T00:00:00", cal: cal), let until = JSDate.parse("\(start)T00:00:00", cal: cal),
              let found = try? await source.workouts(sport: sport, since: since, until: until, cal: cal),
              !Task.isCancelled, generation == self.generation else { return nil }
        // A copy still waiting to be sent isn't made: it shows only here.
        let waiting = Set(queuedPast(of: uri).map(\.rkey))
        var held = heldEntryRkeys, ledger = health.ledger.entry(uri)
        for rkey in waiting { held[rkey] = nil }
        ledger.copied.removeAll(where: waiting.contains)
        return await Self.listed(found, tracker: tracker, start: start, rows: entries(for: uri).filter { !waiting.contains($0.rkey) }, held: held,
                                 ledger: ledger, picked: linked?.entry?.picked ?? [],
                                 trackerNames: Dictionary(trackers.map { ($0.uri, $0.tracker.name) }, uniquingKeysWith: { first, _ in first }),
                                 now: clock.now(), dates: Dates(cal: cal, words: DateWords(locale: clock.locale, cal: cal)), viewer: unitsViewer)
    }
}

/// What Apple Health says as the step opens.
private struct HealthPastAnswer: Sendable {
    var first: String?
    var limitedFrom: String?
    var typed: Set<String>
}

/// Whichever is first: the answer, or the end of the wait.
@MainActor private final class HealthPastRace<Answer: Sendable> {
    private var continuation: CheckedContinuation<Answer?, Never>?
    var timer: StoreTimer?

    init(_ continuation: CheckedContinuation<Answer?, Never>) { self.continuation = continuation }

    func end(_ answer: Answer?) {
        timer?.cancel()
        timer = nil
        continuation?.resume(returning: answer)
        continuation = nil
    }
}

extension TrackerStore {
    /// The answer, if there is one in three seconds. A question that fails has
    /// none.
    private func inThreeSeconds<Answer: Sendable>(_ ask: @escaping @MainActor () async throws -> Answer) async -> Answer? {
        await withCheckedContinuation { continuation in
            let race = HealthPastRace(continuation)
            let task = Task { race.end(try? await ask()) }
            race.timer = timers.after(.seconds(3)) {
                task.cancel()
                race.end(nil)
            }
        }
    }

    @concurrent private static func listed(_ found: [HealthWorkout], tracker: TrackerRef, start: String, rows: [EntryRef], held: [String: String],
                                           ledger: HealthWorkoutLedger.Entry, picked: Set<String>, trackerNames: [String: String], now: Date,
                                           dates: Dates, viewer: UnitsViewer) async -> [HealthPastWorkout]? {
        let rows = HealthPast.workouts(found, tracker: tracker, start: start, rows: rows, held: held, ledger: ledger, picked: picked,
                                       trackerNames: trackerNames, now: now, dates: dates, viewer: viewer)
        return Task.isCancelled ? nil : rows
    }

    /// What a later change is a change of (§3.1). A copy still waiting to be
    /// sent isn't made: it shows only here.
    private func pastAsItIs(_ linked: HealthLinked, start: String, typed: Set<String>) -> HealthPastStep.Was {
        let uri = linked.tracker.uri, waiting = Set(queuedPast(of: uri).map(\.rkey))
        let stored = entries(for: uri).filter { !waiting.contains($0.rkey) }, held = Set(stored.map(\.rkey))
        guard !linked.isWorkout else {
            // One that a row of the tracker's own is comes and goes with that.
            let own = health.ledger.entry(uri).sameAs.filter { held.contains($0.value) }
            let picked = (linked.entry?.picked ?? []).subtracting(own.keys)
            let first = picked.lazy.compactMap { TID.micros(of: $0) }.min().map { clock.cal.dayKey(JSEpoch.date(ms: $0 / 1000)) }
            return .init(firstDay: first.map { Analytics.precedes($0, start) ? $0 : start } ?? start, picked: picked, stored: picked.intersection(held))
        }
        func earlier(_ rows: [RepoRecord]) -> [String] {
            rows.compactMap { $0.value["date"]?.stringValue }.filter { Analytics.precedes($0, start) }
        }
        return .init(firstDay: healthHistory(linked).firstDay, copiedDays: earlier(stored.filter { jsTruthy($0.value["auto"]) }),
                     shownDays: earlier(readEntries(for: uri).filter { !held.contains($0.rkey) }).filter { !typed.contains($0) })
    }

    // MARK: Where it stands (§1.4)

    /// nil when it reads nothing here.
    func pastStanding(_ linked: HealthLinked) -> HealthPastStanding? {
        guard linked.reads, let entry = linked.entry, entry.syncHere else { return nil }
        // What the job has done and where it waits is told by this alone.
        _ = healthPastRevision
        let uri = linked.tracker.uri, first = healthFirstDay(linked), past = healthSession.past
        var out = HealthPastStanding(firstDay: first)
        let copy = entry.receipt?.copy
        let mayCopy = copy != nil && HealthGate.copyHold(link: linked.link, source: linked.source, entry: entry, tracker: healthFacts(linked.tracker),
                                                         flags: health.flags) == nil
        var wanted: Set<String> = []
        if linked.isWorkout {
            out.isCut = entry.limitedFrom != nil
            if let picked = entry.picked {
                let ledger = health.ledger.entry(uri), held = Set(entries(for: uri).map(\.rkey))
                let shown = Set((health.overlay.entriesByTracker[uri] ?? []).map(\.rkey))
                out.picked = picked.count { held.contains($0) || shown.contains($0) || ledger.sameAs[$0].map(held.contains) == true }
                wanted = picksWanted(linked)
            }
        } else {
            let history = healthHistory(linked)
            out.isAll = history == .all
            out.isCut = entry.limitedFrom.map { Analytics.precedes(history.firstDay, $0) } ?? false
            // Only once a year of it is in, and only while there is more.
            if let from = health.overlay.readFrom[uri], Analytics.precedes(first, from), let shared = past.firstDays[uri]?.day {
                out.isReading = Analytics.precedes(shared, from)
            }
        }
        if mayCopy, let copy {
            let queued = queuedPast(of: uri).count, isAgreed = copy.copyPast && copy.pastCopiedAt == nil
            let left = queued + (isAgreed || copy.picked != nil ? pastToCopy(linked, copy, limit: .max).count : 0)
            out.isCopying = queued > 0 || isAgreed || left > 0 || !wanted.isDisjoint(with: copy.picked ?? [])
            out.left = left
        }
        if !wanted.isEmpty {
            out.left = wanted.count
            out.isBringingIn = true
        }
        if out.isReading { out.left = 0 }
        if out.isCopying { out.resumesAt = past.pause?.until }
        return out
    }
}
