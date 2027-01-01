// Apple Health's figures into the trackers that read it (docs/ios/port/
// 25-health-opt-in.md §9.5; 20-healthkit.md §7.2, §7.3): asked for here, shown on
// this device, and written to the tracker only where the person agreed to
// that, for that tracker, on this device.
//
// A PASS reads some days of one tracker again and makes everything said of
// those days agree with it. Two of one tracker never run at once, and what
// comes in meanwhile is one more pass. After every wait it looks again: with
// another account bound, the tracker deleted, or the link changed, what it was
// told is of no use to anyone.
//
// A DAY NOT READ IS STILL OWED. A phone that is locked answers nothing at all:
// those days are asked for again with the next pass, however old they are, and
// whoever said that they changed is told to say so again.
//
// AN EMPTY ANSWER PROVES NOTHING. Apple Health doesn't say that it won't
// share a type; it says there is nothing. So a copied day goes only when other
// days did come back, or when its sample was seen to go (`vouched`).
//
// THE PAST IS ONLY SHOWN (26-health-history.md §3.5). A pass copies and deletes
// for the last days and those a change named; what it reads beyond them is
// copied, where that was agreed, by the job in `TrackerStore+HealthPast`.

import Foundation

extension TrackerStore {
    /// How far back a pass of its own accord reads (20 §7.3).
    public static let healthWindow = 7
    /// Today's figure moves all day: it is copied at most this often.
    static let healthTodayInterval: Duration = .seconds(15 * 60)
    /// `OutboxOp.origin` of what is copied from Apple Health (C-210).
    static let healthOrigin = OutboxOp.healthOrigin
}

public extension TrackerStore {
    /// Reads what this device keeps about Apple Health again, if it couldn't at
    /// launch. For the app to call when it comes to the front.
    func reloadHealth() {
        health.device.reload()
        health.ledger.reload()
    }

    /// Reads the last days of every tracker that fills in here. For the app to
    /// call when it comes to the front, in the background refresh, and when
    /// another account is bound; every load ends with one.
    func reconcileRecentDays() async {
        guard let did, mayWrite(did), health.isAvailable else { return }
        let generation = generation
        await readHealthSettings()
        guard generation == self.generation else { return }
        for uri in filledIn.map(\.uri) {
            guard let linked = healthLinked(uri) else { continue }
            let days = healthDays(Self.healthWindow)
            await syncHealth(uri, HealthDue(days: linked.isWorkout ? days : inHealthRange(days, of: linked), force: true))
            guard generation == self.generation else { return }
        }
        continueHealthPast()
    }

    /// Something of these types changed in Apple Health.
    ///
    /// - Parameters:
    ///   - metrics: `HealthMetric` ids.
    ///   - days: the local days the samples added and deleted fall on. nil: it
    ///     can't be told which, so the last ones are read. One from more than a
    ///     year ago is read by the job, when the app is in front.
    ///   - deleted: the UUIDs of samples deleted, which say nothing of their
    ///     day. One that made an entry here is told by that entry's key; one
    ///     that was part of a day's figure can't be, so the last days are read.
    /// - Returns: false when it isn't all dealt with: Apple Health couldn't be
    ///   read, or the account's records, which it needs, aren't whole yet
    ///   (`healthNeedsAccount`). What isn't is still to come while the app runs;
    ///   to have it after a relaunch, the caller says it again (it doesn't move
    ///   its place in Apple Health's changes).
    @discardableResult
    func healthChanged(_ metrics: Set<String>, days: Set<String>?, deleted: Set<String> = []) async -> Bool {
        let generation = generation, isOlder = !(days ?? []).isSubset(of: healthDays(Self.healthWindow))
        let isDone = await readChanged({ metrics.contains($0.link.metric ?? "") }, needing: { healthNeedsAccount(metrics) }) { linked in
            guard !linked.isWorkout else {
                healthSession.past.found[linked.tracker.uri] = nil
                healthSession.past.given[linked.tracker.uri] = nil
                return HealthDue(days: days ?? healthDays(Self.healthWindow), deleted: deleted)
            }
            return await changedDue(linked, days, deleted)
        }
        guard generation == self.generation else { return false }
        // The last days are read again each time the account is. What an older
        // one is now, or from where the job is to read it again, is on disk
        // before the change is done with, or a relaunch would never know; and
        // all of it is, where it is done with before the account was read.
        if isOlder || !deleted.isEmpty || loadedAt == nil {
            guard await health.overlay.persist(), generation == self.generation else { return false }
        }
        continueHealthPast()
        return isDone
    }

