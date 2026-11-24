import Foundation

// services/trackerService.js (03 §2.8.1, §3.8; 01 §4.15): the account's own
// records as the PDS holds them. The loaders the store's `load()` reads
// through, the six singletons, and the direct-to-PDS writers (the store
// itself writes through the outbox).
//
// The halves that only build records are 01's `RecordBuilders`, and the
// orders the loaders sort in are `Model/RecordOrder.swift`; nothing here
// builds a record of its own or compares two. The NSIDs come from
// `TrackerCollection` (00 §4.1 moved 03's `TrackerCollections` there), and
// `todayLocalDate(d)` is `cal.dayKey(d)` (00 §5).
//
// Every call goes through the agent, every record key a writer makes comes
// from `ids`, and every timestamp from `clock` (00 §3.8, C-31).
//
// What the JS does with an answer it was not built for is kept where it
// decides what is written, and otherwise read as `AtprotoOutputs.swift`
// reads every answer (a `uri` or `cid` that is not text is none, a listed
// row with no `uri` is left out, a `value` that is not an object is `{}`).

/// The account's records in its own repo.
///
/// A loader answers every record of its collection, page by page (100 a
/// page, on while the answer has a cursor); one failed page fails the whole
/// load. Each record's `rkey` is the last `/` segment of its URI.
public struct TrackerService: Sendable {
    public let agent: any RepoAgent
    public let ids: any IDSource
    public let clock: any StoreClock
    /// Where `mutateProject` waits its turn.
    let projectWrites: ProjectWriteChain

    /// A service over `agent`. Project writes wait in the module's one
    /// chain, shared by every service made this way.
    public init(agent: any RepoAgent, ids: any IDSource, clock: any StoreClock) {
        self.init(agent: agent, ids: ids, clock: clock, projectWrites: .shared)
    }

    /// The same with a chain of the caller's: a test's own, so that what it
    /// holds there holds up no other test.
    init(agent: any RepoAgent, ids: any IDSource, clock: any StoreClock, projectWrites: ProjectWriteChain) {
        self.agent = agent
        self.ids = ids
        self.clock = clock
        self.projectWrites = projectWrites
    }

    /// The account's own Bluesky profile record (`loadBskyProfileRecord`).
    public static let bskyProfileCollection = "app.bsky.actor.profile"

    // MARK: Trackers

    /// trackerService.js#createTracker: a new tracker at a fresh TID, put
    /// straight to the PDS. The record is `RecordBuilders.serviceTracker`'s
    /// (`visibility` "unlisted" unless `fields` names one; `createdAt` and
    /// `updatedAt` now).
    public func createTracker(did: String, substrate: Substrate, fields: JSONObject = [:]) async throws -> RepoRecord {
        let collection = substrate.collection.nsid
        let rkey = ids.tid()
        let record = RecordBuilders.serviceTracker(substrate, fields: RecordPatch(fields), now: ISOTime.string(clock.now())).raw
        let written = try await agent.putRecord(repo: did, collection: collection, rkey: rkey, record: record)
        return RepoRecord(uri: written.uri ?? buildAtUri(did: did, collection: collection, rkey: rkey), rkey: rkey, cid: written.cid,
                          collection: collection, value: record)
    }

