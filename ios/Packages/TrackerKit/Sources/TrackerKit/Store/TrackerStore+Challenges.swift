// Challenges written, and joined (docs/ios/port/02-store.md §1.12, §2.16, §3.4,
// vectors §5.33; `src/state/trackerStore.js#createChallenge`, `#joinChallenge`,
// `#joinChallengeByClone`, `#leaveChallenge`): the challenge is its owner's
// record, and joining one is a record of your own naming it and the tracker
// that counts. In a group's space everything about it stays there: the
// challenge, who joined, their trackers and what they log.

import Foundation

// MARK: - Your own

public extension TrackerStore {
    /// `createChallenge`: public unless `space` says which group's it is.
    ///
    /// - Returns: nil with no account.
    @discardableResult
    func createChallenge(_ fields: JSONObject = [:], space: String? = nil) -> RepoRecord? {
        guard !noAccount else { return nil }
        let collection = TrackerCollection.challenge
        let space = space.flatMap { $0.isEmpty ? nil : $0 }
        let rkey = ids.tid(), now = nowIso
        var value: JSONObject = [
            "$type": .string(collection.nsid), "visibility": .string(TrackerVisibility.public.rawValue),
        ]
        value.merge(fields) { _, given in given }
        value["createdAt"] = .string(now)
        value["updatedAt"] = .string(now)
        value = reachableTemplate(value, space: space)
        // No feed can see it there.
        if space != nil { value["visibility"] = .string(TrackerVisibility.unlisted.rawValue) }
        let challenge = record(collection, rkey, value, space: space)
        challenges.insert(challenge, at: 0)
        persist()
        enqueuePut(collection, rkey, value, space: space)
        return challenge
    }

    func updateChallenge(_ c: RepoRecord, _ patch: RecordPatch) {
        guard !noAccount else { return }
        let collection = TrackerCollection.challenge
        let cur = challenges.first { $0.uri == c.uri } ?? c
        let space = spaceOf(cur)
        var value = patch.applied(to: cur.value)
        value["$type"] = .string(collection.nsid)
        value["updatedAt"] = .string(nowIso)
        value = reachableTemplate(value, space: space)
        if let i = challenges.firstIndex(where: { $0.uri == c.uri }) { challenges[i].value = value }
        persist()
        enqueuePut(collection, c.rkey, value, space: space)
    }

    /// Off the host, and out of your areas. Who joined keeps their record.
    func deleteChallenge(_ c: RepoRecord) {
        guard !noAccount else { return }
        challenges.removeAll { $0.uri == c.uri }
        persist()
        enqueueDelete(.challenge, c.rkey, space: spaceOf(c))
        dropFromAreas(c.uri)
    }
}

// MARK: - Joining

public extension TrackerStore {
    /// `joinChallenge`: counts it with one of your trackers. Joining again, with
    /// another, takes the first one's place: you are in a challenge once.
    ///
    /// The tracker has to be kept where the challenge is. A public record
    /// naming a private one would publish it, and one from another space would
    /// show it to the group.
    ///
    /// - Returns: nil with no account, or when it is kept elsewhere (said).
    @discardableResult
    func joinChallenge(challengeUri: String, trackerUri: String, substrate: String, joinedVia: String? = nil,
                       displayName: String? = nil) -> RepoRecord? {
        guard let did else { return nil }
        let collection = TrackerCollection.challengeParticipant
        let space = SpaceURI.spaceOf(challengeUri)
        guard SpaceURI.spaceOf(trackerUri) == space else {
            toasts.push(LeakRefusal.challenge.message, .error)
            return nil
        }
        let rkey = participantRkey(myDid: did, challengeUri: challengeUri)
        var value: JSONObject = [
            "$type": .string(collection.nsid),
            "challenge": .string(challengeUri),
            "tracker": .string(trackerUri),
            "trackerKind": .string(substrate),
            "createdAt": .string(nowIso),
        ]
        if let joinedVia, !joinedVia.isEmpty { value["joinedVia"] = .string(joinedVia) }
        if let displayName, !displayName.isEmpty { value["displayName"] = .string(displayName) }
        let mine = record(collection, rkey, value, space: space)
        participations = [mine] + participations.filter { $0.value["challenge"] != .string(challengeUri) }
        persist()
        enqueuePut(collection, rkey, value, space: space)
        return mine
    }

    /// `joinChallengeByClone`: joins with a new tracker made from the
    /// challenge's template, so everyone counts the same thing. It is public in
    /// a public challenge, so that it can be scored, and in the group's space in
    /// a group's. Joining shares what the challenge counts, not a workout's
    /// heart rate: that stays off your profile unless the challenge is about it
    /// (D-35).
    ///
    /// - Returns: the tracker; nil with no account, for a challenge that
    ///   doesn't say what it counts, or for one of your own with no room left
    ///   (said).
    @discardableResult
    func joinChallengeByClone(_ c: RepoRecord, displayName: String? = nil) -> RepoRecord? {
        guard !noAccount, let kind = c.value["substrate"]?.stringValue, let substrate = Substrate(rawValue: kind) else { return nil }
        let space = spaceOf(c)
        var fields = cloneFields(of: c, substrate, space: space)
        if !HealthData.isHeartKey(c.value["goal"]?.objectValue?["key"]?.stringValue) {
            fields = HealthData.withHeartVisibility(fields, .unlisted)
        }
        // Someone else's challenge can always be joined; a tracker for your own
        // counts (D-43).
        guard let tracker = createTracker(substrate, fields: fields, space: space, free: Limits.challengeOwner(c.uri) != did) else { return nil }
        updateTracker(tracker, ["source": .set(.object(["uri": .string(c.uri)]))])
        joinChallenge(challengeUri: c.uri, trackerUri: tracker.uri, substrate: kind, joinedVia: "clone", displayName: displayName)
        return tracker
    }

