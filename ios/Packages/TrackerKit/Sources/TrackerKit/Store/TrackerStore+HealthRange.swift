// How far back a tracker goes here, and what its figures were read for
// (docs/ios/port/26-health-history.md §3.2, §3.5, §3.6).
//
// ROWS ARE FOR THE TRACKER THEY WERE READ FOR. Its unit, its columns or its
// sport may change on any device, so after every load and every edit, and before
// a copy, what this device shows of it is held against what it is now. Rows of
// something else go, and are read again.

import Foundation

extension TrackerStore {
    // MARK: The window (§3.2)

    var healthToday: String { clock.cal.dayKey(clock.now()) }

    /// How far back it was asked to go, by this version or the one before.
    func healthHistory(_ linked: HealthLinked) -> HealthHistory {
        HealthPast.history(of: linked.entry ?? HealthDeviceEntry(), linkedAt: linked.link.linkedAt, today: healthToday, cal: clock.cal)
    }

    /// The first day it shows; of a workout tracker, the first of its window,
    /// with none of the picked ones before it.
    func healthFirstDay(_ linked: HealthLinked) -> String {
        guard !linked.isWorkout else { return healthWindowStart(linked) }
        return HealthPast.windowFirst(healthHistory(linked), consent: linked.entry?.receipt?.copy, limitedFrom: linked.entry?.limitedFrom)
    }

    /// The day a workout tracker was linked on, or the first the person asked
    /// to have copied, and never one Apple Health doesn't share.
    private func healthWindowStart(_ linked: HealthLinked) -> String {
        var first = clock.cal.dayKey(linked.link.linkedAt.flatMap { JSDate.parse($0, cal: clock.cal) } ?? clock.now())
        if let copy = linked.entry?.receipt?.copy, copy.copyPast, let past = copy.pastFrom, Analytics.precedes(past, first) { first = past }
        if let limit = linked.entry?.limitedFrom, Analytics.precedes(first, limit) { first = limit }
        return first
    }

    /// How far back a tracker of days or sessions goes once nothing earlier is
    /// copied: as far as it did for the copying (§1.4).
    func historyKept(_ linked: HealthLinked) -> HealthHistory {
        let history = healthHistory(linked), first = HealthPast.windowFirst(history, consent: linked.entry?.receipt?.copy, limitedFrom: nil)
        return Analytics.precedes(first, history.firstDay) ? .from(first) : history
    }

    /// The same of a workout tracker, whose window begins earlier for the
    /// copying: those shown here from before the window it goes back to are
    /// picked ones from here on.
    ///
    /// - Parameter copies: rows the tracker is about to lose, which show here
    ///   instead.
    func picksKept(_ linked: HealthLinked, losing copies: Set<String>) -> Set<String>? {
        let picked = linked.entry?.picked
        guard linked.isWorkout else { return picked }
        var stopped = linked
        stopped.entry?.receipt?.copy = nil
        let first = healthFirstDay(linked), start = healthFirstDay(stopped)
        guard Analytics.precedes(first, start) else { return picked }
        let uri = linked.tracker.uri, stored = Set(entries(for: uri).map(\.rkey)).subtracting(copies)
        let here = readEntries(for: uri).filter { row in
            guard let day = row.value["date"]?.stringValue, !stored.contains(row.rkey) else { return false }
            return Analytics.precedes(day, start) && !Analytics.precedes(day, first)
        }.map(\.rkey)
        return here.isEmpty ? picked : (picked ?? []).union(here)
    }

    /// Those of some days it shows: from its first day on, and any day typed
    /// through Apple Health, which is the person's own log.
    func inHealthRange(_ days: Set<String>, of linked: HealthLinked) -> Set<String> {
        let first = healthFirstDay(linked), early = days.filter { Analytics.precedes($0, first) }
        guard !early.isEmpty, linked.isTypedThrough else { return days.subtracting(early) }
        let shown = Set((health.overlay.entriesByTracker[linked.tracker.uri] ?? []).compactMap { $0.value["date"]?.stringValue })
        return days.subtracting(early.subtracting(shown))
    }

