import Foundation

// trackerStore.js's selectors (02 §1.16, §3.4) and hooks/useOwnRecords.js
// (05 §2.36; 00 §3.18, C-98, C-99): what a screen, an intent or a service
// call reads of the store without changing it.
//
// Every selector reads the store as it is now. The JS's hooks over a slice
// (`useCheckinConfig`, `useCheckinOccurrences`, `useTrackers`) have no
// counterpart here: a view reads `checkins`, `checkinRecords` or the store
// itself, and Observation redraws it. `isLocalClock` is in
// `TrackerStore+Time.swift`, `wasRefused` and `claimRefused` in
// `TrackerStore+Drain.swift`, `PROMPT_MAX` is `StoreConstants.promptMax`.
//
// A record's value is compared as the JS compares it: `===` on a string is
// the same code units (`JSText.utf8Equal`, `jsStrictEquals`), and a value
// that is no string never equals the string asked for.
//
// HOOK(3p): 00 §3.17's Health selectors belong in this file:
// `effectiveEntriesByTracker`, `glanceEntriesByTracker` and
// `readEntries(for:)`, the stored entries merged with `HealthOverlay`'s
// (25 §9.5 step 3, C-85, C-87). They read the overlay the store is handed
// in unit 3p, so they are written there.

// MARK: - Own records (hooks/useOwnRecords.js)

public extension TrackerStore {
    /// What the store says about its loads, for `TrackerPage.missingState`
    /// and `OwnRecords.ownRecordsState` (05 §2.5.8): `status`, `loadedAt`,
    /// `settledAt`.
    var loadFacts: LoadFacts {
        LoadFacts(status: status, loadedAt: loadedAt, settledAt: settledAt)
    }

    /// `ownRecordsNow()` / `useOwnRecords()`: whether the store's lists of
    /// your own social records (the challenges you made and joined, your
    /// follows, your blocks) are the whole of them, from `loadFacts` and
    /// `SyncStatus.online`. A screen offers Join, Follow or "No challenges
    /// yet" on an absence only while this is `.known` (C-98): until a load
    /// this session came back whole (or a snapshot painted offline with no
    /// load yet), an empty list proves nothing.
    var ownRecords: OwnRecordsState {
        OwnRecords.ownRecordsState(loadFacts, online: sync.online)
    }

    /// `ownBlockRead()`: what a read that leaves blocked accounts out
    /// takes (03 §2.8.7's `loadBlockExclusion` and the feeds): the store's
    /// own blocks as `blockedDids`, and `localOutgoing` only while
    /// `ownRecords` is `.known`. Until then the AppView's rows of who you
    /// blocked count too, so a failed first load never brings back someone
    /// you blocked (C-99).
    func ownBlockRead() -> (blockedDids: [String], localOutgoing: Bool) {
        (blockedDids, ownRecords == .known)
    }
}

// MARK: - The social graph

public extension TrackerStore {
    /// `isFollowing(did)`: one of your follows has `did` as its subject.
    func isFollowing(_ did: String) -> Bool {
        follows.contains { jsStrictEquals($0.value["subject"], .string(did)) }
    }

    /// `isLiked(uri)`: one of your likes has `uri` as its subject.
    func isLiked(_ uri: String) -> Bool {
        likes.contains { jsStrictEquals($0.value["subject"], .string(uri)) }
    }

    /// `isBlocked(did)`: one of your blocks has `did` as its subject.
    func isBlocked(_ did: String) -> Bool {
        blocks.contains { jsStrictEquals($0.value["subject"], .string(did)) }
    }

    /// `blockedDids()`: the accounts you blocked (your outgoing blocks), in
    /// the order the store holds the blocks, one per block, so a DID
    /// blocked twice is there twice. Handed to the feed and notification
    /// reads so a Block just tapped hides them at once, before the AppView
    /// has indexed the record. Who blocked you is known only to the
    /// AppView, which adds it there.
    ///
    /// The JS keeps every truthy `subject` (`filter(Boolean)`); here a
    /// subject that is no string is left out too. No DID equals one, so the
    /// reads that take this list leave out the same accounts.
    var blockedDids: [String] {
        blocks.compactMap { block in
            guard case .string(let did)? = block.value["subject"], !did.isEmpty else { return nil }
            return did
        }
    }

