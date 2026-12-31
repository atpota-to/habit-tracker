// The past workouts someone ticked, brought in and copied (docs/ios/port/
// 26-health-history.md §3.6, §5.3): the steps of the job in
// `TrackerStore+HealthPast` for a workout tracker. What its own window holds is
// read by its passes (`TrackerStore+HealthWorkouts`).
//
// ONLY WHAT WAS TICKED COMES IN, BY ITS KEY. A pick that Apple Health doesn't
// give is asked for once while the app runs. One whose workout is deleted there
// is a pick no more.

import Foundation

/// The workouts of one sport from `since` to before `until`, as Apple Health
/// gave them.
struct HealthFoundWorkouts: Sendable {
    var sport: SportID
    /// Local days.
    var since: String
    var until: String
    /// Newest first, each under its key; one without isn't here.
    var workouts: [(rkey: String, workout: HealthWorkout)]
}

extension TrackerStore {
    // MARK: Bringing in

    /// Routes were saved for workouts of some days: the picked ones shown from
    /// before the window are brought in again, with theirs.
    func forgetEarlierRows(of linked: HealthLinked, _ days: Set<String>) {
        let first = healthFirstDay(linked)
        health.overlay.keepRows(of: linked.tracker.uri) { row in
            let day = row.value["date"]?.stringValue ?? ""
            return !days.contains(day) || !Analytics.precedes(day, first)
        }
    }

    /// The picked workouts that are neither here yet nor known not to come.
    func picksWanted(_ linked: HealthLinked) -> Set<String> {
        guard var wanted = linked.entry?.picked, !wanted.isEmpty else { return [] }
        let uri = linked.tracker.uri, ledger = health.ledger.entry(uri)
        wanted.subtract((health.overlay.entriesByTracker[uri] ?? []).map(\.rkey))
        wanted.subtract(entries(for: uri).map(\.rkey))
        wanted.subtract(ledger.copied)
        wanted.subtract(ledger.sameAs.keys)
        wanted.subtract(healthSession.past.unanswered[uri] ?? [])
        // One of its window is read with the rest of it. Keys are in the order of
        // their times, and there can be thousands, asked for as often as the
        // tracker's settings are drawn.
        guard !wanted.isEmpty, let start = midnight(healthFirstDay(linked)), let end = TID.from(micros: JSEpoch.ms(start) * 1000) else { return [] }
        return wanted.filter { Analytics.precedes($0, end) }
    }

    private func midnight(_ day: String) -> Date? { JSDate.parse("\(day)T00:00:00", cal: clock.cal) }

    /// Reads the workouts someone picked and shows them: all of them at once,
    /// or the newest ones with their routes.
    ///
    /// - Returns: nil when there is none left to read.
    func bringInPicked(_ linked: HealthLinked) async -> Bool? {
        let uri = linked.tracker.uri, wanted = picksWanted(linked), generation = generation, cal = clock.cal
        guard !wanted.isEmpty, let source = health.source, let sport = healthSport(linked.tracker),
              let first = wanted.lazy.compactMap({ TID.micros(of: $0) }).min().map({ cal.dayKey(JSEpoch.date(ms: $0 / 1000)) }) else { return nil }
        // What was copied before can't be read yet.
        guard !health.ledger.isHeld else { return leavePast(uri) }
        let start = healthFirstDay(linked), routes = healthRoutes(linked.tracker)
        /// Is it as it was, so that what was read is for it?
        func isStill() -> Bool {
            healthLinked(uri).map { linked.isSame(as: $0) && readsHealth($0) && healthRoutes($0.tracker) == routes } ?? false
        }
        var some: [HealthWorkout], asked: Set<String>
        do {
            var found = healthSession.past.found[uri]
            if found.map({ $0.sport != sport || Analytics.precedes(first, $0.since) || $0.until != start }) ?? true {
                guard let since = midnight(first), let until = midnight(start) else { return nil }
                let given = try await source.workouts(sport: sport, since: since, until: until, cal: cal)
                guard generation == self.generation else { return false }
                found = HealthFoundWorkouts(sport: sport, since: first, until: start, workouts: await Self.keyed(given, cal: cal))
                guard generation == self.generation else { return false }
                healthSession.past.found[uri] = found
            }
            let given = (found?.workouts ?? []).filter { wanted.contains($0.rkey) }
            // A route is some 30 ms, so those come in a portion at a time.
            let portion = routes == nil ? given : Array(given.prefix(Self.healthPastLot))
            some = portion.map(\.workout)
            asked = Set(portion.map(\.rkey)).union(wanted.subtracting(given.map(\.rkey)))
            guard isStill() else { return true }
            if let routes {
                let missing = Set(HealthWorkouts.needsRoute(some, tracker: linked.tracker, routes: routes, rows: entries(for: uri), held: heldEntryRkeys,
                                                            ledger: health.ledger.entry(uri), overlay: [], windowStart: start, picked: wanted, cal: cal))
                guard let read = try await withRoutes(some, missing, routes, source, while: isStill) else { return generation == self.generation }
                some = read
            }
        } catch {
            health.log(.info, "health: picked workouts not read, tried again later")
            return generation == self.generation ? leavePast(uri) : false
        }
        let plan = await Self.plan(some, tracker: linked.tracker, routes: routes, rows: entries(for: uri), held: heldEntryRkeys,
                                   ledger: health.ledger.entry(uri), windowStart: start, picked: wanted, now: clock.now(), cal: cal)
        guard generation == self.generation else { return false }
        guard isStill(), let now = healthLinked(uri) else { return true }
        // One may have been unticked meanwhile.
        let picked = now.entry?.picked ?? []
        health.ledger.pair(plan.sameAs, in: uri)
        health.overlay.changeWorkouts(uri, adding: plan.overlay.filter { picked.contains($0.rkey) }, heartRate: plan.heartRate)
        health.overlay.setReadFor(uri, HealthReadFor(now, routes: routes))
        asked.subtract(plan.overlay.map(\.rkey))
        asked.subtract(plan.sameAs.keys)
        healthSession.past.unanswered[uri, default: []].formUnion(asked)
        healthPastRevision += 1
        return true
    }

