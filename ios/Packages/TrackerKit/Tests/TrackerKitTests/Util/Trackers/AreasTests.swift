// Areas: `src/utils/areas.js` (docs/ios/port/08-utils-privacy-areas.md §2.4.1
// to §2.4.8, §3.5, vectors §5.4.1 to §5.4.11) and `scripts/check-areas.mjs`'s
// groups on them. Every row was computed by Node 22 from the web module. The
// templates and first run's areas are in `AreasTemplateTests`.

import Foundation
import Testing
@testable import TrackerKit

/// 08 §5.4's fixtures.
enum AreasFixture {
    static let me = "did:plc:me"
    static let them = "did:plc:them"
    static let personal = PrivacyFixtures.personal
    static let theirs = "at://did:plc:them/space/to.atpota.tracker.personal/self"
    static let group = PrivacyFixtures.group
    static let now = PrivacyFixtures.now
    static let later = PrivacyFixtures.later
    static let nowISO = "2026-11-03T09:30:00.000Z"
    static let laterISO = "2026-11-04T18:00:00.000Z"

    static func pub(_ c: TrackerCollection, _ rkey: String, _ did: String = me) -> String { "at://\(did)/\(c.nsid)/\(rkey)" }
    static func inSpace(_ space: String, _ c: TrackerCollection, _ rkey: String, _ did: String = me) -> String {
        "\(space)/\(did)/\(c.nsid)/\(rkey)"
    }
    static func tracker(_ s: Substrate, _ rkey: String, _ name: String, _ extra: JSONObject = [:]) -> TrackerRef {
        TrackerRef(uri: pub(s.collection, rkey), rkey: rkey, collection: s.collection.nsid,
                   value: ["name": .string(name)].merging(extra) { $1 })
    }
    static func spaced(_ space: String, _ s: Substrate, _ rkey: String, _ name: String) -> TrackerRef {
        TrackerRef(uri: inSpace(space, s.collection, rkey), rkey: rkey, collection: s.collection.nsid, space: space,
                   value: ["name": .string(name)])
    }

    static let run = tracker(.number, "3krun", "Run", ["description": "Morning miles"])
    static let water = tracker(.number, "3kwater", "Water")
    static let plan = tracker(.project, "3kplan", "Race plan")
    static let old = tracker(.number, "3kold", "Old shoes", ["archivedAt": "2026-10-01T00:00:00Z"])
    static let gone = pub(.number, "3kgone")
    static let pulse = spaced(personal, .number, "3kpulse", "Resting pulse")
    static let vo2 = spaced(personal, .number, "3kvo2", "VO2 max")
    static let crew = spaced(group, .number, "3kcrew", "Crew km")
    static let trackers = [run, water, plan, old, pulse, vo2, crew]
    static let theirRecord = inSpace(theirs, .number, "3kz", them)

    static let ch = pub(.challenge, "3kch")
    static let joined = pub(.challenge, "3kx", them)
    static let groupCh = inSpace(group, .challenge, "3kgch")
    static func challenge(_ uri: String, _ name: String) -> ChallengeRef {
        ChallengeRef(uri: uri, rkey: SpaceURI.rkeyOf(uri) ?? "", collection: TrackerCollection.challenge.nsid,
                     value: ["name": .string(name)])
    }
    static let rides = challenge(ch, "Easy rides")

    static let folderURI = pub(.folder, "3kfold")
    static func folder(_ members: [String], _ rkey: String = "3kfold", did: String = me) -> FolderRef {
        folder(raw: .array(members.map(JSONValue.string)), rkey, did: did)
    }
    static func folder(raw members: JSONValue?, _ rkey: String = "3kfold", did: String = me) -> FolderRef {
        var value: JSONObject = [
            "$type": "to.atpota.tracker.folder", "name": "Running", "visibility": "unlisted", "createdAt": .string(nowISO),
        ]
        value["members"] = members
        return FolderRef(uri: pub(.folder, rkey, did), rkey: rkey, collection: TrackerCollection.folder.nsid, value: value)
    }
    static func bare(_ uri: String) -> FolderRef {
        FolderRef(uri: uri, rkey: "3kfold", collection: TrackerCollection.folder.nsid, value: [:])
    }
    static func partRow(_ members: [String], folder: String = folderURI, _ rkey: String = "3kfold",
                        in space: String = personal, did: String = me) -> FolderPartRef {
        FolderPartRef(uri: inSpace(space, .folderPart, rkey, did), rkey: rkey, collection: TrackerCollection.folderPart.nsid,
                      space: space, value: [
                          "$type": "to.atpota.tracker.folderPart", "folder": .string(folder),
                          "members": .array(members.map(JSONValue.string)),
                          "createdAt": .string(nowISO), "updatedAt": .string(nowISO),
                      ])
    }
    static let descriptor = FolderRef(uri: inSpace(group, .folder, "3kdesc"), rkey: "3kdesc",
                                      collection: TrackerCollection.folder.nsid, space: group,
                                      value: ["name": "Crew", "members": []])
    static func with(_ r: RepoRecord, uri: String? = nil, rkey: String? = nil, space: String?? = .none,
                     _ change: (inout JSONObject) -> Void = { _ in }) -> RepoRecord {
        var out = r
        if let uri { out.uri = uri }
        if let rkey { out.rkey = rkey }
        if case .some(let s) = space { out.space = s }
        change(&out.value)
        return out
    }
}