    /// trackerService.js#loadTrackersOfKind: every tracker of one
    /// substrate, in the order the PDS listed them (not sorted).
    public func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord] {
        try await loadOwnCollection(did: did, nsid: substrate.collection.nsid)
    }

    /// trackerService.js#loadAllTrackers: the six substrates read at once,
    /// put together in `Substrate.order` (not in the order they came back)
    /// and sorted newest first (`byNewest`, stable).
    ///
    /// A substrate whose read fails is what `onError` answers for it, or
    /// none: the store hands back the trackers it already holds of that
    /// substrate, so one failed read does not make them vanish.
    public func loadAllTrackers(did: String, onError: (@Sendable (Substrate, any Error) -> [RepoRecord])? = nil) async -> [RepoRecord] {
        let substrates = Substrate.order
        let lists = await withTaskGroup(of: (Int, [RepoRecord]).self) { group in
            for (place, substrate) in substrates.enumerated() {
                group.addTask {
                    do {
                        return (place, try await loadTrackers(did: did, substrate: substrate))
                    } catch {
                        return (place, onError?(substrate, error) ?? [])
                    }
                }
            }
            var lists = Array(repeating: [RepoRecord](), count: substrates.count)
            for await (place, list) in group { lists[place] = list }
            return lists
        }
        return lists.flatMap { $0 }.stableSorted(by: byNewest)
    }

    /// trackerService.js#updateTracker: the stored record read, `patch`
    /// laid over it (`RecordBuilders.updatedTracker`: shallow, `$type` and
    /// `updatedAt` set), and put back.
    ///
    /// - Throws: what the read or the put throws, and
    ///   `URLError(.badServerResponse)` for a read whose answer had no
    ///   `data` at all, where the JS throws reading `existing.data.value`.
    public func updateTracker(did: String, substrate: Substrate, rkey: String, patch: RecordPatch = RecordPatch()) async throws -> RepoRecord {
        let collection = substrate.collection.nsid
        let existing = try await storedValue(space: nil, did: did, collection: collection, rkey: rkey)
        let record = RecordBuilders.updatedTracker(TrackerValue(raw: existing), substrate, fields: patch, now: ISOTime.string(clock.now())).raw
        let written = try await agent.putRecord(repo: did, collection: collection, rkey: rkey, record: record)
        return RepoRecord(uri: written.uri ?? buildAtUri(did: did, collection: collection, rkey: rkey), rkey: rkey, cid: written.cid,
                          collection: collection, value: record)
    }

    /// trackerService.js#deleteTracker: the tracker's record only. The
    /// store deletes its entries.
    public func deleteTracker(did: String, substrate: Substrate, rkey: String) async throws {
        try await agent.deleteRecord(repo: did, collection: substrate.collection.nsid, rkey: rkey)
    }

    // MARK: The account's other collections

    /// trackerService.js#loadOwnCollection: every record of `collection`,
    /// in the order the PDS listed them. Not sorted: each named loader
    /// below sorts as its JS does (00 C-6).
    public func loadOwnCollection(did: String, collection: TrackerCollection) async throws -> [RepoRecord] {
        try await loadOwnCollection(did: did, nsid: collection.nsid)
    }

    /// trackerService.js#loadFolders, newest first.
    public func loadFolders(did: String) async throws -> [RepoRecord] {
        try await loadOwnCollection(did: did, collection: .folder).stableSorted(by: byNewest)
    }

    /// The challenges the account made, newest first.
    public func loadChallenges(did: String) async throws -> [RepoRecord] {
        try await loadOwnCollection(did: did, collection: .challenge).stableSorted(by: byNewest)
    }

    /// The account's `challengeParticipant` records (the challenges it
    /// joined), newest first.
    public func loadParticipations(did: String) async throws -> [RepoRecord] {
        try await loadOwnCollection(did: did, collection: .challengeParticipant).stableSorted(by: byNewest)
    }

    /// The accounts it follows, newest first.
    public func loadFollows(did: String) async throws -> [RepoRecord] {
        try await loadOwnCollection(did: did, collection: .follow).stableSorted(by: byNewest)
    }

    /// What it has liked, newest first.
    public func loadLikes(did: String) async throws -> [RepoRecord] {
        try await loadOwnCollection(did: did, collection: .like).stableSorted(by: byNewest)
    }

    /// The accounts it has blocked, newest first.
    public func loadBlocks(did: String) async throws -> [RepoRecord] {
        try await loadOwnCollection(did: did, collection: .block).stableSorted(by: byNewest)
    }

    /// Its boards, newest first.
    public func loadDashboards(did: String) async throws -> [RepoRecord] {
        try await loadOwnCollection(did: did, collection: .dashboard).stableSorted(by: byNewest)
    }

    /// Every chart of every board, newest first.
    public func loadDashboardWidgets(did: String) async throws -> [RepoRecord] {
        try await loadOwnCollection(did: did, collection: .dashboardWidget).stableSorted(by: byNewest)
    }

    /// trackerService.js#loadCheckinRecords: every check-in occurrence,
    /// oldest first (`byOccurrence`).
    public func loadCheckinRecords(did: String) async throws -> [RepoRecord] {
        try await loadOwnCollection(did: did, collection: .checkin).stableSorted(by: byOccurrence)
    }

    // MARK: Singletons

    /// trackerService.js#loadSingleton: the record at the key `self`, or
    /// nil when there is none (`isRecordNotFound`: a first run, which is
    /// no error).
    ///
    /// Any other failure throws, so the store keeps what it had: every
    /// singleton is merge-written, and a failed read taken for "no record"
    /// would have the next save rebuild the record from `{}`.
    ///
    /// The record's `value` is `{}` when the answer has none, and its `uri`
    /// the one the answer gave, else the one built from the parts (the JS
    /// leaves it undefined; a `RepoRecord` always has one).
    public func loadSingleton(did: String, collection: TrackerCollection) async throws -> RepoRecord? {
        let nsid = collection.nsid
        let found: GetRecordOutput
        do {
            found = try await agent.getRecord(repo: did, collection: nsid, rkey: singletonRkey)
        } catch {
            if isRecordNotFound(error) { return nil }
            throw error
        }
        return RepoRecord(uri: found.uri ?? buildAtUri(did: did, collection: nsid, rkey: singletonRkey), rkey: singletonRkey,
                          cid: found.cid, collection: nsid, value: found.value ?? [:])
    }

    /// The synced preferences (`loadPreferences`).
    public func loadPreferences(did: String) async throws -> RepoRecord? {
        try await loadSingleton(did: did, collection: .preferences)
    }

    /// The check-in setup (`loadCheckins`).
    public func loadCheckins(did: String) async throws -> RepoRecord? {
        try await loadSingleton(did: did, collection: .checkins)
    }

    /// The running clock (`loadRunningTimer`): nil when no clock runs.
    public func loadRunningTimer(did: String) async throws -> RepoRecord? {
        try await loadSingleton(did: did, collection: .timer)
    }

    /// The equipped badge and the claimed level (`loadProgress`).
    public func loadProgress(did: String) async throws -> RepoRecord? {
        try await loadSingleton(did: did, collection: .progress)
    }

    /// Who invited the account (`loadReferral`).
    public func loadReferral(did: String) async throws -> RepoRecord? {
        try await loadSingleton(did: did, collection: .referral)
    }

    /// The app's own profile record (`loadProfile`).
    public func loadProfile(did: String) async throws -> RepoRecord? {
        try await loadSingleton(did: did, collection: .profile)
    }

    /// trackerService.js#loadBskyProfileRecord: the value of the account's
    /// own `app.bsky.actor.profile/self`, for first run to import. nil when
    /// there is none, and for any failure.
    public func loadBskyProfileRecord(did: String) async -> JSONObject? {
        try? await agent.getRecord(repo: did, collection: Self.bskyProfileCollection, rkey: singletonRkey).value
    }

    // MARK: Entries

    /// trackerService.js#logNumber: a number tracker's day, put at the
    /// day's own key (`deterministicEntryRkey`), so logging the day again
    /// overwrites it. `value` is already scaled. The record is
    /// `RecordBuilders.numberEntry`'s.
    public func logNumber(did: String, trackerUri: String, date: String, value: Int, note: String? = nil,
                          visibility: TrackerVisibility = .unlisted) async throws -> RepoRecord {
        let rkey = deterministicEntryRkey(trackerUri: trackerUri, date: date)
        let record = RecordBuilders.numberEntry(trackerUri: trackerUri, date: date, value: value, note: note, visibility: visibility,
                                                now: ISOTime.string(clock.now())).raw
        return try await putEntry(did: did, rkey: rkey, record: record)
    }

    /// trackerService.js#appendEntry: a list's or a dataset's entry at a
    /// fresh TID, one of many a day. The record is
    /// `RecordBuilders.appendedEntry`'s: `value` 1 for a list and none for
    /// a dataset, the texts when not empty, `fields` and `images` when they
    /// have an item.
    public func appendEntry(did: String, trackerUri: String, substrate: Substrate, date: String, note: String? = nil, title: String? = nil,
                            choice: String? = nil, fields: [FieldValue]? = nil, images: [EntryImage]? = nil,
                            visibility: TrackerVisibility = .unlisted) async throws -> RepoRecord {
        let rkey = ids.tid()
        let input = RecordBuilders.AppendEntryInput(trackerUri: trackerUri, substrate: substrate, date: date, note: note, title: title,
                                                    choice: choice, fields: fields, images: images, visibility: visibility)
        return try await putEntry(did: did, rkey: rkey, record: RecordBuilders.appendedEntry(input, now: ISOTime.string(clock.now())).raw)
    }

    /// trackerService.js#loadEntries: one tracker's entries, the ones whose
    /// `tracker` is exactly `trackerUri`, oldest first (`byEntryTime`).
    public func loadEntries(did: String, trackerUri: String) async throws -> [RepoRecord] {
        try await loadOwnCollection(did: did, collection: .entry)
            .filter { entry in entry.value["tracker"]?.stringValue.map { JSText.utf8Equal($0, trackerUri) } ?? false }
            .stableSorted(by: byEntryTime)
    }

    /// trackerService.js#loadEntriesByTracker: every entry in one read,
    /// by the URI of its tracker, each list oldest first (`byEntryTime`).
    /// An entry with no tracker (a missing or falsy `tracker`) is left out.
    ///
    /// The key is `String(tracker)`, as a JS object's key is: an entry
    /// whose `tracker` is not text is filed under that text. Unlike a JS
    /// object's, two `tracker` texts that are canonically equivalent but
    /// differ in code units (`Å` as U+00C5 and as `A` + U+030A) are one
    /// key, the first one seen, with both trackers' entries in its list: a
    /// `String`-keyed dictionary joins them (00 §3.1, 01 §3.12), and 03
    /// §3.8 fixes the type. No valid tracker URI is hit (a DID, an NSID and
    /// a record key are ASCII).
    public func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]] {
        var byTracker: [String: [RepoRecord]] = [:]
        for entry in try await loadOwnCollection(did: did, collection: .entry) {
            let tracker = entry.value["tracker"]
            guard jsTruthy(tracker) else { continue }
            byTracker[jsString(tracker), default: []].append(entry)
        }
        return byTracker.mapValues { $0.stableSorted(by: byEntryTime) }
    }

    /// trackerService.js#deleteEntry.
    public func deleteEntry(did: String, rkey: String) async throws {
        try await agent.deleteRecord(repo: did, collection: TrackerCollection.entry.nsid, rkey: rkey)
    }

    /// trackerService.js#deleteEntryForDate: a number tracker's day, at the
    /// key worked out again from the tracker and the date.
    public func deleteEntryForDate(did: String, trackerUri: String, date: String) async throws {
        try await deleteEntry(did: did, rkey: deterministicEntryRkey(trackerUri: trackerUri, date: date))
    }

    // MARK: A project's steps

    /// trackerService.js#mutateProject: the project read, changed by
    /// `mutator`, and put back, after every project write before it has
    /// settled (`ProjectWriteChain`), so two quick edits never lose one.
    ///
    /// On the way out every linked step loses `done` and `doneAt`
    /// (`RecordBuilders.stripLinkedDone`, when `milestones` is a list):
    /// whatever the mutator did, a derived flag is never stored. `$type` is
    /// the project collection and `updatedAt` now.
    ///
    /// With `space` (a space URI) the project is read from and written back
    /// into that permissioned repo (`com.atproto.space.*`), and the answer's
    /// `uri` is the space-record form; an empty `space` is none. Without
    /// it, a project kept in a space would be read from the public repo and
    /// a public copy written.
    ///
    /// The JS mutator changes the value or returns a new one
    /// (`mutator(value) || value`); here it edits the value in place, which
    /// covers both (00 C-29).
    ///
    /// - Throws: what the read or the put throws (the chain goes on), and
    ///   `URLError(.badServerResponse)` for a read whose answer had no
    ///   `data` at all, where the JS throws reading `existing.data.value`.
    public func mutateProject(did: String, rkey: String, space: String? = nil,
                              _ mutator: @escaping @Sendable (inout TrackerValue) -> Void) async throws -> RepoRecord {
        try await mutate(did: did, rkey: rkey, space: space, mutator)
    }

    /// trackerService.js#toggleMilestone: the manual step with this id
    /// ticked or un-ticked (`RecordBuilders.toggledMilestones`), through
    /// `mutateProject`. A linked step is left as it is (its completion is
    /// derived), and so is every other step; the record is written either
    /// way, with `updatedAt` now. A project with no steps is written with
    /// `milestones: []`, as the JS writes it.
    ///
    /// - Throws: as `mutateProject`, and `URLError(.badServerResponse)`,
    ///   with nothing written, for a stored `milestones` that is not a list
    ///   and not falsy, which the JS cannot `map`, and for steps with a
    ///   `null` among them, whose `m.id` the JS throws reading.
    public func toggleMilestone(did: String, rkey: String, milestoneId: String, space: String? = nil) async throws -> RepoRecord {
        let clock = clock
        return try await mutate(did: did, rkey: rkey, space: space) { project in
            // JS `(project.milestones || []).map(…)`.
            let held = project.raw["milestones"]
            let steps: [JSONValue]
            if let list = held?.arrayValue {
                // The map reads `m.id` of every step, wherever the null is.
                // (`RecordBuilders.toggledMilestones` passes a null through,
                // 01's choice for the pure mapper; the service writes nothing.)
                if list.contains(where: \.isNull) { throw URLError(.badServerResponse) }
                steps = list
            } else if jsTruthy(held) {
                throw URLError(.badServerResponse)
            } else {
                steps = []
            }
            project.raw["milestones"] = .array(RecordBuilders.toggledMilestones(steps, id: milestoneId, now: ISOTime.string(clock.now())))
        }
    }

    // MARK: Private

    /// `mutateProject` with a mutator that may refuse, for
    /// `toggleMilestone`: a throw from it writes nothing.
    private func mutate(did: String, rkey: String, space: String?,
                        _ mutator: @escaping @Sendable (inout TrackerValue) throws -> Void) async throws -> RepoRecord {
        try await projectWrites.run { try await writeProject(did: did, rkey: rkey, space: space, mutator) }
    }

    /// trackerService.js#_mutateProjectImpl.
    private func writeProject(did: String, rkey: String, space: String?,
                              _ mutator: @Sendable (inout TrackerValue) throws -> Void) async throws -> RepoRecord {
        let collection = TrackerCollection.project.nsid
        // JS `space ? …`: an empty space is the public repo.
        let space = space.flatMap { $0.isEmpty ? nil : $0 }
        var project = TrackerValue(raw: try await storedValue(space: space, did: did, collection: collection, rkey: rkey))
        try mutator(&project)
        if let steps = project.milestonesRaw { project.raw["milestones"] = .array(RecordBuilders.stripLinkedDone(steps)) }
        project.stampType(.project)
        project.updatedAt = ISOTime.string(clock.now())
        guard let space else {
            let written = try await agent.putRecord(repo: did, collection: collection, rkey: rkey, record: project.raw)
            return RepoRecord(uri: written.uri ?? buildAtUri(did: did, collection: collection, rkey: rkey), rkey: rkey, cid: written.cid,
                              collection: collection, value: project.raw)
        }
        let answer = try await agent.spacePutRecord(space: space, repo: did, collection: collection, rkey: rkey, record: project.raw)
        // buildSpaceRecordUri; the JS has null where a part is empty, and a
        // record here always has an address.
        let uri = SpaceURI.buildRecord(spaceUri: space, authorDid: did, collection: collection, rkey: rkey)
            ?? "\(space)/\(did)/\(collection)/\(rkey)"
        return RepoRecord(uri: uri, rkey: rkey, cid: WriteOutput(json: answer.map(JSONValue.object)).cid, collection: collection,
                          space: space, value: project.raw)
    }

    /// The stored record a read-merge-write starts from: the JS
    /// `{ ...existing.data.value }`.
    ///
    /// Read off the agent's own answer, not `GetRecordOutput`, which cannot
    /// tell an answer with no `data` (`existing.data` undefined: the JS
    /// throws, and nothing is written) from one with no `value` (the JS
    /// spreads it as `{}`). A write built on `{}` there would put a record
    /// with none of the stored one's keys. A `value` that is not an object
    /// is `{}`.
    private func storedValue(space: String?, did: String, collection: String, rkey: String) async throws -> JSONObject {
        let data: JSONValue
        if let space {
            // RepoAgent.spaceGetRecord's call.
            data = try await agent.query("com.atproto.space.getRecord", params: [
                ("space", .string(space)), ("repo", .string(did)), ("collection", .string(collection)), ("rkey", .string(rkey)),
            ], atprotoProxy: nil)
        } else {
            // RepoAgent.getRecord's call.
            data = try await agent.query("com.atproto.repo.getRecord", params: [
                ("repo", .string(did)), ("collection", .string(collection)), ("rkey", .string(rkey)),
            ], atprotoProxy: nil)
        }
        if data.isNull { throw URLError(.badServerResponse) }
        return data.objectValue?["value"]?.objectValue ?? [:]
    }

    /// `putRecord` of an entry, answered as the entry writers answer:
    /// `{ rkey, uri, cid, value }`.
    private func putEntry(did: String, rkey: String, record: JSONObject) async throws -> RepoRecord {
        let collection = TrackerCollection.entry.nsid
        let written = try await agent.putRecord(repo: did, collection: collection, rkey: rkey, record: record)
        return RepoRecord(uri: written.uri ?? buildAtUri(did: did, collection: collection, rkey: rkey), rkey: rkey, cid: written.cid,
                          collection: collection, value: record)
    }

    /// The paged `listRecords` loop every loader shares: pages of 100, the
    /// first with no cursor, on while an answer has one.
    private func loadOwnCollection(did: String, nsid: String) async throws -> [RepoRecord] {
        var out: [RepoRecord] = []
        var cursor: String?
        repeat {
            let page = try await agent.listRecords(repo: did, collection: nsid, limit: 100, cursor: cursor)
            for row in page.records {
                out.append(RepoRecord(uri: row.uri, rkey: Self.lastSegment(row.uri), cid: row.cid, collection: nsid, value: row.value))
            }
            cursor = page.cursor
        } while cursor != nil
        return out
    }

    /// JS `uri.split('/').pop()`: what follows the last `/`, all of it when
    /// there is none, and "" when the URI ends in one. Cut at the byte of
    /// `/`, which no other character's UTF-8 holds.
    static func lastSegment(_ uri: String) -> String {
        let bytes = uri.utf8
        guard let slash = bytes.lastIndex(of: UInt8(ascii: "/")) else { return uri }
        return String(decoding: bytes[bytes.index(after: slash)...], as: UTF8.self)
    }
}
