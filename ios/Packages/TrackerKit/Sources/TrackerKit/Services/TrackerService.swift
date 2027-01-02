// The trackers, entries and singletons of an account's own repo
// (docs/ios/port/03-services.md §2.8.1, §3.8; `src/services/trackerService.js`):
// the network half over `RepoAgent` (C-29). What a record holds is
// `RecordBuilders`' and how a list sorts is `RecordOrder`'s, both 01's.
//
// The store reads through this and writes through its outbox; the writes here
// go straight to the host.
//
// A page that fails fails its whole read: a list is never part of one. Reads
// of whole collections leave the caller's actor, since a repo holds tens of
// thousands of entries, and the two long ones are read in ranges side by side
// where the host allows it (`OwnReadCuts`).

import Foundation

public struct TrackerService: Sendable {
    private let agent: any RepoAgent
    private let ids: any IDSource
    private let clock: any StoreClock

    public init(agent: any RepoAgent, ids: any IDSource, clock: any StoreClock) {
        self.agent = agent
        self.ids = ids
        self.clock = clock
    }

    private var now: String { ISOTime.string(clock.now()) }

    // MARK: Trackers

    /// A new tracker: `fields` over a visibility of `unlisted`, then the type and both times.
    public func createTracker(did: String, substrate: Substrate, fields: JSONObject) async throws -> RepoRecord {
        let value = RecordBuilders.serviceTracker(substrate, fields: RecordPatch(fields), now: now)
        return try await put(did, substrate.collection.nsid, ids.tid(), value.raw)
    }