@Suite struct AreasTests {
    typealias X = AreasFixture
    private let f = X.folder([X.run.uri])

    // MARK: 5.4.1 Vocabulary

    @Test func theWords() {
        #expect(AreaWords.one == "Area" && AreaWords.many == "Areas" && AreaWords.an == "an area")
        #expect(AreaWords.noun == "area" && AreaWords.nouns == "areas")
        #expect(AreaWords.none == "In no area" && AreaWords.newArea == "New area")
        #expect(Areas.privateWords == [
            .unavailable: "Its private trackers aren’t available here.",
            .loading: "Its private trackers haven’t loaded yet.",
        ])
    }

    /// Every string an area says: no em dash, no exclamation mark, and never
    /// the record's word for it.
    @Test func plainWords() {
        var all = [AreaWords.one, AreaWords.many, AreaWords.an, AreaWords.noun, AreaWords.nouns, AreaWords.none, AreaWords.newArea]
        all += Areas.privateWords.values
        for hold in PartsHold.allCases {
            all += [1, 2].map { Areas.areaPrivateWords($0, hold) }
            all += [[], ["A"], ["A", "B"]].map { Areas.privateUnsavedWords($0, hold) }
        }
        all += [false, true].map { Areas.privateMembersLine(["A"], description: $0) }
        for words in all { #expect(!words.isEmpty && !words.contains("\u{2014}") && !words.contains("!") && !words.lowercased().contains("folder")) }
    }

    // MARK: 5.4.2 Which folders are areas

    @Test func whichFoldersAreAreas() {
        #expect(Areas.isAreaFolder(f) && Areas.isAreaFolder(f, did: X.me) && !Areas.isAreaFolder(f, did: X.them))
        #expect(!Areas.isAreaFolder(X.descriptor))
        #expect(!Areas.isAreaFolder(X.with(f, space: X.group)))
        #expect(!Areas.isAreaFolder(X.bare(X.inSpace(X.personal, .folder, "3kp"))))
        #expect(!Areas.isAreaFolder(X.run))
        #expect(!Areas.isAreaFolder(nil))
        #expect(Areas.isAreaFolder(X.with(f, space: "")))
        #expect(!Areas.isAreaFolder(X.bare(X.folderURI + "/x")))
        #expect(Areas.isAreaFolder(X.bare(X.folderURI)))
        // An empty DID is no filter, as the JS's falsy one.
        #expect(Areas.isAreaFolder(f, did: ""))
    }

    @Test func areaFolders() {
        let theirs = X.folder([], "3kt", did: X.them)
        #expect(Areas.areaFolders([f, X.descriptor, theirs], did: X.me) == [f])
        #expect(Areas.areaFolders([f, X.descriptor, theirs]) == [f, theirs])
        #expect(Areas.areaFolders(nil).isEmpty)
    }

    @Test func anAreasPage() {
        let path = "/profile/did:plc:me/to.atpota.tracker.folder/3kfold"
        #expect(Areas.areaPath(f) == path && Areas.areaPath(uri: X.folderURI) == path)
        #expect(Areas.areaPath(X.descriptor) == nil)
        #expect(Areas.areaPath(uri: X.descriptor.uri) == nil)
        #expect(Areas.areaPath(X.with(f, space: X.group)) == nil)
        #expect(Areas.areaPath(uri: X.run.uri) == nil && Areas.areaPath(X.run) == nil)
        #expect(Areas.areaPath(uri: nil) == nil && Areas.areaPath(nil) == nil)
        #expect(Areas.areaPath(uri: X.pub(.folder, "3kt", X.them)) == "/profile/did:plc:them/to.atpota.tracker.folder/3kt")
    }

    // MARK: 5.4.3 The part row, its lookup and its URI

    @Test func aWellFormedPart() {
        let p = X.partRow([])
        #expect(p.uri == "at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.folderPart/3kfold")
        #expect(Areas.isFolderPartRow(p) && Areas.isFolderPartRow(p, did: X.me) && !Areas.isFolderPartRow(p, did: X.them))
        // Not written yet: no URI, but its rkey and space.
        #expect(Areas.isFolderPartRow(X.with(p, uri: "")))
        // The URI alone.
        #expect(Areas.isFolderPartRow(X.with(p, rkey: "", space: .some(nil))))
        // The bare space's URI, an edge.
        #expect(Areas.isFolderPartRow(X.with(p, uri: X.personal)))
        let theirs = X.partRow([], folder: X.pub(.folder, "3kfold", X.them), in: X.theirs, did: X.them)
        #expect(Areas.isFolderPartRow(theirs))
    }

    @Test func noPart() {
        let p = X.partRow([])
        let bad: [FolderPartRef?] = [
            X.partRow([], in: X.group),
            X.partRow([], in: X.theirs),
            X.partRow([], in: X.theirs, did: X.them),
            X.with(p, uri: X.inSpace(X.personal, .folderPart, "3kother"), rkey: "3kother"),
            X.with(p, uri: X.pub(.folderPart, "3kfold"), space: .some(nil)),
            X.with(p, uri: X.pub(.folderPart, "3kfold")),
            X.with(p, uri: X.inSpace(X.personal, .entryPart, "3kfold")),
            X.partRow([], folder: X.descriptor.uri, "3kdesc"),
            X.with(p) { $0["members"] = "x" },
            X.with(p) { $0["members"] = nil },
            X.with(p, uri: "", rkey: ""),
            X.with(p, uri: X.inSpace(X.personal, .folderPart, "3kfold", X.them)),
            X.with(p, space: X.group),
            X.with(p) { $0 = [:] },
            nil,
        ]
        for part in bad { #expect(!Areas.isFolderPartRow(part), "\(String(describing: part?.uri))") }
    }

    @Test func thePartOfAFolder() {
        let p = X.partRow([X.pulse.uri])
        let other = X.partRow([X.vo2.uri], folder: X.pub(.folder, "3kelse"), "3kelse")
        #expect(Areas.folderPartOf([other, p], f) == p)
        #expect(Areas.folderPartOf([other], f) == nil)
        #expect(Areas.folderPartOf([p], X.descriptor) == nil)
        #expect(Areas.folderPartOf(nil, f) == nil && Areas.folderPartOf([p], nil) == nil)
        #expect(Areas.folderPartOf([p], folderURI: X.folderURI) == p)
        // A malformed one before it is skipped.
        #expect(Areas.folderPartOf([X.with(p, space: X.group), p], f) == p)
    }

    @Test func aPartsOwnURI() {
        let own = "at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.folderPart/3kfold"
        #expect(Areas.folderPartURI(partSpace: X.personal, folderURI: X.folderURI) == own)
        #expect(Areas.folderPartURI(partSpace: X.pulse.uri, folderURI: X.folderURI) == own)
        for space in [X.group, X.theirs, nil] { #expect(Areas.folderPartURI(partSpace: space, folderURI: X.folderURI) == nil) }
        for uri in [X.descriptor.uri, X.run.uri, nil] { #expect(Areas.folderPartURI(partSpace: X.personal, folderURI: uri) == nil) }
    }

    // MARK: 5.4.4 The join's order

    @Test func thePartsOrderWins() {
        let (run, water, plan, pulse) = (X.run.uri, X.water.uri, X.plan.uri, X.pulse.uri)
        let f = X.folder([run, water, X.ch, plan])
        #expect(Areas.joinedOrder(f, part: X.partRow([pulse, water, run, X.ch])) == [pulse, water, run, X.ch, plan])
        #expect(Areas.joinedOrder(f) == [run, water, X.ch, plan])
        let elses = X.partRow([pulse, X.gone], folder: X.pub(.folder, "3kelse"), "3kelse")
        #expect(Areas.joinedOrder(f, part: elses) == [run, water, X.ch, plan])
        // Run left the folder where the part couldn't be read: it stays out.
        #expect(Areas.joinedOrder(X.folder([water]), part: X.partRow([run, pulse, water])) == [pulse, water])
        #expect(Areas.joinedOrder(X.folder([run]), part: X.partRow([X.crew.uri, pulse, X.groupCh, run])) == [pulse, run])
        #expect(Areas.joinedOrder(X.folder([run, run]), part: X.partRow([pulse, pulse])) == [pulse, run])
        #expect(Areas.joinedOrder(X.folder([run, X.theirRecord])) == [run])
        // A part read in a group's space is no part.
        #expect(Areas.joinedOrder(X.folder([run]), part: X.partRow([pulse, run], in: X.group)) == [run])
    }

    /// A folder written before the leak rule lists a personal-space tracker:
    /// it reads as the part's.
    @Test func legacyFolders() {
        let (run, water, pulse) = (X.run.uri, X.water.uri, X.pulse.uri)
        #expect(Areas.joinedOrder(X.folder([run, pulse])) == [run, pulse])
        #expect(Areas.joinedOrder(X.folder([run, pulse, water]), part: X.partRow([water, run])) == [water, run, pulse])
        #expect(Areas.joinedOrder(X.folder([run, X.crew.uri, X.groupCh])) == [run])
    }

    @Test func oddMembers() {
        let (run, water, pulse) = (X.run.uri, X.water.uri, X.pulse.uri)
        let odd = X.folder(raw: [.string(run), "", .null, "  ", ["uri": .string(water)], 3, ["uri": 3], [.string(run)]])
        #expect(Areas.joinedOrder(odd) == [run, water])
        // C-173: the JS reads a string's characters, ["x"].
        #expect(Areas.joinedOrder(X.folder(raw: "x")).isEmpty)
        let descriptor = X.with(X.descriptor) { $0["members"] = [.string(run)] }
        #expect(Areas.joinedOrder(descriptor, part: X.partRow([pulse, run])) == [run])
        #expect(Areas.joinedOrder(X.bare(X.folderURI), part: X.partRow([pulse])) == [pulse])
        #expect(Areas.joinedOrder(nil).isEmpty)
    }

    /// Two URIs that only Unicode calls equal are two members, as in the JS.
    @Test func codeUnits() {
        let composed = "at://did:plc:me/to.atpota.tracker.number/caf\u{e9}"
        let decomposed = "at://did:plc:me/to.atpota.tracker.number/cafe\u{301}"
        #expect(Areas.joinedOrder(X.folder([composed, decomposed])).count == 2)
        #expect(Areas.splitMembers([composed, decomposed]).folderMembers.count == 2)
        #expect(Areas.areasWith(decomposed, folders: [X.folder([composed])]).isEmpty)
    }

    // MARK: 5.4.5 The join's members

    private func rows(_ m: AreaMembers) -> [String] {
        m.members.map { "\($0.uri) \($0.kind.rawValue) \($0.isPrivate) \($0.record?.value["name"]?.stringValue ?? "nil")" }
    }

    @Test func membersDrawn() {
        let f = X.folder([X.run.uri, X.gone, X.joined, X.old.uri, X.ch, X.plan.uri, X.water.uri])
        let p = X.partRow([X.vo2.uri, X.run.uri, X.pulse.uri, X.gone, X.joined])
        let m = Areas.areaMembers(f, part: p, trackers: X.trackers, challenges: [X.rides], privateRead: true)
        #expect(rows(m) == [
            "\(X.vo2.uri) tracker true VO2 max", "\(X.run.uri) tracker false Run", "\(X.pulse.uri) tracker true Resting pulse",
            "\(X.joined) challenge false nil", "\(X.old.uri) tracker false Old shoes", "\(X.ch) challenge false Easy rides",
            "\(X.plan.uri) project false Race plan", "\(X.water.uri) tracker false Water",
        ])
        #expect(m.order == m.members.map(\.uri) && m.missing == [X.gone])
        #expect(m.unavailable.isEmpty && !m.partUnavailable && m.hasPart)
        #expect(m.members[1].record == X.run && m.members[5].record == X.rides && m.members[3].record == nil)
        // Every private member is held, so nothing waits for the read.
        #expect(Areas.areaMembers(f, part: p, trackers: X.trackers, challenges: [X.rides]) == m)
    }

    @Test func membersSetAside() {
        let (run, pulse, vo2) = (X.run.uri, X.pulse.uri, X.vo2.uri)
        let gone = X.inSpace(X.personal, .number, "3kdel")
        let read = Areas.areaMembers(X.folder([run]), part: X.partRow([gone, run]), trackers: X.trackers, privateRead: true)
        #expect(read.missing == [gone] && read.order == [run])

        let blind = Areas.areaMembers(X.folder([run]), part: X.partRow([pulse, run, vo2]), trackers: [X.run])
        #expect(blind.members.map(\.uri) == [run] && blind.unavailable == [pulse, vo2])
        #expect(blind.order == [pulse, run, vo2] && blind.partUnavailable && blind.missing.isEmpty)

        let held = Areas.areaMembers(X.folder([run]), part: X.partRow([pulse, run]), trackers: [X.run, X.pulse])
        #expect(held.members.map(\.uri) == [pulse, run] && held.members.map(\.isPrivate) == [true, false])

        let legacy = Areas.areaMembers(X.folder([run, pulse]), trackers: [X.run])
        #expect(legacy.members.map(\.uri) == [run] && !legacy.members[0].isPrivate)
        #expect(legacy.order == [run, pulse] && legacy.unavailable == [pulse] && !legacy.hasPart && legacy.partUnavailable)
    }

    @Test func membersWithNoPart() {
        let plain = Areas.areaMembers(X.folder([X.water.uri, X.run.uri]), trackers: X.trackers)
        #expect(plain.members.map(\.uri) == [X.water.uri, X.run.uri] && !plain.hasPart && !plain.partUnavailable)
        #expect(Areas.areaMembers(X.folder([]), trackers: X.trackers) == .empty)
        #expect(Areas.areaMembers(nil, part: X.partRow([X.pulse.uri]), trackers: X.trackers) == .empty)
        #expect(Areas.areaMembers(X.folder([X.crew.uri, X.run.uri]), trackers: X.trackers).order == [X.run.uri])
        let blank = X.with(X.water, uri: "")
        #expect(Areas.areaMembers(X.folder([X.run.uri]), trackers: [blank, X.run]).members.map(\.uri) == [X.run.uri])
    }

    /// A private challenge is no challenge an area draws, and another
    /// collection's record is no tracker.
    @Test func otherCollections() {
        let dash = X.pub(.dashboard, "3kdash"), privateCh = X.inSpace(X.personal, .challenge, "3kpch")
        let f = X.folder([X.run.uri, dash]), p = X.partRow([privateCh, X.run.uri])
        let m = Areas.areaMembers(f, part: p, trackers: X.trackers)
        #expect(m.members.map(\.uri) == [X.run.uri] && m.members[0].kind == .tracker)
        #expect(m.order == [privateCh, X.run.uri] && m.missing == [dash] && m.unavailable == [privateCh])
        let read = Areas.areaMembers(f, part: p, trackers: X.trackers, privateRead: true)
        #expect(read.missing == [privateCh, dash] && read.unavailable.isEmpty)
    }

    /// The last of a repeated URI is the one drawn.
    @Test func aRepeatedTracker() {
        let renamed = X.with(X.run) { $0["name"] = "Run again" }
        #expect(Areas.areaMembers(f, trackers: [X.run, renamed]).members[0].record == renamed)
    }

    // MARK: 5.4.6 Which areas hold a tracker

    @Test func whichAreasHoldIt() {
        let b = X.folder([X.water.uri], "3kb"), parts = [X.partRow([X.pulse.uri, X.run.uri])]
        #expect(Areas.areasWith(X.run.uri, folders: [f, b, X.descriptor], parts: parts) == [f])
        #expect(Areas.areasWith(X.pulse.uri, folders: [f, b], parts: parts) == [f])
        #expect(Areas.areasWith(X.pulse.uri, folders: [f, b]).isEmpty)
        #expect(Areas.areasWith(X.crew.uri, folders: [f, b, X.descriptor], parts: parts).isEmpty)
        #expect(Areas.areasWith(X.water.uri, folders: [f, b]) == [b])
        #expect(Areas.areasWith("", folders: [f]).isEmpty && Areas.areasWith(nil, folders: [f]).isEmpty)
        #expect(Areas.areasWith(X.run.uri, folders: nil).isEmpty)
        let theirs = X.folder([X.run.uri], "3kt", did: X.them)
        #expect(Areas.areasWith(X.run.uri, folders: [theirs]) == [theirs])
    }

    // MARK: 5.4.7 Joining and what Add offers

    @Test func whoMayJoin() {
        #expect(Areas.canJoinArea(X.run) && Areas.canJoinArea(X.run, partSpace: X.personal))
        #expect(!Areas.canJoinArea(X.pulse) && Areas.canJoinArea(X.pulse, partSpace: X.personal))
        #expect(!Areas.canJoinArea(X.crew, partSpace: X.personal) && !Areas.canJoinArea(X.crew, partSpace: X.group))
        #expect(Areas.canJoinArea(uri: X.pulse.uri, partSpace: X.personal) && !Areas.canJoinArea(uri: X.crew.uri, partSpace: X.personal))
        #expect(!Areas.canJoinArea(X.pulse, partSpace: X.theirs))
        #expect(Areas.canJoinArea(X.pulse, partSpace: X.vo2.uri))
        #expect(Areas.canJoinArea(uri: X.theirRecord, partSpace: X.theirs))
        #expect(!Areas.canJoinArea(uri: "") && !Areas.canJoinArea(uri: nil) && !Areas.canJoinArea(nil))
        #expect(Areas.canJoinArea(X.with(X.run, space: X.personal), partSpace: X.personal))
        #expect(!Areas.canJoinArea(X.with(X.run, space: X.group), partSpace: X.personal))
    }

    private func offered(_ order: [String], partSpace: String? = nil, query: String = "",
                         trackers: [TrackerRef] = X.trackers) -> [String] {
        let challenges = [X.rides, X.challenge(X.groupCh, "Crew ride"), X.challenge(X.joined, "Hill month")]
        return Areas.areaCandidates(order: order, trackers: trackers, challenges: challenges, partSpace: partSpace, query: query)
            .map { "\($0.uri) \($0.kind.rawValue) \($0.isPrivate)" }
    }

    @Test func whatAddOffers() {
        let run = "\(X.run.uri) tracker false", plan = "\(X.plan.uri) project false"
        let pulse = "\(X.pulse.uri) tracker true", vo2 = "\(X.vo2.uri) tracker true"
        let challenges = ["\(X.ch) challenge false", "\(X.joined) challenge false"]
        let water = [X.water.uri]
        #expect(offered(water) == [run, plan] + challenges)
        #expect(offered(water, partSpace: X.personal) == [run, plan, pulse, vo2] + challenges)
        #expect(offered(water, partSpace: X.group) == [run, plan] + challenges)
        #expect(offered([], query: "miles") == [run])
        #expect(offered([], query: "rides") == [challenges[0]])
        #expect(offered([], partSpace: X.personal, query: "pulse") == [pulse])
        for query in ["RACE PLAN", "plan race"] { #expect(offered([], partSpace: X.personal, query: query) == [plan]) }
        #expect(!offered([], partSpace: X.personal).contains { $0.contains(X.old.uri) })
        #expect(Areas.areaCandidates(order: []).isEmpty)
    }

    @Test func offeredOnce() {
        let twice = Areas.areaCandidates(order: [], trackers: [X.run, X.with(X.run) { $0["name"] = "Run again" }, X.water])
        #expect(twice.map(\.record) == [X.run, X.water])
        #expect(Areas.areaCandidates(order: [], challenges: [X.challenge(X.run.uri, "Run")]).isEmpty)
        #expect(Areas.areaCandidates(order: [], challenges: [X.rides, X.rides]).map(\.record) == [X.rides])
    }

    // MARK: 5.4.8 The split

    @Test func theSplit() {
        let (run, water, pulse, vo2, crew) = (X.run.uri, X.water.uri, X.pulse.uri, X.vo2.uri, X.crew.uri)
        let order = [pulse, run, X.ch, vo2, water]
        func split(_ folder: [String], _ part: [String]?, _ action: PartAction, _ dropped: [String] = []) -> MembersSplit {
            MembersSplit(folderMembers: folder, partMembers: part, part: action, dropped: dropped)
        }
        #expect(Areas.splitMembers(order, partSpace: X.personal) == split([run, X.ch, water], order, .put))
        #expect(Areas.splitMembers([run, X.ch], partSpace: X.personal) == split([run, X.ch], nil, .delete))
        #expect(Areas.splitMembers(order) == split([run, X.ch, water], nil, .keep, [pulse, vo2]))
        #expect(Areas.splitMembers(order, partSpace: X.group) == Areas.splitMembers(order))
        #expect(Areas.splitMembers([crew, run, X.groupCh], partSpace: X.personal) == split([run], nil, .delete, [crew, X.groupCh]))
        #expect(Areas.splitMembers([run, run, "", pulse], partSpace: X.personal) == split([run], [run, pulse], .put))
        #expect(Areas.splitMembers([], partSpace: X.personal) == split([], nil, .delete))
        #expect(Areas.splitMembers([]) == split([], nil, .keep))
        #expect(Areas.splitMembers([run, X.theirRecord, pulse], partSpace: X.personal) == split([run], [run, pulse], .put, [X.theirRecord]))
        #expect(Areas.splitMembers([run, pulse], partSpace: vo2) == split([run], [run, pulse], .put))
        // No DID check: the store passes its own.
        #expect(Areas.splitMembers([run, pulse], partSpace: X.theirs) == split([run], nil, .delete, [pulse]))
        #expect(Areas.splitMembers([run, X.personal], partSpace: X.personal) == split([run], [run, X.personal], .put))
    }

    /// The leak rule over every mix: the folder never names a space, the part
    /// never another's, and what neither may name is dropped, not lost. The
    /// split joined back is the order it was cut from.
    @Test func everyMix() {
        let pool = [X.run.uri, X.pulse.uri, X.crew.uri, X.ch, X.groupCh, X.water.uri, X.vo2.uri]
        for mask in 0 ..< 1 << pool.count {
            let forward = pool.indices.filter { mask & (1 << $0) != 0 }.map { pool[$0] }
            for list in [forward, Array(forward.reversed())] {
                for partSpace in [nil, X.personal, X.group] {
                    let x = Areas.splitMembers(list, partSpace: partSpace)
                    let isPrivate = partSpace == X.personal && list.contains { $0.hasPrefix(X.personal) }
                    #expect(!x.folderMembers.contains { SpaceURI.isSpace($0) })
                    #expect(!(x.partMembers ?? []).contains { SpaceURI.isSpace($0) && !$0.hasPrefix(X.personal) })
                    #expect((x.partMembers != nil) == isPrivate && (x.part == .put) == isPrivate)
                    #expect(x.part == .keep || partSpace == X.personal)
                    let kept = x.partMembers ?? x.folderMembers
                    #expect(kept == list.filter { !x.dropped.contains($0) })
                    #expect(Areas.joinedOrder(X.folder(x.folderMembers), part: x.partMembers.map { X.partRow($0) }) == kept)
                }
            }
        }
    }

    // MARK: 5.4.9 The gate

    @Test func theGate() {
        #expect(Areas.areaPartGate(partSpace: X.personal, held: true) == .ready)
        #expect(Areas.areaPartGate(partSpace: X.personal, read: true) == .ready)
        #expect(Areas.areaPartGate(partSpace: X.personal) == .loading)
        #expect(Areas.areaPartGate(partSpace: nil, held: true, read: true) == .unavailable)
        #expect(Areas.areaPartGate(partSpace: X.group, read: true) == .unavailable)
        #expect(Areas.areaPartGate(partSpace: X.theirs, read: true) == .ready)
        #expect(AreaPartGate.allCases.map(\.hold) == [nil, .loading, .unavailable])
    }

    // MARK: 5.4.10 The part record and the sweep

    @Test func thePartRecord() throws {
        let (run, pulse) = (X.run.uri, X.pulse.uri)
        func part(_ members: [String]?, _ now: Date, prior: JSONObject? = nil, folder: String? = X.folderURI) -> JSONObject? {
            Areas.folderPartFor(folderURI: folder, members: members, now: now, prior: prior)
        }
        func record(_ members: [String], created: String, updated: String) -> JSONObject {
            ["$type": "to.atpota.tracker.folderPart", "folder": .string(X.folderURI), "members": .array(members.map(JSONValue.string)),
             "createdAt": .string(created), "updatedAt": .string(updated)]
        }
        let first = try #require(part([pulse, run, X.crew.uri, X.ch, pulse], X.now))
        #expect(first == record([pulse, run, X.ch], created: X.nowISO, updated: X.nowISO))
        #expect(part([run, pulse], X.later, prior: first) == record([run, pulse], created: X.nowISO, updated: X.laterISO))
        #expect(part([run, X.ch], X.now) == nil)
        #expect(part([pulse], X.now, folder: X.descriptor.uri) == nil)
        #expect(part([X.theirRecord], X.now) == nil)
        let parsed = try #require(JSDate.parse("2026-11-03T09:30:00Z", cal: StoreVectors.london))
        #expect(part([pulse], parsed)?["createdAt"] == .string(X.nowISO))
        #expect(part([pulse], X.later, prior: ["createdAt": ""]) == record([pulse], created: X.laterISO, updated: X.laterISO))
        #expect(part([pulse], X.later, prior: ["createdAt": "yesterday"]) == record([pulse], created: "yesterday", updated: X.laterISO))
        #expect(part([pulse, "", run], X.now)?["members"] == [.string(pulse), .string(run)])
        #expect(part([X.crew.uri], X.now) == nil && part(nil, X.now) == nil && part([pulse], X.now, folder: nil) == nil)
        #expect(part([pulse], X.now, folder: X.pub(.folder, "3kfold", X.them)) == nil)
    }

    @Test func theSweep() {
        let a = X.folder([]), b = X.folder([], "3kb")
        let parts = [
            X.partRow([X.pulse.uri]), X.partRow([X.vo2.uri], folder: b.uri, "3kb"),
            X.partRow([X.vo2.uri], folder: X.pub(.folder, "3kgonef"), "3kgonef"),
        ]
        func gone(_ folders: [FolderRef]?, _ did: String? = nil, _ list: [FolderPartRef]? = parts) -> [String] {
            Areas.partsOfGoneFolders(list, folders: folders, did: did).map(\.rkey)
        }
        #expect(gone([a, b], X.me) == ["3kgonef"])
        #expect(gone([a]) == ["3kb", "3kgonef"])
        #expect(gone([a, b], X.them).isEmpty)
        #expect(gone([]) == ["3kfold", "3kb", "3kgonef"])
        #expect(gone([a], nil, [X.partRow([], folder: b.uri, "3kb", in: X.group)]).isEmpty)
        let junk = FolderPartRef(uri: "", rkey: "x", collection: TrackerCollection.folderPart.nsid, value: ["folder": "junk", "members": []])
        #expect(gone([a], nil, [junk]).isEmpty && gone(nil, nil, nil).isEmpty)
    }

    // MARK: 5.4.11 Words

    private func model(_ kinds: [AreaMemberKind], unavailable: [String] = []) -> AreaMembers {
        AreaMembers(members: kinds.enumerated().map { AreaMember(uri: "u\($0)", kind: $1, record: nil, isPrivate: false) },
                    unavailable: unavailable)
    }

    @Test func theHeadsReading() {
        #expect(Areas.areaReading(model([.tracker, .tracker, .project, .tracker, .tracker, .challenge])) == "5 trackers and 1 challenge")
        #expect(Areas.areaReading(model([.tracker])) == "1 tracker" && Areas.areaReading(model([.project])) == "1 tracker")
        #expect(Areas.areaReading(model([.tracker, .tracker])) == "2 trackers")
        #expect(Areas.areaReading(model([.challenge, .challenge])) == "2 challenges")
        #expect(Areas.areaReading(model([.tracker, .challenge, .challenge])) == "1 tracker and 2 challenges")
        #expect(Areas.areaReading(model([])) == "No trackers yet" && Areas.areaReading(nil) == "No trackers yet")
        #expect(Areas.areaReading(model([], unavailable: ["x"])) == "")
        #expect(Areas.areaReading(model([.tracker], unavailable: ["x"])) == "1 tracker")
    }

    @Test func countedPrivateWords() {
        #expect(Areas.areaPrivateWords(0) == "" && Areas.areaPrivateWords(-1) == "")
        #expect(Areas.areaPrivateWords(1) == "1 private tracker isn’t available here.")
        #expect(Areas.areaPrivateWords(2) == "2 private trackers aren’t available here.")
        #expect(Areas.areaPrivateWords(1, .loading) == "1 private tracker hasn’t loaded yet.")
        #expect(Areas.areaPrivateWords(3, .loading) == "3 private trackers haven’t loaded yet.")
        #expect(Areas.areaPrivateWords(11, .loading) == "11 private trackers haven’t loaded yet.")
    }

    @Test func theLockLine() {
        let name = "The area’s name is in the public record.", both = "The area’s name and description are in the public record."
        let line: ([String?]) -> String = { Areas.privateMembersLine($0) }
        #expect(line(["Resting pulse"]) == "Resting pulse is kept in your private space. \(name)")
        #expect(line(["Resting pulse", "VO2 max"]) == "Resting pulse and VO2 max are kept in your private space. \(name)")
        #expect(line(["A", "B", "C", "D", "E"]) == "A, B, C and 2 more are kept in your private space. \(name)")
        #expect(line(["A", "B", "C", "D"]) == "A, B, C and 1 more are kept in your private space. \(name)")
        #expect(Areas.privateMembersLine(["Resting pulse"], description: true) == "Resting pulse is kept in your private space. \(both)")
        #expect(Areas.privateMembersLine(["A", "B"], description: true) == "A and B are kept in your private space. \(both)")
        #expect(line([]) == "" && line(["", nil]) == "")
        #expect(line([" A ", "", nil, "B"]) == "A and B are kept in your private space. \(name)")
    }

    @Test func whatWasntSaved() {
        let loading = "kept in your private space, which hasn’t loaded yet."
        let unavailable = "kept in your private space, which isn’t available here."
        #expect(Areas.privateUnsavedWords(["Resting pulse"], .loading) == "Resting pulse wasn’t saved in the area: it’s \(loading)")
        #expect(Areas.privateUnsavedWords(["Resting pulse"]) == "Resting pulse wasn’t saved in the area: it’s \(unavailable)")
        #expect(Areas.privateUnsavedWords(["A", "B"]) == "A and B weren’t saved in the area: they’re \(unavailable)")
        #expect(Areas.privateUnsavedWords([], .loading) == "A private tracker wasn’t saved in the area: it’s \(loading)")
        #expect(Areas.privateUnsavedWords([]) == "A private tracker wasn’t saved in the area: it’s \(unavailable)")
        #expect(Areas.privateUnsavedWords([""]) == "A private tracker wasn’t saved in the area: it’s \(unavailable)")
        #expect(Areas.privateUnsavedWords(["A", "B", "C", "D", "E"], .loading)
            == "A, B, C and 2 more weren’t saved in the area: they’re \(loading)")
        #expect(Areas.privateUnsavedWords([" A ", " "], .loading) == "A wasn’t saved in the area: it’s \(loading)")
    }
}
