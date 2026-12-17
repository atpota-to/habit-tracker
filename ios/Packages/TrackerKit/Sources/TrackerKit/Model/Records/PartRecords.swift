// The two space-only records (docs/ios/port/01-model.md §2.4, §2.5, §3.4,
// §4.7; ddecb23): a form row's private part and an area's private part,
// written only into the personal space (`TrackerCollection.isSpaceOnly`),
// each under its public record's rkey. Each names its public record, never
// the reverse (the leak rule). Their writers are 08's `partFor` and
// `folderPartFor`, through the store (02).

import Foundation

/// `to.atpota.tracker.entryPart`: `{ entry, tracker, fields, route?, createdAt }`.
public struct EntryPartValue: LexiconRecord {
    public static let collection = TrackerCollection.entryPart
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// The public entry's at:// URI.
    public var entry: String? { get { read("entry") } set { write("entry", newValue) } }
    /// The public tracker's at:// URI.
    public var tracker: String? { get { read("tracker") } set { write("tracker", newValue) } }
    /// The row's private values; `[]` when the part holds only a route.
    public var fields: [FieldValue]? { get { read("fields") } set { write("fields", newValue) } }
    /// A workout's private route, whole (no `trimmed`).
    public var route: RouteValue? { get { read("route") } set { write("route", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
}

/// `to.atpota.tracker.folderPart`: `{ folder, members, createdAt, updatedAt? }`.
public struct FolderPartValue: LexiconRecord {
    public static let collection = TrackerCollection.folderPart
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    /// The public folder's at:// URI.
    public var folder: String? { get { read("folder") } set { write("folder", newValue) } }
    /// The area's WHOLE ordered member list, public and personal-space URIs.
    public var members: [String]? { get { read("members") } set { write("members", newValue) } }
    public var createdAt: String? { get { read("createdAt") } set { write("createdAt", newValue) } }
    public var updatedAt: String? { get { read("updatedAt") } set { write("updatedAt", newValue) } }
}
