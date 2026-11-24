// trackerStore.js's leak rule and its Spaces routing (02 §1.5, §2.10;
// 00 C-28; docs/SPACES.md).
//
// A record may store another record's URI only if that record is public or
// lives in the same space: a public record naming a record in a private
// space publishes the space and the record. `canReference` is the store's
// check, and every writer that stores a URI goes through it. A record's
// destination is read off the parent it names (`inferSpace`), so no writer
// threads a `space` through by hand.
//
// The words of a refusal are `LeakRefusal.message` (`LEAK_REFUSED`), which
// a writer returns as `StoreRefusal.leak(_:)`; no copy of them is kept here.
// `ShareCompose.namesSpace(payload)` (06) is another JS function, over a
// share payload, and keeps its own name (C-28).

/// The leak rule's helpers, each the JS function of the same name.
public enum LeakRule {
    /// `PARENT_URI_FIELDS`: the fields a record names its parent in, in the
    /// order `inferSpace` reads them.
    public static let parentURIFields = ["tracker", "challenge", "subject"]

    /// How deep `namesSpace` looks into lists and objects: one at a depth
    /// past this is not looked into.
    static let maxDepth = 16

    /// trackerStore.js#namesSpace: whether a value names a space anywhere,
    /// in any string at any depth.
    ///
    /// A string names one when it is a permissioned URI (`SpaceURI.isSpace`).
    /// A list or an object names one when one of its items or values does;
    /// one at a depth past 16 is not looked into and names none, though a
    /// string held by one at depth 16 is still read. `null`, a missing
    /// value, a number and a flag name none.
    public static func namesSpace(_ value: JSONValue?, depth: Int = 0) -> Bool {
        switch value {
        case .string(let text)?:
            return SpaceURI.isSpace(text)
        case .array(let items)?:
            return depth <= maxDepth && items.contains { namesSpace($0, depth: depth + 1) }
        case .object(let object)?:
            return depth <= maxDepth && object.values.contains { namesSpace($0, depth: depth + 1) }
        default:
            return false
        }
    }

    /// `namesSpace` of a record's value.
    public static func namesSpace(_ record: JSONObject) -> Bool {
        namesSpace(.object(record))
    }

    /// trackerStore.js#canReference: may a record kept in `dest` (a bare
    /// space URI, or nil or `""` for the public repo) store `uri`?
    ///
    /// Yes when `uri` names no space (a public record, or nil), and when it
    /// names the space `dest` is, compared by code unit.
    public static func canReference(dest: String?, uri: String?) -> Bool {
        guard let target = SpaceURI.spaceOf(uri) else { return true }
        guard let dest, !dest.isEmpty else { return false }
        return JSText.utf8Equal(target, dest)
    }

    /// trackerStore.js#spaceOf: the space a record lives in, `record.space`
    /// or the space its URI names, or nil for the public repo.
    public static func spaceOf(_ record: RepoRecord?) -> String? {
        record?.spaceURI
    }

    /// trackerStore.js#inferSpace: the space a record of `collection`
    /// should be written to, read off the parent it names.
    ///
    /// The fields of `parentURIFields` are read in order, and the first
    /// that is a string naming a space decides: the record follows its
    /// parent into that space only when the space's type declares
    /// `collection` (`spaceAcceptsCollection`), and stays in the public
    /// repo (nil) when it does not. A dashboard chart of a private tracker,
    /// for one, stays a public report record: a personal space takes no
    /// `dashboard.widget`, so the OAuth grant would not cover the write. A
    /// field that is not a string, or a string naming no space, is passed
    /// over. No parent naming a space is nil.
    public static func inferSpace(collection: String, record: JSONObject?) -> String? {
        guard let record else { return nil }
        for field in parentURIFields {
            guard case .string(let parent)? = record[field], let space = SpaceURI.spaceOf(parent) else { continue }
            let type = SpaceURI.parse(space)?.type
            return spaceAcceptsCollection(type, collection) ? space : nil
        }
        return nil
    }
}
