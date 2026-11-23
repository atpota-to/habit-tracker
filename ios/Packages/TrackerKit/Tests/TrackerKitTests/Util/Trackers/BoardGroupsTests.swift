import Foundation
import Testing
import TrackerKit

/// `TrackerList` against utils/trackers.js: 05 §5.17's vectors, which are
/// check-tracker-models' "trackers and folders", then every row of
/// `js-leaves-trackers.json`. `BoardGroups` (utils/boardGroups.js) and its
/// vectors join this suite at 05 §4.2 step 5.
@Suite struct BoardGroupsTests {
    /// check-tracker-models' "trackers and folders": F-models' sixteen
    /// trackers, with the bench's four folders (`f1 Health [water, floss,
    /// old, a challenge]`, `f2 Empty []`, `f3 Gone [a missing uri]`,
    /// `f4 (no name) [reading, water]`), its group space's descriptor and
    /// its tracker in that space.
    struct Bench {
        static let challenge = "at://did:plc:test/to.atpota.tracker.challenge/c1"
        static let space = "at://did:plc:auth/space/to.atpota.tracker.space.group/3kx"

        let trackers: [TrackerRef]
        let folders: [FolderRef]
        let descriptor: FolderRef
        let spaceTracker: TrackerRef
        private let models: JSLeavesFixture.Models

        init() throws {
            let m = try JSLeavesFixture.Models.load()
            func folder(_ rkey: String, _ value: JSONObject) -> FolderRef {
                FolderRef(uri: "at://did:plc:test/to.atpota.tracker.folder/\(rkey)", rkey: rkey, collection: TrackerCollection.folder.nsid, value: value)
            }
            func uri(_ rkey: String) throws -> JSONValue { .string(try m.tracker(rkey).uri) }
            models = m
            trackers = m.trackers
            folders = [
                folder("f1", ["name": "Health", "members": [try uri("water"), try uri("floss"), try uri("old"), .string(Self.challenge)]]),
                folder("f2", ["name": "Empty", "members": []]),
                folder("f3", ["name": "Gone", "members": ["at://did:plc:test/to.atpota.tracker.number/nope"]]),
                folder("f4", ["members": [try uri("reading"), try uri("water")]]),
            ]
            descriptor = FolderRef(uri: "\(Self.space)/did:plc:test/to.atpota.tracker.folder/d1", rkey: "d1", collection: TrackerCollection.folder.nsid,
                                   space: Self.space, value: ["name": "Run crew", "members": [try uri("water")]])
            // The bench's `tracker('number', 'sp', …, { space })`: a public URI, and a `space`.
            spaceTracker = TrackerRef(uri: "at://did:plc:test/to.atpota.tracker.number/sp", rkey: "sp", collection: TrackerCollection.number.nsid,
                                      space: Self.space, value: ["name": "Secret", "inputMethod": "value"])
        }

        func tracker(_ rkey: String) throws -> TrackerRef { try models.tracker(rkey) }
        var live: [TrackerRef] { trackers.filter { !$0.tracker.isArchived } }
    }

    // MARK: 05 §5.17 (check-tracker-models, F-models)

    @Test func foldersFirstThenEverythingElse() throws {
        let bench = try Bench()
        let groups = TrackerList.groupTracks(bench.trackers, bench.folders)
        #expect(groups.first?.name == "Health")
        #expect(groups.first?.tracks.count == 2)
        #expect(groups.last?.name == "Everything else")
        // Archived trackers are not grouped.
        #expect(!groups.contains { $0.tracks.contains { $0.tracker.isArchived } })
        // Most recently archived first.
        #expect(TrackerList.archivedTracks(bench.trackers).first == (try bench.tracker("old")))
        #expect(TrackerList.archivedTracks(bench.trackers).map(\.rkey) == ["old", "older"])
    }

    @Test func theGroupsInFull() throws {
        let bench = try Bench()
        let groups = TrackerList.groupTracks(bench.trackers, bench.folders)
        // A folder with no name is "Folder"; a folder none of whose members is a live tracker makes no group.
        #expect(groups.map(\.name) == ["Health", "Folder", "Everything else"])
        #expect(groups.map(\.key) == [bench.folders[0].uri, bench.folders[3].uri, "ungrouped"])
        // In the folder's own member order.
        #expect(groups[0].tracks.map(\.rkey) == ["water", "floss"])
        #expect(groups[1].tracks.map(\.rkey) == ["reading", "water"])
        // A tracker in two folders is drawn under both, and the rest follow in store order.
        #expect(groups[2].tracks.map(\.rkey) == ["run", "mood", "weight", "coffee", "sleep", "posts", "garden", "meals", "strength", "darts", "kitchen"])
        // With no folder that groups, the one run has no name.
        #expect(TrackerList.groupTracks(bench.trackers, []).map(\.name) == [nil])
        #expect(TrackerList.groupTracks(bench.trackers, []).first?.key == "ungrouped")
        #expect(TrackerList.groupTracks([], bench.folders).isEmpty)
    }

    @Test func matchesQueryReadsNameAndDescription() throws {
        // Name or description, any case, words in any order; blank matches all.
        let garden = try Bench().tracker("garden")
        let queries = ["", "gar", "greenhouse beds", "GARDEN", "zzz", "  "]
        #expect(queries.map { TrackerList.matchesQuery(garden, $0) } == [true, true, true, true, false, true])
        #expect(TrackerList.matchesQuery(garden, nil))
        #expect(!TrackerList.matchesQuery(nil, "x"))
    }

