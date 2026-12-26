// Apple Health's workouts into the workout tracker that reads their sport
// (docs/ios/port/20-healthkit.md §7.6; C-209 to C-211, C-217): shown on this
// device, and written as the rows a file import writes, where the person agreed
// to that.
//
// The whole window is read again each time, because which workout is new
// depends on the others: one is a row already, or the same run twice. In the
// background, where there are seconds, only its last month: what is older stays
// as it is shown, and is read when the app is in front. A workout from before
// the window is here only when someone picked it, and stays as it is too
// (`TrackerStore+HealthPicks`).
//
// NOTHING IS COPIED ON A GUESS. A copy waits for every record of the account
// (one already there would lose what was written on it), for what this device
// copied before (one deleted would come back), and for the private space to be
// found or known not to be there (its private figures would be lost, as a row is
// copied once).

import Foundation

extension TrackerStore {
    /// For how long after a workout a route that wasn't there is asked for
    /// again, in milliseconds: a day.
    private static let lateRoute: Double = 24 * 60 * 60 * 1000

    /// The most days read in the background.
    private static let backgroundWindow = 30

    /// One question to Apple Health, and what its answer changes.
    func readHealthWorkouts(_ uri: String, _ due: HealthDue) async {
        guard !health.ledger.isHeld else { return stillUnread(uri, due) }
        guard let source = health.source, let linked = healthLinked(uri), readsHealth(linked),
              let sport = healthSport(linked.tracker) else { return }
        let window = healthWindow(linked), routes = healthRoutes(linked.tracker), generation = generation, cal = clock.cal
        guard let since = JSDate.parse("\(window.first)T00:00:00", cal: cal) else { return }
        var found: [HealthWorkout], gone: Set<String>, routesAsked = true, isAnswered: Bool
        beginGiven(uri)
        do {
            found = try await source.workouts(sport: sport, since: since, until: clock.now(), cal: cal)
            guard generation == self.generation else { return }
            isAnswered = window.isWhole && !found.isEmpty
            if window.isWhole, found.isEmpty, let copy = linked.entry?.receipt?.copy, copy.copyPast, copy.pastCopiedAt == nil {
                // None in its window, or it may have been refused since.
                isAnswered = (try? await firstSharedDay(linked, again: true)) != nil
                guard generation == self.generation else { return }
            }
            gone = try await goneWorkouts(linked, due.deleted, before: window.first, sport: sport, source)
            guard generation == self.generation else { return }
            let new = routesToRead(&found, for: linked.tracker, routes, windowStart: window.first, due)
            if let routes {
                for i in found.indices where new.contains(found[i].uuid) {
                    do {
                        found[i].route = try await source.route(of: found[i].uuid, visibility: routes)
                    } catch HealthSourceError.notAsked {
                        routesAsked = false
                    }
                    guard generation == self.generation else { return }
                    // Turned off, or its routes were, meanwhile: no more is read.
                    guard routesAsked, let now = healthLinked(uri), linked.isSame(as: now), healthRoutes(now.tracker) == routes else { break }
                }
            }
        } catch {
            health.log(.info, "health: workouts not read, tried again later")
            if generation == self.generation { stillUnread(uri, due) }
            return
        }
        guard var now = healthLinked(uri), readsHealth(now) else { return }
        guard linked.isSame(as: now), healthRoutes(now.tracker) == routes else {
            healthSession.due[uri, default: HealthDue()].add(due)
            return
        }
        if !gone.isEmpty {
            dropPicks(gone, of: uri)
            health.overlay.changeWorkouts(uri, removing: gone)
            now.entry = health.device.entry(uri)
        }

        let plan = HealthWorkouts.plan(found, tracker: now.tracker, routes: routes, rows: entries(for: uri), held: heldEntryRkeys,
                                       ledger: health.ledger.entry(uri), windowStart: window.first, picked: now.entry?.picked ?? [],
                                       now: clock.now(), cal: cal)
        var written: Set<String> = []
        if !hasReadEntries(of: now.tracker) {
            // What the tracker holds isn't known whole yet.
            healthSession.awaitingLoad[uri, default: HealthDue()].add(due)
        } else {
            health.ledger.pair(plan.sameAs, in: uri)
            written = copyWorkouts(plan.copies, now, .forward)
        }
        if isAnswered { healthSession.past.answered.insert(uri) }
        // One just copied is a stored row now, with its heart rate beside it.
        let heartRate = plan.heartRate.merging(heartRateBeside(plan.overlay, written)) { _, own in own }
        // With the routes never asked for, none is known not to be there: they
        // are all asked for with the next pass.
        showWorkouts(now, plan.overlay.filter { !written.contains($0.rkey) }, heartRate, in: window, routes: routesAsked ? routes : nil)
        health.overlay.setReadFor(uri, HealthReadFor(now, routes: routes))
        // The rest of the window is read whenever the app comes to the front;
        // that its routes are to be, only this remembers.
        let missed = due.routes.filter { Analytics.precedes($0, window.first) && !Analytics.precedes($0, window.start) }
        if !window.isWhole, routes != nil, due.allRoutes || !missed.isEmpty {
            stillUnread(uri, HealthDue(routes: missed, allRoutes: due.allRoutes))
        }
    }