    /// Some workouts with the routes of those named, read one after another.
    ///
    /// - Returns: nil once `isStill` says they are for nothing any more.
    private func withRoutes(_ workouts: [HealthWorkout], _ uuids: Set<String>, _ routes: RouteVisibility, _ source: any HealthSource,
                            while isStill: () -> Bool) async throws -> [HealthWorkout]? {
        let generation = generation
        var out = workouts
        for i in out.indices where uuids.contains(out[i].uuid) {
            do {
                out[i].route = try await source.route(of: out[i].uuid, visibility: routes)
            } catch HealthSourceError.notAsked {
                return out
            }
            guard generation == self.generation, isStill() else { return nil }
        }
        return out
    }

    /// A workout tracker's sport, where this build knows it.
    func healthSport(_ tracker: TrackerRef) -> SportID? { Workout.storedSportOf(tracker).flatMap(SportID.init(rawValue:)) }

    // Thousands of them take a moment, which nothing drawn should wait for.

    @concurrent private static func keyed(_ workouts: [HealthWorkout], cal: JSCalendar) async -> [(rkey: String, workout: HealthWorkout)] {
        // A key begins with when its workout started.
        workouts.compactMap { w in HealthWorkouts.rkey(w, cal: cal).map { (rkey: $0, workout: w) } }.sorted { Analytics.precedes($1.rkey, $0.rkey) }
    }

    @concurrent private static func plan(_ some: [HealthWorkout], tracker: TrackerRef, routes: RouteVisibility?, rows: [EntryRef], held: [String: String],
                                         ledger: HealthWorkoutLedger.Entry, windowStart: String, picked: Set<String>, now: Date,
                                         cal: JSCalendar) async -> HealthWorkoutPlan {
        HealthWorkouts.plan(some, tracker: tracker, routes: routes, rows: rows, held: held, ledger: ledger, windowStart: windowStart, picked: picked,
                            now: now, cal: cal)
    }

    // MARK: Copying

