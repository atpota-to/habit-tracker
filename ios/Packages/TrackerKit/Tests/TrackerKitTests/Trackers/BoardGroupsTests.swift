// TrackerList: `src/utils/trackers.js` (docs/ios/port/05-utils-trackers.md
// §2.1, vectors §5.17; check-tracker-models.mjs' 'trackers and folders').
// 05's K2.6 adds `BoardGroups`' rows.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct BoardGroupsTests {
    static func folder(_ uri: String, space: String? = nil, _ value: JSONObject = [:]) -> FolderRef {
        FolderRef(uri: uri, rkey: "d1", collection: "to.atpota.tracker.folder", space: space, value: value)
    }

    @Test func aGroupsDescriptor() {
        let space = "at://did:plc:auth/space/to.atpota.tracker.space.group/3kx"
        let uri = "\(space)/did:plc:test/to.atpota.tracker.folder/d1"
        #expect(TrackerList.isSpaceDescriptor(Self.folder(uri, space: space, ["name": "Run crew"])))
        #expect(TrackerList.isSpaceDescriptor(Self.folder(uri)))
        let area = "at://did:plc:test/to.atpota.tracker.folder/f1"
        #expect(!TrackerList.isSpaceDescriptor(Self.folder(area, ["name": "Health"])))
        // A `space` field is enough, and an empty one is none.
        #expect(TrackerList.isSpaceDescriptor(Self.folder(area, space: space)))
        #expect(!TrackerList.isSpaceDescriptor(Self.folder(area, space: "")))
    }

    // MARK: Areas and archived trackers (F-models)

    static let f = ModelsFixture.shared
    static let folders: [FolderRef] = [
        named("f1", ["name": "Health", "members": .array(["water", "floss", "old"].map { .string(f.tracker($0).uri) } + [
            "at://did:plc:test/to.atpota.tracker.challenge/c1",
        ])]),
        named("f2", ["name": "Empty", "members": []]),
        named("f3", ["name": "Gone", "members": ["at://did:plc:test/to.atpota.tracker.number/nope"]]),
        named("f4", ["members": [.string(f.tracker("reading").uri), .string(f.tracker("water").uri)]]),
    ]
    static let descriptor = folder(
        "at://did:plc:auth/space/to.atpota.tracker.space.group/3kx/did:plc:test/to.atpota.tracker.folder/d1",
        space: "at://did:plc:auth/space/to.atpota.tracker.space.group/3kx",
        ["name": "Run crew", "members": [.string(f.tracker("water").uri)]])

    static func named(_ rkey: String, _ value: JSONObject) -> FolderRef {
        FolderRef(uri: "at://did:plc:test/to.atpota.tracker.folder/\(rkey)", rkey: rkey, collection: "to.atpota.tracker.folder", value: value)
    }

    @Test func foldersFirstThenTheRest() {
        let groups = TrackerList.groupTracks(Self.f.trackers, Self.folders)
        #expect(groups.map(\.name) == ["Health", "Area", "Everything else"])
        #expect(groups[0].key == Self.folders[0].uri && groups[2].key == "ungrouped")
        #expect(groups[0].tracks.map(\.rkey) == ["water", "floss"])
        // In the folder's own order, and in both folders.
        #expect(groups[1].tracks.map(\.rkey) == ["reading", "water"])
        #expect(groups[2].tracks == Self.f.live.filter { !["water", "floss", "reading"].contains($0.rkey) })
        #expect(!groups.contains { $0.tracks.contains { $0.tracker.isArchived } })
        // The rest is unnamed when no folder shows anything.
        #expect(TrackerList.groupTracks(Self.f.trackers, []).map(\.name) == [nil])
        #expect(TrackerList.groupTracks(Self.f.trackers, [Self.descriptor]).map(\.name) == [nil])
        #expect(TrackerList.groupTracks([], Self.folders) == [])
    }

    @Test func oneFolderAlone() {
        let one = TrackerList.groupTracks(Self.f.trackers, Self.folders, folderUri: Self.folders[3].uri)
        #expect(one.map(\.name) == [nil] && one.map(\.key) == ["folder"])
        // In the order they are listed, not the folder's.
        #expect(one[0].tracks.map(\.rkey) == ["water", "reading"])
        let gone = TrackerList.groupTracks(Self.f.trackers, Self.folders, folderUri: Self.folders[2].uri)
        #expect(gone == [TrackGroup(key: "folder", name: nil, tracks: [])])
        #expect(TrackerList.groupTracks(Self.f.trackers, Self.folders, folderUri: "at://gone") == gone)
    }

    @Test func theLastArchivedFirst() {
        #expect(TrackerList.archivedTracks(Self.f.trackers).first == Self.f.tracker("old"))
        var later = Self.f.tracker("old")
        later.rkey = "older"
        later.value["archivedAt"] = "2030-01-01T00:00:00.000Z"
        #expect(TrackerList.archivedTracks([Self.f.tracker("old"), later]).map(\.rkey) == ["older", "old"])
        #expect(TrackerList.archivedTracks(Self.f.live) == [])
    }

    @Test(arguments: [("", true), ("gar", true), ("greenhouse beds", true), ("GARDEN", true), ("zzz", false), ("  ", true)])
    func searchingNamesAndDescriptions(_ query: String, _ matches: Bool) {
        #expect(TrackerList.matchesQuery(Self.f.tracker("garden"), query) == matches)
    }

    @Test func theFoldersToFilterBy() {
        #expect(TrackerList.folderWords([]) == [])
        #expect(TrackerList.folderWords([Self.descriptor]) == [])
        // An empty folder groups nothing, so there is nothing to filter by.
        let grouping = [Self.folders[0], Self.folders[2], Self.folders[3]]
        #expect(TrackerList.trackerFolders(Self.folders + [Self.descriptor]) == grouping)
        let words = TrackerList.folderWords(Self.folders)
        #expect(words.map(\.label) == ["All", "Health", "Gone", "Area"])
        #expect(words.map(\.id) == ["all"] + grouping.map(\.uri))
    }
}
