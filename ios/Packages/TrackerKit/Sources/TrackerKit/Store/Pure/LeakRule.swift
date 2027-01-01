// The leak rule (docs/ios/port/00-conventions.md C-28; 01-model.md §3.4;
// 02-store.md §1.1, §2.10; `src/state/trackerStore.js` "atproto Spaces
// routing"): a record may store another record's URI only if that record is
// public or lives in the same space, since a public record naming a space
// record publishes the space and the record. Every writer that stores a URI
// asks `canReference`; the drain asks `namesSpace` of every public put.
//
// The words a refusal says are `LeakRefusal.message` (Store/Core/StoreTypes.swift).
// 06's `ShareCompose.namesSpace(payload)` is another function, over a post.

import Foundation

public enum LeakRule {
    /// The fields through which a record names the record it hangs off
    /// (`PARENT_URI_FIELDS`), in the order they are asked.
    public static let parentURIFields = ["tracker", "challenge", "subject"]

    /// How deep `namesSpace` looks; nothing deeper is scanned.
    static let maxDepth = 16

    /// Does a value name a space anywhere: any string in it, at any depth down
    /// to 16? Object keys are not looked at.
    public static func namesSpace(_ value: JSONValue?) -> Bool {
        namesSpace(value, depth: 0)
    }

    /// The same of a whole record.
    public static func namesSpace(_ record: JSONObject) -> Bool {
        namesSpace(.object(record), depth: 0)
    }

    private static func namesSpace(_ value: JSONValue?, depth: Int) -> Bool {
        switch value {
        case .string(let s)?: SpaceURI.isSpace(s)
        case .array(let items)? where depth <= maxDepth: items.contains { namesSpace($0, depth: depth + 1) }
        case .object(let o)? where depth <= maxDepth: o.values.contains { namesSpace($0, depth: depth + 1) }
        default: false
        }
    }

    /// May a record kept in `dest` (a space URI; nil or `""` for the public
    /// repo) store `uri`?
    public static func canReference(dest: String?, uri: String?) -> Bool {
        guard let target = SpaceURI.spaceOf(uri) else { return true }
        return SpaceURI.sameRepo(target, dest)
    }

    /// The space a record lives in, nil for the public repo.
    public static func spaceOf(_ record: RepoRecord?) -> String? {
        record?.spaceURI
    }

    /// The space a record should be written to, read off the first parent it
    /// names that is in one. A record follows its parent only into a space
    /// whose type declares its collection. A chart is kept where its board
    /// is, whatever it charts: one on a public board naming a private tracker
    /// is refused elsewhere.
    public static func inferSpace(collection: String, record: JSONObject?) -> String? {
        for field in collection == TrackerCollection.dashboardWidget.nsid ? ["dashboard"] : parentURIFields {
            guard let space = SpaceURI.spaceOf(record?[field]?.stringValue) else { continue }
            return spaceAcceptsCollection(SpaceURI.parse(space)?.type, collection) ? space : nil
        }
        return nil
    }
}