    /// `participationForChallenge(uri)`: your participation in the
    /// challenge at `uri`, the first the store holds, or nil when you have
    /// not joined it (or the store has not read your participations: see
    /// `ownRecords`).
    func participation(forChallenge uri: String) -> ParticipantRef? {
        participations.first { jsStrictEquals($0.value["challenge"], .string(uri)) }
    }

    /// `challengeSelfProgress(challenge)`: your standing in a challenge,
    /// worked out on this device from the tracker you joined it with and
    /// that tracker's entries inside the challenge's window, now
    /// (`Challenge.progress`: the challenge's goal stands in for the
    /// tracker's own; a project counts its manual steps done).
    ///
    /// nil for a challenge with no URI, one you have not joined, or one
    /// whose joined tracker the store does not hold.
    func challengeSelfProgress(_ challenge: ChallengeRef) -> GoalStatus? {
        guard !challenge.uri.isEmpty, let mine = participation(forChallenge: challenge.uri) else { return nil }
        guard case .string(let trackerUri)? = mine.value["tracker"], let tracker = currentTracker(trackerUri) else { return nil }
        return Challenge.progress(challenge.challenge, tracker: tracker, entries: entries(for: tracker.uri), now: clock.now(),
                                  engine: GoalEngine(cal: clock.cal))
    }
}

// MARK: - Preferences

public extension TrackerStore {
    /// `getDefaultEngagement()`: who may like and reply on a tracker made
    /// without a choice, `preferences.defaultEngagement` when it is set
    /// (truthy, read as its text), else `everyone`.
    var defaultEngagement: String {
        jsTruthyText(preferences?.value["defaultEngagement"]) ?? Engagement.everyone.rawValue
    }

    /// `getDefaultVisibility()`: the visibility a new tracker or a copy gets
    /// when the flow picks none (D-6, D-20): `public` only when the
    /// preference says so, else `unlisted` ("Off your profile").
    var defaultVisibility: String {
        jsStrictEquals(preferences?.value["defaultVisibility"], .string(TrackerVisibility.public.rawValue))
            ? TrackerVisibility.public.rawValue
            : TrackerVisibility.unlisted.rawValue
    }

    /// `getShowStreak()`: "Show my streak on my profile" (D-10, D-16), on
    /// only when the preference is `true`.
    var showStreak: Bool {
        preferences?.value["showStreak"] == .bool(true)
    }
}

// MARK: - Check-ins

public extension TrackerStore {
    /// `getCheckins()` (`checkinList()`): every check-in of the setup
    /// record in the owner's order, those that are objects with a string
    /// `id`; none with no setup record (or one whose `checkins` is no
    /// list).
    var checkinList: [CheckinDef] {
        (checkins?.value["checkins"]?.arrayValue ?? []).compactMap { item in
            guard let def = item.objectValue, case .string? = def["id"] else { return nil }
            return CheckinDef(raw: def)
        }
    }

    /// `checkinById(id)`: the first check-in with that id, or nil.
    func checkin(byId id: String) -> CheckinDef? {
        checkinList.first { jsStrictEquals($0.raw["id"], .string(id)) }
    }

    /// `checkinsPaused(now)`: "Pause check-ins" is on at `now`: the setup
    /// record's `pausedUntil`, read as `Date.parse` reads it (a time with
    /// no offset is local), is after `now`. Off with no setup record, no
    /// `pausedUntil`, one that is no string, or one that is no date.
    func checkinsPaused(now: Date) -> Bool {
        guard case .string(let text)? = checkins?.value["pausedUntil"], let until = JSDate.parse(text, cal: clock.cal) else {
            return false
        }
        return until > now
    }

