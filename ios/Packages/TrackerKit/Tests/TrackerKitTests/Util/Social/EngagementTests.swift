import Foundation
import Testing
import TrackerKit

/// 06 §5.4: the engagement gate (`Util/Social/Engagement.swift`), with
/// check-social-models' and check-moderation's rows, then every row of
/// `js-challenges-engagement.json`.
@Suite struct EngagementTests {
    private typealias X = JSChallengesFixture
    private typealias F = JSAnalyticsFixture

    /// The list 06 §5.4 runs each reader over: the five, an unknown mode and none.
    private static let modes: [String?] = ["everyone", "followers", "following", "mutuals", "nobody", "bogus", nil]
    private static let entry = "at://did:plc:alex/to.atpota.tracker.entry/r2"

    private static func like(_ subject: String?) -> LikeRef {
        RepoRecord(uri: "at://did:plc:alex/to.atpota.tracker.like/l", rkey: "l", collection: TrackerCollection.like.nsid,
                   value: subject.map { ["subject": .string($0)] } ?? [:])
    }

    // MARK: - 06 §5.4

    @Test func theTruthTableHasFortyNineCells() {
        let cols: [(Bool?, Bool?)] = [(true, true), (true, false), (false, true), (false, false), (true, nil), (nil, true), (nil, nil)]
        let want: [[Bool]] = [
            [true, true, true, true, true, true, true],
            [true, true, false, false, true, false, false],
            [true, false, true, false, false, true, false],
            [true, false, false, false, false, false, false],
            [false, false, false, false, false, false, false],
            [true, true, true, true, true, true, true],
            [true, true, true, true, true, true, true],
        ]
        for (row, mode) in Self.modes.enumerated() {
            let got = cols.map { vfo, ofv in
                Engagement.canEngage(ownerDid: "did:o", viewerDid: "did:v", mode: mode,
                                     rel: Relationship(viewerFollowsOwner: vfo, ownerFollowsViewer: ofv))
            }
            #expect(got == want[row], "\(mode ?? "nil")")
        }
    }

    @Test func theGateWithNoEdgesSignedOutAndAsTheOwner() {
        let gate = { (owner: String?, viewer: String?, rel: Relationship?) in
            Self.modes.map { Engagement.canEngage(ownerDid: owner, viewerDid: viewer, mode: $0, rel: rel) }
        }
        #expect(gate("did:o", "did:v", nil) == [true, false, false, false, false, true, true])
        let every = Relationship(viewerFollowsOwner: true, ownerFollowsViewer: true)
        // Signed out: no mode passes, unknown and missing included, every edge true or not.
        for viewer in [nil, ""] as [String?] {
            #expect(gate("did:o", viewer, nil) == Array(repeating: false, count: 7))
            #expect(gate("did:o", viewer, every) == Array(repeating: false, count: 7))
        }
        #expect(gate(nil, nil, nil) == Array(repeating: false, count: 7), "never \"the owner always can\"")
        #expect(gate(nil, nil, every) == Array(repeating: false, count: 7))
        #expect(gate("did:v", "did:v", nil) == Array(repeating: true, count: 7), "the owner always can, nobody included")
        #expect(gate(nil, "did:v", nil) == [true, false, false, false, false, true, true], "no owner: as the table")
    }

    @Test func theEdgesEachModeNeeds() {
        #expect(Self.modes.map(Engagement.needsViewerEdge) == [false, true, false, true, false, false, false])
        #expect(Self.modes.map(Engagement.needsOwnerEdge) == [false, false, true, true, false, false, false])
    }

    @Test func theTwoWaitingTables() {
        #expect(Engagement.followsUnknown[.failed] == "Likes and replies wait for who you follow, which couldn’t be loaded.")
        #expect(Engagement.followsUnknown[.offline] == "Likes and replies wait for who you follow, which loads when you’re back online.")
        #expect(Engagement.followsUnknown[.wait] == nil)
        #expect(Engagement.followsUnknown[.known] == nil)
        #expect(Engagement.followWaits[.failed] == "Who you follow couldn’t be loaded.")
        #expect(Engagement.followWaits[.offline] == "Who you follow loads when you’re back online.")
        #expect(Engagement.followWaits[.wait] == nil)
        #expect(Engagement.followWaits[.known] == nil)
    }