    /// The local days a workout tracker reads.
    private struct HealthWindow {
        /// `healthFirstDay`.
        var start: String
        /// The first read now.
        var first: String
        var isWhole: Bool { !Analytics.precedes(start, first) }
    }

    /// Of the rows from before `first`, those whose workout is among the ones
    /// deleted. A deleted uuid only suggests its row, so Apple Health is asked
    /// for the workouts of each one's day (26 §3.6).
    private func goneWorkouts(_ linked: HealthLinked, _ deleted: Set<String>, before first: String, sport: SportID,
                              _ source: any HealthSource) async throws -> Set<String> {
        guard !deleted.isEmpty else { return [] }
        // Of a day that isn't shared any more it can't be told.
        let cal = clock.cal, model = CheckinModel(cal: cal), limit = linked.entry?.limitedFrom ?? ""
        let earlier = (health.overlay.entriesByTracker[linked.tracker.uri] ?? []).filter { row in
            let day = row.value["date"]?.stringValue ?? ""
            return Analytics.precedes(day, first) && HealthGate.isOnOrAfter(day, limit)
        }
        var gone = HealthPast.maybeGone(earlier, deleted: deleted, cal: cal)
        for day in Set(earlier.lazy.filter { gone.contains($0.rkey) }.compactMap { $0.value["date"]?.stringValue }) {
            guard let since = JSDate.parse("\(day)T00:00:00", cal: cal),
                  let until = model.addDays(day, 1).flatMap({ JSDate.parse("\($0)T00:00:00", cal: cal) }) else { continue }
            gone.subtract(try await source.workouts(sport: sport, since: since, until: until, cal: cal).compactMap { HealthWorkouts.rkey($0, cal: cal) })
        }
        return gone
    }

    private func healthWindow(_ linked: HealthLinked) -> HealthWindow {
        let start = healthFirstDay(linked), today = healthToday
        guard !health.isInFront(), let month = CheckinModel(cal: clock.cal).addDays(today, Double(1 - Self.backgroundWindow)),
              Analytics.precedes(start, month) else { return HealthWindow(start: start, first: start) }
        return HealthWindow(start: start, first: month)
    }

    /// What this device shows of a workout tracker is now this, and of the days
    /// not read what it was; before its window, what someone picked.
    ///
    /// - Parameter routes: where the routes of these rows go; nil when they are
    ///   all to be asked for again.
    private func showWorkouts(_ linked: HealthLinked, _ rows: [EntryRef], _ heartRate: [String: [JSONValue]], in window: HealthWindow,
                              routes: RouteVisibility?) {
        let uri = linked.tracker.uri, shown = health.overlay.entriesByTracker[uri] ?? [], held = health.overlay.heartRate[uri]
        var rows = rows, heartRate = heartRate, routes = routes
        func isEarlier(_ row: EntryRef) -> Bool { Analytics.precedes(row.value["date"]?.stringValue ?? "", window.start) }
        if let picked = linked.entry?.picked { rows += shown.filter { isEarlier($0) && picked.contains($0.rkey) } }
        if let held {
            for row in entries(for: uri) where heartRate[row.rkey] == nil && isEarlier(row) { heartRate[row.rkey] = held[row.rkey] }
        }
        if !window.isWhole {
            func isLeft(_ row: EntryRef) -> Bool {
                let day = row.value["date"]?.stringValue ?? ""
                return Analytics.precedes(day, window.first) && !Analytics.precedes(day, window.start)
            }
            var left = shown.filter(isLeft)
            if health.overlay.routes[uri] != routes {
                // Theirs were read to go elsewhere.
                for i in left.indices { left[i].value["route"] = nil }
                routes = nil
            }
            rows += left
            if let held {
                for row in entries(for: uri) where heartRate[row.rkey] == nil && isLeft(row) { heartRate[row.rkey] = held[row.rkey] }
            }
        }
        health.overlay.replaceWorkouts(trackerURI: uri, rows, heartRate: heartRate, knownFrom: linked.entry?.limitedFrom, routes: routes)
    }

