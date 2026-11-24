import Foundation
import Testing
import TrackerKit

/// `TrackerList` against utils/trackers.js: 05 §5.17's vectors, which are
/// check-tracker-models' "trackers and folders", then every row of
/// `js-leaves-trackers.json`. `BoardGroups` against utils/boardGroups.js:
/// 05 §5.9's groups (check-trackers over F-preview-utc), 00 C-8's Apple
/// Health case, then every row of `js-boards-groups.json` and
/// `js-boards-folders.json`.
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

    // MARK: 05 §5.9: groups (check-trackers, F-preview-utc)

    typealias F = JSBoardsFixture

    static func groups(_ p: F.Preview, healthDevice: HealthDeviceState? = nil) -> [BoardGroup] {
        BoardGroups.checkinGroups(trackers: p.trackers, checkins: p.snapshot.checkins?.checkins,
                                  records: (p.snapshot.checkinRecords ?? []).map(OccurrenceRecord.init),
                                  entriesByTracker: p.entriesByTracker, now: p.now, cal: F.utc,
                                  devices: .map(p.device), later: { _, _ in [] }, healthDevice: healthDevice)
    }

    static func names(_ group: BoardGroup) -> String {
        group.trackers.map(\.tracker.name).joined(separator: ",")
    }

    @Test func groupsByCheckin() throws {
        let p = try F.preview("preview-utc-2026-10-18T2020")
        let groups = Self.groups(p)
        // The order: due, done, none.
        #expect(groups.map { $0.title ?? "null" }.joined(separator: " | ") == "Evening check-in | Morning check-in | Not in a check-in")
        // The evening reads its time and what is left (D4).
        #expect(groups[0].meta == "20:30 \u{00B7} 6 to go")
        #expect(groups[0].state == .active)
        // The morning is done, with its count (D4).
        #expect(groups[1].meta == "Done 07:12 \u{00B7} 2")
        #expect(groups[1].doneAt == "07:12")
        #expect(groups[1].state == .done)
        // The evening holds its six in order; the rest.
        #expect(Self.names(groups[0]) == "Water,Stretch,Mood,Run,Strength,Garden log")
        #expect(Self.names(groups[2]) == "Reading,Kitchen reno")
        #expect(groups.map(\.kind) == [.checkin, .checkin, .none])
        #expect(groups.map(\.key) == ["evening", "morning", "none"])
        #expect(groups[0].toGo == 6)
        // Ten trackers, each once (Mood is in two check-ins).
        #expect(BoardGroups.countTrackers(groups) == 10)
        // No check-ins: one untitled group.
        let none = BoardGroups.checkinGroups(trackers: p.trackers, checkins: nil as CheckinsValue?, now: p.now, cal: F.utc, healthDevice: nil)
        #expect(none.count == 1 && none[0].title == nil && none[0].trackers.count == 10)
        // Search reads names and descriptions, not entries; a description matches (Garden log).
        #expect(BoardGroups.countTrackers(BoardGroups.filterGroups(groups, "garlic")) == 0)
        #expect(BoardGroups.countTrackers(BoardGroups.filterGroups(groups, "slugs")) == 1)
    }

    @Test func groupsByFolder() throws {
        let p = try F.preview("preview-utc-2026-10-18T2020")
        let folders = p.snapshot.folders ?? []
        let run = try p.tracker("Run")
        func titled(_ groups: [BoardGroup]) -> String {
            groups.map { "\($0.title ?? "null"):\($0.trackers.count)" }.joined(separator: ",")
        }
        // The two folders.
        #expect(titled(BoardGroups.folderGroups(p.trackers, folders)) == "Body:7,Home:3")
        // A group space descriptor is never a folder.
        let descriptor = FolderRef(uri: "at://x/space/to.atpota.tracker.group/abc/did:x/to.atpota.tracker.folder/1", rkey: "1",
                                   collection: TrackerCollection.folder.nsid, space: "x", value: ["name": "Crew", "members": [.string(run.uri)]])
        #expect(!BoardGroups.folderGroups(p.trackers, folders + [descriptor]).contains { $0.title == "Crew" })

        // An empty folder keeps its heading on the list (where it is edited), never on the board.
        let more = folders + [
            FolderRef(uri: "at://did:plc:x/to.atpota.tracker.folder/empty", rkey: "empty", collection: TrackerCollection.folder.nsid,
                      value: ["name": "Later", "members": []]),
            FolderRef(uri: "at://did:plc:x/to.atpota.tracker.folder/old", rkey: "old", collection: TrackerCollection.folder.nsid,
                      value: ["name": "Old", "members": [.string("\(run.uri)-archived")]]),
        ]
        let oldRun = TrackerRef(uri: "\(run.uri)-archived", rkey: "old", collection: TrackerCollection.number.nsid,
                                value: ["name": "Old run", "archivedAt": "2026-10-01T00:00:00Z"])
        let withArchived = p.trackers.filter { $0.tracker.name != "Weight" } + [oldRun]
        let board = BoardGroups.folderGroups(withArchived, more)
        #expect(!board.contains { $0.title == "Later" || $0.title == "Old" })
        let list = BoardGroups.folderGroups(withArchived, more, withEmpty: true)
        let later = try #require(list.first { $0.title == "Later" })
        #expect(later.trackers.isEmpty && later.empty == "Nothing in it yet." && later.meta == "Empty")
        #expect(list.first { $0.title == "Old" }?.empty == "Its trackers are archived.")
        #expect(list.map { $0.title ?? "null" }.joined(separator: ",") == "Body,Home,Later,Old")
        // In no folder stays last.
        let loose = TrackerRef(uri: "at://did:plc:x/to.atpota.tracker.number/loose", rkey: "loose", collection: TrackerCollection.number.nsid,
                               value: ["name": "Loose"])
        let last = try #require(BoardGroups.folderGroups(p.trackers + [loose], more, withEmpty: true).last)
        #expect(last.kind == .none && last.title == "In no folder")
        // No folders: one untitled group.
        #expect(BoardGroups.folderGroups(p.trackers, [], withEmpty: true).first.map { $0.title == nil } == true)
        // A tracker in two folders counts once.
        let mind = FolderRef(uri: "at://did:plc:x/to.atpota.tracker.folder/mind", rkey: "mind", collection: TrackerCollection.folder.nsid,
                             value: ["name": "Mind", "members": [.string(try p.tracker("Meditate").uri), .string(try p.tracker("Mood").uri)]])
        #expect(BoardGroups.countTrackers(BoardGroups.folderGroups(p.trackers, folders + [mind])) == p.trackers.filter { !$0.tracker.isArchived }.count)
    }

    @Test func theFolderSheet() throws {
        let p = try F.preview("preview-utc-2026-10-18T2020")
        // A folder offers public, live trackers only.
        let pulse = TrackerRef(uri: "at://did:plc:x/space/to.atpota.tracker.personal/self/did:plc:x/to.atpota.tracker.number/9", rkey: "9",
                               collection: TrackerCollection.number.nsid, space: "s", value: ["name": "Pulse"])
        let picks = BoardGroups.folderPickList(p.trackers + [pulse])
        #expect(!picks.contains { $0.tracker.name == "Pulse" } && !picks.contains { $0.tracker.isArchived })
        // Chosen first in order, then what it held unlisted; no repeats, no blanks.
        #expect(BoardGroups.folderMembersToSave(["c1", "a", "chal", "b"], chosen: ["b", "a", "n"], listed: ["a", "b", "n"]).joined(separator: ",") == "b,a,n,c1,chal")
        #expect(BoardGroups.folderMembersToSave([], chosen: ["a", "a", ""], listed: ["a"]).joined(separator: ",") == "a")
        // Up one; at an end it stays (the JS hands back the same array).
        #expect(BoardGroups.moveMember(["a", "b", "c"], uri: "c", dir: -1).joined(separator: ",") == "a,c,b")
        #expect(BoardGroups.moveMember(["a", "b"], uri: "a", dir: -1) == ["a", "b"])
        #expect(BoardGroups.moveMember(["a", "b"], uri: "z", dir: 1) == ["a", "b"])
        #expect(BoardGroups.moveMember(["a", "b"], uri: "a", dir: .max) == ["a", "b"])
    }

    // MARK: 00 C-8: a tracker Apple Health fills in is never still to ask

    @Test func appleHealthFillsItIn() throws {
        let p = try F.preview("preview-utc-2026-10-18T2020")
        // Nothing on the device: the six of the evening are all to go.
        #expect(Self.groups(p, healthDevice: nil)[0].toGo == 6)
        #expect(Self.groups(p, healthDevice: HealthDeviceState())[0].toGo == 6)
        // Mood's link is a sensitive type's, so only this device holds it:
        // the evening asks five, and still lists Mood.
        let mood = try p.tracker("Mood")
        let held: JSONObject = ["metric": "stateOfMind", "direction": "read"]
        let device = HealthDeviceState(trackers: [mood.uri: HealthDeviceEntry(syncHere: true, metric: "stateOfMind", localLink: held)])
        let groups = Self.groups(p, healthDevice: device)
        #expect(groups[0].toGo == 5)
        #expect(groups[0].meta == "20:30 \u{00B7} 5 to go")
        #expect(Self.names(groups[0]) == "Water,Stretch,Mood,Run,Strength,Garden log")
        // A link that only saves leaves it asked.
        let saving = HealthDeviceState(trackers: [mood.uri: HealthDeviceEntry(syncHere: true, metric: "stateOfMind",
                                                                              localLink: ["metric": "stateOfMind", "direction": "write"])])
        #expect(Self.groups(p, healthDevice: saving)[0].toGo == 6)
    }

    // MARK: The fixtures, row by row

    struct GroupRow: Equatable, CustomStringConvertible {
        var key: String, kind: String, checkinId: String?, title: String?, state: String, meta: String, doneAt: String, toGo: Int
        var places: [Int]
        var empty: String?

        var description: String {
            "\(key)|\(kind)|\(checkinId ?? "null")|\(title ?? "null")|\(state)|\(meta)|\(doneAt)|\(toGo)|\(places)|\(empty ?? "-")"
        }

        init(_ g: BoardGroup, pool: [TrackerRef]) {
            self.init(key: g.key, kind: g.kind.rawValue, checkinId: g.checkinId, title: g.title, state: g.state.rawValue, meta: g.meta,
                      doneAt: g.doneAt, toGo: g.toGo, places: g.trackers.map { pool.firstIndex(of: $0) ?? -1 }, empty: g.empty)
        }

        init(key: String, kind: String, checkinId: String?, title: String?, state: String, meta: String, doneAt: String, toGo: Int,
             places: [Int], empty: String?) {
            (self.key, self.kind, self.checkinId, self.title, self.state, self.meta, self.doneAt, self.toGo, self.places, self.empty) =
                (key, kind, checkinId, title, state, meta, doneAt, toGo, places, empty)
        }

        init(json: JSONValue) throws {
            let o = try #require(json.objectValue)
            self.init(key: o["key"]?.stringValue ?? "", kind: o["kind"]?.stringValue ?? "", checkinId: o["checkinId"]?.stringValue,
                      title: o["title"]?.stringValue, state: o["state"]?.stringValue ?? "", meta: o["meta"]?.stringValue ?? "",
                      doneAt: o["doneAt"]?.stringValue ?? "", toGo: o["toGo"]?.intValue ?? -1,
                      places: (o["t"]?.arrayValue ?? []).compactMap(\.intValue), empty: o["empty"]?.stringValue)
        }
    }

    static func pool(_ root: JSONObject) throws -> [TrackerRef] {
        try (root["pool"]?.arrayValue ?? []).map { try #require(try F.tracker($0)) }
    }

    @Test func everyCheckinListAsTheWebGroupsIt() throws {
        let root = try F.load("js-boards-groups")
        let pool = try Self.pool(root)
        var rows = Mismatches()
        for (i, row) in (root["checkins"]?.arrayValue ?? []).enumerated() {
            let c = try #require(row.objectValue)
            let trackers = (c["ts"]?.arrayValue ?? []).compactMap(\.intValue).map { pool[$0] }
            let now = try F.moment(c["now"])
            let records = (c["records"]?.arrayValue ?? []).compactMap(OccurrenceRecord.init(json:))
            var entries: [String: [EntryRef]] = [:]
            for (uri, list) in c["entries"]?.objectValue ?? [:] { entries[uri] = try F.entries(list) }
            var device: [String: CheckinDevice] = [:]
            for (id, settings) in c["device"]?.objectValue ?? [:] { device[id] = CheckinDevice(json: settings) }
            let later = c["later"]?.objectValue ?? [:]
            let put: (String, String) -> [String] = { id, _ in F.strings(later[id]) }
            let groups: [BoardGroup]
            switch c["shape"]?.stringValue {
            case "array":
                let list = (c["checkins"]?.arrayValue ?? []).compactMap { $0.objectValue.map(CheckinDef.init(raw:)) }
                groups = BoardGroups.checkinGroups(trackers: trackers, checkins: list, records: records, entriesByTracker: entries, now: now,
                                                   cal: F.london, devices: .map(device), later: put, healthDevice: nil)
            case "null":
                groups = BoardGroups.checkinGroups(trackers: trackers, checkins: nil as CheckinsValue?, records: records, entriesByTracker: entries,
                                                   now: now, cal: F.london, devices: .map(device), later: put, healthDevice: nil)
            default:
                groups = BoardGroups.checkinGroups(trackers: trackers, checkins: c["checkins"]?.objectValue.map(CheckinsValue.init(raw:)),
                                                   records: records, entriesByTracker: entries, now: now, cal: F.london, devices: .map(device),
                                                   later: put, healthDevice: nil)
            }
            let want = try (c["groups"]?.arrayValue ?? []).map(GroupRow.init(json:))
            rows.check(groups.map { GroupRow($0, pool: pool) }.map(\.description), want.map(\.description), "checkins \(i) at \(c["now"]?.stringValue ?? "")")
        }
        rows.report("checkinGroups")
    }

    @Test func everyFolderListAsTheWebGroupsIt() throws {
        let pool = try Self.pool(try F.load("js-boards-groups"))
        let root = try F.load("js-boards-folders")
        var rows = Mismatches()
        for (i, row) in (root["cases"]?.arrayValue ?? []).enumerated() {
            let c = try #require(row.objectValue)
            let trackers = (c["ts"]?.arrayValue ?? []).compactMap(\.intValue).map { pool[$0] }
            let folders = try F.records(c["folders"], collection: TrackerCollection.folder.nsid)
            let board = BoardGroups.folderGroups(trackers, folders)
            let list = BoardGroups.folderGroups(trackers, folders, withEmpty: true)
            func described(_ key: String) throws -> [String] { try (c[key]?.arrayValue ?? []).map { try GroupRow(json: $0).description } }
            rows.check(board.map { GroupRow($0, pool: pool).description }, try described("board"), "folders \(i): board")
            rows.check(list.map { GroupRow($0, pool: pool).description }, try described("list"), "folders \(i): list")
            rows.check([BoardGroups.countTrackers(board), BoardGroups.countTrackers(list)], (c["counts"]?.arrayValue ?? []).compactMap(\.intValue),
                       "folders \(i): countTrackers")
            for query in c["queries"]?.arrayValue ?? [] {
                let q = query.objectValue?["q"]?.stringValue ?? ""
                func short(_ groups: [BoardGroup]) -> String {
                    groups.map { "\($0.key):\($0.trackers.map { pool.firstIndex(of: $0) ?? -1 })" }.joined(separator: " ")
                }
                func want(_ key: String) -> String {
                    (query.objectValue?[key]?.arrayValue ?? []).map { pair in
                        let p = pair.arrayValue ?? []
                        return "\(p.first?.stringValue ?? ""):\((p.last?.arrayValue ?? []).compactMap(\.intValue))"
                    }.joined(separator: " ")
                }
                rows.check(short(BoardGroups.filterGroups(board, q)), want("board"), "folders \(i): filterGroups(board, \"\(q)\")")
                rows.check(short(BoardGroups.filterGroups(list, q)), want("list"), "folders \(i): filterGroups(list, \"\(q)\")")
            }
        }
        rows.report("folderGroups, filterGroups, countTrackers")
    }

    @Test func everyFolderSheetRow() throws {
        let root = try F.load("js-boards-groups")
        let pool = try Self.pool(root)
        var rows = Mismatches()
        for (i, row) in (root["picks"]?.arrayValue ?? []).enumerated() {
            let ts = (row.objectValue?["ts"]?.arrayValue ?? []).compactMap(\.intValue)
            rows.check(BoardGroups.folderPickList(ts.map { pool[$0] }).map { pool.firstIndex(of: $0) ?? -1 },
                       (row.objectValue?["kept"]?.arrayValue ?? []).compactMap(\.intValue), "folderPickList \(i)")
        }
        for (i, row) in (root["saves"]?.arrayValue ?? []).enumerated() {
            let args = (row.objectValue?["args"]?.arrayValue ?? []).map(F.strings)
            try #require(args.count == 3)
            rows.check(BoardGroups.folderMembersToSave(args[0], chosen: args[1], listed: args[2]).map { Array($0.utf8) },
                       F.strings(row.objectValue?["out"]).map { Array($0.utf8) }, "folderMembersToSave \(i) \(args)")
        }
        for (i, row) in (root["moves"]?.arrayValue ?? []).enumerated() {
            let o = row.objectValue ?? [:]
            let out = BoardGroups.moveMember(F.strings(o["list"]), uri: o["uri"]?.stringValue ?? "", dir: o["dir"]?.intValue ?? 0)
            rows.check(out.map { Array($0.utf8) }, F.strings(o["out"]).map { Array($0.utf8) }, "moveMember \(i)")
        }
        // countTrackers: none; two groups sharing a tracker and a URI; one tracker with no URI twice.
        let counted = (root["counted"]?.arrayValue ?? []).compactMap(\.intValue)
        rows.check([
            BoardGroups.countTrackers([]),
            BoardGroups.countTrackers([BoardGroup(key: "a", kind: .none, title: nil, state: .none, trackers: [pool[0], pool[0], pool[15]]),
                                       BoardGroup(key: "b", kind: .none, title: nil, state: .none, trackers: [pool[1]])]),
            BoardGroups.countTrackers([BoardGroup(key: "a", kind: .none, title: nil, state: .none, trackers: [pool[13], pool[13]])]),
        ], counted, "countTrackers")
        rows.report("folderPickList, folderMembersToSave, moveMember, countTrackers")
    }
}
