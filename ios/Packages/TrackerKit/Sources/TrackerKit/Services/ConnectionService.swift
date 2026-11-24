// services/connectionService.js (03 §2.8.3, §3.8): reading another
// collection of the owner's repo, for a tracker that logs itself from it.
//
// The value types the service answers with come first, as 00 §3.7 declares
// them: `ConnectionPreview`, which 05's `Connections.summarizePreview`
// reads, and `SampleFields` (unit 2e, once 2w's service files were beside
// it: they name 05's `SyntheticEntry` and `SamplePath`). Then the service
// itself (unit 3d, K3.2).
//
// The records are other apps' data, read raw: a page is read key by key as
// the JS reads `res?.data?.records`, not through `ListRecordsOutput`, which
// leaves out a row with no `uri` and makes every `value` an object. Where
// the JS throws a TypeError reading a page, the port throws
// `URLError(.badServerResponse)`, as `TrackerService` does.

import Foundation

/// What a connection preview read (`previewConnection`): how many records,
/// the per-day entries they come to, and whether the read stopped at its
/// page limit. With no collection chosen it is no records, no entries and
/// not capped.
public struct ConnectionPreview: Sendable, Hashable {
    public var records: Int
    public var entries: [SyntheticEntry]
    public var capped: Bool

    public init(records: Int, entries: [SyntheticEntry], capped: Bool) {
        self.records = records
        self.entries = entries
        self.capped = capped
    }
}

/// What a look at a collection's first page found (`fetchSampleFields`),
/// for the condition builder: the first record, its keys in the order the
/// JS lists them; every field of the page's records by its path, each with
/// a preview of a value; and how many records the page held.
///
/// With no collection, or when the read failed, there is no sample, no
/// field and no `count`: the JS answers `{ sample: null, fields: [] }`.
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

/// Reads of another collection of the account's own repo: what a connected
/// tracker counts, the collections a picker offers, and a sample record's
/// fields. `listRecords` and `describeRepo` are world-readable, and go
/// through the same agent as the account's own collections.
public struct ConnectionService: Sendable {
    /// Records a page: `PAGE`.
    public static let page = 100
    /// How many pages a read goes to before it stops and says so
    /// (`DEFAULT_MAX_PAGES`, about 4,000 records): a busy collection's
    /// figures are then of its newest records.
    public static let defaultMaxPages = 40

    public let agent: any RepoAgent
    /// Where a preview's records are put on a day: the device's zone at the
    /// time of the read (`deriveEntries` reads the local day).
    public let clock: any StoreClock

    public init(agent: any RepoAgent, clock: any StoreClock) {
        self.agent = agent
        self.clock = clock
    }

    /// connectionService.js#listForeignRecords: the record values of a
    /// collection of `did`'s repo, in the order the PDS lists them, page by
    /// page while the answer has a cursor and fewer than `maxPages` pages
    /// have been read (the first page is always read). `capped` says the
    /// read stopped with a cursor left. No collection (nil or `""`) reads
    /// nothing.
    ///
    /// A value is as the row has it: any JSON. A row with no `value`, or
    /// one that is no object, is a record whose value is `null` (the JS
    /// pushes `undefined`; nothing that reads the records tells the two
    /// apart, and both are counted).
    ///
    /// - Throws: what a page's read throws (one failed page fails the
    ///   whole read), and `URLError(.badServerResponse)` for a page whose
    ///   `records` the JS cannot walk (a `null` row, or a `records` that is
    ///   a number, `true` or an object).
    public func listForeignRecords(did: String, collection: String?, maxPages: Int = defaultMaxPages) async throws -> (records: [JSONValue], capped: Bool) {
        guard let collection, !collection.isEmpty else { return ([], false) }
        var out: [JSONValue] = []
        var cursor: String?
        var pages = 0
        repeat {
            let data = try await agent.query("com.atproto.repo.listRecords", params: [
                ("repo", .string(did)), ("collection", .string(collection)), ("limit", .int(Self.page)), ("cursor", cursor.map(QueryValue.string)),
            ], atprotoProxy: nil)
            out += try Self.values(of: data.objectValue?["records"])
            // `cursor = res?.data?.cursor`: on while it is truthy, sent as its text.
            cursor = jsTruthyText(data.objectValue?["cursor"])
            pages += 1
        } while cursor != nil && pages < maxPages
        return (out, cursor != nil)
    }

    /// connectionService.js#listRepoCollections: the NSIDs of the
    /// collections in `did`'s repo, for the connection picker. nil when the
    /// read failed, so the picker can tell "couldn't list" from a repo with
    /// nothing in it (`[]`, also the answer when the reply names none).
    /// Never throws.
    public func listRepoCollections(did: String) async -> [String]? {
        do {
            return try await agent.describeRepo(repo: did) ?? []
        } catch {
            return nil
        }
    }

    /// connectionService.js#previewConnection: what a connection would
    /// count, read and derived without touching the store, for the editor.
    /// No collection is no records, no entries and not capped, and no
    /// request. `records` is how many records were read; `entries` are
    /// 05's `deriveEntries` of them, over the whole read (no `since`).
    ///
    /// - Throws: what `listForeignRecords` throws.
    public func previewConnection(did: String, connection: ConnectionConfig?, scale: Int = 0) async throws -> ConnectionPreview {
        // `connection?.collection`, read as the JS reads it: any truthy value, as its text.
        guard let connection, let collection = jsTruthyText(connection.raw["collection"]) else {
            return ConnectionPreview(records: 0, entries: [], capped: false)
        }
        let read = try await listForeignRecords(did: did, collection: collection)
        let entries = await Self.derive(read.records, connection, scale: scale, cal: clock.cal)
        return ConnectionPreview(records: read.records.count, entries: entries, capped: read.capped)
    }