    /// Where its routes go now; nil: none is read.
    func healthRoutes(_ tracker: RepoRecord) -> RouteVisibility? {
        WorkoutImport.readerRoutes(tracker, writeState: routeWriteState(tracker))
    }

    /// Gives each workout the route this device has read, and says whose to ask
    /// for. All of them, when the tracker's routes have come to go elsewhere:
    /// one kept whole isn't one with its ends cut off. And those that were seen
    /// to change: a route may be saved long after its workout.
    private func routesToRead(_ found: inout [HealthWorkout], for tracker: RepoRecord, _ routes: RouteVisibility?,
                              windowStart: String, _ due: HealthDue) -> Set<String> {
        let uri = tracker.uri, cal = clock.cal, nowMs = Double(JSEpoch.ms(clock.now()))
        guard let routes else { return [] }
        var asked: Set<String> = []
        if health.overlay.routes[uri] == routes, !due.allRoutes {
            let shown = Dictionary((health.overlay.entriesByTracker[uri] ?? []).map { ($0.rkey, $0) }, uniquingKeysWith: { _, last in last })
            for i in found.indices {
                guard let rkey = HealthWorkouts.rkey(found[i], cal: cal), let row = shown[rkey] else { continue }
                let ended = JSDate.parseMs(found[i].endedAt ?? found[i].startedAt, cal: cal) ?? nowMs
                // A track can start after midnight, a little later than its workout.
                let days = [row.value["date"]?.stringValue ?? "", cal.dayKey(JSEpoch.date(ms: Int(ended)))]
                guard due.routes.isDisjoint(with: days) else { continue }
                found[i].route = row.value["route"]?.objectValue
                if found[i].route != nil || nowMs - ended > Self.lateRoute { asked.insert(rkey) }
            }
        }
        return Set(HealthWorkouts.needsRoute(found, tracker: tracker, routes: routes, rows: entries(for: uri), held: heldEntryRkeys,
                                             ledger: health.ledger.entry(uri), overlay: asked, windowStart: windowStart, cal: cal))
    }

    /// The heart rate of rows just written, which they don't have themselves.
    func heartRateBeside(_ rows: [EntryRef], _ written: Set<String>) -> [String: [JSONValue]] {
        var cells: [String: [JSONValue]] = [:]
        for row in rows where written.contains(row.rkey) {
            let own = HealthWorkouts.heartRate(in: row.value["fields"]?.arrayValue ?? [])
            if !own.isEmpty { cells[row.rkey] = own }
        }
        return cells
    }

    /// Writes the rows the person agreed to have in the tracker, in one import.
    ///
    /// - Parameter mode: a pass copies what is on or after the consent day, the
    ///   job what is before it.
    /// - Returns: the rkeys written.
    func copyWorkouts(_ copies: [HealthWorkoutCopy], _ linked: HealthLinked, _ mode: PublishMode) -> Set<String> {
        let tracker = linked.tracker, uri = tracker.uri, facts = healthFacts(tracker)
        var agreed = copies.compactMap { copy -> ImportWorkout? in
            guard let backfill = publishesHealth(linked, facts, day: copy.date, rkey: copy.rkey, mode) else { return nil }
            return ImportWorkout(rkey: copy.rkey, startedAt: copy.startedAt, endedAt: copy.endedAt, fields: copy.fields, route: copy.route,
                                 backfill: backfill || copy.importBackfill)
        }
        let hidden = Set(FieldPrivacy.privateFieldKeys(tracker).map(CodeUnits.init))
        if !hidden.isEmpty, privatePartSpace == nil, !agreed.isEmpty {
            // Not known yet: all of it waits.
            guard partsUnreachable else { return [] }
            // There is nowhere to keep them, as the copying was agreed to.
            agreed = agreed.compactMap { workout in
                var workout = workout
                workout.fields.removeAll { $0.objectValue?["key"]?.stringValue.map { hidden.contains(CodeUnits($0)) } ?? false }
                return workout.fields.isEmpty ? nil : workout
            }
        }
        guard !agreed.isEmpty else { return [] }
        let written = importWorkouts(tracker, agreed, now: clock.now(), visibility: TrackerVisibility.unlisted.rawValue,
                                     origin: Self.healthOrigin).written
        health.ledger.copied(written, into: uri)
        healthSession.past.given[uri]?.formUnion(written)
        return Set(written)
    }
}