    @Test func blockedReasonsAndLabels() {
        #expect(Self.modes.map(Engagement.blockedReason) == [
            "", "Only followers can respond here.", "Only people the owner follows can respond here.", "Only mutuals can respond here.",
            "Responses are turned off here.", "", "",
        ])
        #expect(Self.modes.map { Engagement.label($0) } == ["Everyone", "Followers", "People you follow", "Mutuals", "No one", "Everyone", "Everyone"])
        #expect(Engagement.allCases.map(\.label) == ["Everyone", "Followers", "People you follow", "Mutuals", "No one"])
    }

    @Test func theEffectiveModeAndTheModeSaved() {
        #expect(Engagement.effective(raw: nil) == .everyone)
        #expect(Engagement.effective(raw: "mutuals") == .mutuals)
        #expect(Engagement.effective(raw: "nope") == .everyone)
        #expect(Engagement.toSave("followers") == .followers)
        for raw in ["", nil, "whatever"] as [String?] { #expect(Engagement.toSave(raw) == .everyone) }
        #expect(Engagement.default == .everyone)
    }

    @Test func thePickerMarksTheDefault() {
        #expect(Engagement.pickerOptions(default: "followers").map(\.label)
            == ["Everyone", "Followers · your default", "People you follow", "Mutuals", "No one"])
        #expect(Engagement.pickerOptions(default: "followers").map(\.value) == [.everyone, .followers, .following, .mutuals, .nobody])
        #expect(Engagement.pickerOptions(default: nil).first?.label == "Everyone · your default")
        #expect(Engagement.pickerOptions(default: "bogus").filter { $0.label.contains("your default") }.count == 1)
    }

    @Test func theWordsSayReplyNeverComment() {
        for option in Engagement.options {
            #expect(!"\(option.label) \(option.help)".lowercased().contains("comment"), "\(option.value)")
        }
        let help = Dictionary(uniqueKeysWithValues: Engagement.options.map { ($0.value, $0.help) })
        #expect(help[.everyone]?.contains("reply") == true)
        #expect(help[.nobody]?.contains("new") == true)
        #expect(help[.nobody]?.lowercased().contains("entirely") == false)
    }

    @Test func aLikeCountFoldsInYourOwnTap() {
        let mine = [Self.like(Self.entry)]
        func count(_ likeCount: Int?, _ byMe: Bool?, _ likes: [LikeRef], uri: String? = EngagementTests.entry, known: Bool = true,
                   unliked: Set<String>? = nil) -> LikeCount {
            Engagement.likeCountWithLocal(likeCount: likeCount, likedByMe: byMe, uri: uri, likes: likes, known: known, unliked: unliked)
        }
        #expect(count(2, false, mine) == LikeCount(liked: true, count: 3), "a fresh like counts at once")
        #expect(count(3, true, mine) == LikeCount(liked: true, count: 3), "an indexed like counts once")
        #expect(count(3, true, []) == LikeCount(liked: false, count: 2), "a fresh unlike takes it back")
        #expect(count(0, true, []) == LikeCount(liked: false, count: 0), "never below 0")
        #expect(count(1, nil, mine) == LikeCount(liked: true, count: 2), "a separate subject URI (the thread)")
        #expect(count(nil, nil, [], uri: nil) == LikeCount(liked: false, count: 0), "nothing")
        // Before the store has read your likes the AppView's stands, until you take it back.
        #expect(count(3, true, [], known: false) == LikeCount(liked: true, count: 3))
        #expect(count(3, true, [], known: false, unliked: [Self.entry]) == LikeCount(liked: false, count: 2))
        #expect(count(3, true, mine, known: false, unliked: [Self.entry]) == LikeCount(liked: true, count: 3))
        #expect(count(3, false, [], known: false) == LikeCount(liked: false, count: 3))
        #expect(count(3, true, [], uri: nil, known: false) == LikeCount(liked: false, count: 2), "no uri at all")
        #expect(count(3, true, [], uri: Self.entry, known: false) == LikeCount(liked: true, count: 3))
    }

    @Test func anUnlikeIsTheURIByCodeUnit() {
        // "é" and "e" + U+0301 are one string to Swift's `Set`; JS's `Set#has` tells them apart.
        let precomposed = "at://did:plc:alex/to.atpota.tracker.entry/caf\u{e9}"
        let decomposed = "at://did:plc:alex/to.atpota.tracker.entry/cafe\u{301}"
        let r = Engagement.likeCountWithLocal(likeCount: 3, likedByMe: true, uri: precomposed, likes: [], known: false, unliked: [decomposed])
        #expect(r == LikeCount(liked: true, count: 3))
        #expect(Engagement.likeCountWithLocal(likeCount: Int.max, likedByMe: false, uri: precomposed, likes: [Self.like(precomposed)]).count == .max)
    }

    // MARK: - js-challenges-engagement.json

    @Test func everyRowAsTheJSAnswers() throws {
        let fixture = try X.load("js-challenges-engagement")
        var rows = Mismatches()

        for row in try F.rows(fixture["modes"]) {
            let m = X.text(row["m"])
            let name = "mode \(m.map { "\"\($0)\"" } ?? "null")"
            rows.checkText(Engagement.label(m), try F.string(row["label"]), "\(name) label")
            rows.checkText(Engagement.toSave(m).rawValue, try F.string(row["save"]), "\(name) save")
            rows.check(Engagement.needsOwnerEdge(m), try F.bool(row["ownerEdge"]), "\(name) ownerEdge")
            rows.check(Engagement.needsViewerEdge(m), try F.bool(row["viewerEdge"]), "\(name) viewerEdge")
            rows.checkText(Engagement.blockedReason(m), try F.string(row["reason"]), "\(name) reason")
            let picker = Engagement.pickerOptions(default: m).map { "\($0.value.rawValue)=\($0.label)" }
            rows.checkLines(picker, try F.lists(row["picker"]).map { "\(try F.string($0[0]))=\(try F.string($0[1]))" }, "\(name) picker")
        }
        for row in try F.rows(fixture["effective"]) {
            let raw = X.text(row["v"]) ?? X.text(row["i"])
            rows.checkText(Engagement.effective(raw: raw).rawValue, try F.string(row["r"]), "effective \(row)")
        }
        let options = try F.rows(fixture["options"])
        rows.checkLines(Engagement.options.map { "\($0.value.rawValue)|\($0.label)|\($0.help)" },
                        try options.map { "\(try F.string($0["value"]))|\(try F.string($0["label"]))|\(try F.string($0["help"]))" }, "options")
        let tables = try F.object(fixture["tables"])
        for (name, table) in [("followsUnknown", Engagement.followsUnknown), ("followWaits", Engagement.followWaits)] {
            let want = try F.object(tables[name])
            for state in OwnRecordsState.allCases {
                rows.checkText(table[state], want[state.rawValue]?.stringValue, "\(name)[\(state)]")
            }
        }

        // The 49 cells.
        let tableModes = try F.list(fixture["tableModes"]).map { $0.stringValue }
        let cols = try F.lists(fixture["cols"])
        for (i, cells) in try F.lists(fixture["table"]).enumerated() {
            for (j, cell) in cells.enumerated() {
                let rel = Relationship(viewerFollowsOwner: cols[j][0].boolValue, ownerFollowsViewer: cols[j][1].boolValue)
                rows.check(Engagement.canEngage(ownerDid: "did:o", viewerDid: "did:v", mode: tableModes[i], rel: rel), try F.bool(cell),
                           "table \(tableModes[i] ?? "null") \(cols[j])")
            }
        }

        // canEngage over owners, viewers, modes and edges.
        let owners = try F.list(fixture["owners"]).map(\.stringValue)
        let viewers = try F.list(fixture["viewers"]).map(\.stringValue)
        let modes = try F.list(fixture["gateModes"]).map(\.stringValue)
        let rels: [Relationship?] = try F.list(fixture["rels"]).map { value in
            value.objectValue.map { Relationship(viewerFollowsOwner: $0["viewerFollowsOwner"]?.boolValue, ownerFollowsViewer: $0["ownerFollowsViewer"]?.boolValue) }
        }
        for cells in try F.lists(fixture["gate"]) {
            let (o, v, m, r) = (try F.int(cells[0]), try F.int(cells[1]), try F.int(cells[2]), try F.int(cells[3]))
            rows.check(Engagement.canEngage(ownerDid: owners[o], viewerDid: viewers[v], mode: modes[m], rel: rels[r]), try F.bool(cells[4]),
                       "gate \(owners[o] ?? "null") \(viewers[v] ?? "null") \(modes[m] ?? "null") \(String(describing: rels[r]))")
        }

        // likeCountWithLocal.
        for row in try F.rows(fixture["likes"]) {
            let item = row["item"]?.objectValue
            // The JS's default `uri = item?.uri` stands where the call left it out.
            let uri = row.keys.contains("uri") ? X.text(row["uri"]) : X.text(item?["uri"])
            let likes = try F.list(row["likes"]).map { Self.like($0.stringValue) }
            let unliked = row["unliked"]?.arrayValue.map { Set($0.compactMap(\.stringValue)) }
            let got = Engagement.likeCountWithLocal(likeCount: item?["likeCount"]?.intValue, likedByMe: item?["likedByMe"]?.boolValue, uri: uri,
                                                    likes: likes, known: row["known"]?.boolValue ?? true, unliked: unliked)
            let want = try F.object(row["r"])
            rows.check("\(got.liked) \(got.count)", "\(try F.bool(want["liked"])) \(try F.int(want["count"]))", "likes \(row)")
        }
        rows.report("js-challenges-engagement")
        X.note("engagement", rows)
    }
}
