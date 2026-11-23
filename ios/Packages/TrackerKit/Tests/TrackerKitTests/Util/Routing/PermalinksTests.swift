import Foundation
import Testing
import TrackerKit

/// 06 §5.18 (check-tracker-models "permalinks", check-shell's isFlowPath,
/// check-friends' profile tabs), then every row of
/// `js-links-permalinks.json`.
@Suite struct PermalinksTests {
    private static let number = TrackerCollection.number.nsid
    private static let time = TrackerCollection.time.nsid
    private static let list = TrackerCollection.list.nsid
    private static let me = "did:plc:me"

    private static let runUri = "at://did:plc:test/\(number)/run"
    private static let spaceUri = "at://did:plc:auth/space/to.atpota.tracker.space.group/3kx/did:plc:me/\(time)/3ky"
    private static let group = SpaceAddress(authority: "did:plc:auth", type: "to.atpota.tracker.space.group", skey: "3kx")

    // MARK: 06 §5.18

    @Test func recordPaths() {
        #expect(Permalinks.recordPath(forUri: Self.runUri) == "/profile/did:plc:test/to.atpota.tracker.number/run")
        #expect(Permalinks.recordPath(forUri: Self.spaceUri) == "/space/did:plc:auth/to.atpota.tracker.space.group/3kx/did:plc:me/to.atpota.tracker.time/3ky")
        #expect(Permalinks.recordPath(forUri: Self.runUri, suffix: "edit/goal") == "/profile/did:plc:test/to.atpota.tracker.number/run/edit/goal")
        #expect(Permalinks.recordPath(forUri: Self.runUri, suffix: "") == "/profile/did:plc:test/to.atpota.tracker.number/run")
        #expect(Permalinks.recordPath(forUri: Self.spaceUri, suffix: "history") == "/space/did:plc:auth/to.atpota.tracker.space.group/3kx/did:plc:me/to.atpota.tracker.time/3ky/history")
        // A bare space URI is no record's.
        #expect(Permalinks.recordPath(forUri: "at://did:plc:me/space/to.atpota.tracker.personal/self") == nil)
        #expect(Permalinks.recordPath(forUri: nil) == nil)
        #expect(Permalinks.recordPath(forUri: "not-a-uri", suffix: "history") == nil)
    }

