// services/connectionService.js (03 §2.8.3, §3.8): reading another
// collection of the owner's repo, for a tracker that logs itself from it.
//
// For now this file holds only the two value types the service answers
// with, as 00 §3.7 declares them: `ConnectionPreview`, which 05's
// `Connections.summarizePreview` reads, and `SampleFields` (unit 2e, once
// 2w's service files were beside it: they name 05's `SyntheticEntry` and
// `SamplePath`). K3.2 adds the rest: `ConnectionService`.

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
