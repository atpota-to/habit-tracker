// Your Bluesky follows and blocks, live (decision D-36; docs/ios/port/
// 27-bluesky-graph.md §3; `src/state/trackerStore.js#syncBskyGraph`,
// `#setBskyGraph`, `src/hooks/useBskyGraph.js`). `BskyGraph` holds the rules.
//
// The lists that count are read off the account's own host once a session, and
// again when the app comes back after a while, in the background: a load never
// waits for them. A read that fails keeps what this device held: it is never
// read as "nobody".

import Foundation

extension TrackerStore {
    /// How long a read of the lists stands before a load reads them again.
    static let graphAgain: TimeInterval = 30 * 60
    /// How long what a screen read to offer them stands for the next.
    static let graphFoundFor: TimeInterval = 5 * 60

    // MARK: On this device

    /// The lists are long and change only when they are read, so they aren't in
    /// the snapshot, which is written whole at every change.
    private static func graphKey(_ did: String) -> String { "tracker-bsky-graph-\(did)" }

    func heldGraph(of did: String) -> BskyGraph.Held? {
        BskyGraph.Held(json: kv.string(forKey: Self.graphKey(did)).flatMap { try? TrackerJSON.decode(Data($0.utf8)) })
    }

    func forgetGraph(of did: String) { kv.setString(nil, forKey: Self.graphKey(did)) }

    /// `holdBskyGraph`: keeps what a read gave, only the lists that count.
    private func hold(_ read: BskyGraph.Held?, _ settings: BskyGraph.Settings) {
        var held = settings.isOn ? read : nil
        for kind in BskyGraph.Kind.allCases where !settings.counts(kind) {
            if kind == .follow { held?.follows = nil } else { held?.blocks = nil }
        }
        if held?.follows == nil, held?.blocks == nil { held = nil }
        bsky = held
        bskyAt = held == nil ? nil : clock.now()
        bskyFailed = false
        guard let did, mayWrite(did) else { return }
        guard let held, let data = try? TrackerJSON.encode(held.json) else { return forgetGraph(of: did) }
        kv.setString(String(decoding: data, as: UTF8.self), forKey: Self.graphKey(did))
    }

    // MARK: Reading them

    /// A list that counts, and that this device doesn't have.
    private var isGraphShort: Bool { BskyGraph.Kind.allCases.contains { graphSettings.counts($0) && bsky?.list($0) == nil } }

    /// Reads the lists that count, unless a read of them still stands. Whoever
    /// asks meanwhile waits for the one under way.
    ///
    /// - Parameter force: whatever stands.
    public func syncBskyGraph(force: Bool = false) async {
        guard let did, mayWrite(did) else { return }
        guard graphSettings.isOn else {
            if bsky != nil || bskyFailed { hold(nil, graphSettings) }
            return
        }
        guard isOnline else { return }
        if let graphRead { return await graphRead.task.value }
        if !force, !isGraphShort, let bskyAt, clock.now().timeIntervalSince(bskyAt) < Self.graphAgain { return }
        lastGraphReadId += 1
        let id = lastGraphReadId, generation = generation, want = graphSettings, services = services
        let task = Task {
            let read = try? await Self.read(did, follows: want.follows, blocks: want.blocks, services)
            guard generation == self.generation else { return }
            if graphRead?.id == id { graphRead = nil }
            guard var read else { return bskyFailed = true }
            // An AppView that can't say keeps who was here when it last could.
            if read.here == nil { read.here = bsky?.here }
            hold(read, graphSettings)
            // The other list was turned on meanwhile.
            if isGraphShort { await syncBskyGraph() }
        }
        graphRead = (id, task)
        await task.value
    }

    /// Both lists at once, then who of them is here. Throws when a list
    /// couldn't be read; `here` is nil when the AppView can't say.
    private nonisolated static func read(_ did: String, follows: Bool, blocks: Bool, _ services: any StoreServices) async throws -> BskyGraph.Held {
        async let theirs = follows ? services.readBskyList(did: did, kind: .follow) : nil
        async let away = blocks ? services.readBskyList(did: did, kind: .block) : nil
        var read = BskyGraph.Held(follows: try await theirs, blocks: try await away)
        read.here = await services.accountsHere((read.follows ?? []) + (read.blocks ?? []))
        return read
    }

