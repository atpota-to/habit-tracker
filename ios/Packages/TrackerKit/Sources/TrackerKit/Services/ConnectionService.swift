// Another app's records, for the trackers that count them
// (docs/ios/port/00-conventions.md §3.7; 03-services.md §2.8.3, §3.8;
// `src/services/connectionService.js`): a collection of the account's own
// repo, read as the app's own are. How records become days is `Connections`'.

import Foundation

/// `previewConnection`: the whole collection counted as the connection would
/// count it. `capped` when there were more records than the pages read.
public struct ConnectionPreview: Sendable, Hashable {
    /// How many records were read.
    public var records: Int
    /// One per day, oldest first.
    public var entries: [SyntheticEntry]
    public var capped: Bool

    public init(records: Int, entries: [SyntheticEntry], capped: Bool) {
        self.records = records
        self.entries = entries
        self.capped = capped
    }
}

/// `fetchSampleFields`: the fields of a collection's latest page. `sample` is
/// its first record, in the record's own key order (C-33); `count` is nil
/// when nothing was read (no collection, or the read failed).
public struct SampleFields: Sendable, Hashable {
    public var sample: OrderedJSON?
    public var fields: [SamplePath]
    public var count: Int?

    public init(sample: OrderedJSON? = nil, fields: [SamplePath] = [], count: Int? = nil) {
        self.sample = sample
        self.fields = fields
        self.count = count
    }
}

/// Reads for the trackers that count another app's records in the account's own repo.
public struct ConnectionService: Sendable {
    /// The most a host lists at once.
    public static let page = 100
    /// Some 4000 records. A busy collection holds far more, so a count is of
    /// the newest and `capped` says there were others.
    public static let defaultMaxPages = 40

    private let agent: any RepoAgent
    private let clock: any StoreClock

    /// `clock` says which local day a record falls on.
    public init(agent: any RepoAgent, clock: any StoreClock) {
        self.agent = agent
        self.clock = clock
    }

    /// A collection's records, newest first, at most `maxPages` pages of them.
    @concurrent public func listForeignRecords(did: String, collection: String?, maxPages: Int = defaultMaxPages) async throws
        -> (records: [JSONValue], capped: Bool) {
        guard let collection, !collection.isEmpty else { return ([], false) }
        var out: [JSONValue] = []
        var (pages, capped) = (0, false)
        try await eachCursor { cursor in
            let page = try await agent.listRecords(repo: did, collection: collection, limit: Self.page, cursor: cursor)
            out += page.records.map { .object($0.value) }
            pages += 1
            capped = page.cursor != nil && pages >= maxPages
            return capped ? nil : page.cursor
        }
        return (out, capped)
    }

    /// The collections in the account's repo; nil when they couldn't be read,
    /// which isn't an account with nothing in it.
    public func listRepoCollections(did: String) async -> [String]? {
        do {
            return try await agent.describeRepo(repo: did) ?? []
        } catch {
            return nil
        }
    }

    /// What a connection would count, over the whole collection, with nothing saved.
    @concurrent public func previewConnection(did: String, connection: ConnectionConfig, scale: Int = 0) async throws -> ConnectionPreview {
        let (records, capped) = try await listForeignRecords(did: did, collection: connection.collection)
        return ConnectionPreview(records: records.count,
                                 entries: Connections.deriveEntries(records, connection: connection, scale: scale, cal: clock.cal),
                                 capped: capped)
    }

    /// The fields found across the newest page of a collection, by path: what
    /// a condition or a metric can read. Each shows the first value that has
    /// words. Never fails.
    @concurrent public func fetchSampleFields(did: String, collection: String?) async -> SampleFields {
        guard let collection, !collection.isEmpty,
              let answer = try? await agent.queryOrdered("com.atproto.repo.listRecords", params: [
                  ("repo", .string(did)), ("collection", .string(collection)), ("limit", .int(Self.page)),
              ], atprotoProxy: nil),
              case .array(let rows)? = answer["records"] else { return SampleFields() }
        let records = rows.map { $0["value"] }
        var fields: [SamplePath] = []
        var place: [String: Int] = [:]
        for found in records.flatMap(Connections.flattenPaths) {
            if let at = place[found.path] {
                if fields[at].preview.isEmpty, !found.preview.isEmpty { fields[at] = found }
            } else {
                place[found.path] = fields.count
                fields.append(found)
            }
        }
        return SampleFields(sample: records.first ?? nil, fields: fields.stableSorted { jsLocaleCompare($0.path, $1.path) < 0 },
                            count: records.count)
    }
}
