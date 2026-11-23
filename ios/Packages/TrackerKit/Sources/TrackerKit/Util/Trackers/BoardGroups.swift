import Foundation

// utils/trackers.js (05 §2.1): the Trackers list's grouping and filtering.
// Folders as groups, the archived trackers, search, and the folder filter's
// words. `BoardGroups` (utils/boardGroups.js), which builds on these, joins
// this file at 05 §4.2 step 5.

/// One run of the Trackers list: a folder's trackers, or the ones in no
/// folder. `key` is `folder` (the one group a folder filter gives), the
/// folder's URI, or `ungrouped`. A group with no `name` needs no heading.
public struct TrackGroup: Sendable, Hashable, Identifiable {
    public var key: String
    public var name: String?
    public var tracks: [TrackerRef]

    public var id: String { key }

    public init(key: String, name: String?, tracks: [TrackerRef]) {
        self.key = key
        self.name = name
        self.tracks = tracks
    }
}

/// A choice of the folder filter: `all`, or a folder by its URI.
public struct FolderWord: Sendable, Hashable, Identifiable {
    public var id: String
    public var label: String

    public init(id: String, label: String) {
        self.id = id
        self.label = label
    }
}

public enum TrackerList {
    /// The filter's first choice.
    public static let allFolders = FolderWord(id: "all", label: "All")

    /// isSpaceDescriptor: is this folder a group space's descriptor, the
    /// record inside a space that names it, and not a folder of trackers?
    /// One with a `space`, or with a permissioned URI.
    public static func isSpaceDescriptor(_ folder: FolderRef?) -> Bool {
        guard let folder else { return false }
        return !(folder.space ?? "").isEmpty || SpaceURI.isSpace(folder.uri)
    }

    /// trackerFolders: the folders that group trackers. Descriptors and
    /// folders with no members are dropped.
    public static func trackerFolders(_ folders: [FolderRef]) -> [FolderRef] {
        folders.filter { !isSpaceDescriptor($0) && !members(of: $0).isEmpty }
    }

    /// groupTracks: the live trackers in drawing order, cut into folder
    /// groups.
    ///
    /// Each folder that holds a live tracker is a group, in folder order,
    /// its trackers in the folder's own member order; the rest follow as
    /// `ungrouped`, named "Everything else" once any folder group exists.
    /// A tracker in two folders is drawn under both.
    ///
    /// With `folderUri` there is one group, `folder`, with no name: that
    /// folder's live trackers in store order (none for a folder that is
    /// not there).
    public static func groupTracks(_ trackers: [TrackerRef], _ folders: [FolderRef], folderUri: String? = nil) -> [TrackGroup] {
        let live = trackers.filter { !$0.tracker.isArchived }
        let list = trackerFolders(folders)

        if let folderUri, !folderUri.isEmpty {
            let folder = list.first { JSText.utf8Equal($0.uri, folderUri) }
            let members = Set((folder.map(members(of:)) ?? []).compactMap(\.stringValue).map(OrderedJSON.ExactKey.init))
            return [TrackGroup(key: "folder", name: nil, tracks: live.filter { members.contains(OrderedJSON.ExactKey($0.uri)) })]
        }

        var groups: [TrackGroup] = []
        var claimed: Set<OrderedJSON.ExactKey> = []
        for folder in list {
            let tracks = members(of: folder).compactMap { member -> TrackerRef? in
                guard let uri = member.stringValue else { return nil }
                return live.first { JSText.utf8Equal($0.uri, uri) }
            }
            if tracks.isEmpty { continue }
            for track in tracks { claimed.insert(OrderedJSON.ExactKey(track.uri)) }
            groups.append(TrackGroup(key: folder.uri, name: name(of: folder), tracks: tracks))
        }
        let rest = live.filter { !claimed.contains(OrderedJSON.ExactKey($0.uri)) }
        if !rest.isEmpty {
            groups.append(TrackGroup(key: "ungrouped", name: groups.isEmpty ? nil : "Everything else", tracks: rest))
        }
        return groups
    }

    /// archivedTracks: the archived trackers, most recently archived first.
    public static func archivedTracks(_ trackers: [TrackerRef]) -> [TrackerRef] {
        trackers.filter { $0.tracker.isArchived }.stableSorted { a, b in
            jsLocaleCompare(archivedAt(b), archivedAt(a)) < 0
        }
    }

    /// matchesQuery: does the tracker's name or description hold every word
    /// of the query? Any case, words in any order; a blank query matches
    /// everything.
    public static func matchesQuery(_ tracker: TrackerRef?, _ query: String?) -> Bool {
        let q = JSText.lowercased(JSText.trim(query ?? ""))
        if q.isEmpty { return true }
        let hay = JSText.lowercased(text(tracker?.value["name"]) + " " + text(tracker?.value["description"]))
        // `q.split(/\s+/)`: `q` is trimmed, so no word is empty.
        return q.unicodeScalars.split(whereSeparator: JSText.isWhitespace).allSatisfy {
            JSText.includes(hay, String(String.UnicodeScalarView($0)))
        }
    }

    /// folderWords: the folder filter's choices. All, then each folder that
    /// groups trackers; none at all when there is no such folder.
    public static func folderWords(_ folders: [FolderRef]) -> [FolderWord] {
        let list = trackerFolders(folders)
        if list.isEmpty { return [] }
        return [allFolders] + list.map { FolderWord(id: $0.uri, label: name(of: $0)) }
    }

    // MARK: Private

    /// `f.value?.members || []`, as the record holds it. Items that are no
    /// string match no tracker.
    private static func members(of folder: FolderRef) -> [JSONValue] {
        folder.value["members"]?.arrayValue ?? []
    }

    /// `f.value?.name || 'Folder'`.
    private static func name(of folder: FolderRef) -> String {
        let name = folder.value["name"]
        return jsTruthy(name) ? jsString(name) : "Folder"
    }

    /// `String(t.value?.archivedAt || '')`.
    private static func archivedAt(_ tracker: TrackerRef) -> String {
        text(tracker.value["archivedAt"])
    }

    /// `` `${x || ''}` ``.
    private static func text(_ value: JSONValue?) -> String {
        jsTruthy(value) ? jsString(value) : ""
    }
}