    /// The next lot of a workout tracker's earlier workouts, read again first.
    func copyPastWorkouts(_ linked: HealthLinked, _ copy: CopyConsent) async -> Bool {
        let uri = linked.tracker.uri, generation = generation, cal = clock.cal
        guard copy.picked != nil || copy.copyPast && copy.pastCopiedAt == nil, !health.ledger.isHeld, let source = health.source,
              let sport = healthSport(linked.tracker),
              HealthGate.copyHold(link: linked.link, source: linked.source, entry: linked.entry, tracker: healthFacts(linked.tracker),
                                  flags: health.flags) == nil else { return false }
        pairHealthWorkouts(uri)
        let lot = pastToCopy(linked, copy, limit: Self.healthPastLot), days = lot.compactMap { $0.value["date"]?.stringValue }
        guard let newest = days.first, let oldest = days.last else {
            // Of its window only a pass that Apple Health did answer says that
            // all of it is here.
            if copy.pastCopiedAt == nil, !copy.copyPast || healthSession.past.answered.contains(uri) { healthPastCopied(uri, copy) }
            return false
        }
        guard let since = midnight(oldest), let until = CheckinModel(cal: cal).addDays(newest, 1).flatMap(midnight) else { return leavePast(uri) }
        let shown = Dictionary(lot.map { ($0.rkey, $0) }, uniquingKeysWith: { first, _ in first }), routes = healthRoutes(linked.tracker)
        /// May they still be copied, as what they were read for?
        func isStill() -> Bool {
            guard mayCopyPast(uri), let now = healthLinked(uri) else { return false }
            return linked.isSame(as: now) && readsHealth(now) && hasReadEntries(of: now.tracker) && healthRoutes(now.tracker) == routes
        }
        var still: [HealthWorkout]
        beginGiven(uri)
        do {
            let given = try await source.workouts(sport: sport, since: since, until: until, cal: cal)
            // It gives none of them: deleted, or refused since.
            if given.isEmpty, try await firstSharedDay(linked, again: true) == nil { return generation == self.generation ? leavePast(uri) : false }
            guard generation == self.generation else { return false }
            guard isStill() else { return leavePast(uri) }
            still = given.compactMap { workout in
                guard let rkey = HealthWorkouts.rkey(workout, cal: cal), let row = shown[rkey] else { return nil }
                var workout = workout
                workout.route = row.value["route"]?.objectValue
                return workout
            }
            // A route may be deleted without its workout.
            if let routes {
                let drawn = Set(still.lazy.filter { $0.route != nil }.map(\.uuid))
                guard let read = try await withRoutes(still, drawn, routes, source, while: isStill) else {
                    return generation == self.generation ? leavePast(uri) : false
                }
                still = read
            }
        } catch {
            health.log(.info, "health: workouts not read again, tried again later")
            return generation == self.generation ? leavePast(uri) : false
        }
        guard generation == self.generation, let now = healthLinked(uri) else { return false }

        let keys = Set(still.compactMap { HealthWorkouts.rkey($0, cal: cal) })
        dropPicks(Set(shown.keys).subtracting(keys), of: uri)
        let plan = HealthWorkouts.plan(still, tracker: now.tracker, routes: routes, rows: entries(for: uri), held: heldEntryRkeys,
                                       ledger: health.ledger.entry(uri), windowStart: oldest, picked: keys, now: clock.now(), cal: cal)
        health.ledger.pair(plan.sameAs, in: uri)
        // Asked again: without a pick, an agreement may cover less.
        let written = healthLinked(uri).map { copyWorkouts(plan.copies, $0, .copyPast) } ?? []
        // One just copied is a stored row now, with its heart rate beside it.
        let left = plan.overlay.filter { !written.contains($0.rkey) }
        health.overlay.changeWorkouts(uri, adding: left, removing: Set(shown.keys),
                                      heartRate: plan.heartRate.merging(heartRateBeside(plan.overlay, written)) { _, own in own })
        healthPastRevision += 1
        // One that may not be written yet, as with a private column whose place
        // isn't known: all of it waits.
        return written.isEmpty && !left.isEmpty ? leavePast(uri) : true
    }

    /// Before Apple Health is asked for workouts to copy. What changes there
    /// before the answer is dealt with empties `given`, and it stays empty.
    func beginGiven(_ uri: String) {
        if healthSession.past.given[uri] == nil { healthSession.past.given[uri] = [] }
    }

    /// Asks for the workouts whose copies wait to be sent, and takes out those
    /// that aren't there any more.
    ///
    /// - Returns: false when Apple Health couldn't say.
    func readWaitingWorkouts(_ waiting: [OutboxOp], _ linked: HealthLinked) async -> Bool {
        let uri = linked.tracker.uri, days = waiting.compactMap(\.day), generation = generation, cal = clock.cal
        guard let source = health.source, let sport = healthSport(linked.tracker), let since = days.min(by: Analytics.precedes).flatMap(midnight),
              let until = days.max(by: Analytics.precedes).flatMap({ CheckinModel(cal: cal).addDays($0, 1) }).flatMap(midnight) else { return false }
        beginGiven(uri)
        do {
            let there = try await source.workouts(sport: sport, since: since, until: until, cal: cal)
            if there.isEmpty, try await firstSharedDay(linked, again: true) == nil { return false }
            guard generation == self.generation else { return false }
            let keys = Set(there.compactMap { HealthWorkouts.rkey($0, cal: cal) }), gone = Set(waiting.map(\.rkey)).subtracting(keys)
            healthSession.past.given[uri]?.formUnion(keys)
            guard !gone.isEmpty else { return true }
            purgeHealthPuts(of: uri) { $0.isPastCopy && gone.contains($0.rkey) }
            dropPicks(gone, of: uri)
            return true
        } catch {
            health.log(.info, "health: waiting workouts not read again, tried again later")
            return false
        }
    }
}