    // MARK: Offering them

    /// `useGraphOffered`: asks whether the AppView can count Bluesky's lists,
    /// until it has said so (`isGraphOffered`).
    public func askGraphOffered() async {
        guard !isGraphOffered, isOnline, await services.accountsHere([]) != nil else { return }
        isGraphOffered = true
    }

    /// `readGraph`: whom the account follows and blocks on Bluesky as it stands
    /// now, for the two screens that ask about counting them. Kept a few
    /// minutes, so Back and Next, or the sheet opened twice, never read a long
    /// list again.
    func findBskyGraph() async -> BskyGraph.Found {
        guard let did, mayWrite(did) else { return .unavailable }
        if let graphFound, clock.now().timeIntervalSince(graphFound.at) < Self.graphFoundFor { return graphFound.found }
        if let findingGraph { return await findingGraph.value }
        let generation = generation, services = services
        let task = Task {
            let found = await Self.find(did, services)
            guard generation == self.generation else { return found }
            findingGraph = nil
            switch found {
            case .found, .nobody:
                graphFound = (clock.now(), found)
                isGraphOffered = true
            case .failed, .unavailable: break
            }
            return found
        }
        findingGraph = task
        return await task.value
    }

    private nonisolated static func find(_ did: String, _ services: any StoreServices) async -> BskyGraph.Found {
        // Asked first: with no answer there is nothing to offer, and no list to read.
        guard await services.accountsHere([]) != nil else { return .unavailable }
        guard let read = try? await read(did, follows: true, blocks: true, services) else { return .failed }
        if read.follows?.isEmpty != false, read.blocks?.isEmpty != false { return .nobody }
        return read.here == nil ? .unavailable : .found(read)
    }

    // MARK: Counting them

    /// `setBskyGraph`: counts your Bluesky follows, your Bluesky blocks, both
    /// or neither here. Whom you had unfollowed or unblocked here stays so.
    ///
    /// - Parameter read: what the screen that asked just read, so turning it on
    ///   answers at once.
    /// - Returns: whether it was saved.
    @discardableResult
    public func setBskyGraph(follows: Bool, blocks: Bool, read: BskyGraph.Held? = nil) async -> Bool {
        guard await canWrite(.preferences) else { return false }
        var next = graphSettings
        next.follows = follows
        next.blocks = blocks
        if let read { hold(read, next) }
        mergeSingleton(.preferences, ["bskyGraph": .set(next.record)])
        Task { await syncBskyGraph() }
        return true
    }

    /// `blueskyHas`: does a counted Bluesky list have you following, or
    /// blocking, them? Undoing it here leaves it there.
    public func blueskyHas(_ kind: BskyGraph.Kind, _ subject: String) -> Bool { BskyGraph.has(kind, subject, graphSettings, bsky) }

    /// Following, pressed: unfollows them, and says so when Bluesky still has
    /// the follow, since the button changes only here.
    ///
    /// - Parameter who: their name or handle, nil for "this account".
    public func unfollowHere(_ subject: String, who: String?) {
        if blueskyHas(.follow, subject) { toasts.push(BskyGraph.still(.follow, ProfilePage.Follow.words(who))) }
        unfollowUser(subject)
    }

    /// `saveException`: someone Bluesky has you following, or blocking, is
    /// undone here by an exception in the preferences, and taken back the same
    /// way. There is only one to write once they are known, so the write can't
    /// be refused.
    ///
    /// - Returns: whether there was one.
    func saveException(_ kind: BskyGraph.Kind, _ subject: String, undo: Bool) -> Bool {
        guard let next = graphSettings.undoing(kind, subject, undo, held: bsky) else { return false }
        mergeSingleton(.preferences, ["bskyGraph": .set(next.record)])
        return true
    }
}

extension BskyGraph {
    /// What looking for your Bluesky follows and blocks came to.
    public enum Found: Sendable, Hashable {
        /// One of the lists has someone in it.
        case found(Held)
        /// You follow and block nobody there.
        case nobody
        /// A list couldn't be read, which is never "nobody".
        case failed
        /// The AppView can't count them yet, so nobody is offered them.
        case unavailable
    }
}
