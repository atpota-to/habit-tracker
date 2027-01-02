// Your trackers written (docs/ios/port/02-store.md §2.15, §2.26, §2.27, §3.4,
// vectors §5.33; `src/state/trackerStore.js#createTracker`, `#copyTracker`,
// `#updateTracker`, `#deleteTracker` and what reduces to them): one made, one
// copied, one changed, one deleted with all it logged.
//
// Whoever built the fields (New tracker, a copy, a challenge's clone, a seed),
// what is written passes the same backstops here, each only ever taking
// something out: a measure only where it measures (07 `cleanMeasure`, D-24), a
// column's visibility only on a form outside a space (08 `cleanFieldPrivacy`,
// D-26), routes only on a workout outside one (09 `cleanRoutes`, D-28), and no
// URI of another space (`LeakRule`).

import Foundation

// MARK: - Making one

public extension TrackerStore {
    /// `createTracker`. Without `space` it goes to the public repo; with one,
    /// the tracker and everything logged to it is kept in that space. Where it
    /// goes is settled here: moving it later would change its URI, and every
    /// URI that names it.
    ///
    /// - Parameter fields: its record but for `$type` and its dates. With no
    ///   `visibility` it takes the account's (D-6). A health tracker has no
    ///   default: every flow asks first, so one that got here unasked stays off
    ///   your profile (D-35).
    /// - Parameter free: it is for someone else's challenge, which counts
    ///   toward no limit (D-43).
    /// - Returns: nil with no account, or where the free limits leave no room
    ///   for one (said).
    @discardableResult
    func createTracker(_ substrate: Substrate, fields: JSONObject, space: String? = nil, free: Bool = false) -> RepoRecord? {
        guard !noAccount, free || refuseFull() == nil else { return nil }
        let collection = substrate.collection
        let space = space.flatMap { $0.isEmpty ? nil : $0 }
        let rkey = ids.tid(), now = nowIso
        // Nothing a tracker says nests past a handful of levels. A copy of a
        // stranger's could, and from your repo it would come back in every
        // listing, too deep for the page to be read.
        let fields = fields.filter { !$0.value.nests(past: 32) }
        let clean = FieldPrivacy.cleanFieldPrivacy(substrate: substrate, record: MeasureRecord.cleanMeasure(substrate, fields),
                                                   inSpace: space != nil) ?? fields
        var value: JSONObject = ["$type": .string(collection.nsid)]
        value.merge(clean) { _, given in given }
        value["createdAt"] = .string(now)
        value["updatedAt"] = .string(now)
        value = Workout.cleanRoutes(substrate: substrate.rawValue, value, inSpace: space != nil)
        if value["visibility"] == nil {
            value["visibility"] = .string((HealthData.isHealth(value) ? .unlisted : defaultVisibility).rawValue)
        }
        cleanPrompt(&value)
        // Nothing that broadcasts can see into a space, so "public" there would
        // claim a reach it doesn't have.
        if space != nil { value["visibility"] = .string(TrackerVisibility.unlisted.rawValue) }
        dropUnreachableSource(&value, space: space)
        if let steps = value["milestones"]?.arrayValue {
            value["milestones"] = .array(MilestoneOps.keepReachableLinks(steps, space: space))
        }
        // Everyone may like and reply unless it says otherwise, so only a
        // stricter default is written.
        if value["engagement"] == nil, let standing = preferences?.value["defaultEngagement"], jsTruthy(standing),
           standing != .string("everyone") {
            value["engagement"] = standing
        }
        let tracker = record(collection, rkey, value, space: space)
        trackers.insert(tracker, at: 0)
        persist()
        enqueuePut(collection, rkey, value, space: space)
        return tracker
    }