    /// Routes of workouts were saved in Apple Health, or deleted. It says
    /// nothing of the workouts themselves, which only `healthChanged` does.
    ///
    /// - Parameters:
    ///   - days: the local days those saved are of; nil when it can't be told,
    ///     and then the last ones' are asked for again.
    ///   - wereDeleted: a route that is gone doesn't say whose it was, so every
    ///     one is asked for again.
    /// - Returns: as `healthChanged`.
    @discardableResult
    func healthRoutesChanged(days: Set<String>?, wereDeleted: Bool = false) async -> Bool {
        let due = HealthDue(routes: days ?? healthDays(Self.healthWindow), allRoutes: wereDeleted), generation = generation
        let isDone = await readChanged({ $0.isWorkout && healthRoutes($0.tracker) != nil },
                                       needing: { healthNeedsAccount([HealthMetric.workout.rawValue], ofRoutes: true) }) { linked in
            forgetEarlierRows(of: linked, days ?? [])
            return due
        }
        guard generation == self.generation else { return false }
        if loadedAt == nil {
            guard await health.overlay.persist(), generation == self.generation else { return false }
        }
        continueHealthPast()
        return isDone
    }

    /// Whether a change of these types has to wait for a whole read of the
    /// account (rule 9), which a start in the background leaves out. Not where
    /// its figures only go on this device's own overlay: every tracker it may
    /// be of is here, reads here, and has never been agreed to be copied from
    /// this device. That is asked of the receipt, which is this device's, and
    /// not of the record, which may have been changed elsewhere since.
    ///
    /// - Parameter ofRoutes: only the routes of workouts changed.
    func healthNeedsAccount(_ metrics: Set<String>, ofRoutes: Bool = false) -> Bool {
        guard loadedAt == nil else { return false }
        guard let did, !health.device.isHeld else { return true }
        return health.device.state.trackers.contains { uri, entry in
            guard entry.syncHere, HealthDeviceState.isOwn(uri, did), entry.metric.map(metrics.contains) ?? true else { return false }
            guard let linked = healthLinked(uri), linked.link.metric == entry.metric else { return true }
            guard linked.reads, linked.isWorkout || !ofRoutes else { return false }
            return entry.receipt?.copy != nil || !readsHealth(linked)
        }
    }

    /// `HealthGate.save` for what is logged by hand on this tracker, asked at
    /// the moment a sample of it is saved: whatever was agreed may have been
    /// taken back since the save was asked for.
    func maySaveToHealth(_ trackerURI: String) -> Bool {
        healthLinked(trackerURI).map { savesToHealth($0, isAuto: false) } ?? false
    }
}

extension TrackerStore {
    /// Reads again, one after another, the trackers something changed for.
    private func readChanged(_ isAbout: (HealthLinked) -> Bool, needing needsAccount: () -> Bool,
                             _ due: (HealthLinked) async -> HealthDue?) async -> Bool {
        guard let did, mayWrite(did), health.isAvailable, !health.device.isHeld else { return false }
        let generation = generation, changed = filledIn.compactMap(healthLinked).filter(isAbout)
        for linked in changed {
            if let due = await due(linked) { await syncHealth(linked.tracker.uri, due) }
            guard generation == self.generation else { return false }
        }
        guard !needsAccount() else { return false }
        return changed.allSatisfy { linked in
            let uri = linked.tracker.uri
            return healthSession.unread[uri] == nil && (healthSession.awaitingLoad[uri] == nil || linked.entry?.receipt?.copy == nil)
        }
    }

