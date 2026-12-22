// The reads "From another app" makes while you set it up
// (docs/ios/port/12-screens-trackers.md §10.9, §13;
// `src/hooks/useConnectionForm.js`): the collections in your repo, a page of
// the chosen one's records to suggest fields from, and the whole of it counted
// as the connection would count it. Nothing here writes, and nothing here
// reads: a change returns the reads to make, and each answer comes back with
// what it was asked for, so one that has been overtaken is dropped.

import Foundation

public struct ConnectionFormState: Sendable, Hashable {
    /// `PREVIEW_DELAY`: a preview reads a whole collection, so it waits for the
    /// form to rest.
    public static let previewDelay: Duration = .milliseconds(450)

    /// A read to make. Its answer goes back to `repoAnswered`,
    /// `sampleAnswered` or `previewAnswered`.
    public enum Read: Sendable, Hashable {
        /// `listRepoCollections`.
        case repo(Int)
        /// `fetchSampleFields` of a collection.
        case sample(String)
        /// `previewConnection`, `previewDelay` from now unless another preview
        /// is asked for first: ask `isWanted` when the delay is over.
        case preview(PreviewRead)
    }

    public struct PreviewRead: Sendable, Hashable {
        public let id: Int
        public let connection: ConnectionConfig
        public let scale: Int
        public let connectedAt: String?

        public init(id: Int, connection: ConnectionConfig, scale: Int, connectedAt: String?) {
            self.id = id
            self.connection = connection
            self.scale = scale
            self.connectedAt = connectedAt
        }
    }

    /// The collections in your repo. "Type a collection name" is offered in
    /// every state.
    public struct Repo: Sendable, Hashable {
        public enum Status: Sendable, Hashable { case loading, ready, offline, failed }
        public fileprivate(set) var status: Status
        public fileprivate(set) var collections: [String]

        public init(status: Status = .loading, collections: [String] = []) {
            self.status = status
            self.collections = collections
        }
    }

    /// "Suggest fields": the dot-paths a page of the collection's records
    /// carries.
    public struct Sample: Sendable, Hashable {
        public enum Status: Sendable, Hashable { case idle, loading, ready, failed }
        public fileprivate(set) var collection: String
        public fileprivate(set) var status: Status = .idle
        public fileprivate(set) var fields: [SamplePath] = []
        public fileprivate(set) var count = 0
    }

    /// The connection counted, once it could be saved.
    public struct Preview: Sendable, Hashable {
        public enum Status: Sendable, Hashable { case idle, offline, loading, ready, failed }
        public fileprivate(set) var status: Status = .idle
        /// Kept while the same connection is counted again.
        public fileprivate(set) var facts: PreviewFacts?
    }

    public private(set) var online = false
    public private(set) var repo = Repo()
    public private(set) var sample = Sample(collection: "")
    public private(set) var preview = Preview()

    /// What the preview counts: another definition is another preview.
    private struct Key: Hashable, Sendable {
        let connection: ConnectionConfig
        let scale: Int
        let connectedAt: String
    }

    private var enabled = false
    private var started = false
    private var repoRead = false
    private var repoTry: Int?
    private var key: Key?
    private var previewing: Int?
    private var last = 0

    public init() {}

    /// The form as it stands: the draft's connection, its scale and
    /// `connectedAt`, whether the form is up, and the connection to the
    /// network. Call it with every change; the reads it returns are to be made.
    /// A preview under way that it doesn't return again is still wanted unless
    /// `isWanted` says otherwise.
    public mutating func show(_ connection: (any ConnectionReading)?, scale: Int, connectedAt: String?, online: Bool,
                              enabled: Bool = true) -> [Read] {
        let reach = !started || online != self.online || enabled != self.enabled
        (self.online, self.enabled, started) = (online, enabled, true)
        var reads: [Read] = []
        if reach { reads += readRepo() }

        let collection = JSText.trim(connection?.raw["collection"]?.stringValue ?? "")
        if !JSText.utf8Equal(sample.collection, collection) { sample = Sample(collection: collection) }

        let next = ConnectionForm.readyConnection(connection).map {
            Key(connection: $0, scale: scale, connectedAt: connectedAt ?? "")
        }
        if reach || next != key { reads += readPreview(next) }
        return reads
    }

    // MARK: The repo

    /// `retryRepo()`.
    public mutating func retryRepo() -> [Read] { readRepo() }

    private mutating func readRepo() -> [Read] {
        // A read under way answers for the reach it had.
        repoTry = nil
        guard enabled, !repoRead else { return [] }
        guard online else {
            repo.status = .offline
            return []
        }
        repo.status = .loading
        let id = next()
        repoTry = id
        return [.repo(id)]
    }

    /// nil: they couldn't be read, which isn't a repo with nothing in it.
    public mutating func repoAnswered(_ id: Int, _ collections: [String]?) {
        guard repoTry == id else { return }
        repoTry = nil
        guard let collections else {
            repo.status = .failed
            return
        }
        repoRead = true
        repo = Repo(status: .ready, collections: collections)
    }

    // MARK: Suggest fields

    /// "Suggest fields": nothing for a collection that isn't a name yet.
    public mutating func suggest() -> [Read] {
        guard !sample.collection.isEmpty, Connections.looksLikeNsid(sample.collection) else { return [] }
        sample = Sample(collection: sample.collection, status: .loading)
        return [.sample(sample.collection)]
    }

    /// The fields of `collection`; nil when they couldn't be read.
    public mutating func sampleAnswered(_ collection: String, _ found: SampleFields?) {
        guard JSText.utf8Equal(sample.collection, collection) else { return }
        if let found, let count = found.count {
            sample = Sample(collection: collection, status: .ready, fields: found.fields, count: count)
        } else {
            sample = Sample(collection: collection, status: .failed)
        }
    }

    // MARK: The preview

    /// `retry()`.
    public mutating func retryPreview() -> [Read] { readPreview(key) }

    private mutating func readPreview(_ next: Key?) -> [Read] {
        let same = next == key
        previewing = nil
        guard enabled, let next else {
            key = nil
            preview = Preview()
            return []
        }
        key = next
        guard online else {
            preview = Preview(status: .offline)
            return []
        }
        preview = Preview(status: .loading, facts: same ? preview.facts : nil)
        let id = self.next()
        previewing = id
        return [.preview(PreviewRead(id: id, connection: next.connection, scale: next.scale,
                                     connectedAt: next.connectedAt.isEmpty ? nil : next.connectedAt))]
    }

    /// Still the preview to make, once its delay is over.
    public func isWanted(_ read: PreviewRead) -> Bool { previewing == read.id }

    /// nil: it couldn't be read.
    public mutating func previewAnswered(_ read: PreviewRead, _ found: ConnectionPreview?, now: Date, cal: JSCalendar) {
        guard previewing == read.id else { return }
        previewing = nil
        let facts = found.flatMap {
            ConnectionForm.previewFacts($0, scale: read.scale, connectedAt: read.connectedAt, now: now, cal: cal)
        }
        preview = Preview(status: found == nil ? .failed : .ready, facts: facts)
    }

    private mutating func next() -> Int {
        last += 1
        return last
    }
}
