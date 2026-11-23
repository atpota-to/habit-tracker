// The objects an entry holds (01 §2.2, §4.6): `#fieldValue` (a dataset
// row's cell, a game round's cell), `#round`, `#image`, and the blob an
// image or a profile picture is.

/// One cell: an item of a dataset entry's `fields`, or of a game round's
/// `fields` and `oppFields`. `key` names the column (`FieldDef.key`), and
/// one of the three others holds the cell, by the column's type: `value`
/// for a number, rating, duration or toggle (a scaled integer; a toggle is
/// 0 or 1), `text` for a text, `choice` for a choice.
public struct FieldValue: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// The column's key, or `""` when the cell names none.
    public var key: String { get { read("key") ?? "" } set { write("key", newValue) } }
    public var value: Int? { get { read("value") } set { write("value", newValue) } }
    public var text: String? { get { read("text") } set { write("text", newValue) } }
    public var choice: String? { get { read("choice") } set { write("choice", newValue) } }
}

/// An item of a game entry's `rounds`. `index` counts from 0. `fields` are
/// the player's cells for the round, and `oppFields` the opponent's in a
/// versus game, which the app leaves out when there are none.
public struct GameRound: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var index: Int? { get { read("index") } set { write("index", newValue) } }
    public var fields: [FieldValue]? { get { read("fields") } set { write("fields", newValue) } }
    public var oppFields: [FieldValue]? { get { read("oppFields") } set { write("oppFields", newValue) } }
}

/// An item of an entry's `images`: the blob, and its alt text.
public struct EntryImage: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var image: BlobRef? { get { read("image") } set { write("image", newValue) } }
    public var alt: String? { get { read("alt") } set { write("alt", newValue) } }
}

/// A blob as a record holds it:
/// `{"$type":"blob","ref":{"$link":"<cid>"},"mimeType":"image/jpeg","size":12345}`.
/// An entry's image, a profile's `avatar` and `banner`.
///
/// The PDS makes this object when a file is uploaded, and a record carries
/// it as it came. The lens only reads it apart; there is no setter for the
/// CID.
public struct BlobRef: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// `$type`, which is `blob`.
    public var lexType: String? { get { read("$type") } set { write("$type", newValue) } }
    public var mimeType: String? { get { read("mimeType") } set { write("mimeType", newValue) } }
    /// The size in bytes.
    public var size: Int? { get { read("size") } set { write("size", newValue) } }

    /// utils/images.js#imageCid: the blob's CID. `ref` as a string, or
    /// `ref.$link`; nil when neither is there, or when it is empty.
    ///
    /// For any other `ref` that is truthy (a number, a list, an object
    /// whose `$link` is missing or empty) the JS goes on to
    /// `ref.toString()` and gets a text that is no CID (`[object Object]`),
    /// and a `$link` that is not a string it hands back as it is. Those are
    /// nil here: no record holds such a ref, and no PDS has a blob for one.
    public var cid: String? {
        let found = raw["ref"]?.stringValue ?? raw["ref"]?.objectValue?["$link"]?.stringValue
        guard let found, !found.isEmpty else { return nil }
        return found
    }
}
