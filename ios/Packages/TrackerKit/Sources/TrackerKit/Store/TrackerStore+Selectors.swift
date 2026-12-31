// What the screens ask the store (docs/ios/port/02-store.md §1.16, §3.4;
// 00-conventions.md §3.18, C-97 to C-100, C-170; `src/state/trackerStore.js`'s
// lookups, `src/hooks/useOwnRecords.js`): a record by its URI, whether you
// follow, like or block, and how far an absence can be believed. Each reads
// the observed state, so a view that calls one is drawn again when its answer
// may have changed.

import Foundation

// MARK: - Trackers and entries

public extension TrackerStore {
    /// `trackerByUri`.
    func tracker(byUri uri: String) -> RepoRecord? {
        trackers.first { $0.uri == uri }
    }

    /// `entriesFor`: in entry-time order; none for a tracker never logged.
    func entries(for uri: String) -> [RepoRecord] {
        entriesByTracker[uri] ?? []
    }

    /// `trackersReady`: the trackers are here, or as many as a load could read.
    var trackersReady: Bool { status == .ready }

    /// Whether the tracker at `uri` is gone for good: it isn't here, and the
    /// last load read all that is kept where it was. One that isn't here
    /// otherwise may only not have been read, by a load that failed in part or
    /// on a phone that has been offline since it opened.
    ///
    /// One in a space is gone too once spaces are known not to work, or once
    /// its space is no longer one of the account's (`localClockOrphaned`). Not
    /// while the spaces have no answer.
    func isTrackerGone(_ uri: String) -> Bool {
        guard trackersReady, tracker(byUri: uri) == nil else { return false }
        guard let place = SpaceURI.parse(uri) else {
            return collectionOfPublicUri(uri).map(trackerReads.contains) ?? true
        }
        guard spaces.status != .idle, spaces.status != .checking else { return false }
        if !spaces.supported { return spaces.reason != nil }
        if !spaces.allSpaceUris.contains(place.spaceUri) { return spaces.status == .ready }
        return place.collection.map { spaceTrackerReads[place.spaceUri]?.contains($0) == true } ?? false
    }

    /// The space a record is kept in; nil for the public repo.
    func spaceOf(_ record: RepoRecord?) -> String? {
        LeakRule.spaceOf(record)
    }

    /// May a record kept in `dest` (nil: the public repo) name `uri`?
    func canReference(dest: String?, uri: String) -> Bool {
        LeakRule.canReference(dest: dest, uri: uri)
    }

    /// Is this clock running on this device only? One on a tracker in a space
    /// never writes the public timer record.
    func isLocalClock(_ running: RunningClock?) -> Bool {
        ClockResolution.isLocal(running)
    }

    /// The same of the clock running now.
    func isLocalClock() -> Bool {
        isLocalClock(runningTimer)
    }
}

extension TrackerStore {
    /// `currentTracker`: the store's own copy, whatever a caller holds.
    func currentTracker(_ uri: String) -> RepoRecord? {
        tracker(byUri: uri)
    }

    func isArchived(_ tracker: RepoRecord) -> Bool {
        (currentTracker(tracker.uri) ?? tracker).tracker.isArchived
    }

    /// `refuseArchived`: an archived tracker takes nothing new, and says so.
    func refuseArchived(_ tracker: RepoRecord) -> Bool {
        guard isArchived(tracker) else { return false }
        toasts.push(StoreRefusal.archived.message)
        return true
    }
}

// MARK: - Check-ins

public extension TrackerStore {
    /// `getCheckins`: every check-in, in the account's order. An empty list
    /// says there are none only when `checkinsKnown`.
    var checkinList: [CheckinDef] {
        (checkins?.value["checkins"]?.arrayValue ?? []).compactMap { item in
            guard let raw = item.objectValue, raw["id"]?.stringValue != nil else { return nil }
            return CheckinDef(raw: raw)
        }
    }

    /// `useCheckinsKnown`: the setup was read, or is known not to exist.
    var checkinsKnown: Bool { isKnown(.checkins) }

    /// `checkinById`.
    func checkin(byId id: String) -> CheckinDef? {
        checkinList.first { $0.has(id: id) }
    }

    /// Is every check-in paused at `now`?
    func checkinsPaused(now: Date) -> Bool {
        guard let until = checkins?.value["pausedUntil"]?.stringValue.flatMap({ JSDate.parseMs($0, cal: clock.cal) })
        else { return false }
        return until > Double(JSEpoch.ms(now))
    }

    /// `occurrenceByRkey`.
    func occurrence(byRkey rkey: String) -> RepoRecord? {
        checkinRecords.first { $0.rkey == rkey }
    }

    /// `occurrencesFor`: one check-in's, oldest first; only a day's with `date`.
    func occurrences(for checkinId: String, date: String? = nil) -> [RepoRecord] {
        checkinRecords.filter {
            $0.value["checkin"]?.stringValue.map { JSText.utf8Equal($0, checkinId) } == true
                && (date == nil || $0.value["date"]?.stringValue == date)
        }
    }
}

extension CheckinDef {
    /// Is this the check-in `id` names? By code unit, as JS compares: another
    /// client may write an id this app never would, and one that only reads
    /// the same is another check-in.
    func has(id: String) -> Bool {
        self.id.map { JSText.utf8Equal($0, id) } == true
    }
}