    /// `checkinsPaused()`: the same, now. A default argument cannot read
    /// the store's clock.
    func checkinsPaused() -> Bool {
        checkinsPaused(now: clock.now())
    }

    /// `occurrenceByRkey(rkey)`: the occurrence at that record key, or nil
    /// (always for an empty key).
    func occurrence(byRkey rkey: String) -> OccurrenceRef? {
        guard !rkey.isEmpty else { return nil }
        return checkinRecords.first { JSText.utf8Equal($0.rkey, rkey) }
    }

    /// `occurrencesFor(checkinId, date)`: one check-in's occurrences, in
    /// the order the store holds them (`byOccurrence`: oldest first), and
    /// only that day's when `date` is given.
    func occurrences(for checkinId: String, date: String? = nil) -> [OccurrenceRef] {
        checkinRecords.filter { record in
            jsStrictEquals(record.value["checkin"], .string(checkinId))
                && (date.map { jsStrictEquals(record.value["date"], .string($0)) } ?? true)
        }
    }

    /// `useCheckinsKnown()` (`singletonKnown('checkins')`): whether the
    /// check-in setup is known: the store holds the record, or a read
    /// confirmed there is none. A nil `checkins` alone can also mean the
    /// read failed, and a screen must not call that "No check-ins yet".
    var checkinsKnown: Bool {
        checkins != nil || known.contains(.checkins)
    }
}

// MARK: - Trackers, entries and folders

public extension TrackerStore {
    /// `entriesFor(uri)`: a tracker's entries as the store holds them
    /// (`byEntryTime`), none for a tracker with no list.
    func entries(for uri: String) -> [EntryRef] {
        entriesByTracker[uri] ?? []
    }

    /// `trackerByUri(uri)`: the tracker the store holds now under `uri`, or
    /// nil (a running clock's strip naming its tracker, an intent).
    func tracker(byUri uri: String) -> TrackerRef? {
        currentTracker(uri)
    }

    /// `trackersReady()`: the store has trackers to go by (`status` is
    /// `ready`, from a load or a snapshot), so a tracker it does not hold
    /// is not merely one that has not loaded yet.
    var trackersReady: Bool {
        status == .ready
    }

    /// `foldersContaining(uri)`: the folders whose members include `uri`,
    /// in the store's order.
    ///
    /// A `members` that is a string is searched as the JS's
    /// `String.includes` searches it (a folder naming `uri` inside its
    /// text holds it); an empty one is falsy, so `|| []` makes it a list
    /// that holds nothing, even `""`. One that is truthy and neither a list
    /// nor a string throws in the JS (it has no `includes`); here such a
    /// folder holds nothing.
    func foldersContaining(_ uri: String) -> [FolderRef] {
        folders.filter { folder in
            switch folder.value["members"] {
            case .array(let members)?: members.contains { jsStrictEquals($0, .string(uri)) }
            case .string(let text)? where !text.isEmpty: JSText.includes(text, uri)
            default: false
            }
        }
    }

    /// `canReference(dest, uri)`: may a record kept in `dest` (a space URI,
    /// or nil for the public repo) store `uri`? The leak rule
    /// (`LeakRule.canReference`).
    func canReference(dest: String?, uri: String) -> Bool {
        LeakRule.canReference(dest: dest, uri: uri)
    }

    /// `spaceOf(record)`: the space a record lives in, or nil for the
    /// public repo (`LeakRule.spaceOf`).
    func spaceOf(_ record: RepoRecord?) -> String? {
        LeakRule.spaceOf(record)
    }
}

// MARK: - What the actions share

extension TrackerStore {
    /// `currentTracker(uri)`: the tracker the store holds now under `uri`,
    /// compared by code unit. The actions read a tracker through this, so
    /// they act on the store's copy rather than the one a screen handed in.
    func currentTracker(_ uri: String?) -> TrackerRef? {
        guard let uri else { return nil }
        return trackers.first { JSText.utf8Equal($0.uri, uri) }
    }
}