    /// What to read now of what changed for a tracker of days or sessions, and
    /// from where the job is to read again.
    private func changedDue(_ linked: HealthLinked, _ days: Set<String>?, _ deleted: Set<String>) async -> HealthDue? {
        let uri = linked.tracker.uri, overlay = health.overlay, generation = generation
        var linked = linked, changed = days ?? healthDays(Self.healthWindow), vouched = days ?? []
        if linked.isEvent {
            let gone = deletedDays(of: linked, deleted)
            changed.formUnion(gone)
            vouched.formUnion(gone)
        } else if !deleted.isEmpty {
            changed.formUnion(healthDays(Self.healthWindow))
        }
        if !changed.isSubset(of: healthDays(HealthPast.sliceDays)) {
            // An older one is read by the job when it is behind it. The pass
            // that runs may be taking it on, with an answer from before this.
            await healthSession.passes[uri]?.value
            guard generation == self.generation, let now = healthLinked(uri) else { return nil }
            linked = now
        }
        if let known = healthSession.past.firstDays[uri], changed.contains(where: { Analytics.precedes($0, known.day) }) {
            healthSession.past.firstDays[uri] = nil
        }
        let shown = inHealthRange(changed, of: linked), first = healthFirstDay(linked)
        let named = HealthPast.named(shown, readFrom: overlay.readFrom[uri], today: healthToday, cal: clock.cal)
        if let from = named.readFrom { overlay.setReadFrom(uri, from) }
        // A copy of one that waits doesn't go before it is read again.
        healthSession.past.read[uri]?.subtract(shown)
        // The job never comes to one typed before the range.
        let typed = shown.subtracting(named.now).filter { Analytics.precedes($0, first) }
        return HealthDue(days: named.now, vouched: vouched, past: typed)
    }

    /// The trackers this device fills in.
    private var filledIn: [RepoRecord] {
        trackers.filter { t in healthLinked(t).map(readsHealth) ?? false }
    }

    /// Is every entry the tracker has known here (rule 9)? A private space may
    /// not give its own when the rest of the load comes back.
    func hasReadEntries(of tracker: RepoRecord) -> Bool {
        loadedAt != nil && (tracker.spaceURI.map(spaceEntryReads.contains) ?? true)
    }

    /// The days of the entries those samples made in one tracker.
    private func deletedDays(of linked: HealthLinked, _ uuids: Set<String>) -> Set<String> {
        guard !uuids.isEmpty else { return [] }
        let uri = linked.tracker.uri
        let rkeys = Set(uuids.map { HealthDerivation.eventRkey(trackerURI: uri, uuid: $0) })
        let held = entries(for: uri) + (health.overlay.entriesByTracker[uri] ?? [])
        return Set(held.filter { rkeys.contains($0.rkey) }.compactMap { $0.value["date"]?.stringValue })
    }

    /// Today and the days before it, `count` in all.
    func healthDays(_ count: Int) -> Set<String> {
        let model = CheckinModel(cal: clock.cal), today = clock.cal.dayKey(clock.now())
        return Set((0 ..< count).compactMap { model.addDays(today, Double(-$0)) })
    }

    /// Every day of `first ..< end`.
    func healthDays(from first: String, to end: String) -> Set<String> {
        let model = CheckinModel(cal: clock.cal)
        var days: Set<String> = [], day = first
        while Analytics.precedes(day, end) {
            days.insert(day)
            guard let next = model.addDays(day, 1), Analytics.precedes(day, next) else { break }
            day = next
        }
        return days
    }

    /// The first day shared of each type whose history is limited, and whether
    /// each that saves still may, asked again: both are changed in Settings,
    /// not here.
    private func readHealthSettings() async {
        guard let access = health.access, let did else { return }
        func mine() -> [(uri: String, metric: String)] {
            health.device.state.trackers.compactMap { uri, entry in
                guard entry.syncHere, HealthDeviceState.isOwn(uri, did), let metric = entry.metric else { return nil }
                return (uri, metric)
            }
        }
        let metrics = Set(mine().map(\.metric))
        guard !metrics.isEmpty else { return }
        let generation = generation
        let limits = await access.limitedFrom(metrics, cal: clock.cal)
        guard generation == self.generation else { return }
        for (uri, metric) in mine() where metrics.contains(metric) {
            // A tracker not loaded says nothing of its link.
            let entry = health.device.entry(uri), saves = healthLinked(uri).map { isSaveTaken($0.link) } ?? entry?.savesHere ?? false
            guard entry?.limitedFrom != limits[metric] || entry?.savesHere != saves else { continue }
            health.device.update(uri) {
                $0.limitedFrom = limits[metric]
                $0.savesHere = saves
            }
        }
    }

