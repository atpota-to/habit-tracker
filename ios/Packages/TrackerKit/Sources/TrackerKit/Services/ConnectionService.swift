// What reading another app's collection gives the store
// (docs/ios/port/00-conventions.md §3.7; 03-services.md §3.8;
// `src/services/connectionService.js`).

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
