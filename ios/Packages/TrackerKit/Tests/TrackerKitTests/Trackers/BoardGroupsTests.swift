// TrackerList: `src/utils/trackers.js` (docs/ios/port/05-utils-trackers.md
// §2.1, vectors §5.17; check-tracker-models.mjs' 'trackers and folders'), and
// `BoardGroups`: `src/utils/boardGroups.js` (§2.10, vectors §5.9;
// check-trackers.mjs' groups, over its UTC fixture).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct BoardGroupsTests {
    static func folder(_ uri: String, space: String? = nil, _ value: JSONObject = [:]) -> FolderRef {
        FolderRef(uri: uri, rkey: "d1", collection: "app.ethogram.folder", space: space, value: value)
    }

    @Test func aGroupsDescriptor() {
        let space = "at:space/did:plc:auth/app.ethogram.space.group/3kx"
        let uri = "\(space)/did:plc:test/app.ethogram.folder/d1"
        #expect(TrackerList.isSpaceDescriptor(Self.folder(uri, space: space, ["name": "Run crew"])))
        #expect(TrackerList.isSpaceDescriptor(Self.folder(uri)))
        let area = "at://did:plc:test/app.ethogram.folder/f1"
        #expect(!TrackerList.isSpaceDescriptor(Self.folder(area, ["name": "Health"])))
        // A `space` field is enough, and an empty one is none.
        #expect(TrackerList.isSpaceDescriptor(Self.folder(area, space: space)))
        #expect(!TrackerList.isSpaceDescriptor(Self.folder(area, space: "")))
    }

    // MARK: Areas and archived trackers (F-models)

    static let f = ModelsFixture.shared
    static let folders: [FolderRef] = [
        named("f1", ["name": "Health", "members": .array(["water", "floss", "old"].map { .string(f.tracker($0).uri) } + [
            "at://did:plc:test/app.ethogram.challenge/c1",
        ])]),
        named("f2", ["name": "Empty", "members": []]),
        named("f3", ["name": "Gone", "members": ["at://did:plc:test/app.ethogram.number/nope"]]),
        named("f4", ["members": [.string(f.tracker("reading").uri), .string(f.tracker("water").uri)]]),
    ]
    static let descriptor = folder(
        "at:space/did:plc:auth/app.ethogram.space.group/3kx/did:plc:test/app.ethogram.folder/d1",
        space: "at:space/did:plc:auth/app.ethogram.space.group/3kx",
        ["name": "Run crew", "members": [.string(f.tracker("water").uri)]])

    static func named(_ rkey: String, _ value: JSONObject) -> FolderRef {
        FolderRef(uri: "at://did:plc:test/app.ethogram.folder/\(rkey)", rkey: rkey, collection: "app.ethogram.folder", value: value)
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

    // MARK: The list grouped by check-in (§5.9, the UTC fixture)

    /// check-trackers' `checkinGroups` call.
    static func groups(_ s: PageAccount) -> [BoardGroup] {
        BoardGroups.checkinGroups(s.trackers, checkins: s.config, records: s.records, entriesByTracker: s.entriesByTracker,
                                  health: [:], now: PageBench.metric.now, cal: PageBench.utc, device: { s.devices[$0] })
    }
    static func names(_ g: BoardGroup) -> String { g.trackers.map { $0.nameWord(or: "Untitled") }.joined(separator: ",") }

    @Test func groupsByCheckin() throws {
        let s = try PageAccount.load("default")
        let groups = Self.groups(s)
        #expect(groups.map(\.title) == ["Evening check-in", "Morning check-in", "Not in a check-in"])
        #expect(groups[0].meta == "20:30 · 6 to go" && groups[0].toGo == 6 && groups[0].state == .active)
        #expect(groups[1].meta == "Done 07:12 · 2" && groups[1].doneAt == "07:12" && groups[1].state == .done)
        #expect(Self.names(groups[0]) == "Water,Stretch,Mood,Run,Strength,Garden log")
        #expect(Self.names(groups[2]) == "Reading,Kitchen reno")
        #expect(groups[2].kind == .none && groups[2].key == "none" && groups[2].checkinId == nil && groups[2].meta == "")
        #expect(groups.map(\.checkinId) == ["evening", "morning", nil])
        // Mood is in two check-ins, and counts once.
        #expect(BoardGroups.countTrackers(groups) == 10)
    }

    @Test func noCheckinsIsOneUntitledGroup() throws {
        let s = try PageAccount.load("default")
        let none = BoardGroups.checkinGroups(s.trackers, checkins: nil, health: [:], now: PageBench.metric.now, cal: PageBench.utc)
        #expect(none.count == 1 && none[0].title == nil && none[0].trackers.count == 10)
        #expect(BoardGroups.checkinGroups([], checkins: nil, health: [:], now: PageBench.metric.now, cal: PageBench.utc) == [])
    }

    /// C-323: "Not in a check-in" heads the rest only under another group.
    @Test func theRestAloneIsUntitled() throws {
        let s = try PageAccount.load("default")
        func groups(_ checkins: [JSONValue]) -> [BoardGroup] {
            var raw = s.config?.raw ?? [:]
            raw["checkins"] = .array(checkins)
            return BoardGroups.checkinGroups(s.trackers, checkins: CheckinsValue(raw: raw), health: [:], now: PageBench.metric.now, cal: PageBench.utc)
        }
        func checkin(_ id: String, _ name: String, _ trackers: [String]) -> JSONValue {
            ["id": .string(id), "name": .string(name), "trackers": .array(trackers.map { .string($0) }), "schedule": ["kind": "anytime"]]
        }
        // Check-ins that ask nothing, or only trackers that are gone.
        let empty = groups([checkin("morning", "Morning", []), checkin("evening", "Evening", [])])
        #expect(empty.count == 1 && empty[0].title == nil && empty[0].key == "none" && empty[0].trackers.count == 10)
        let gone = groups([checkin("old", "Old", ["at://did:plc:me/app.ethogram.number/gone"])])
        #expect(gone.count == 1 && gone[0].title == nil)
        // Under a check-in's group it keeps its heading.
        let one = groups([checkin("one", "Morning", [s.trackers[0].uri])])
        #expect(one.map(\.title) == ["Morning check-in", "Not in a check-in"])
    }

    @Test func searchingTheGroups() throws {
        let groups = Self.groups(try PageAccount.load("default"))
        // Names and descriptions, not entries.
        #expect(BoardGroups.countTrackers(BoardGroups.filterGroups(groups, "garlic")) == 0)
        let slugs = BoardGroups.filterGroups(groups, "slugs")
        #expect(BoardGroups.countTrackers(slugs) == 1 && Self.names(slugs[0]) == "Garden log")
        #expect(BoardGroups.filterGroups(groups, " ") == groups && BoardGroups.filterGroups(groups, nil) == groups)
    }

    @Test func pausedAndWeekly() throws {
        let s = try PageAccount.load("default")
        func groups(_ patch: (inout JSONObject) -> Void) -> [BoardGroup] {
            var raw = s.config?.raw ?? [:]
            patch(&raw)
            return BoardGroups.checkinGroups(s.trackers, checkins: CheckinsValue(raw: raw), records: s.records, entriesByTracker: s.entriesByTracker,
                                             health: [:], now: PageBench.metric.now, cal: PageBench.utc, device: { s.devices[$0] })
        }
        let paused = groups { $0["pausedUntil"] = "2026-10-25T00:00:00.000Z" }
        #expect(paused.map(\.meta) == ["Paused", "Paused", ""] && paused.map(\.state) == [.paused, .paused, .none])
        // Back in the record's order.
        #expect(paused.map(\.title) == ["Morning check-in", "Evening check-in", "Not in a check-in"])
        let weekly = groups { raw in
            raw["checkins"] = [["id": "gym", "name": "", "trackers": [.string(s.trackers[0].uri)], "schedule": ["kind": "count", "count": 2, "period": "week"]]]
        }
        #expect(weekly[0].title == "Your check-in" && weekly[0].state == .active)
        #expect(weekly[0].meta.hasPrefix("Twice a week · "))
    }

    // MARK: The list grouped by area

    static func area(_ rkey: String, _ value: JSONObject) -> FolderRef {
        FolderRef(uri: "at://did:plc:x/app.ethogram.folder/\(rkey)", rkey: rkey, collection: "app.ethogram.folder", value: value)
    }
    /// `title:trackers`, as the bench prints them.
    static func words(_ groups: [BoardGroup]) -> String {
        groups.map { "\($0.title ?? "null"):\($0.trackers.count)" }.joined(separator: ",")
    }

    @Test func groupsByArea() throws {
        let s = try PageAccount.load("default")
        let groups = BoardGroups.folderGroups(s.trackers, s.folders)
        #expect(Self.words(groups) == "Body:7,Home:3")
        #expect(groups[0].kind == .folder && groups[0].state == .folder && groups[0].meta == "7 trackers" && groups[0].key == s.folders[0].uri)
        let crew = FolderRef(uri: "at:space/did:plc:x/app.ethogram.group/abc/did:plc:x/app.ethogram.folder/1", rkey: "1", collection: "app.ethogram.folder",
                             space: "x", value: ["name": "Crew", "members": try [.string(s.t("Run").uri)]])
        #expect(!BoardGroups.folderGroups(s.trackers, s.folders + [crew]).contains { $0.title == "Crew" })
        #expect(BoardGroups.folderGroups(s.trackers, [], withEmpty: true).map(\.title) == [nil])
        let twice = try s.folders + [Self.area("mind", ["name": "Mind", "members": [.string(s.t("Meditate").uri), .string(s.t("Mood").uri)]])]
        #expect(BoardGroups.countTrackers(BoardGroups.folderGroups(s.trackers, twice)) == s.trackers.count)
        #expect(try BoardGroups.folderGroups(s.trackers, [Self.area("anon", ["members": [.string(s.t("Run").uri)]])])[0].title == "Area")
    }

    @Test func emptyAreasKeepTheirPlaceOnTheList() throws {
        let s = try PageAccount.load("default")
        let gone = try s.t("Run").uri + "-archived"
        let archived = PageBench.record("number", "old", ["name": "Old run", "archivedAt": "2026-10-01T00:00:00Z"])
        var trackers = s.trackers.filter { $0.value["name"] != "Weight" }
        trackers.append(TrackerRef(uri: gone, rkey: "old", collection: archived.collection, value: archived.value))
        let folders = s.folders + [Self.area("empty", ["name": "Later", "members": []]), Self.area("old", ["name": "Old", "members": [.string(gone)]])]
        #expect(BoardGroups.folderGroups(trackers, folders).map(\.title) == ["Body", "Home"])
        let list = BoardGroups.folderGroups(trackers, folders, withEmpty: true)
        #expect(list.map(\.title) == ["Body", "Home", "Later", "Old"])
        #expect(list[2].trackers.isEmpty && list[2].empty == "Nothing in it yet." && list[2].meta == "")
        #expect(list[3].empty == "Its trackers are archived." && list[0].empty == nil)

        let loose = PageBench.record("number", "loose", ["name": "Loose"])
        let last = try #require(BoardGroups.folderGroups(s.trackers + [loose], folders, withEmpty: true).last)
        #expect(last.kind == .none && last.title == "In no area" && last.key == "ungrouped")

        // One holding only challenges counts them, and has no trackers yet.
        func together(_ members: [String], _ trackers: [TrackerRef], withEmpty: Bool = true) -> BoardGroup? {
            let area = Self.area("chal", ["name": "Together", "members": .array(members.map(JSONValue.string))])
            return BoardGroups.folderGroups(trackers, s.folders + [area], withEmpty: withEmpty).first { $0.title == "Together" }
        }
        let x = "at://did/app.ethogram.challenge/x", y = "at://did/app.ethogram.challenge/y"
        let one = try #require(together([x], s.trackers))
        #expect(one.meta == "1 challenge" && one.empty == "No trackers in it yet." && one.trackers.isEmpty)
        #expect(together([x, y], s.trackers)?.meta == "2 challenges")
        #expect(together([x, x], s.trackers)?.meta == "1 challenge")
        let both = try #require(together([x, gone], trackers))
        #expect(both.meta == "1 challenge" && both.empty == "Its trackers are archived.")
        #expect(together([x], s.trackers, withEmpty: false) == nil)
    }

    // MARK: An area's private part (D-27)

    @Test func privateMembersUnderTheirArea() throws {
        let s = try PageAccount.load("default")
        let did = try #require(s.folders[0].uri.split(separator: "/").dropFirst().first.map(String.init))
        let personal = "at:space/\(did)/app.ethogram.personal/self", group = "at:space/\(did)/app.ethogram.group/3kgroup"
        let someone = "did:plc:someoneelse", theirs = "at:space/\(someone)/app.ethogram.personal/self"
        let pulse = TrackerRef(uri: "\(personal)/\(did)/app.ethogram.number/3kpulse", rkey: "3kpulse", collection: "app.ethogram.number",
                               space: personal, value: ["name": "Resting pulse", "inputMethod": "value"])
        func part(_ f: FolderRef, _ members: [String], space: String? = nil, owner: String? = nil) -> FolderPartRef {
            let space = space ?? personal
            return FolderPartRef(uri: "\(space)/\(owner ?? did)/app.ethogram.folderPart/\(f.rkey)", rkey: f.rkey, collection: "app.ethogram.folderPart",
                                 space: space, value: ["$type": "app.ethogram.folderPart", "folder": .string(f.uri), "members": .array(members.map(JSONValue.string)),
                                                       "createdAt": "2026-10-18T20:20:00.000Z", "updatedAt": "2026-10-18T20:20:00.000Z"])
        }
        let body = s.folders[0], members = body.folder.members ?? []
        let bodyPart = part(body, [members[0], pulse.uri] + members.dropFirst())
        let withPulse = s.trackers + [pulse]
        let vitals = FolderRef(uri: "at://\(did)/app.ethogram.folder/3kvitals", rkey: "3kvitals", collection: "app.ethogram.folder", value: ["name": "Vitals", "members": []])
        let vitalsPart = part(vitals, [pulse.uri]), more = s.folders + [vitals]

        // Without parts, or with one for an area not here, the groups are a folder's.
        let plain = BoardGroups.folderGroups(s.trackers, s.folders, withEmpty: true)
        #expect(BoardGroups.folderGroups(s.trackers, s.folders, withEmpty: true, parts: []) == plain)
        #expect(BoardGroups.folderGroups(s.trackers, s.folders, withEmpty: true, parts: nil) == plain)
        #expect(Self.words(BoardGroups.folderGroups(s.trackers, s.folders, parts: [])) == "Body:7,Home:3")
        #expect(BoardGroups.folderGroups(s.trackers, s.folders, withEmpty: true, parts: [vitalsPart]) == plain)

        // In the part's order, under its area rather than in none.
        #expect(Self.words(BoardGroups.folderGroups(withPulse, s.folders, withEmpty: true)) == "Body:7,Home:3,In no area:1")
        let joined = BoardGroups.folderGroups(withPulse, s.folders, withEmpty: true, parts: [bodyPart])
        #expect(Self.words(joined) == "Body:8,Home:3" && joined[0].trackers[1].uri == pulse.uri && joined[0].meta == "8 trackers")
        #expect(Self.words(BoardGroups.folderGroups(withPulse, s.folders, parts: [bodyPart])) == "Body:8,Home:3")
        #expect(BoardGroups.countTrackers(joined) == 11)

        // An area holding only private trackers is drawn like any other.
        let only = BoardGroups.folderGroups(withPulse, more, withEmpty: true, parts: [vitalsPart])
        let v = try #require(only.first { $0.title == "Vitals" })
        #expect(v.trackers.count == 1 && v.empty == nil && v.meta == "1 tracker" && !only.contains { $0.kind == .none })
        #expect(BoardGroups.folderGroups(withPulse, more, parts: [vitalsPart]).contains { $0.title == "Vitals" })

        // One whose only members this device can't draw says so.
        func away(_ trackers: [TrackerRef], privateRead: Bool = false, partsLoading: Bool = false) throws -> BoardGroup {
            try #require(BoardGroups.folderGroups(trackers, more, withEmpty: true, parts: [vitalsPart], privateRead: privateRead, partsLoading: partsLoading)
                .first { $0.title == "Vitals" })
        }
        let unavailable = try away(s.trackers)
        #expect(unavailable.trackers.isEmpty && unavailable.empty == "1 private tracker isn’t available here." && unavailable.meta == "")
        #expect(unavailable.empty == Areas.areaPrivateWords(1, .unavailable))
        #expect(try away(s.trackers, partsLoading: true).empty == "1 private tracker hasn’t loaded yet.")
        // Read whole and not there: gone, so the area is empty.
        let read = try away(s.trackers, privateRead: true)
        #expect(read.empty == "Nothing in it yet." && read.meta == "")
        #expect(!BoardGroups.folderGroups(s.trackers, more, parts: [vitalsPart]).contains { $0.title == "Vitals" })
        var old = pulse
        old.value["archivedAt"] = "2026-10-01T00:00:00Z"
        #expect(try away(s.trackers + [old]).empty == "Its trackers are archived.")

        // Only a part of yours, in your personal space, is joined.
        for stray in [part(body, [pulse.uri], space: theirs, owner: someone), part(body, [pulse.uri], space: group)] {
            #expect(Self.words(BoardGroups.folderGroups(withPulse, s.folders, withEmpty: true, parts: [stray])) == "Body:7,Home:3,In no area:1")
        }
        // A group's descriptor is never an area, part or no part.
        let crew = FolderRef(uri: "\(group)/\(did)/app.ethogram.folder/3kdesc", rkey: "3kdesc", collection: "app.ethogram.folder", space: group,
                             value: ["name": "Crew", "members": try [.string(s.t("Run").uri), .string(pulse.uri)]])
        for parts in [[], [bodyPart], [part(crew, [pulse.uri])]] {
            #expect(!BoardGroups.folderGroups(withPulse, s.folders + [crew], withEmpty: true, parts: parts).contains { $0.title == "Crew" || $0.key == crew.uri })
        }
        // New area and a tracker's settings offer public trackers only.
        #expect(BoardGroups.folderPickList(withPulse) == s.trackers)
    }

    @Test func aFoldersMembers() {
        let space = TrackerRef(uri: "at:space/did:plc:x/app.ethogram.personal/self/did:plc:x/app.ethogram.number/9", rkey: "9",
                               collection: "app.ethogram.number", space: "s", value: ["name": "Pulse"])
        #expect(BoardGroups.folderPickList(Self.f.trackers + [space]) == Self.f.live)
        // Chosen first, in order, then what it held that the sheet didn't list.
        #expect(BoardGroups.folderMembersToSave(["c1", "a", "chal", "b"], ["b", "a", "n"], ["a", "b", "n"]) == ["b", "a", "n", "c1", "chal"])
        #expect(BoardGroups.folderMembersToSave([], ["a", "a", ""], ["a"]) == ["a"])
        #expect(BoardGroups.moveMember(["a", "b", "c"], uri: "c", dir: -1) == ["a", "c", "b"])
        #expect(BoardGroups.moveMember(["a", "b"], uri: "a", dir: -1) == ["a", "b"])
        #expect(BoardGroups.moveMember(["a", "b"], uri: "b", dir: 1) == ["a", "b"] && BoardGroups.moveMember(["a", "b"], uri: "z", dir: 1) == ["a", "b"])
    }
}
