// The value types a connection's reads hand back (docs/ios/port/
// 05-utils-trackers.md §2.21, §3.1; `src/utils/connection.js`), named by
// `StoreServices.previewConnection` and `fetchSampleFields`.

import Foundation

/// One day a connection counted: JS `{ synthetic: true, rkey: 'conn-<date>',
/// value: { date, value } }`. Never a record of its own.
public struct SyntheticEntry: Sendable, Hashable {
    /// `"conn-" + date`.
    public var rkey: String
    /// A local day key.
    public var date: String
    /// `toStored(perDay[date], scale)`.
    public var value: Int

    public init(rkey: String, date: String, value: Int) {
        self.rkey = rkey
        self.date = date
        self.value = value
    }
}

/// A field found in another app's records (`flattenPaths`): its dot path, its
/// first value cut to 40 characters (`[3]` for an array of three), and
/// whether it is an array.
public struct SamplePath: Sendable, Hashable {
    public var path: String
    public var preview: String
    /// JS `array: true`; false when the JS leaves the key out.
    public var array: Bool

    public init(path: String, preview: String, array: Bool = false) {
        self.path = path
        self.preview = preview
        self.array = array
    }
}
