// The Trackers list's folders, search and archive
// (docs/ios/port/05-utils-trackers.md §2.1; `src/utils/trackers.js`; vectors
// §5.17 "trackers and folders"). A folder reads Area in the UI (D-27); the
// code keeps the record's word. `boardGroups.js`' `BoardGroups`, the page's
// own grouping, is a later step's and joins this file.

import Foundation

/// A run of trackers under one heading.
public struct TrackGroup: Sendable, Hashable {
    /// The folder's URI, `folder` (only one folder's trackers) or
    /// `ungrouped`.
    public var key: String
    /// nil needs no heading.
    public var name: String?
    public var tracks: [TrackerRef]

    public init(key: String, name: String?, tracks: [TrackerRef]) {
        self.key = key
        self.name = name
        self.tracks = tracks
    }
}

/// A choice of the folder filter.
public struct FolderWord: Sendable, Hashable, Identifiable {
    /// The folder's URI, or `all`.
    public var id: String
    public var label: String

    public init(id: String, label: String) {
        self.id = id
        self.label = label
    }
}

public enum TrackerList {
    /// `isSpaceDescriptor(folder)`: is this folder a group space's descriptor
    /// (the record inside the space whose name is the group's) rather than an
    /// area? Every area lives in the public repo.
    public static func isSpaceDescriptor(_ folder: FolderRef) -> Bool {
        !(folder.space ?? "").isEmpty || SpaceURI.isSpace(folder.uri)
    }

    /// `trackerFolders(folders)`: the folders that group trackers, without
    /// descriptors and empty ones.
    public static func trackerFolders(_ folders: [FolderRef]) -> [FolderRef] {
        folders.filter { !isSpaceDescriptor($0) && $0.value["members"]?.arrayValue?.isEmpty == false }
    }

    /// `groupTracks(trackers, folders, folderUri)`: the live trackers, cut
    /// into the folders' own order, then the rest ("Everything else" once
    /// there is any folder). A tracker in two folders is drawn under both.
    /// With `folderUri`, only that folder's, in the store's order and one
    /// group with no name: the filter already names it.
    public static func groupTracks(_ trackers: [TrackerRef], _ folders: [FolderRef], folderUri: String? = nil) -> [TrackGroup] {
        let live = trackers.filter { !$0.tracker.isArchived }
        let list = trackerFolders(folders)
        if let folderUri, !folderUri.isEmpty {
            let members = Set(list.first { JSText.utf8Equal($0.uri, folderUri) }?.folder.members ?? [])
            return [TrackGroup(key: "folder", name: nil, tracks: live.filter { members.contains($0.uri) })]
        }
        let byUri = Dictionary(live.map { ($0.uri, $0) }, uniquingKeysWith: { first, _ in first })
        var groups: [TrackGroup] = []
        var claimed: Set<String> = []
        for f in list {
            let tracks = (f.folder.members ?? []).compactMap { byUri[$0] }
            guard !tracks.isEmpty else { continue }
            claimed.formUnion(tracks.map(\.uri))
            groups.append(TrackGroup(key: f.uri, name: areaName(f), tracks: tracks))
        }
        let rest = live.filter { !claimed.contains($0.uri) }
        if !rest.isEmpty {
            groups.append(TrackGroup(key: "ungrouped", name: groups.isEmpty ? nil : "Everything else", tracks: rest))
        }
        return groups
    }

    /// `archivedTracks(trackers)`: the archived ones, the last archived
    /// first.
    public static func archivedTracks(_ trackers: [TrackerRef]) -> [TrackerRef] {
        trackers.filter { $0.tracker.isArchived }
            .map { (tracker: $0, at: jsString($0.value["archivedAt"])) }
            .stableSorted { jsLocaleCompare($1.at, $0.at) < 0 }
            .map(\.tracker)
    }

    /// `matchesQuery(tracker, query)`: does its name or description hold
    /// every word typed, in any case and order? Nothing typed matches all. A
    /// challenge or a folder is searched the same way.
    public static func matchesQuery(_ record: RepoRecord?, _ query: String?) -> Bool {
        let words = JSText.words(GoalText.jsLowerCase(JSText.trim(query ?? "")))
        guard !words.isEmpty else { return true }
        func text(_ key: String) -> String { jsTruthy(record?.value[key]) ? jsString(record?.value[key]) : "" }
        let hay = GoalText.jsLowerCase("\(text("name")) \(text("description"))")
        return words.allSatisfy { JSText.includes(hay, $0) }
    }

    /// `folderWords(folders)`: the filter's choices, All then each folder;
    /// none when no folder groups trackers.
    public static func folderWords(_ folders: [FolderRef]) -> [FolderWord] {
        let list = trackerFolders(folders)
        guard !list.isEmpty else { return [] }
        return [FolderWord(id: "all", label: "All")] + list.map { FolderWord(id: $0.uri, label: areaName($0)) }
    }

    /// A nameless folder reads "Area" (08 `AreaWords.one`).
    private static func areaName(_ f: FolderRef) -> String {
        f.folder.name.isEmpty ? "Area" : f.folder.name
    }
}