    /// `leaveChallenge`: takes your record of it off the host; the tracker, and
    /// all it logged, stays. Someone else's challenge leaves your areas with it,
    /// one of your own doesn't.
    func leaveChallenge(_ challengeUri: String) {
        guard !noAccount, let mine = participation(forChallenge: challengeUri) else { return }
        participations.removeAll { $0.uri == mine.uri }
        persist()
        enqueueDelete(.challengeParticipant, mine.rkey, space: spaceOf(mine))
        if !challenges.contains(where: { $0.uri == challengeUri }) { dropFromAreas(challengeUri) }
    }
}

// MARK: - The template

extension TrackerStore {
    /// `reachableTemplate`: a challenge's template as its repo may hold it. A
    /// project's step linked into another space becomes a plain one, and a
    /// column carries no visibility: a joiner's start at their own defaults
    /// (D-26).
    private func reachableTemplate(_ challenge: JSONObject, space: String?) -> JSONObject {
        guard var template = challenge["template"]?.objectValue else { return challenge }
        if let steps = template["milestones"]?.arrayValue {
            template["milestones"] = .array(MilestoneOps.keepReachableLinks(steps, space: space))
        }
        if let bare = FieldPrivacy.stripForTemplate(template["fields"]?.arrayValue) { template["fields"] = .array(bare) }
        var out = challenge
        out["template"] = .object(template)
        return out
    }

    /// What a clone of the challenge is made with: the template's setup, the
    /// challenge's goal, and none of what was its owner's own.
    private func cloneFields(of c: RepoRecord, _ substrate: Substrate, space: String?) -> JSONObject {
        let challenge = c.value, template = challenge["template"]?.objectValue ?? [:]
        func first(_ values: JSONValue?...) -> JSONValue? {
            values.compactMap(\.self).first { jsTruthy($0) }
        }
        var out: JSONObject = [
            "name": first(challenge["name"]) ?? "Challenge",
            "visibility": .string((space == nil ? TrackerVisibility.public : .unlisted).rawValue),
        ]
        out["icon"] = first(challenge["icon"], template["icon"])
        if substrate != .project {
            let method: InputMethod = switch substrate {
            case .dataset: .form
            case .time: .clock
            default: .value
            }
            out["inputMethod"] = first(template["inputMethod"]) ?? .string(method.rawValue)
        }
        for key in ["unit", "scale", "dimension", "rating", "vocabulary", "categories", "fields", "rollups"] {
            if let value = template[key] { out[key] = value }
        }
        if substrate == .dataset, template["entryMode"] == .string(FormEntryMode.workout.rawValue) {
            asWorkout(&out, sport: template["sport"]?.stringValue)
        }
        if let fields = FieldPrivacy.stripForTemplate(out["fields"]?.arrayValue) {
            // A unit its owner pinned is theirs: each joiner reads their own
            // system (D-25).
            out["fields"] = .array(fields.map { field in
                guard var column = field.objectValue, column["unitOverride"] != nil else { return field }
                column["unitOverride"] = nil
                return .object(column)
            })
        }
        // A measured amount is stored in its dimension's base unit, as the
        // challenge's target already is (D-24).
        if substrate == .number, out["inputMethod"] == .string(InputMethod.value.rawValue),
           let dimension = MeasureDimension.named(template["dimension"]?.stringValue) {
            out["unit"] = .string(dimension.base)
            out["scale"] = .int(dimension.scale)
        } else {
            out["dimension"] = nil
        }
        if substrate == .project {
            out["milestones"] = .array((template["milestones"]?.arrayValue ?? []).map { m in
                guard var step = m.objectValue else { return m }
                step["done"] = false
                step["doneAt"] = nil
                return .object(step)
            })
            out["startDate"] = .string(nowIso)
        }
        if let goal = challenge["goal"], jsTruthy(goal.objectValue?["type"]) { out["goal"] = goal }
        return out
    }

    /// A workout's clone (D-28): its mode, its sport when this app knows it, no
    /// totals, and the metrics a new workout of the sport starts with. A
    /// template never carries metrics, which are its owner's; one over a column
    /// the template has off would start broken, so it is left out, as New
    /// tracker does.
    private func asWorkout(_ fields: inout JSONObject, sport: String?) {
        let sport = sport.flatMap { Workout.sportIds.contains($0) ? $0 : nil }
        fields["entryMode"] = .string(FormEntryMode.workout.rawValue)
        fields["sport"] = sport.map(JSONValue.string)
        fields["rollups"] = nil
        let holder = RepoRecord(uri: "", rkey: "", collection: TrackerCollection.dataset.nsid, value: fields)
        fields["metrics"] = .array(Workout.defaultMetrics(Workout.sportEntry(sport))
            .filter { !TrackerMetrics.isBrokenMetric(holder, MetricDef(raw: $0)) }
            .map(JSONValue.object))
    }
}