    /// One substrate's trackers, in the host's order (the newest key first).
    public func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord] {
        try await loadOwnCollection(did: did, collection: substrate.collection.nsid)
    }

    /// Every tracker, newest first. A substrate that couldn't be read is what
    /// `onError` answers (the store: the ones it already holds), else empty.
    @concurrent public func loadAllTrackers(
        did: String, onError: (@Sendable (Substrate, any Error) -> [RepoRecord])? = nil
    ) async -> [RepoRecord] {
        await Substrate.order.inParallel { substrate in
            do {
                return try await loadTrackers(did: did, substrate: substrate)
            } catch {
                return onError?(substrate, error) ?? []
            }
        }.flatMap(\.self).newestFirst()
    }

    /// Merges `patch` over the record the host holds, with its type and a new `updatedAt`.
    public func updateTracker(did: String, substrate: Substrate, rkey: String, patch: RecordPatch) async throws -> RepoRecord {
        let collection = substrate.collection.nsid
        guard let held = try await agent.getRecord(repo: did, collection: collection, rkey: rkey).value else { throw Self.unread }
        let next = RecordBuilders.updatedTracker(TrackerValue(raw: held), substrate, fields: patch, now: now)
        return try await put(did, collection, rkey, next.raw)
    }

    /// The tracker's own record only: whoever holds its entries deletes them.
    public func deleteTracker(did: String, substrate: Substrate, rkey: String) async throws {
        try await agent.deleteRecord(repo: did, collection: substrate.collection.nsid, rkey: rkey)
    }

    // MARK: Collections

    /// Every record of one collection, in the host's order.
    @concurrent public func loadOwnCollection(did: String, collection: String) async throws -> [RepoRecord] {
        try await loadWhole(did, collection, cuts: nil)
    }

    /// - Parameter cuts: where the list may be cut into ranges, for one longer
    ///   than a page.
    @concurrent private func loadWhole(_ did: String, _ collection: String, cuts: (@Sendable () async -> [String])?) async throws -> [RepoRecord] {
        var out: [RepoRecord] = []
        try await eachPage(did, collection, cuts: cuts) { out += $0 }
        return out
    }

    /// Newest first, as every list below but the check-ins'.
    @concurrent func loadNewest(_ did: String, _ collection: TrackerCollection) async throws -> [RepoRecord] {
        try await loadOwnCollection(did: did, collection: collection.nsid).newestFirst()
    }

    public func loadFolders(did: String) async throws -> [RepoRecord] { try await loadNewest(did, .folder) }

    /// The challenges this account made.
    public func loadChallenges(did: String) async throws -> [RepoRecord] { try await loadNewest(did, .challenge) }

    /// The challenges it joined.
    public func loadParticipations(did: String) async throws -> [RepoRecord] { try await loadNewest(did, .challengeParticipant) }

    public func loadFollows(did: String) async throws -> [RepoRecord] { try await loadNewest(did, .follow) }

    public func loadLikes(did: String) async throws -> [RepoRecord] { try await loadNewest(did, .like) }

    public func loadBlocks(did: String) async throws -> [RepoRecord] { try await loadNewest(did, .block) }

    public func loadDashboards(did: String) async throws -> [RepoRecord] { try await loadNewest(did, .dashboard) }

    /// Every board's charts, flat: a board names its own in order.
    public func loadDashboardWidgets(did: String) async throws -> [RepoRecord] { try await loadNewest(did, .dashboardWidget) }

    /// Every check-in occurrence, oldest first (a listing can't be asked for some days only).
    ///
    /// - Parameter setup: the same load's read of the setup's record, which
    ///   says how the list may be cut; nil for none, or a read that failed.
    @concurrent public func loadCheckinRecords(
        did: String, setup: @escaping @Sendable () async -> JSONObject? = { nil }
    ) async throws -> [RepoRecord] {
        let now = clock.now()
        return try await loadWhole(did, TrackerCollection.checkin.nsid, cuts: { OwnReadCuts.occurrences(setup: await setup(), now: now) })
            .inOccurrenceOrder()
    }

    // MARK: Singletons

    /// One of the account's `self` records; nil only when the host has none
    /// (`isRecordMissing`). A read that failed, or one with no value in it, throws: every
    /// singleton is written by merging, so taking it for "none" would rebuild
    /// the record from nothing.
    public func loadSingleton(did: String, collection: String) async throws -> RepoRecord? {
        do {
            let held = try await agent.getRecord(repo: did, collection: collection, rkey: singletonRkey)
            guard let value = held.value else { throw Self.unread }
            return RepoRecord(uri: held.uri ?? buildAtUri(did: did, collection: collection, rkey: singletonRkey),
                              rkey: singletonRkey, cid: held.cid, collection: collection, value: value)
        } catch {
            guard await agent.isRecordMissing(error, repo: did, collection: collection, rkey: singletonRkey) else { throw error }
            return nil
        }
    }

    /// The account's own `app.bsky.actor.profile`, whose blobs stay good in
    /// this repo; nil when there is none. Throws when it couldn't be read.
    public func loadBskyProfileRecord(did: String) async throws -> JSONObject? {
        try await loadSingleton(did: did, collection: "app.bsky.actor.profile")?.value
    }

    // MARK: Entries

    /// A number tracker's one figure for a day, already scaled: logging the
    /// day again replaces it. `visibility` is the tracker's.
    public func logNumber(did: String, trackerUri: String, date: String, value: Int, note: String?,
                          visibility: TrackerVisibility = .unlisted) async throws -> RepoRecord {
        let entry = RecordBuilders.numberEntry(trackerUri: trackerUri, date: date, value: value, note: note,
                                               visibility: visibility, now: now)
        return try await put(did, TrackerCollection.entry.nsid, deterministicEntryRkey(trackerUri: trackerUri, date: date), entry.raw)
    }

    /// One more list or form entry, many a day.
    public func appendEntry(did: String, _ input: RecordBuilders.AppendEntryInput) async throws -> RepoRecord {
        try await put(did, TrackerCollection.entry.nsid, ids.tid(), RecordBuilders.appendedEntry(input, now: now).raw)
    }

    /// One tracker's entries in entry-time order, found among all of them.
    @concurrent public func loadEntries(did: String, trackerUri: String) async throws -> [RepoRecord] {
        var out: [RepoRecord] = []
        try await eachPage(did, TrackerCollection.entry.nsid) { page in
            out += page.lazy.filter { $0.value["tracker"]?.stringValue.map { JSText.utf8Equal($0, trackerUri) } == true }
        }
        return out.inEntryOrder()
    }

    /// Every entry by the tracker it names, each list in entry-time order.
    @concurrent public func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]] {
        let now = clock.now()
        return try await loadWhole(did, TrackerCollection.entry.nsid, cuts: { OwnReadCuts.entries(now: now) }).byTracker { $0.value }
    }

    public func deleteEntry(did: String, rkey: String) async throws {
        try await agent.deleteRecord(repo: did, collection: TrackerCollection.entry.nsid, rkey: rkey)
    }

    /// A number tracker's day, by the key `logNumber` gave it.
    public func deleteEntryForDate(did: String, trackerUri: String, date: String) async throws {
        try await deleteEntry(did: did, rkey: deterministicEntryRkey(trackerUri: trackerUri, date: date))
    }

    // MARK: Projects

    /// Reads a project, changes it and writes it back, one at a time across
    /// the app, so two quick edits both land. `space` says which repo it is in:
    /// without it a private project would be written into the public one. No
    /// linked step is written done, whatever `mutator` left.
    public func mutateProject(did: String, rkey: String, space: String? = nil,
                              _ mutator: @escaping @Sendable (inout TrackerValue) -> Void) async throws -> RepoRecord {
        try await ProjectWriteChain.shared.run {
            let collection = Substrate.project.collection.nsid
            let space = space.flatMap { $0.isEmpty ? nil : $0 }
            let held = if let space {
                try await agent.spaceGetRecord(space: space, repo: did, collection: collection, rkey: rkey)?["value"]?.objectValue
            } else {
                try await agent.getRecord(repo: did, collection: collection, rkey: rkey).value
            }
            guard let held else { throw Self.unread }
            var next = TrackerValue(raw: held)
            mutator(&next)
            if let steps = next.milestonesRaw { next.raw["milestones"] = .array(RecordBuilders.stripLinkedDone(steps)) }
            next.stampType(.project)
            next.updatedAt = now
            guard let space else { return try await put(did, collection, rkey, next.raw) }
            let written = try await agent.spacePutRecord(space: space, repo: did, collection: collection, rkey: rkey, record: next.raw)
            return RepoRecord(uri: "\(space)/\(did)/\(collection)/\(rkey)", rkey: rkey, cid: written?["cid"]?.stringValue,
                              collection: collection, space: space, value: next.raw)
        }
    }

    /// Ticks or unticks a step by hand. A linked one is left as it is: its
    /// tracker's goal says when it is done.
    public func toggleMilestone(did: String, rkey: String, milestoneId: String, space: String? = nil) async throws -> RepoRecord {
        let clock = clock
        return try await mutateProject(did: did, rkey: rkey, space: space) { project in
            if jsTruthy(project.raw["milestones"]), project.milestonesRaw == nil { return }
            project.raw["milestones"] = .array(RecordBuilders.toggledMilestones(
                project.milestonesRaw ?? [], id: milestoneId, now: ISOTime.string(clock.now())))
        }
    }

    // MARK: Pieces

    /// A record answered without its value: changing nothing and writing it back would empty it.
    private static let unread = XRPCError(status: nil, code: nil, message: "The record wasn't read")

    private func put(_ did: String, _ collection: String, _ rkey: String, _ record: JSONObject) async throws -> RepoRecord {
        let written = try await agent.putRecord(repo: did, collection: collection, rkey: rkey, record: record)
        let uri = written.uri.flatMap { $0.isEmpty ? nil : $0 } ?? buildAtUri(did: did, collection: collection, rkey: rkey)
        return RepoRecord(uri: uri, rkey: rkey, cid: written.cid, collection: collection, value: record)
    }

    /// Each page of a collection as it is read. One read in ranges comes as
    /// one page, in the same order.
    private func eachPage(_ did: String, _ collection: String, cuts: (@Sendable () async -> [String])? = nil,
                          _ body: ([RepoRecord]) -> Void) async throws {
        var ranged = if let cuts { try await agent.listInRanges(repo: did, collection: collection, cuts: cuts) } else { ListRecordsOutput?.none }
        try await eachCursor { cursor in
            let page = if let held = ranged.take() { held } else {
                try await agent.listRecords(repo: did, collection: collection, cursor: cursor)
            }
            body(page.records.map { row in
                RepoRecord(uri: row.uri, rkey: lastSegment(row.uri), cid: row.cid, collection: collection, value: row.value)
            })
            return page.cursor
        }
    }

    /// JS `uri.split('/').pop()`.
    private func lastSegment(_ uri: String) -> String {
        String(uri[(uri.utf8.lastIndex(of: UInt8(ascii: "/")).map(uri.utf8.index(after:)) ?? uri.startIndex)...])
    }
}

extension Array where Element: Sendable {
    /// `Promise.all(xs.map(f))`: every call at once, the answers in the array's order.
    func inParallel<T: Sendable>(_ call: @escaping @Sendable (Element) async -> T) async -> [T] {
        await withTaskGroup(of: (Int, T).self) { group in
            for (i, x) in enumerated() { group.addTask { (i, await call(x)) } }
            var out = [T?](repeating: nil, count: count)
            for await (i, answer) in group { out[i] = answer }
            return out.compactMap(\.self)
        }
    }
}