    // MARK: After a load

    /// A load landed. What was read before the account's records were whole is
    /// copied now, and the last days are read again.
    ///
    /// - Parameter whole: every read of it came back.
    func healthLoadLanded(whole: Bool) {
        guard let did else { return }
        if healthSession.heldForLoad {
            healthSession.heldForLoad = false
            scheduleFlush()
        }
        guard health.device.state.trackers.keys.contains(where: { HealthDeviceState.isOwn($0, did) }) else { return }
        if whole { forgetGoneHealth(did) }
        // What was changed on the web, or another device.
        for linked in trackers.compactMap(healthLinked) where linked.reads && linked.entry?.syncHere == true {
            if followHealth(linked) { healthSession.due[linked.tracker.uri, default: HealthDue()].add(healthDueAfresh(linked, wentRows: true)) }
            pairHealthWorkouts(linked.tracker.uri)
            if whole { countCopied(linked) }
        }
        let generation = generation
        if whole {
            for (uri, due) in healthSession.awaitingLoad { healthSession.due[uri, default: HealthDue()].add(due) }
            healthSession.awaitingLoad = [:]
        }
        Task {
            guard generation == self.generation else { return }
            await reconcileRecentDays()
            guard generation == self.generation else { return }
            saveRecentToHealth()
        }
    }

    /// Trackers deleted on another device, and links that changed or stopped
    /// reading there: what this one keeps of them goes, as it does when they
    /// change here. One in a space may only not have been read.
    private func forgetGoneHealth(_ did: String) {
        for (uri, entry) in health.device.state.trackers where HealthDeviceState.isOwn(uri, did) {
            guard currentTracker(uri) != nil else {
                if !SpaceURI.isSpace(uri) { forgetHealth(of: uri) }
                continue
            }
            let linked = healthLinked(uri), metric = linked?.link.metric
            let isSameType = metric.map { JSText.utf8Equal($0, entry.metric ?? "") } ?? false
            if isSameType, linked?.reads == true { continue }
            health.overlay.forget(trackerURI: uri)
            health.ledger.remove(uri)
            healthSession.past.forget(uri)
            // How far back it went, and what was agreed, were for what it was.
            guard entry.history != nil || entry.picked != nil || entry.receipt?.copy != nil || metric != nil && !isSameType else { continue }
            health.device.update(uri) {
                if let metric { $0.metric = metric }
                $0.history = nil
                $0.picked = nil
                $0.receipt?.copy = nil
            }
        }
    }

    /// Everything this device keeps of a tracker about Apple Health: it is
    /// deleted, or uses it no more.
    func forgetHealth(of uri: String) {
        if health.device.entry(uri) != nil { health.device.remove(uri) }
        health.overlay.forget(trackerURI: uri)
        health.ledger.remove(uri)
        healthSession.due[uri] = nil
        healthSession.awaitingLoad[uri] = nil
        healthSession.unread[uri] = nil
        healthSession.unsaved[uri] = nil
        healthSession.past.forget(uri)
        healthSession.todayCopiedAt[uri] = nil
        healthSession.todayTimers.removeValue(forKey: uri)?.cancel()
    }

    // MARK: A pass

    func syncHealth(_ uris: [String], _ due: HealthDue) async {
        let generation = generation
        for uri in uris {
            await syncHealth(uri, due)
            guard generation == self.generation else { return }
        }
    }

