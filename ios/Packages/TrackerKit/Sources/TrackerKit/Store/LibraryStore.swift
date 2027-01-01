// Your books and films as Bookhive and Popfeed keep them
// (docs/ios/port/14-books-and-films.md §2.10, §3.9; vectors §5.4;
// `src/state/libraryStore.js`): their records, read whole from your repo, for
// the shelf, the diary and their sheets. Network only and never persisted
// (the records are the other app's, and change there): a page reads them when
// it opens, and keeps them for the session. Kept by the account, so a switch
// reads its own.
//
// A failed read is never read as none (architecture rule 9): the status is
// `error` or `offline` with no records, and the page says so with Try again.
//
// Two of the web's faults are not kept. A forced read there joins one already
// running, so the read after a save could have begun before it; here a forced
// read always starts its own. And a read landing after a sign-out wrote its
// records back and counted them for the next account; here only the newest
// read of the account signed in writes anything.

import Foundation
import Observation

public enum LibraryStatus: String, Sendable, Hashable {
    case idle, loading, ready, error, offline
}

/// A library as far as it has been read.
public struct LibraryEntry: Sendable, Hashable {
    public var status: LibraryStatus
    /// By collection, an empty list for one that has none; nil until read.
    public var records: [String: [LibraryRecord]]?
    /// One of them stopped at the most records it reads.
    public var capped: Bool
    /// The last read's, when it failed. With `ready`, what was read before is
    /// still here.
    public var error: XRPCError?
    public var loadedAt: Date?
    /// Whether a read is running; nil until one starts.
    public var refreshing: Bool?

    public init(status: LibraryStatus, records: [String: [LibraryRecord]]? = nil, capped: Bool = false,
                error: XRPCError? = nil, loadedAt: Date? = nil, refreshing: Bool? = nil) {
        self.status = status
        self.records = records
        self.capped = capped
        self.error = error
        self.loadedAt = loadedAt
        self.refreshing = refreshing
    }

    /// Nothing read, or nobody signed in.
    public static let empty = LibraryEntry(status: .idle)

    /// One collection's; nil until read.
    public func records(_ collection: String) -> [LibraryRecord]? {
        records?[collection]
    }

    /// The records with what a plan wrote laid over them, a new one first
    /// (`utils/library.js#withWritten`). Nothing where none were read: one
    /// record isn't a library.
    mutating func lay(_ written: [LibraryWritten]) {
        for w in written {
            guard var held = records?[w.op.collection] else { continue }
            let at = held.firstIndex { $0.uri == w.uri }
            if w.op.op == .delete {
                if let at { held.remove(at: at) }
            } else {
                let record = LibraryRecord(uri: w.uri, cid: w.cid, value: w.op.record ?? [:])
                if let at { held[at] = record } else { held.insert(record, at: 0) }
            }
            records?[w.op.collection] = held
        }
    }
}

/// Whose library, and the way to their host.
public struct LibraryAccount: Sendable {
    public var did: String
    public var agent: any RepoAgent

    public init(did: String, agent: any RepoAgent) {
        self.did = did
        self.agent = agent
    }
}

/// What a library's trackers are counted from: records, each its listing's
/// whole row.
public struct LibraryCount: Sendable, Hashable {
    public var records: [JSONValue]
    /// Older ones were left out.
    public var capped: Bool
    /// The records as they were, when a save has just changed the ones held.
    public var before: [JSONValue]?
    /// When the read they came by began; nil for a save's.
    public var began: Date?

    public init(records: [JSONValue], capped: Bool, before: [JSONValue]? = nil, began: Date? = nil) {
        self.records = records
        self.capped = capped
        self.before = before
        self.began = began
    }
}

