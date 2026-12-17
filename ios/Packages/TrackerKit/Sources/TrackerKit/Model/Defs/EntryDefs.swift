// The entry record's defs (docs/ios/port/01-model.md §2.2, §2.4, §4.6):
// `#fieldValue` (a form row's or a round's cell), `#round`, `#image` with its
// blob ref, and `#route` (P8.6: an imported workout's line, in the public
// entry or in its `…entryPart`).

import Foundation

/// `#fieldValue`: one cell, `{ key, value? | text? | choice? }`.
public struct FieldValue: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// Required by the lexicon; `""` when absent.
    public var key: String { get { read("key") ?? "" } set { write("key", newValue) } }
    public var value: Int? { get { read("value") } set { write("value", newValue) } }
    public var text: String? { get { read("text") } set { write("text", newValue) } }
    public var choice: String? { get { read("choice") } set { write("choice", newValue) } }
}

/// `#round`: a game match's round, yours and the opponent's cells.
public struct GameRound: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var index: Int? { get { read("index") } set { write("index", newValue) } }
    public var fields: [FieldValue]? { get { read("fields") } set { write("fields", newValue) } }
    public var oppFields: [FieldValue]? { get { read("oppFields") } set { write("oppFields", newValue) } }
}

/// `#image`: a photo on a list or dataset entry.
public struct EntryImage: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var image: BlobRef? { get { read("image") } set { write("image", newValue) } }
    public var alt: String? { get { read("alt") } set { write("alt", newValue) } }
}

/// A blob: `{"$type":"blob","ref":{"$link":cid},"mimeType":…,"size":…}`.
public struct BlobRef: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var lexType: String? { get { read("$type") } set { write("$type", newValue) } }
    public var mimeType: String? { get { read("mimeType") } set { write("mimeType", newValue) } }
    public var size: Int? { get { read("size") } set { write("size", newValue) } }

    /// `utils/images.js#imageCid`: `ref` as a string, else `ref.$link`.
    public var cid: String? {
        if let s = raw["ref"]?.stringValue { return s }
        return raw["ref"]?.objectValue?["$link"]?.stringValue
    }
}

/// `#route`: a workout's simplified line (09 `route.storedRoute` is its only
/// producer). Not `Route`: that is 23's navigation enum.
public struct RouteValue: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// Google's encoded polyline, precision 5 (09 `route.js` decodes it).
    public var polyline: String? { get { read("polyline") } set { write("polyline", newValue) } }
    /// Metres cut from each end: 500 on a public route, absent on a private one.
    public var trimmed: Int? { get { read("trimmed") } set { write("trimmed", newValue) } }
}