    /// Reads a tracker's days again, and returns once that is done, by this
    /// call or the one under way.
    func syncHealth(_ uri: String, _ due: HealthDue) async {
        guard did != nil else { return }
        healthSession.due[uri, default: HealthDue()].add(due)
        if let pass = healthSession.passes[uri] { return await pass.value }
        if let unread = healthSession.unread.removeValue(forKey: uri) { healthSession.due[uri, default: HealthDue()].add(unread) }
        let generation = generation
        let pass = Task {
            while generation == self.generation, var due = healthSession.due.removeValue(forKey: uri) {
                if let linked = healthLinked(uri), readsHealth(linked), followHealth(linked) { due.add(healthDueAfresh(linked, wentRows: true)) }
                if healthLinked(uri)?.isWorkout == true { await readHealthWorkouts(uri, due) } else { await readHealthDays(uri, due) }
            }
            if generation == self.generation { healthSession.passes[uri] = nil }
        }
        healthSession.passes[uri] = pass
        await pass.value
    }

    /// One question to Apple Health, and what its answer changes.
    private func readHealthDays(_ uri: String, _ due: HealthDue) async {
        guard let source = health.source, let linked = healthLinked(uri), !linked.isWorkout, readsHealth(linked) else { return }
        let today = healthToday, limit = linked.entry?.limitedFrom, generation = generation
        func shared(_ days: Set<String>) -> Set<String> {
            days.filter { !Analytics.precedes(today, $0) && HealthGate.isOnOrAfter($0, limit ?? "") }
        }
        // What was still to be read may be from before its range by now.
        var days = shared(inHealthRange(due.days, of: linked)), past = shared(inHealthRange(due.past, of: linked)), typed: Set<String> = []
        var derived: [AutoEntryDiff.Derived], isBelieved = false
        do {
            if due.typed, linked.isTypedThrough {
                typed = shared(Set(try await source.saved(for: linked.tracker, link: linked.link).compactMap { $0.value["date"]?.stringValue }))
                past.formUnion(typed)
            }
            past.subtract(days)
            guard !days.isEmpty || !past.isEmpty else { return }
            if linked.isEvent {
                derived = try await healthSessions(linked, source, &days, &past)
            } else {
                let asked = days.union(past)
                let values = try await source.dailyValues(linked.link, of: linked.tracker, days: asked.sorted(by: Analytics.precedes), cal: clock.cal)
                derived = HealthDerivation.entries(values.filter { asked.contains($0.day) }, linked.link, of: linked.tracker)
            }
            guard generation == self.generation else { return }
            if !past.isEmpty {
                // Nothing at all may be a refusal since, so its first day is
                // asked for again.
                let isEmpty = !derived.contains { past.contains($0.date) }
                isBelieved = (try? await firstSharedDay(linked, again: isEmpty)) != nil
            }
        } catch {
            health.log(.info, "health: not read, tried again later")
            // The past is asked for again until it has been read.
            if generation == self.generation, !due.days.isEmpty || due.typed { stillUnread(uri, due.typed ? due : due.withoutPast) }
            return
        }
        guard generation == self.generation, let now = healthLinked(uri), readsHealth(now) else { return }
        guard linked.isSame(as: now) else {
            // Its unit or its link changed meanwhile: these are not its figures.
            healthSession.due[uri, default: HealthDue()].add(due)
            return
        }
        // Its range may have been narrowed meanwhile.
        days = inHealthRange(days, of: now)
        past = inHealthRange(past, of: now).union(past.intersection(typed))
        derived = derived.filter { days.contains($0.date) || past.contains($0.date) }
        // Not believed, the past only gains what did come back.
        let read = isBelieved ? past : past.intersection(due.vouched.union(derived.map(\.date)))
        showHealth(now, derived, on: days.union(read), limitedFrom: limit)
        followWaiting(now, on: days.union(read))
        if isBelieved {
            // Not one that changed since it was asked for.
            healthSession.past.read[uri, default: []].formUnion(past.subtracting(healthSession.due[uri]?.days ?? []))
            let reached = HealthPast.reached(days.union(past), readFrom: health.overlay.readFrom[uri], today: today, cal: clock.cal)
            if let reached { health.overlay.setReadFrom(uri, reached) }
        }
        guard !days.isEmpty else { return }
        if hasReadEntries(of: now.tracker) {
            copyHealth(now, derived.filter { days.contains($0.date) }, on: days, due)
        } else {
            // What the tracker holds isn't known whole yet.
            healthSession.awaitingLoad[uri, default: HealthDue()].add(due.withoutPast)
        }
    }