/// What the store asks of the rest of the app.
public struct LibraryStoreEnvironment: Sendable {
    /// The account signed in; nil when nobody is.
    public var account: @MainActor @Sendable () -> LibraryAccount?
    public var online: @MainActor @Sendable () -> Bool
    /// Reads the collections named, all of them or a throw.
    public var list: @Sendable (LibraryAccount, [String]) async throws -> [String: LibraryList]
    public var run: @Sendable (LibraryAccount, [LibraryOp]) async -> LibraryRunResult
    public var trackers: @MainActor @Sendable () -> [TrackerRef]
    /// Counts one tracker.
    public var count: @MainActor @Sendable (TrackerRef, LibraryCount) async -> Void
    public var now: @Sendable () -> Date

    public init(account: @escaping @MainActor @Sendable () -> LibraryAccount?,
                online: @escaping @MainActor @Sendable () -> Bool,
                list: @escaping @Sendable (LibraryAccount, [String]) async throws -> [String: LibraryList],
                run: @escaping @Sendable (LibraryAccount, [LibraryOp]) async -> LibraryRunResult,
                trackers: @escaping @MainActor @Sendable () -> [TrackerRef],
                count: @escaping @MainActor @Sendable (TrackerRef, LibraryCount) async -> Void,
                now: @escaping @Sendable () -> Date) {
        self.account = account
        self.online = online
        self.list = list
        self.run = run
        self.trackers = trackers
        self.count = count
        self.now = now
    }

    /// The app's own: the account the tracker store holds, read and written as
    /// itself (C-128), and its trackers counted there.
    @MainActor public static func live(store: TrackerStore, client: BFFClient) -> LibraryStoreEnvironment {
        let clock = store.clock
        return LibraryStoreEnvironment(
            account: { store.did.map { LibraryAccount(did: $0, agent: client.agent(as: $0)) } },
            online: { store.connectivity.isOnline },
            list: { try await LibraryService.listCollections(client.ownReads(of: $0.did), did: $0.did, collections: $1) },
            run: { await LibraryService.run($0.agent, did: $0.did, ops: $1) },
            trackers: { store.trackers },
            count: { await store.syncLibraryCount($0, records: $1.records, capped: $1.capped, before: $1.before, began: $1.began) },
            now: { clock.now() })
    }
}

@MainActor @Observable
public final class LibraryStore {
    /// By `"did::id"`.
    public private(set) var entries: [String: LibraryEntry] = [:]

    /// One read under way. The one in `reads` is its library's newest, and the
    /// only one that may write.
    private struct Read {
        let token: Int
        let task: Task<LibraryEntry, Never>
    }

    @ObservationIgnored private let environment: LibraryStoreEnvironment
    @ObservationIgnored private var reads: [String: Read] = [:]
    @ObservationIgnored private var lastToken = 0

    public init(environment: LibraryStoreEnvironment) {
        self.environment = environment
    }

    private static func key(_ did: String, _ id: LibraryID) -> String { "\(did)::\(id.rawValue)" }

    /// The library of the account signed in.
    public func entry(_ id: LibraryID) -> LibraryEntry {
        environment.account().flatMap { entries[Self.key($0.did, id)] } ?? .empty
    }

    /// Reads a library, every collection it uses, then counts its trackers.
    /// One already read this session is not read again, and one being read is
    /// waited for; `force` always starts a read of its own. nil when nobody is
    /// signed in.
    @discardableResult
    public func load(_ id: LibraryID, force: Bool = false) async -> LibraryEntry? {
        guard let account = environment.account() else { return nil }
        let key = Self.key(account.did, id)
        var entry = entries[key] ?? .empty
        if !force {
            if entry.status == .ready { return entry }
            if let running = reads[key] { return await running.task.value }
        }
        guard environment.online() else {
            entry.status = entry.records == nil ? .offline : .ready
            entries[key] = entry
            return entry
        }
        entry.status = entry.records == nil ? .loading : .ready
        entry.refreshing = true
        entry.error = nil
        entries[key] = entry

        lastToken += 1
        let token = lastToken
        let task = Task { await read(id, account: account, key: key, token: token) }
        reads[key] = Read(token: token, task: task)
        return await task.value
    }