    /// What is read as a tracker begins to be filled in, and whenever its rows
    /// went: the last days, which are copied too, and the newest year of the
    /// rest. The job reads what is older.
    ///
    /// - Parameter wentRows: rows went, so days typed before its range too.
    func healthDueAfresh(_ linked: HealthLinked, wentRows: Bool) -> HealthDue {
        let days = healthDays(Self.healthWindow)
        guard !linked.isWorkout else { return HealthDue(days: days, force: true) }
        let slice = HealthPast.slice(first: healthFirstDay(linked), readFrom: health.overlay.readFrom[linked.tracker.uri], today: healthToday,
                                     cal: clock.cal)
        return HealthDue(days: inHealthRange(days, of: linked), past: Set(slice ?? []), typed: wentRows && linked.isTypedThrough, force: true)
    }

    // MARK: The first shared day (§3.5)

    /// The first day Apple Health shares of its type, asked for once; nil when
    /// it gives none, which a refusal looks like too, and is asked again the
    /// next time.
    ///
    /// - Parameter again: asked whatever is known: an empty answer about the
    ///   past may be a refusal since.
    func firstSharedDay(_ linked: HealthLinked, again: Bool = false) async throws -> String? {
        guard let source = health.source, let metric = linked.link.metric else { return nil }
        let uri = linked.tracker.uri, asked = HealthFirstDay.Asked(metric: metric, sport: Workout.storedSportOf(linked.tracker),
                                                                   limitedFrom: linked.entry?.limitedFrom)
        if !again, let known = healthSession.past.firstDays[uri], known.asked == asked { return known.day }
        let generation = generation
        let day = try await source.firstDay(metric: metric, sport: asked.sport.flatMap(SportID.init(rawValue:)), cal: clock.cal)
        guard generation == self.generation else { return nil }
        let first = day.map { HealthFirstDay(asked: asked, day: $0) }
        if healthSession.past.firstDays[uri] != first {
            healthSession.past.firstDays[uri] = first
            healthPastRevision += 1
        }
        return day
    }

    // MARK: What its rows were read for

    /// Holds what is shown of a tracker against the tracker as it is, and takes
    /// out what was read for another unit, type, sport, column or route, and
    /// what was read from before its range.
    ///
    /// - Returns: whether any went, so that what is missing is read again.
    @discardableResult
    func followHealth(_ linked: HealthLinked) -> Bool {
        let isNarrower = followRange(linked)
        return followTracker(linked) || isNarrower
    }

    /// Its range may begin later than what was read: it was copied from further
    /// back and that is done, or the app was gone before the overlay was
    /// written. A limit takes out nothing: what it no longer shares can't be
    /// read again.
    private func followRange(_ linked: HealthLinked) -> Bool {
        let uri = linked.tracker.uri, overlay = health.overlay
        guard !linked.isWorkout, let from = overlay.readFrom[uri] else { return false }
        let first = HealthPast.windowFirst(healthHistory(linked), consent: linked.entry?.receipt?.copy, limitedFrom: nil)
        guard Analytics.precedes(from, first) else { return false }
        overlay.setReadFrom(uri, first)
        return overlay.keepRows(of: uri) { !Analytics.precedes($0.value["date"]?.stringValue ?? "", first) }
    }

    private func followTracker(_ linked: HealthLinked) -> Bool {
        let uri = linked.tracker.uri, overlay = health.overlay
        var now = HealthReadFor(linked, routes: healthRoutes(linked.tracker))
        guard let was = overlay.readFor[uri] else {
            // From before it was kept: they count for the tracker as it is.
            if overlay.entriesByTracker[uri] != nil || overlay.heartRate[uri] != nil { overlay.setReadFor(uri, now) }
            return false
        }
        // Whether there is a place for private ones isn't known yet.
        if routeWriteState(linked.tracker) == .loading { now.raw["routes"] = was.raw["routes"] }
        guard was != now else { return false }

        healthSession.past.unanswered[uri] = nil
        if linked.isWorkout, was.isSameKind(as: now) {
            // The window is read whole each time, in place of what is there.
            let first = healthFirstDay(linked)
            overlay.keepRows(of: uri) { !Analytics.precedes($0.value["date"]?.stringValue ?? "", first) }
            overlay.setReadFor(uri, now)
        } else {
            overlay.forget(trackerURI: uri)
            healthSession.past.found[uri] = nil
            // What waits to be sent is of what it was, too.
            healthSession.past.read[uri] = nil
            // Its runs aren't rides.
            if was.raw["sport"] != now.raw["sport"], let entry = health.device.entry(uri) {
                dropPicks((entry.picked ?? []).union(entry.receipt?.copy?.picked ?? []), of: uri)
            }
        }
        return true
    }