    /// `copyTracker`: someone's tracker, or one of yours, as a new one of your
    /// own. What it is set up to do carries over; its dates, what it logged
    /// and its visibility don't (D-20).
    ///
    /// - A project's steps start not done.
    /// - A connection counts from now: with the original's `connectedAt`, its
    ///   first sync would bring the past in as if it were logged live.
    /// - A goal's plan starts when the copy does (D-30): none of the
    ///   original's entries came with it, so the same plan runs from today.
    /// - A local Health link is never copied (C-86): this device may not have
    ///   agreed to it.
    /// - A health one is asked about before it gets here (`WhoCanSeeAsk`,
    ///   D-35); a workout's heart rate is never copied Public unasked.
    /// - Your own, copied without an answer, is never more visible than the
    ///   original.
    /// - Someone else's routes setting is theirs (D-28): Track this too starts
    ///   with routes off. Duplicate keeps your own.
    /// - So is how they have its tile drawn on their board (D-58), and which
    ///   of their publications it counts (C-339).
    /// - Where it was put on the board is the original's alone, your own too
    ///   (web D-80): a copy is a new tracker.
    ///
    /// - Parameters:
    ///   - record: the original's own record.
    ///   - source: which it is.
    ///   - visibility: over the account's.
    ///   - heart: who can see a workout's heart rate.
    ///   - space: the original's own space, for a duplicate: a copy of
    ///     something private never goes quietly to the public repo.
    @discardableResult
    func copyTracker(_ substrate: Substrate, record: JSONObject, source: TrackerSource?, visibility: TrackerVisibility? = nil,
                     heart: TrackerVisibility? = nil, space: String? = nil) -> RepoRecord? {
        guard !noAccount else { return nil }
        var fields = record
        for key in ["$type", "createdAt", "updatedAt", "archivedAt", "visibility", "health", "reached", "position"] { fields[key] = nil }
        let isForeign = source?.did.map { !$0.isEmpty && $0 != did } ?? false
        if let visibility {
            fields["visibility"] = .string(visibility.rawValue)
        } else if !isForeign, record["visibility"] != .string(TrackerVisibility.public.rawValue) {
            fields["visibility"] = .string(TrackerVisibility.unlisted.rawValue)
        }
        if let steps = fields["milestones"]?.arrayValue { fields["milestones"] = .array(steps.map(Self.unfinished)) }
        if var connection = fields["connection"]?.objectValue {
            if isForeign { connection = Publications.without(connection) }
            connection["connectedAt"] = .string(nowIso)
            connection["backfilledAt"] = nil
            fields["connection"] = .object(connection)
        }
        if var goal = fields["goal"]?.objectValue {
            var original = fields
            original["createdAt"] = record["createdAt"]
            let from = RepoRecord(uri: "", rkey: "", collection: substrate.collection.nsid, value: original)
            if let moved = GoalPace.restartedGoal(from, now: clock.now(), cal: clock.cal) {
                fields["goal"] = .object(moved.raw)
            } else if jsTruthy(goal["startDate"]) {
                // No plan to move: only the start it carries is today's.
                goal["startDate"] = Dates.dayStamp(clock.cal.dayKey(clock.now())).map(JSONValue.string)
                fields["goal"] = .object(goal)
            }
        }
        if let source, let uri = source.uri, !uri.isEmpty {
            var from: JSONObject = ["uri": .string(uri)]
            if let did = source.did, !did.isEmpty { from["did"] = .string(did) }
            if let handle = source.handle, !handle.isEmpty { from["handle"] = .string(handle) }
            fields["source"] = .object(from)
        }
        if isForeign { for key in ["routes", "tile"] { fields[key] = nil } }
        return createTracker(substrate, fields: HealthData.withHeartVisibility(fields, heart), space: space)
    }

    /// A step as a copy starts with it: a linked one without a stored `done`,
    /// which its tracker's goal says; a manual one not done.
    private static func unfinished(_ step: JSONValue) -> JSONValue {
        guard var step = step.objectValue else { return step }
        step["done"] = jsTruthy(step["trackerUri"]) ? nil : false
        step["doneAt"] = nil
        return .object(step)
    }
}

// MARK: - Changing one

public extension TrackerStore {
    /// `updateTracker`: `patch` over the store's own copy, whichever the
    /// screen holds, written back where the tracker lives.
    ///
    /// A form stays the kind of form it was made (D-28): a workout stays one,
    /// and a plain form never becomes one, whatever the patch says.
    func updateTracker(_ t: RepoRecord, _ patch: RecordPatch) {
        guard !noAccount, let made = t.substrate else { return }
        let cur = currentTracker(t.uri) ?? t
        let substrate = cur.substrate ?? made
        let space = spaceOf(cur)
        var value = patch.applied(to: cur.value)
        value["$type"] = .string(made.collection.nsid)
        value["updatedAt"] = .string(nowIso)
        value = MeasureRecord.cleanMeasure(substrate, value)
        value = FieldPrivacy.cleanFieldPrivacy(substrate: substrate, record: value, inSpace: space != nil) ?? value
        if patch.touches("prompt") { cleanPrompt(&value) }
        if substrate == .dataset, patch.touches("entryMode") { value["entryMode"] = cur.value["entryMode"] }
        // After that lock: routes go with the mode the form really has.
        value = Workout.cleanRoutes(substrate: substrate.rawValue, value, inSpace: space != nil)
        dropUnreachableSource(&value, space: space)
        if patch.touches("milestones"), let steps = value["milestones"]?.arrayValue {
            value["milestones"] = .array(RecordBuilders.stripLinkedDone(MilestoneOps.keepReachableLinks(steps, space: space)))
        }
        if let i = trackers.firstIndex(where: { $0.uri == t.uri }) { trackers[i].value = value }
        persist()
        enqueuePut(made.collection, t.rkey, value, space: space)
        healthFollows(cur)
    }