    /// Runs a sheet's plan, then reads the library again whatever happened (a
    /// failure part way may have left an edit), so the shelf and the count
    /// follow. What landed is on the shelf and counted before that read, which
    /// may fail. Answers the plan's result.
    ///
    /// - Parameter did: whose plan it is. Its records are that account's, so
    ///   it is refused once another one is signed in.
    public func save(_ id: LibraryID, as did: String?, ops: [LibraryOp]) async -> LibraryRunResult {
        guard let account = environment.account(), account.did == did else {
            let error = XRPCError(status: nil, code: "OAUTH_SESSION_MISSING", message: "Signed out")
            return .failed(LibraryRunFailure(error: error, done: 0))
        }
        guard !ops.isEmpty else { return .ok(written: []) }
        let result = await environment.run(account, ops)
        // Whoever signed in meanwhile has a library of their own to read.
        guard environment.account()?.did == did else { return result }
        let key = Self.key(account.did, id), written = result.written
        if !written.isEmpty, entries[key]?.records != nil {
            let before = rows(id)
            entries[key]?.lay(written)
            // The read after says it again: one that began before the plan ran must not land on this.
            reads[key] = nil
            await count(id, before: before) { self.environment.account()?.did == account.did && self.entries[key]?.records != nil }
        }
        if environment.account()?.did == did { await load(id, force: true) }
        return result
    }

    /// Forgets every library read, at a sign-out or a switch. A read still
    /// under way writes and counts nothing when it lands.
    public func reset() {
        entries = [:]
        for read in reads.values { read.task.cancel() }
        reads = [:]
    }

    // MARK: One read

    private func read(_ id: LibraryID, account: LibraryAccount, key: String, token: Int) async -> LibraryEntry {
        let library = Library.info(id), began = environment.now()
        let answer: Result<[String: LibraryList], any Error>
        do {
            answer = .success(try await environment.list(account, library.collections))
        } catch {
            answer = .failure(error)
        }
        // The newest read of this library still, with no reset since, and
        // nobody else signed in.
        func isCurrent() -> Bool {
            reads[key]?.token == token && environment.account()?.did == account.did
        }
        defer { if reads[key]?.token == token { reads[key] = nil } }
        guard isCurrent() else { return entry(id) }

        var entry = entries[key] ?? .empty
        entry.refreshing = false
        switch answer {
        case .failure(let error):
            // What was read before stays: none read is an error, never none.
            entry.status = entry.records != nil ? .ready : environment.online() ? .error : .offline
            entry.error = XRPCError(error)
            entries[key] = entry
        case .success(let lists):
            entry.status = .ready
            entry.records = Dictionary(uniqueKeysWithValues: library.collections.map { ($0, lists[$0]?.records ?? []) })
            entry.capped = library.collections.contains { lists[$0]?.capped ?? false }
            entry.error = nil
            entry.loadedAt = environment.now()
            entries[key] = entry
            await count(id, began: began, while: isCurrent)
        }
        return self.entry(id)
    }

    /// The records held that are counted, each as JSON.
    private func rows(_ id: LibraryID) -> [JSONValue] {
        (entry(id).records(Library.info(id).collection) ?? []).map(\.json)
    }

    /// Counts a library's trackers from its records as they are held now:
    /// never a space's, nor one that is read only.
    private func count(_ id: LibraryID, before: [JSONValue]? = nil, began: Date? = nil, while goesOn: () -> Bool) async {
        let trackers = environment.trackers().filter {
            ($0.space ?? "").isEmpty && !$0.isReadOnly && Library.libraryOf($0) == id
        }
        guard !trackers.isEmpty else { return }
        let made = LibraryCount(records: rows(id), capped: entry(id).capped, before: before, began: began)
        for tracker in trackers {
            guard goesOn() else { return }
            await environment.count(tracker, made)
        }
    }
}