    @Test func aDescriptorNeverShows() throws {
        let bench = try Bench()
        // No folders, no filter.
        #expect(TrackerList.folderWords([]).isEmpty)
        #expect(TrackerList.folderWords([bench.descriptor]).isEmpty)
        #expect(TrackerList.isSpaceDescriptor(bench.descriptor))
        // Told by its URI alone, with no `space`.
        #expect(TrackerList.isSpaceDescriptor(FolderRef(uri: bench.descriptor.uri, rkey: "d1", collection: TrackerCollection.folder.nsid, value: [:])))
        #expect(!TrackerList.isSpaceDescriptor(bench.folders[0]))
        #expect(!TrackerList.isSpaceDescriptor(nil))
        // A descriptor does not group trackers.
        let groups = TrackerList.groupTracks(bench.trackers, [bench.descriptor])
        #expect(groups.count == 1)
        #expect(groups.first?.name == nil)
    }

    @Test func theFolderFiltersWords() throws {
        let bench = try Bench()
        let words = TrackerList.folderWords(bench.folders + [bench.descriptor])
        #expect(words.first == TrackerList.allFolders)
        // A folder is listed for having members, even when none of them is a tracker the store holds.
        #expect(words.map(\.label) == ["All", "Health", "Gone", "Folder"])
        #expect(words.dropFirst().map(\.id) == [bench.folders[0].uri, bench.folders[2].uri, bench.folders[3].uri])
    }

    @Test func aFolderFilterGivesOneUnnamedGroupInStoreOrder() throws {
        let bench = try Bench()
        // f4's members are [reading, water]; the store has water first.
        let groups = TrackerList.groupTracks(bench.trackers, bench.folders, folderUri: bench.folders[3].uri)
        #expect(groups.map(\.key) == ["folder"])
        #expect(groups[0].name == nil)
        #expect(groups[0].tracks.map(\.rkey) == ["water", "reading"])
        // A folder that is not there gives the one group, empty.
        let none = TrackerList.groupTracks(bench.trackers, bench.folders, folderUri: "at://nowhere")
        #expect(none.map(\.key) == ["folder"])
        #expect(none[0].tracks.isEmpty)
    }

    @Test func membersThatAreNoListAreNoMembers() {
        // The JS reads `members.length`, and throws on a string a moment later; here neither is a folder.
        let folder = { (members: JSONValue) in
            FolderRef(uri: "at://did:plc:test/to.atpota.tracker.folder/f", rkey: "f", collection: TrackerCollection.folder.nsid, value: ["name": "X", "members": members])
        }
        #expect(TrackerList.trackerFolders([folder("abc"), folder([:]), folder(5), folder(.null), folder([])]).isEmpty)
        #expect(TrackerList.trackerFolders([folder(["at://x/y/z"])]).count == 1)
    }

    // MARK: The fixture, row by row

    @Test func everyListAsTheWebGroupsIt() throws {
        let fixture: JSTrackersFixture = try JSLeavesFixture.load("js-leaves-trackers")
        var mismatches = Mismatches()
        for (number, world) in fixture.lists.enumerated() {
            func places(_ tracks: [TrackerRef]) -> [Int] {
                tracks.map { world.trackers.firstIndex(of: $0) ?? -1 }
            }
            func rows(_ groups: [TrackGroup]) -> [JSTrackersFixture.World.Group] {
                groups.map { .init(key: $0.key, name: $0.name, tracks: places($0.tracks)) }
            }
            mismatches.check(rows(TrackerList.groupTracks(world.trackers, world.folders)), world.groups, "list \(number): groupTracks")
            for row in world.byFolder {
                mismatches.check(rows(TrackerList.groupTracks(world.trackers, world.folders, folderUri: row.folderUri)), row.groups,
                                 "list \(number): groupTracks(\(row.folderUri))")
            }
            mismatches.check(places(TrackerList.archivedTracks(world.trackers)), world.archived, "list \(number): archivedTracks")
            mismatches.check(TrackerList.trackerFolders(world.folders).map { world.folders.firstIndex(of: $0) ?? -1 }, world.trackerFolders,
                             "list \(number): trackerFolders")
            mismatches.check(world.folders.map { TrackerList.isSpaceDescriptor($0) }, world.descriptors, "list \(number): isSpaceDescriptor")
            mismatches.check(TrackerList.folderWords(world.folders).map { JSTrackersFixture.World.Word(id: $0.id, label: $0.label) }, world.words,
                             "list \(number): folderWords")
        }
        mismatches.report("groupTracks, archivedTracks, trackerFolders, isSpaceDescriptor, folderWords")
    }

    @Test func everyQuery() throws {
        let fixture: JSTrackersFixture = try JSLeavesFixture.load("js-leaves-trackers")
        var mismatches = Mismatches()
        for (i, tracker) in fixture.query.trackers.enumerated() {
            for (j, query) in fixture.query.queries.enumerated() {
                mismatches.check(TrackerList.matchesQuery(tracker.t, query.q), fixture.query.matches[i][j],
                                 "matchesQuery(tracker \(i) \(tracker.t.map { "\($0.value)" } ?? "nil"), \(query.q.map { "\"\($0)\"" } ?? "nil"))")
            }
        }
        mismatches.report("matchesQuery")
    }
}