    /// The same through the record's lens (C-30): what `mutate` changed is the
    /// patch. Nothing changed, nothing written.
    func updateTracker(_ t: RepoRecord, mutate: (inout TrackerValue) -> Void) {
        let before = (currentTracker(t.uri) ?? t).value
        var after = TrackerValue(raw: before)
        mutate(&after)
        let gone = Set(before.keys).subtracting(after.raw.keys)
        let patch = RecordPatch(after.raw.filter { before[$0.key] != $0.value }, removing: gone)
        if !patch.isEmpty { updateTracker(t, patch) }
    }

    /// `recordReached`: writes down what a tracker has reached (D-46: `Reached`
    /// works it out). `updatedAt` stays as it was: the trackers load in its
    /// order, and reaching a goal isn't an edit that should move one.
    func recordReached(_ uri: String, _ reached: [JSONValue]) {
        guard !noAccount, let i = trackers.firstIndex(where: { $0.uri == uri }), let substrate = trackers[i].substrate else { return }
        trackers[i].value["reached"] = reached.isEmpty ? nil : .array(reached)
        let t = trackers[i]
        persist()
        enqueuePut(substrate.collection, t.rkey, t.value, space: spaceOf(t))
    }

    /// Adds the goal, or puts it in place of the one there.
    func setGoal(_ t: RepoRecord, _ goal: JSONObject) {
        updateTracker(t, ["goal": .set(.object(goal))])
    }

    /// Takes the goal off whole: never `{}` left behind.
    func clearGoal(_ t: RepoRecord) {
        updateTracker(t, ["goal": .remove])
    }

    /// Archives it, or brings it back, by what `t` says. Bringing one back
    /// needs room under the free limits (D-43); without it, it is refused and
    /// said.
    @discardableResult
    func toggleArchive(_ t: RepoRecord) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        let isArchived = jsTruthy(t.value["archivedAt"])
        if isArchived, let refusal = refuseFull() { return OkResult(ok: false, refusal: refusal) }
        updateTracker(t, ["archivedAt": isArchived ? .remove : .set(.string(nowIso))])
        return OkResult(ok: true)
    }

    func setVisibility(_ t: RepoRecord, _ visibility: String) {
        updateTracker(t, ["visibility": .set(.string(visibility))])
    }

    /// The question a check-in asks for it (D-1). An empty one is taken off,
    /// and the card words its own from the name.
    func setTrackerPrompt(_ t: RepoRecord, _ prompt: String) {
        updateTracker(t, ["prompt": .set(.string(prompt))])
    }

    /// Who may like and reply; nil clears it, and it is everyone.
    func setTrackerEngagement(_ t: RepoRecord, _ mode: String?) {
        updateTracker(t, ["engagement": mode.flatMap { $0.isEmpty ? nil : .set(.string($0)) } ?? .remove])
    }

    /// `applyEngagementToAll`: `mode` on every tracker, over any choice of its
    /// own.
    ///
    /// - Parameter include: which it covers; nil, all of them. The settings
    ///   leave out those in a space, which nobody can like.
    /// - Returns: how many it covers, those that said so already too.
    @discardableResult
    func applyEngagementToAll(_ mode: String?, include: ((RepoRecord) -> Bool)? = nil) -> Int {
        guard !noAccount else { return 0 }
        let mode = JSONValue.string(mode.flatMap { $0.isEmpty ? nil : $0 } ?? "everyone")
        let covered = trackers.filter { include?($0) ?? true }
        for t in covered where t.value["engagement"] != mode {
            updateTracker(t, ["engagement": .set(mode)])
        }
        return covered.count
    }
}

extension TrackerStore {
    /// A check-in's question, trimmed and held to the lexicon's length; an
    /// empty one is no question.
    func cleanPrompt(_ value: inout JSONObject) {
        guard let prompt = value["prompt"] else { return }
        let text = prompt == .null ? "" : JSText.scalarPrefix(JSText.trim(jsString(prompt)), StoreLimits.prompt)
        value["prompt"] = text.isEmpty ? nil : .string(text)
    }