    /// The sessions of some days, and of every day between: what is asked for
    /// is all of them since a day, or from one to another. `days` and `past`
    /// become the days there is an answer for. One question where the past goes
    /// on from the last days, else one for each.
    private func healthSessions(_ linked: HealthLinked, _ source: any HealthSource, _ days: inout Set<String>,
                                _ past: inout Set<String>) async throws -> [AutoEntryDiff.Derived] {
        let cal = clock.cal, model = CheckinModel(cal: cal)
        guard let end = model.addDays(healthToday, 1) else { return [] }
        func sessions(from first: String, to end: String?) async throws -> [AutoEntryDiff.Derived] {
            guard let since = JSDate.parse("\(first)T00:00:00", cal: cal) else { return [] }
            return try await source.events(linked.link, of: linked.tracker, since: since, until: end.flatMap { JSDate.parse("\($0)T00:00:00", cal: cal) },
                                           cal: cal)
        }
        let recent = days.min(by: Analytics.precedes)
        if let recent { days = healthDays(from: recent, to: end) }
        var found: [AutoEntryDiff.Derived] = []
        if let first = past.min(by: Analytics.precedes), let after = past.max(by: Analytics.precedes).flatMap({ model.addDays($0, 1) }) {
            past = healthDays(from: first, to: after).subtracting(days)
            // Up to the last days, or to now: with no end.
            if after == end || recent.map({ !Analytics.precedes(after, $0) }) == true {
                found = try await sessions(from: recent.map { Analytics.precedes($0, first) ? $0 : first } ?? first, to: nil)
            } else {
                found = try await sessions(from: first, to: after)
                if let recent { found += try await sessions(from: recent, to: nil) }
            }
        } else if let recent {
            found = try await sessions(from: recent, to: nil)
        }
        let asked = days.union(past)
        return found.filter { asked.contains($0.date) }
    }

    /// Asked for again with the next pass, while the tracker still reads here.
    func stillUnread(_ uri: String, _ due: HealthDue) {
        guard healthLinked(uri).map(readsHealth) == true else { return }
        healthSession.unread[uri, default: HealthDue()].add(due)
    }

    /// What this device shows for those days is now this.
    private func showHealth(_ linked: HealthLinked, _ derived: [AutoEntryDiff.Derived], on days: Set<String>, limitedFrom: String?) {
        let uri = linked.tracker.uri, held = health.overlay.entriesByTracker[uri] ?? []
        let kept = held.filter { !days.contains($0.value["date"]?.stringValue ?? "") }
        let read = derived.map { record(.entry, $0.rkey, HealthDerivation.record($0, of: linked.tracker), space: linked.tracker.spaceURI) }
        if Set(kept + read) != Set(held) || health.overlay.knownFrom[uri] != limitedFrom {
            health.overlay.replace(trackerURI: uri, entries: kept + read, knownFrom: limitedFrom)
        }
        health.overlay.setReadFor(uri, HealthReadFor(linked, routes: nil))
    }

    // MARK: Copying

    /// Writes to the tracker what the person agreed to have there, and nothing
    /// else.
    private func copyHealth(_ linked: HealthLinked, _ derived: [AutoEntryDiff.Derived], on days: Set<String>, _ due: HealthDue) {
        let tracker = linked.tracker, uri = tracker.uri, facts = healthFacts(tracker), today = healthToday
        let agreed = days.reduce(into: [String: Bool]()) { $0[$1] = publishesHealth(linked, facts, day: $1, .forward) }
        guard !agreed.isEmpty else { return }
        let sure = Set(agreed.keys.filter { !derived.isEmpty || due.vouched.contains($0) })
        let held = entries(for: uri)
        var ops = AutoEntryDiff.diff(derived: derived.filter { agreed[$0.date] != nil }, existing: held,
                                     mode: .health(deletableDays: sure), compareKeys: nil)
        if let left = todayWait(uri, force: due.force), ops.contains(where: { $0.date == today }), held.contains(where: {
            $0.value["date"]?.stringValue == today && jsTruthy($0.value["auto"])
        }) {
            ops.removeAll { $0.date == today }
            copyTodayLater(uri, after: left)
        }
        if tracker.substrate?.usesDayRkey != true { ops = Self.sessionOps(ops, held: held) }
        guard !ops.isEmpty else { return }
        if ops.contains(where: { $0.date == today }) { healthSession.todayCopiedAt[uri] = timers.now }
        var gone: [String] = [], puts: [(rkey: String, value: JSONObject)] = []
        for op in ops {
            switch op {
            case .delete(let rkey, _): gone.append(rkey)
            case .put(let derived): puts.append((derived.rkey, HealthDerivation.record(derived, of: tracker, backfill: agreed[derived.date] ?? false)))
            }
        }
        keepCopies(puts, deleting: gone, of: tracker)
    }