    @Test func recordUris() {
        #expect(Permalinks.recordUri(actor: Self.me, nsid: Self.time, rkey: "3ky", space: Self.group) == Self.spaceUri)
        #expect(Permalinks.recordUri(actor: "did:a", nsid: "n", rkey: "r") == "at://did:a/n/r")
        #expect(Permalinks.recordUri(actor: "did:a", nsid: "n", rkey: "r", space: SpaceAddress(authority: "did:b", type: "t", skey: "k")) == "at://did:b/space/t/k/did:a/n/r")
        // With no space named it is the public form, whatever the parts are.
        #expect(Permalinks.recordUri(actor: "did:a", nsid: "n", rkey: "r", space: nil) == "at://did:a/n/r")
        #expect(Permalinks.recordUri(actor: "", nsid: "", rkey: "") == "at:////")
        // In a space an empty part is no URI (the JS answers null).
        #expect(Permalinks.recordUri(actor: "did:a", nsid: "n", rkey: "r", space: SpaceAddress(authority: "", type: "t", skey: "k")) == nil)
        #expect(Permalinks.recordUri(actor: "did:a", nsid: "n", rkey: "", space: SpaceAddress(authority: "did:b", type: "t", skey: "k")) == nil)
        // What recordUri makes, splitAtUri reads back.
        #expect(Permalinks.splitAtUri(Permalinks.recordUri(actor: Self.me, nsid: Self.time, rkey: "3ky", space: Self.group))
            == SplitURI(did: Self.me, collection: Self.time, rkey: "3ky", space: Self.group))
    }

    @Test func parseRecordRouteTable() {
        let auth = SpaceAddress(authority: "did:plc:auth", type: "t", skey: "3kx")
        let plain = SpaceAddress(authority: "a", type: "t", skey: "k")
        func record(_ nsid: String, _ rkey: String, suffix: String? = nil) -> RecordRoute {
            .record(actor: Self.me, nsid: nsid, rkey: rkey, space: nil, suffix: suffix)
        }
        let rows: [(path: String?, route: RecordRoute?)] = [
            ("/profile/did:plc:me", .profile(actor: Self.me, tab: nil)),
            ("/profile/alice.bsky.social/activity", .profile(actor: "alice.bsky.social", tab: "activity")),
            ("/profile/did:plc:me/nsid", .profile(actor: Self.me, tab: nil)),
            ("/profile/did:plc:me/to.atpota.tracker.number/run", record(Self.number, "run")),
            ("/profile/did:plc:me/to.atpota.tracker.number/run/history", record(Self.number, "run", suffix: "history")),
            ("/profile/did:plc:me/to.atpota.tracker.list/x/log", record(Self.list, "x", suffix: "log")),
            ("/profile/did:plc:me/to.atpota.tracker.number/run/edit/goal", .recordEdit(actor: Self.me, nsid: Self.number, rkey: "run", space: nil, section: "goal")),
            ("/space/did:plc:auth/t/3kx/did:plc:me/to.atpota.tracker.time/3ky/edit/categories",
             .recordEdit(actor: Self.me, nsid: Self.time, rkey: "3ky", space: auth, section: "categories")),
            ("/space/a%3Ab/t/k/d/n/r/log", .record(actor: "d", nsid: "n", rkey: "r", space: SpaceAddress(authority: "a:b", type: "t", skey: "k"), suffix: "log")),
            ("/space/did:plc:auth/t/3kx/did:plc:me/to.atpota.tracker.time", nil),
            ("/profile/edit", nil),
            ("/trackers", nil),
            ("", nil),
            (nil, nil),
            ("/profile/a%40b/trackers", .profile(actor: "a@b", tab: "trackers")),
            ("/profile/did:plc:me/followers/", .profile(actor: Self.me, tab: "followers")),
            ("//profile//did:plc:me//", .profile(actor: Self.me, tab: nil)),
            ("/profile/did:plc:me/to.atpota.tracker.number/run/weird", record(Self.number, "run", suffix: "weird")),
            ("/profile/did:plc:me/to.atpota.tracker.number/run/edit", .recordEdit(actor: Self.me, nsid: Self.number, rkey: "run", space: nil, section: nil)),
            ("/space/a/t/k/d/n/r/history", .record(actor: "d", nsid: "n", rkey: "r", space: plain, suffix: "history")),
            ("/space/a/t/k/d/n/r/edit", .recordEdit(actor: "d", nsid: "n", rkey: "r", space: plain, section: nil)),
            ("/profile", nil),
            // Tabs are matched as written.
            ("/profile/did:x/Trackers", .profile(actor: "did:x", tab: nil)),
            // Your profile's editor, in any case and escaped: never someone called Edit.
            ("/profile/Edit", nil),
            ("/profile/EDIT/", nil),
            ("/profile/%45dit", nil),
            ("/profile/%65dit", nil),
            // The actor test comes first.
            ("/profile/edit/followers", nil),
            // A malformed escape names nothing, and nothing throws.
            ("/profile/%E0%A4%A", nil),
            ("/profile/%E0%A4%A/to.atpota.tracker.number/r1", nil),
            ("/profile/%E0%A4%A/to.atpota.tracker.number/r1/edit", nil),
            ("/space/%E0%A4%A/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.number/r2", nil),
            ("/space/did:plc:me/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.number/r2/%E0%A4%A", nil),
            // Under /profile the record key is not decoded.
            ("/profile/did:plc:me/to.atpota.tracker.number/r%E0%A4%A", record(Self.number, "r%E0%A4%A")),
        ]
        for row in rows {
            #expect(Permalinks.parseRecordRoute(row.path) == row.route, "parseRecordRoute(\(row.path.map { "\"\($0)\"" } ?? "nil"))")
        }
    }

    @Test func theRoutesKnowEveryProfileTab() {
        // check-friends: the profile's three views and its two lists of people, then the names older links used.
        #expect(Permalinks.profileTabs == ["trackers", "check-ins", "badges", "followers", "following", "activity", "people", "checkins"])
        for tab in Permalinks.profileTabs {
            #expect(Permalinks.parseRecordRoute("/profile/did:plc:mira/\(tab)") == .profile(actor: "did:plc:mira", tab: tab))
        }
    }

    @Test func splitAtUriVectors() {
        #expect(Permalinks.splitAtUri(Self.runUri) == SplitURI(did: "did:plc:test", collection: Self.number, rkey: "run", space: nil))
        #expect(Permalinks.splitAtUri(Self.spaceUri) == SplitURI(did: Self.me, collection: Self.time, rkey: "3ky", space: Self.group))
        for uri in ["not-a-uri", "", nil, "at://did:plc:x/only-two"] {
            #expect(Permalinks.splitAtUri(uri) == nil, "splitAtUri(\(uri.map { "\"\($0)\"" } ?? "nil"))")
        }
        // A space with no record in it, and a public URI with a part too many.
        #expect(Permalinks.splitAtUri("at://did:plc:me/space/to.atpota.tracker.personal/self") == nil)
        #expect(Permalinks.splitAtUri("at://a/b/c/d") == nil)
    }

    @Test func composerForCollection() {
        let nsids = [TrackerCollection.dataset.nsid, Self.time, TrackerCollection.game.nsid, Self.list, Self.number, TrackerCollection.project.nsid, "x"]
        #expect(nsids.map { Permalinks.composer(forCollection: $0) } == [.formComposer, .timeEntry, .scorecard, .logComposer, nil, nil, nil])
        #expect(Permalinks.composer(forCollection: nil) == nil)
        #expect(ComposerKind.allRawValues == ["formComposer", "timeEntry", "scorecard", "logComposer"])
    }

    @Test func isFlowPathVectors() {
        let did = Self.me
        let flows = [
            "/check-in/evening", "/check-in/evening/", "/check-in/evening/done", "/check-ins/morning", "/check-ins/new", "/trackers/new", "/trackers/new/",
            "/trackers/new/goal", "/trackers/new/2", "/profile/edit", "/friends/groups/new", "/friends/groups/new-group",
            "/profile/\(did)/to.atpota.tracker.number/run/edit", "/profile/\(did)/to.atpota.tracker.number/run/edit/goal",
            "/space/did:plc:auth/t/3kx/did:plc:me/to.atpota.tracker.time/3ky/edit",
            // Your profile's editor, with slashes to spare, in any case and escaped.
            "/profile/edit/", "//profile/edit", "/profile/Edit", "/profile/EDIT/", "/profile/%45dit", "/profile/%65DIT", "/profile/%65dit",
        ]
        for path in flows {
            #expect(Permalinks.isFlowPath(path), "\(path) is a flow")
        }
        let others: [String?] = [
            "/check-in/evening/other", "/check-in", "/check-ins", "/trackers", "/trackers/board", "/", "/friends", "/profile",
            "/profile/\(did)/to.atpota.tracker.number/run", "/profile/\(did)/to.atpota.tracker.list/x/log", "/quick-log", "/compose", "/settings", nil,
            // A profile tab, not the editor; someone's record called edit; a malformed actor, and its settings.
            "/profile/edit/followers", "/profile/did:plc:me/edit", "/profile/%E0%A4%A", "/profile/%E0%A4%A/to.atpota.tracker.number/r1/edit",
        ]
        for path in others {
            #expect(!Permalinks.isFlowPath(path), "\(path ?? "nil") is not a flow")
        }
        // First run and an overlay holding a draft are flows wherever they show.
        #expect(Permalinks.isFlowPath("/", firstRun: true))
        #expect(Permalinks.isFlowPath("/friends", firstRun: true))
        #expect(Permalinks.isFlowPath("/", busy: true))
        #expect(Permalinks.isFlowPath("/friends/groups", busy: true))
        #expect(!Permalinks.isFlowPath("/friends/groups"))
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var tabs: [String]
        var split: [Split]
        var recordPath: [RecordPath]
        var uri: [Made]
        var route: [Route]
        var flow: [Flow]
        var composer: [Composer]

        struct Space: Decodable { var authority: String; var type: String; var skey: String }
        struct Parts: Decodable { var did: String; var collection: String; var rkey: String; var space: Space? }
        struct Split: Decodable { var uri: String?; var r: Parts? }
        struct Made: Decodable { var actor: String; var nsid: String; var rkey: String; var space: Space?; var r: String? }
        struct Route: Decodable { var p: String?; var r: Answer? }
        struct Answer: Decodable {
            var kind: String; var actor: String; var tab: String?; var nsid: String?; var rkey: String?
            var space: Space?; var suffix: String?; var section: String?
        }
        struct Flow: Decodable { var p: String?; var firstRun: Bool?; var busy: Bool?; var r: Bool }
        struct Composer: Decodable { var nsid: String?; var r: String? }

        /// `suffix` left out is the JS called with one argument; null is null.
        struct RecordPath: Decodable {
            var uri: String?
            var suffix: String?
            var hasSuffix: Bool
            var r: String?
            private enum Keys: String, CodingKey { case uri, suffix, r }

            init(from decoder: any Decoder) throws {
                let row = try decoder.container(keyedBy: Keys.self)
                uri = try row.decodeIfPresent(String.self, forKey: .uri)
                suffix = try row.decodeIfPresent(String.self, forKey: .suffix)
                hasSuffix = row.contains(.suffix)
                r = try row.decodeIfPresent(String.self, forKey: .r)
            }
        }
    }

    private static func fixture() throws -> Fixture {
        try JSLinksFixture.load("js-links-permalinks")
    }

    /// A string's code units, for a comparison as JS makes it: Swift's `==`
    /// calls "é" and "e" + U+0301 one string.
    private static func units(_ text: String?) -> [UInt8]? {
        text.map { Array($0.utf8) }
    }

    private static func units(_ space: SpaceAddress?) -> [[UInt8]]? {
        space.map { [Array($0.authority.utf8), Array($0.type.utf8), Array($0.skey.utf8)] }
    }

    private static func units(_ space: Fixture.Space?) -> [[UInt8]]? {
        space.map { [Array($0.authority.utf8), Array($0.type.utf8), Array($0.skey.utf8)] }
    }

    @Test func profileTabsAreTheWebs() throws {
        let fixture = try Self.fixture()
        #expect(Permalinks.profileTabs == Set(fixture.tabs))
        #expect(fixture.tabs.count == 8)
    }

    @Test func splitAtUriMatchesJS() throws {
        var rows = Mismatches()
        for row in try Self.fixture().split {
            let name = row.uri.map { String(reflecting: $0) } ?? "null"
            let got = Permalinks.splitAtUri(row.uri)
            rows.check(got != nil, row.r != nil, "splitAtUri(\(name)) is a record")
            rows.check(Self.units(got?.did), Self.units(row.r?.did), "did of \(name)")
            rows.check(Self.units(got?.collection), Self.units(row.r?.collection), "collection of \(name)")
            rows.check(Self.units(got?.rkey), Self.units(row.r?.rkey), "rkey of \(name)")
            rows.check(Self.units(got?.space), Self.units(row.r?.space), "space of \(name)")
        }
        rows.report("Permalinks.splitAtUri")
    }

    @Test func recordPathMatchesJS() throws {
        var rows = Mismatches()
        for row in try Self.fixture().recordPath {
            let got = row.hasSuffix ? Permalinks.recordPath(forUri: row.uri, suffix: row.suffix) : Permalinks.recordPath(forUri: row.uri)
            rows.checkText(got, row.r, "recordPathForUri(\(row.uri.map { String(reflecting: $0) } ?? "null"), \(row.suffix ?? "-"))")
        }
        rows.report("Permalinks.recordPath")
    }

    @Test func recordUriMatchesJS() throws {
        var rows = Mismatches()
        var refused = 0
        for row in try Self.fixture().uri {
            let name = "recordUri(\(row.actor), \(row.nsid), \(row.rkey), \(row.space.map { "\($0.authority)/\($0.type)/\($0.skey)" } ?? "-"))"
            if let space = row.space {
                let address = SpaceAddress(authority: space.authority, type: space.type, skey: space.skey)
                rows.checkText(Permalinks.recordUri(actor: row.actor, nsid: row.nsid, rkey: row.rkey, space: address), row.r, name)
                if row.r == nil { refused += 1 }
            } else {
                rows.checkText(Permalinks.recordUri(actor: row.actor, nsid: row.nsid, rkey: row.rkey), row.r, name)
                rows.checkText(Permalinks.recordUri(actor: row.actor, nsid: row.nsid, rkey: row.rkey, space: nil), row.r, "\(name), space nil")
            }
        }
        rows.report("Permalinks.recordUri")
        #expect(refused > 0, "no row leaves a part of a space record empty")
    }

    @Test func parseRecordRouteMatchesJS() throws {
        var rows = Mismatches()
        var kinds: [String: Int] = [:]
        for row in try Self.fixture().route {
            let name = "parseRecordRoute(\(row.p.map { String(reflecting: $0) } ?? "null"))"
            let got = Permalinks.parseRecordRoute(row.p)
            kinds[row.r?.kind ?? "none", default: 0] += 1
            switch got {
            case nil:
                rows.check("none", row.r?.kind ?? "none", name)
            case .profile(let actor, let tab)?:
                rows.check("profile", row.r?.kind ?? "none", name)
                rows.check([Self.units(actor), Self.units(tab)], [Self.units(row.r?.actor), Self.units(row.r?.tab)], "\(name) profile")
            case .record(let actor, let nsid, let rkey, let space, let suffix)?:
                rows.check("record", row.r?.kind ?? "none", name)
                rows.check([Self.units(actor), Self.units(nsid), Self.units(rkey), Self.units(suffix)],
                           [Self.units(row.r?.actor), Self.units(row.r?.nsid), Self.units(row.r?.rkey), Self.units(row.r?.suffix)], "\(name) record")
                rows.check(Self.units(space), Self.units(row.r?.space), "\(name) space")
            case .recordEdit(let actor, let nsid, let rkey, let space, let section)?:
                rows.check("record-edit", row.r?.kind ?? "none", name)
                rows.check([Self.units(actor), Self.units(nsid), Self.units(rkey), Self.units(section)],
                           [Self.units(row.r?.actor), Self.units(row.r?.nsid), Self.units(row.r?.rkey), Self.units(row.r?.section)], "\(name) settings")
                rows.check(Self.units(space), Self.units(row.r?.space), "\(name) space")
            }
        }
        rows.report("Permalinks.parseRecordRoute")
        // The draws reach every answer.
        for kind in ["none", "profile", "record", "record-edit"] {
            #expect(kinds[kind, default: 0] >= 25, "\(kind) rows")
        }
    }

    @Test func isFlowPathMatchesJS() throws {
        var rows = Mismatches()
        var flows = 0
        for row in try Self.fixture().flow {
            let got = Permalinks.isFlowPath(row.p, firstRun: row.firstRun ?? false, busy: row.busy ?? false)
            if row.r { flows += 1 }
            rows.check(got, row.r, "isFlowPath(\(row.p.map { String(reflecting: $0) } ?? "null"), firstRun \(row.firstRun ?? false), busy \(row.busy ?? false))")
        }
        rows.report("Permalinks.isFlowPath")
        #expect(flows >= 60, "the rows that are flows")
    }

    @Test func composerMatchesJS() throws {
        var rows = Mismatches()
        for row in try Self.fixture().composer {
            rows.check(Permalinks.composer(forCollection: row.nsid)?.rawValue, row.r, "composerForCollection(\(row.nsid.map { String(reflecting: $0) } ?? "null"))")
        }
        rows.report("Permalinks.composer")
    }
}

private extension ComposerKind {
    /// The four composers by name, as the JS answers them.
    static var allRawValues: [String] {
        [ComposerKind.formComposer, .timeEntry, .scorecard, .logComposer].map(\.rawValue)
    }
}