    /// The leak rule: a copy made outside its original's space doesn't say
    /// where it came from.
    private func dropUnreachableSource(_ value: inout JSONObject, space: String?) {
        let uri = value["source"]?.objectValue?["uri"]?.stringValue
        if !LeakRule.canReference(dest: space, uri: uri) { value["source"] = nil }
    }
}

// MARK: - Deleting one

public extension TrackerStore {
    /// `deleteTracker`: the tracker, every entry logged to it and their private
    /// parts, off the host too, and out of the areas and check-ins that list
    /// it. A check-in's past days keep its URI: they are history. Charts, linked
    /// steps and challenges that name it keep it as well, and say it is gone.
    ///
    /// Everything but the check-ins is done before it first waits.
    func deleteTracker(_ t: RepoRecord) async {
        guard !noAccount, let collection = t.trackerCollection else { return }
        let generation = generation
        let space = spaceOf(t)
        let rows = entries(for: t.uri)
        let gone = partsGoing(with: t, rows: rows)
        trackers.removeAll { $0.uri == t.uri }
        entriesByTracker[t.uri] = nil
        if gone.held { entryParts.removeAll { $0.value["tracker"]?.stringValue == t.uri } }
        recounts.remove(t.uri)
        persist()
        forgetRefused(t.uri)
        forgetHealth(of: t.uri)
        // A clock running on it would have nowhere to log.
        if runningTimer?.trackerUri == t.uri { endClock() }
        enqueueDelete(collection, t.rkey, space: space)
        // One write: the rows are public, and a phone that stopped halfway
        // would leave the rest of them to come back.
        let entry = TrackerCollection.entry.nsid
        enqueueBatch(rows.filter { !$0.rkey.isEmpty }.map { BatchItem(type: .delete, collection: entry, rkey: $0.rkey, space: space) }
            + gone.deletes)
        for folder in folders where spaceOf(folder) != nil && lists(folder, t.uri) {
            updateFolder(folder, ["members": .set(.array(members(of: folder, without: t.uri)))])
        }
        dropFromAreas(t.uri)
        guard await confirmSingleton(.checkins), generation == self.generation else { return }
        dropFromCheckins(t.uri)
    }

    /// Out of every check-in that asks for it, in one write.
    private func dropFromCheckins(_ uri: String) {
        let list = checkinList
        guard list.contains(where: { $0.trackers?.contains(uri) == true }) else { return }
        putCheckins(list.map { checkin in
            var checkin = checkin
            checkin.trackers = (checkin.trackers ?? []).filter { $0 != uri }
            return checkin
        })
    }

    /// The private parts of a tracker's rows (D-26): those that name it, their
    /// rows gone or not, and those joined into a row. While the parts haven't
    /// been read whole, every other row of a tracker that writes them has one
    /// deleted unseen: all of its rows go, so nothing it could name is left,
    /// and deleting one that was never there is no failure.
    ///
    /// - Returns: their deletes, each with what the host has of it when that
    ///   is known, and whether the store's own list holds any.
    private func partsGoing(with t: RepoRecord, rows: [RepoRecord]) -> (deletes: [BatchItem], held: Bool) {
        struct Key: Hashable { var space: String, rkey: String }
        var keys: [Key] = [], known: Set<Key> = [], values: [Key: JSONObject] = [:]
        func add(_ space: String?, _ rkey: String?, _ value: JSONObject? = nil) {
            guard let space, let rkey, !rkey.isEmpty, FieldPrivacy.isPersonalSpaceURI(space, did: did) else { return }
            let key = Key(space: space, rkey: rkey)
            if known.insert(key).inserted { keys.append(key) }
            if let value { values[key] = value }
        }
        let own = entryParts.filter { $0.value["tracker"]?.stringValue == t.uri }
        for part in own { add(spaceOf(part), PartBackstop.rkey(of: part), part.value) }
        for row in rows { if let part = row.part { add(part.space ?? SpaceURI.spaceOf(part.uri), row.rkey, part.value) } }
        if spaceOf(t) == nil, partsAt == nil, FieldPrivacy.writesParts(currentTracker(t.uri) ?? t), let space = privatePartSpace {
            for row in rows where row.part == nil { add(space, row.rkey) }
        }
        let part = TrackerCollection.entryPart.nsid
        return (keys.map { key in
            BatchItem(type: .delete, collection: part, rkey: key.rkey, space: key.space, after: true,
                      start: values[key].map(PartStart.hostHas))
        }, !own.isEmpty)
    }
}