    /// A tracker filled in here was changed, by hand: what Apple Health gives
    /// it is worked out again where that depends on it. A workout tracker's
    /// columns, sport and routes say what is read of a workout, and a number's
    /// measure what its figures are in.
    func healthFollows(_ before: RepoRecord) {
        let uri = before.uri, overlay = health.overlay
        guard health.device.entry(uri)?.syncHere == true else { return }
        if overlay.readFor[uri] == nil, let was = healthLinked(before) { _ = followTracker(was) }
        guard let now = healthLinked(uri), readsHealth(now) else { return }
        let wentRows = followHealth(now)
        let keys = now.isWorkout ? ["sport", "fields", "routes"] : ["unit", "scale", "dimension"]
        guard wentRows || keys.contains(where: { before.value[$0] != now.tracker.value[$0] }) else {
            if before.tracker.isArchived, !now.tracker.tracker.isArchived { continueHealthPast() }
            return
        }
        let generation = generation, due = healthDueAfresh(now, wentRows: wentRows)
        Task {
            guard generation == self.generation else { return }
            await syncHealth(uri, due)
            guard generation == self.generation else { return }
            continueHealthPast()
        }
    }

    // MARK: What is done with (§4.5)

    /// A copy taken out of the queue may have reached the host all the same, its
    /// answer lost. Where the tracker has the newest days that count as still to
    /// copy, they are done with, or one deleted since would be copied again.
    func countCopied(_ linked: HealthLinked) {
        let uri = linked.tracker.uri
        guard !linked.isWorkout, let copy = linked.entry?.receipt?.copy, copy.pastDone != nil || copy.copyPast, hasReadEntries(of: linked.tracker)
        else { return }
        func day(_ row: EntryRef) -> String { row.value["date"]?.stringValue ?? "" }
        let before = copy.pastDone ?? copy.from, stored = Set(entries(for: uri).filter { jsTruthy($0.value["auto"]) }.map(\.rkey))
        let shown = (health.overlay.entriesByTracker[uri] ?? []).filter { Analytics.precedes(day($0), before) }
        let left = shown.lazy.filter { !stored.contains($0.rkey) }.map(day).max(by: Analytics.precedes) ?? ""
        guard let done = shown.lazy.map(day).filter({ Analytics.precedes(left, $0) }).min(by: Analytics.precedes) else { return }
        health.device.update(uri) { if $0.receipt?.copy == copy { $0.receipt?.copy?.pastDone = done } }
    }

    // MARK: Picked workouts (§3.6)

    /// Workouts that aren't brought in any more, for this device and for what
    /// it agreed to copy: Apple Health has them no longer, or the sport is
    /// another one.
    func dropPicks(_ rkeys: Set<String>, of uri: String) {
        guard let entry = health.device.entry(uri), !rkeys.isDisjoint(with: (entry.picked ?? []).union(entry.receipt?.copy?.picked ?? [])) else { return }
        func left(_ picked: Set<String>?) -> Set<String>? { picked.map { $0.subtracting(rkeys) }.flatMap { $0.isEmpty ? nil : $0 } }
        let picked = left(entry.picked), agreed = left(entry.receipt?.copy?.picked)
        health.device.update(uri) {
            $0.picked = picked
            $0.receipt?.copy?.picked = agreed
        }
    }

    /// One workout, one row: those shown here that a row of the tracker's own
    /// now is, from a file or logged by hand, are known for it from here on,
    /// with the heart rate Apple Health has for it beside it.
    func pairHealthWorkouts(_ uri: String) {
        guard !health.ledger.isHeld, let shown = health.overlay.entriesByTracker[uri], currentTracker(uri).map(Workout.isWorkout) == true else { return }
        let same = HealthPast.pairs(shown, rows: entries(for: uri), known: health.ledger.entry(uri).sameAs, cal: clock.cal)
        guard !same.isEmpty else { return }
        health.ledger.pair(same, in: uri)
        var cells: [String: [JSONValue]] = [:]
        for row in shown {
            guard let stored = same[row.rkey] else { continue }
            let own = HealthWorkouts.heartRate(in: row.value["fields"]?.arrayValue ?? [])
            if !own.isEmpty { cells[stored] = own }
        }
        health.overlay.changeWorkouts(uri, heartRate: cells)
    }
}
