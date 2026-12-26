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

import Foundation

extension TrackerStore {
    /// How far back a pass of its own accord reads (20 §7.3).
    public static let healthWindow = 7
    /// How far back a tracker is first read: a year, which its page can show.
    static let healthFirstRead = 365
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
        let due = HealthDue(days: healthDays(Self.healthWindow), force: true)
        await syncHealth(filledIn.map(\.uri), due)
        guard generation == self.generation else { return }
        continueHealthPast()
    }

    /// Something of these types changed in Apple Health.
    ///
    /// - Parameters:
    ///   - metrics: `HealthMetric` ids.
    ///   - days: the local days the samples added and deleted fall on. nil: it
    ///     can't be told which, so the last ones are read.
    ///   - deleted: the UUIDs of samples deleted, which say nothing of their
    ///     day. One that made an entry here is told by that entry's key; one
    ///     that was part of a day's figure can't be, so the last days are read.
    /// - Returns: false when it isn't all dealt with: Apple Health couldn't be
    ///   read, or the account's records aren't whole yet. What isn't is still
    ///   to come while the app runs; to have it after a relaunch, the caller
    ///   says it again (it doesn't move its place in Apple Health's changes).
    @discardableResult
    func healthChanged(_ metrics: Set<String>, days: Set<String>?, deleted: Set<String> = []) async -> Bool {
        let due = days.map { HealthDue(days: $0, vouched: $0) } ?? HealthDue(days: healthDays(Self.healthWindow))
        return await readChanged({ metrics.contains($0.link.metric ?? "") }) { linked in
            var due = due
            if linked.isEvent {
                let gone = deletedDays(of: linked, deleted)
                due.add(HealthDue(days: gone, vouched: gone))
            } else if !deleted.isEmpty {
                due.add(HealthDue(days: healthDays(Self.healthWindow)))
            }
            return due
        }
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
        let due = HealthDue(routes: days ?? healthDays(Self.healthWindow), allRoutes: wereDeleted)
        return await readChanged({ $0.isWorkout && healthRoutes($0.tracker) != nil }) { _ in due }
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
    private func readChanged(_ isAbout: (HealthLinked) -> Bool, _ due: (HealthLinked) -> HealthDue) async -> Bool {
        guard let did, mayWrite(did), health.isAvailable, !health.device.isHeld else { return false }
        let generation = generation, changed = filledIn.compactMap(healthLinked).filter(isAbout)
        for linked in changed {
            await syncHealth(linked.tracker.uri, due(linked))
            guard generation == self.generation else { return false }
        }
        return loadedAt != nil && changed.map(\.tracker.uri).allSatisfy {
            healthSession.unread[$0] == nil && healthSession.awaitingLoad[$0] == nil
        }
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
    private func healthDays(from first: String, to end: String) -> Set<String> {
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
            if let metric, !isSameType { health.device.update(uri) { $0.metric = metric } }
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
            while generation == self.generation, let due = healthSession.due.removeValue(forKey: uri) {
                if healthLinked(uri)?.isWorkout == true { await readHealthWorkouts(uri, due) } else { await readHealthDays(uri, due, .forward) }
            }
            if generation == self.generation { await copyHealthPast(uri) }
            if generation == self.generation { healthSession.passes[uri] = nil }
        }
        healthSession.passes[uri] = pass
        await pass.value
        // Asked for while the past was being copied.
        if generation == self.generation, healthSession.due[uri] != nil, healthSession.passes[uri] == nil {
            await syncHealth(uri, HealthDue())
        }
    }

    /// One question to Apple Health, and what its answer changes.
    ///
    /// - Returns: how many entries it came to; nil when it wasn't answered, or
    ///   isn't about this tracker any more.
    @discardableResult
    private func readHealthDays(_ uri: String, _ due: HealthDue, _ mode: PublishMode) async -> Int? {
        guard let source = health.source, let linked = healthLinked(uri), !linked.isWorkout, readsHealth(linked) else { return nil }
        let today = clock.cal.dayKey(clock.now()), limit = linked.entry?.limitedFrom
        var days = due.days.filter { !Analytics.precedes(today, $0) && HealthGate.isOnOrAfter($0, limit ?? "") }
        guard let first = days.min(by: Analytics.precedes) else { return nil }
        let generation = generation, cal = clock.cal
        let derived: [AutoEntryDiff.Derived]
        do {
            if linked.isEvent {
                guard let since = JSDate.parse("\(first)T00:00:00", cal: cal) else { return nil }
                // Every one since then, so of every day since then.
                if let after = CheckinModel(cal: cal).addDays(today, 1) { days = healthDays(from: first, to: after) }
                derived = try await source.events(linked.link, of: linked.tracker, since: since, cal: cal)
                    .filter { days.contains($0.date) }
            } else {
                let values = try await source.dailyValues(linked.link, of: linked.tracker, days: days.sorted(by: Analytics.precedes), cal: cal)
                derived = HealthDerivation.entries(values.filter { days.contains($0.day) }, linked.link, of: linked.tracker)
            }
        } catch {
            health.log(.info, "health: not read, tried again later")
            // The past is asked for again until it is copied.
            if mode == .forward, generation == self.generation { stillUnread(uri, due) }
            return nil
        }
        guard generation == self.generation, let now = healthLinked(uri), readsHealth(now) else { return nil }
        guard linked.isSame(as: now) else {
            // Its unit or its link changed meanwhile: these are not its figures.
            if mode == .forward { healthSession.due[uri, default: HealthDue()].add(due) }
            return nil
        }
        showHealth(now, derived, on: days, limitedFrom: limit)
        if !hasReadEntries(of: now.tracker) {
            // What the tracker holds isn't known whole yet.
            healthSession.awaitingLoad[uri, default: HealthDue()].add(due)
        } else {
            copyHealth(now, derived, on: days, due, mode)
        }
        return derived.count
    }

    /// A tracker filled in here was changed, by hand: what Apple Health gives
    /// it is worked out again where that depends on it. A workout tracker's
    /// columns, sport and routes say what is read of a workout, and a number's
    /// measure what its figures are in.
    func healthFollows(_ before: RepoRecord) {
        guard health.device.entry(before.uri)?.syncHere == true, let now = healthLinked(before.uri), readsHealth(now) else { return }
        let keys = now.isWorkout ? ["sport", "fields", "routes"] : ["unit", "scale", "dimension"]
        guard keys.contains(where: { before.value[$0] != now.tracker.value[$0] }) else { return }
        let generation = generation, due = HealthDue(days: healthDays(Self.healthFirstRead), force: true)
        Task {
            guard generation == self.generation else { return }
            await syncHealth(before.uri, due)
        }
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
        guard Set(kept + read) != Set(held) || health.overlay.knownFrom[uri] != limitedFrom else { return }
        health.overlay.replace(trackerURI: uri, entries: kept + read, knownFrom: limitedFrom)
    }

    // MARK: Copying

    /// Writes to the tracker what the person agreed to have there, and nothing
    /// else.
    private func copyHealth(_ linked: HealthLinked, _ derived: [AutoEntryDiff.Derived], on days: Set<String>, _ due: HealthDue,
                            _ mode: PublishMode) {
        let tracker = linked.tracker, uri = tracker.uri, facts = healthFacts(tracker), today = clock.cal.dayKey(clock.now())
        let agreed = days.reduce(into: [String: Bool]()) { $0[$1] = publishesHealth(linked, facts, day: $1, mode) }
        guard !agreed.isEmpty else { return }
        // The past is only ever added to.
        let sure = mode == .copyPast ? [] : Set(agreed.keys.filter { !derived.isEmpty || due.vouched.contains($0) })
        let held = entries(for: uri)
        var ops = AutoEntryDiff.diff(derived: derived.filter { agreed[$0.date] != nil }, existing: held,
                                     mode: .health(deletableDays: sure), compareKeys: nil)
        if let left = todayWait(uri, force: due.force), ops.contains(where: { $0.date == today }), held.contains(where: {
            $0.value["date"]?.stringValue == today && jsTruthy($0.value["auto"])
        }) {
            ops.removeAll { $0.date == today }
            copyTodayLater(uri, after: left)
        }
        guard !ops.isEmpty else { return }

        let entry = TrackerCollection.entry
        var rows = Dictionary(held.map { ($0.rkey, $0) }, uniquingKeysWith: { _, last in last })
        let items = ops.map { op in
            switch op {
            case .delete(let rkey, _):
                rows[rkey] = nil
                return BatchItem(type: .delete, collection: entry.nsid, rkey: rkey, space: tracker.spaceURI, origin: Self.healthOrigin)
            case .put(let derived):
                let value = HealthDerivation.record(derived, of: tracker, backfill: agreed[derived.date] ?? false)
                rows[derived.rkey] = record(entry, derived.rkey, value, space: tracker.spaceURI)
                return BatchItem(type: .put, collection: entry.nsid, rkey: derived.rkey, record: value, origin: Self.healthOrigin)
            }
        }
        if ops.contains(where: { $0.date == today }) { healthSession.todayCopiedAt[uri] = timers.now }
        entriesByTracker[uri] = Array(rows.values).inEntryOrder()
        if tracker.substrate == .time { findTimerConflicts() }
        persist()
        enqueueBatch(items)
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

    /// The days before the consent day the person asked to have copied too,
    /// once each time it is agreed. While nothing comes back it is asked again
    /// at the next pass.
    private func copyHealthPast(_ uri: String) async {
        guard let linked = healthLinked(uri), !linked.isWorkout, hasReadEntries(of: linked.tracker),
              let copy = linked.entry?.receipt?.copy, copy.copyPast,
              copy.pastCopiedAt == nil, let first = copy.pastFrom,
              publishesHealth(linked, healthFacts(linked.tracker), day: first, .copyPast) != nil else { return }
        let generation = generation
        let count = await readHealthDays(uri, HealthDue(days: healthDays(from: first, to: copy.from)), .copyPast)
        guard let count, count > 0, generation == self.generation else { return }
        healthPastCopied(uri, copy)
    }

    /// Says it is done, here and in the link, unless something else was agreed
    /// since.
    func healthPastCopied(_ uri: String, _ copy: CopyConsent) {
        let now = nowIso
        guard healthLinked(uri)?.entry?.receipt?.copy == copy else { return }
        health.device.update(uri) { if $0.receipt?.copy == copy { $0.receipt?.copy?.pastCopiedAt = now } }
        guard let tracker = currentTracker(uri), var link = tracker.tracker.health else { return }
        link.backfilledAt = now
        updateTracker(tracker, ["health": .set(.object(link.raw))])
    }
}