// MARK: - What yours start from

public extension TrackerStore {
    /// Who may like and reply on a new tracker: everyone, unless you said.
    var defaultEngagement: String {
        let mode = preferences?.value["defaultEngagement"]
        return jsTruthy(mode) ? jsString(mode) : "everyone"
    }

    /// Who sees a new tracker, or a copy, when nobody picked (D-6, D-20):
    /// Public until you say otherwise, and Off your profile while what you said
    /// hasn't been read. Never a health tracker's, which is always asked (D-35).
    var defaultVisibility: TrackerVisibility {
        HealthData.startsAs(preferences?.value, known: isKnown(.preferences))
    }

    /// Whether your profile shows your streak (D-10): off, unless you said.
    var showStreak: Bool { preferences?.value["showStreak"] == .bool(true) }
}

// MARK: - Folders and challenges

public extension TrackerStore {
    /// The folders whose record lists `uri`.
    func foldersContaining(_ uri: String) -> [RepoRecord] {
        folders.filter { lists($0, uri) }
    }

    /// `participationForChallenge`: your record of having joined it.
    func participation(forChallenge uri: String) -> RepoRecord? {
        participations.first { $0.value["challenge"] == .string(uri) }
    }

    /// `challengeSelfProgress`: where you stand in a challenge, from what you
    /// logged to the tracker you count it with, by the challenge's goal and
    /// inside its dates. The tracker's own goal has no say.
    ///
    /// - Parameter atAGlance: for a widget or Siri, which leave out what shows
    ///   only in the app (`glanceEntriesByTracker`).
    /// - Returns: nil when you aren't in it, or the tracker isn't here.
    func challengeSelfProgress(_ c: RepoRecord, atAGlance: Bool = false) -> GoalStatus? {
        guard let uri = participation(forChallenge: c.uri)?.value["tracker"]?.stringValue, let tracker = currentTracker(uri) else { return nil }
        return Challenge.progress(ChallengeValue(raw: c.value), tracker: tracker, entries: standingEntries(for: uri, atAGlance: atAGlance),
                                  now: clock.now(), engine: GoalEngine(cal: clock.cal, viewer: unitsViewer))
    }

    /// What your own standing counts of a tracker.
    internal func standingEntries(for uri: String, atAGlance: Bool) -> [RepoRecord] {
        atAGlance ? glanceEntriesByTracker[uri] ?? [] : readEntries(for: uri)
    }
}

// MARK: - The private parts

public extension TrackerStore {
    /// Which of a form's inputs are locked because the private part they are
    /// kept in can't be written, or read, now (C-170).
    func privateInputLocks(for tracker: RepoRecord?, row: RepoRecord? = nil) -> InputLocks {
        PrivateInputs.locks(tracker, row: row, partSpace: privatePartSpace, partsRead: partsAt != nil)
    }

    /// Whether figures over a form's private columns wait for its parts.
    func privatePartsHold(for tracker: RepoRecord?, entries: [RepoRecord]?) -> PartsHold? {
        PrivateInputs.partsHold(tracker, entries: entries, state: partsState)
    }

    /// Whether a workout's private routes wait for them.
    func routeHold(for tracker: RepoRecord?, entries: [RepoRecord]?) -> PartsHold? {
        PrivateInputs.routeHold(tracker, entries: entries, state: partsState)
    }
}

// MARK: - Your own records (C-98, C-99)

public extension TrackerStore {
    /// How this session's reading of the account stands: what every screen
    /// asks before it says that something isn't there.
    var loadFacts: LoadFacts {
        LoadFacts(status: status, loadedAt: loadedAt, settledAt: settledAt)
    }

    /// `useOwnRecords`: only `.known` may read an absence as none.
    var ownRecords: OwnRecordsState {
        OwnRecords.ownRecordsState(loadFacts, online: sync.online)
    }

    /// `useOwnGraph`: the same answers for whom you follow, or whom you block,
    /// which may count Bluesky's lists too (D-36), so those must have been read
    /// as well.
    ///
    /// - Parameter fresh: read this session, not kept from another day.
    func ownGraph(_ kind: BskyGraph.Kind, fresh: Bool = false) -> OwnRecordsState {
        BskyGraph.state(kind, own: ownRecords, settings: graphSettings, held: bsky, isRead: bskyAt != nil, failed: bskyFailed,
                        online: sync.online, fresh: fresh)
    }

    /// What a read of the AppView that leaves out blocked accounts takes:
    /// who you blocked, and whether that is the whole of them. Until it is, the
    /// AppView's own rows of who you blocked count too, so a load that failed
    /// never brings back someone you blocked.
    func ownBlockRead() -> (blockedDids: [String], localOutgoing: Bool) {
        (blockedDids, ownGraph(.block, fresh: true) == .known)
    }

    /// Everyone you block, those who use this app first. Who blocked you is the
    /// AppView's to say.
    var blockedDids: [String] { graph.blockList }

    func isFollowing(_ did: String) -> Bool { graph.allFollows.contains(did) }

    func isLiked(_ uri: String) -> Bool {
        likes.contains { $0.value["subject"]?.stringValue == uri }
    }

    func isBlocked(_ did: String) -> Bool { graph.allBlocks.contains(did) }
}