    /// `deriveEntries(records, connection, { scale })` of a preview's read.
    ///
    /// Off the caller's actor, as `sampleFields(of:)` is: a read is up to
    /// `defaultMaxPages` pages, about 4,000 records, and the editor that
    /// asks is on the main actor (00 §6.1).
    @concurrent
    static func derive(_ records: [JSONValue], _ connection: ConnectionConfig, scale: Int, cal: JSCalendar) async -> [SyntheticEntry] {
        Connections.deriveEntries(records, connection, scale: scale, cal: cal)
    }

    /// connectionService.js#fetchSampleFields: the first page of a
    /// collection (100 records, no cursor), for the condition builder's
    /// suggestions. Read with each record's keys in order (`queryOrdered`,
    /// 00 C-33): the sample is shown, and walked, in that order.
    ///
    /// `fields` is every path `flattenPaths` finds in the page's records,
    /// once each: the first record to have a path gives its entry, and a
    /// later one replaces it only when the kept preview is empty and the
    /// new one is not. They are sorted by path as `localeCompare` sorts
    /// (`jsLocaleCompare`), which is not code-unit order even for ASCII:
    /// `subjectid` before `subjectURI`, `track_id` before `track.id`
    /// (03 §2.8.3). `sample` is the first record when it is truthy.
    ///
    /// No collection (nil or `""`) is `SampleFields()` and no request, and
    /// so is a read that failed or a page the JS cannot walk. Never throws.
    public func fetchSampleFields(did: String, collection: String?) async -> SampleFields {
        guard let collection, !collection.isEmpty else { return SampleFields() }
        do {
            let data = try await agent.queryOrdered("com.atproto.repo.listRecords", params: [
                ("repo", .string(did)), ("collection", .string(collection)), ("limit", .int(Self.page)),
            ], atprotoProxy: nil)
            return await Self.sampleFields(of: data) ?? SampleFields()
        } catch {
            return SampleFields()
        }
    }

    // MARK: Reading a page

    /// `for (const r of records || []) out.push(r.value)`: the values of a
    /// page's rows, in order.
    ///
    /// `records` missing or falsy is no rows. A string is walked by code
    /// point, each a row with no value (`'ab'[0].value` is undefined).
    ///
    /// - Throws: `URLError(.badServerResponse)` where the walk throws.
    static func values(of records: JSONValue?) throws -> [JSONValue] {
        guard jsTruthy(records), let records else { return [] }
        switch records {
        case .array(let rows):
            return try rows.map(value(of:))
        case .string(let text):
            return Array(repeating: .null, count: JSText.scalars(text).count)
        default:
            // `for…of` over a number, `true` or an object: not iterable.
            throw URLError(.badServerResponse)
        }
    }

    /// `r.value` of one row: an object's `value` (`null` where it has
    /// none), and nothing for a row that is no object (a number's or a
    /// string's `.value` is undefined).
    ///
    /// - Throws: `URLError(.badServerResponse)` for a `null` row, which the
    ///   JS cannot read `.value` of.
    private static func value(of row: JSONValue) throws -> JSONValue {
        switch row {
        case .null: throw URLError(.badServerResponse)
        case .object(let members): return members["value"] ?? .null
        default: return .null
        }
    }

    /// The fields and the sample of one page, as fetchSampleFields builds
    /// them. nil where the JS throws inside its `try` and so answers
    /// `{ sample: null, fields: [] }`: a `records` that is truthy and no
    /// list (`.map` is not a function), or a `null` row.
    ///
    /// Off the caller's actor: a page is a hundred records of any size
    /// (00 §6.1).
    @concurrent
    static func sampleFields(of data: OrderedJSON) async -> SampleFields? {
        var records: [OrderedJSON] = []
        switch member(data, "records") {
        case .array(let rows)?:
            for row in rows {
                switch row {
                case .null: return nil
                case .object: records.append(member(row, "value") ?? .null)
                default: records.append(.null)
                }
            }
        case let other? where truthy(other):
            return nil
        default:
            break
        }
        // A Map by path: a path keeps its first place, and its entry is
        // replaced only by one with a preview where it had none. Paths are
        // told apart by code unit, as a Map's string keys are.
        var fields: [SamplePath] = []
        var place: [OrderedJSON.ExactKey: Int] = [:]
        for record in records {
            for field in Connections.flattenPaths(record) {
                let key = OrderedJSON.ExactKey(field.path)
                if let at = place[key] {
                    if fields[at].preview.isEmpty, !field.preview.isEmpty { fields[at] = field }
                } else {
                    place[key] = fields.count
                    fields.append(field)
                }
            }
        }
        let sorted = fields.stableSorted { jsLocaleCompare($0.path, $1.path) < 0 }
        let first = records.first.flatMap { truthy($0) ? $0 : nil }
        return SampleFields(sample: first, fields: sorted, count: records.count)
    }

    /// An object's member by key (code-unit equal, as JS keys are); nil
    /// for a key it lacks or a value that is no object.
    private static func member(_ value: OrderedJSON, _ key: String) -> OrderedJSON? {
        guard case .object(let members) = value else { return nil }
        return members.first { JSText.utf8Equal($0.key, key) }?.value
    }

    /// JS truthiness of a value read with its key order.
    private static func truthy(_ value: OrderedJSON) -> Bool {
        switch value {
        case .null: false
        case .bool(let flag): flag
        case .int(let number): number != 0
        case .double(let number): number != 0 && !number.isNaN
        case .string(let text): !text.isEmpty
        case .array, .object: true
        }
    }
}