    /// What there is to do of a pass's changes to sessions. One is copied once:
    /// Apple Health never changes it, so other times or another category are
    /// its owner's, and one that starts at the same moment is the same, saved
    /// there again. One with a note stays when it goes from there, as a workout
    /// does (I-85).
    private static func sessionOps(_ ops: [AutoEntryDiff.Op], held: [RepoRecord]) -> [AutoEntryDiff.Op] {
        let byRkey = Dictionary(held.map { ($0.rkey, $0) }, uniquingKeysWith: { _, last in last })
        var gone: Set<String> = []
        for case .delete(let rkey, _) in ops where byRkey[rkey].map(isOnlyACopy) == true { gone.insert(rkey) }
        let starts = Set(held.lazy.filter { jsTruthy($0.value["auto"]) && !gone.contains($0.rkey) }.compactMap { $0.value["startedAt"]?.stringValue })
        return ops.filter { op in
            guard case .put(let session) = op else { return gone.contains(op.rkey) }
            return byRkey[op.rkey] == nil && !starts.contains(session.fields["startedAt"]?.stringValue ?? "")
        }
    }

    /// Is an entry as the app copied it? A day corrected by hand is `auto` no
    /// more, and a session someone wrote on has their note.
    static func isOnlyACopy(_ entry: RepoRecord) -> Bool {
        jsTruthy(entry.value["auto"]) && !jsTruthy(entry.value["note"])
    }

    /// Writes copies into a tracker of days or sessions, and takes others out,
    /// in one change.
    func keepCopies(_ puts: [(rkey: String, value: JSONObject)], deleting gone: [String] = [], of tracker: RepoRecord) {
        let entry = TrackerCollection.entry, uri = tracker.uri
        var rows = Dictionary(entries(for: uri).map { ($0.rkey, $0) }, uniquingKeysWith: { _, last in last })
        for rkey in gone { rows[rkey] = nil }
        for put in puts { rows[put.rkey] = record(entry, put.rkey, put.value, space: tracker.spaceURI) }
        entriesByTracker[uri] = Array(rows.values).inEntryOrder()
        if tracker.substrate == .time { findTimerConflicts() }
        persist()
        enqueueBatch(gone.map { BatchItem(type: .delete, collection: entry.nsid, rkey: $0, space: tracker.spaceURI, origin: Self.healthOrigin, base: ["auto": true]) }
            + puts.map { BatchItem(type: .put, collection: entry.nsid, rkey: $0.rkey, record: $0.value, origin: Self.healthOrigin) })
    }

    /// How long until today's figure may be copied again; nil: now.
    private func todayWait(_ uri: String, force: Bool) -> Duration? {
        guard !force, let last = healthSession.todayCopiedAt[uri] else { return nil }
        let left = Self.healthTodayInterval - (timers.now - last)
        return left > .zero ? left : nil
    }

    private func copyTodayLater(_ uri: String, after left: Duration) {
        guard healthSession.todayTimers[uri] == nil else { return }
        healthSession.todayTimers[uri] = timers.after(left) { [weak self] in
            guard let self else { return }
            healthSession.todayTimers[uri] = nil
            let today = clock.cal.dayKey(clock.now())
            Task { await self.syncHealth(uri, HealthDue(days: [today], vouched: [], force: true)) }
        }
    }
}
