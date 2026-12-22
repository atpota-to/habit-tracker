// Permalinks (docs/ios/port/06-utils-social.md §5.18;
// scripts/check-tracker-models.mjs, check-shell.mjs `permalinks · isFlowPath`,
// check-friends.mjs).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct PermalinksTests {
    private let ns = "to.atpota.tracker"
    private let run = "at://did:plc:test/to.atpota.tracker.number/run"
    private let inSpace = "at://did:plc:auth/space/to.atpota.tracker.space.group/3kx/did:plc:me/to.atpota.tracker.time/3ky"
    private let group = SpaceAddress(authority: "did:plc:auth", type: "to.atpota.tracker.space.group", skey: "3kx")

    // MARK: 5.18, URIs and paths

    @Test func recordPaths() {
        #expect(Permalinks.recordPath(forUri: run) == "/profile/did:plc:test/to.atpota.tracker.number/run")
        #expect(Permalinks.recordPath(forUri: inSpace)
            == "/space/did:plc:auth/to.atpota.tracker.space.group/3kx/did:plc:me/to.atpota.tracker.time/3ky")
        #expect(Permalinks.recordPath(forUri: run, suffix: "edit/goal")
            == "/profile/did:plc:test/to.atpota.tracker.number/run/edit/goal")
        #expect(Permalinks.recordPath(forUri: run, suffix: "") == "/profile/did:plc:test/to.atpota.tracker.number/run")
        #expect(Permalinks.recordPath(forUri: "at://did:plc:auth/space/to.atpota.tracker.space.group/3kx") == nil)
        #expect(Permalinks.recordPath(forUri: "nonsense") == nil)
        #expect(Permalinks.recordPath(forUri: nil) == nil)
    }

    @Test func recordUris() {
        #expect(Permalinks.recordUri(actor: "did:plc:me", nsid: "\(ns).time", rkey: "3ky", space: group) == inSpace)
        #expect(Permalinks.recordUri(actor: "did:a", nsid: "n", rkey: "r") == "at://did:a/n/r")
        #expect(Permalinks.recordUri(actor: "did:a", nsid: "n", rkey: "r",
                                     space: SpaceAddress(authority: "did:b", type: "t", skey: "k"))
            == "at://did:b/space/t/k/did:a/n/r")
    }

    @Test func splitsAnAtUri() {
        #expect(Permalinks.splitAtUri(run) == SplitURI(did: "did:plc:test", collection: "\(ns).number", rkey: "run"))
        #expect(Permalinks.splitAtUri(inSpace)
            == SplitURI(did: "did:plc:me", collection: "\(ns).time", rkey: "3ky", space: group))
        for bad in ["not-a-uri", "", nil, "at://did:plc:x/only-two", "at://did:plc:x/a/b/c", "at://did:plc:x//b"] {
            #expect(Permalinks.splitAtUri(bad) == nil, "\(bad ?? "nil")")
        }
    }

    // MARK: 5.18, parseRecordRoute's table

    @Test func parsesRecordRoutes() {
        let number = "\(ns).number", list = "\(ns).list", time = "\(ns).time"
        let t = SpaceAddress(authority: "did:plc:auth", type: "t", skey: "3kx")
        let atk = SpaceAddress(authority: "a", type: "t", skey: "k")
        let rows: [(String?, RecordRoute?)] = [
            ("/profile/did:plc:me", .profile(actor: "did:plc:me", tab: nil)),
            ("/profile/alice.bsky.social/activity", .profile(actor: "alice.bsky.social", tab: "activity")),
            ("/profile/did:plc:me/nsid", .profile(actor: "did:plc:me", tab: nil)),
            ("/profile/did:plc:me/\(number)/run", .record(actor: "did:plc:me", nsid: number, rkey: "run", space: nil, suffix: nil)),
            ("/profile/did:plc:me/\(number)/run/history",
             .record(actor: "did:plc:me", nsid: number, rkey: "run", space: nil, suffix: "history")),
            ("/profile/did:plc:me/\(list)/x/log", .record(actor: "did:plc:me", nsid: list, rkey: "x", space: nil, suffix: "log")),
            ("/profile/did:plc:me/\(number)/run/edit/goal",
             .recordEdit(actor: "did:plc:me", nsid: number, rkey: "run", space: nil, section: "goal")),
            ("/space/did:plc:auth/t/3kx/did:plc:me/\(time)/3ky/edit/categories",
             .recordEdit(actor: "did:plc:me", nsid: time, rkey: "3ky", space: t, section: "categories")),
            ("/space/a%3Ab/t/k/d/n/r/log",
             .record(actor: "d", nsid: "n", rkey: "r", space: SpaceAddress(authority: "a:b", type: "t", skey: "k"), suffix: "log")),
            ("/space/did:plc:auth/t/3kx/did:plc:me/\(time)", nil),
            ("/profile/edit", nil), ("/trackers", nil), ("", nil), (nil, nil),
            ("/profile/a%40b/trackers", .profile(actor: "a@b", tab: "trackers")),
            ("/profile/did:plc:me/followers/", .profile(actor: "did:plc:me", tab: "followers")),
            ("//profile//did:plc:me//", .profile(actor: "did:plc:me", tab: nil)),
            ("/profile/did:plc:me/\(number)/run/weird",
             .record(actor: "did:plc:me", nsid: number, rkey: "run", space: nil, suffix: "weird")),
            ("/profile/did:plc:me/\(number)/run/edit",
             .recordEdit(actor: "did:plc:me", nsid: number, rkey: "run", space: nil, section: nil)),
            ("/space/a/t/k/d/n/r/history", .record(actor: "d", nsid: "n", rkey: "r", space: atk, suffix: "history")),
            ("/space/a/t/k/d/n/r/edit", .recordEdit(actor: "d", nsid: "n", rkey: "r", space: atk, section: nil)),
            ("/profile", nil),
            ("/profile/did:x/Trackers", .profile(actor: "did:x", tab: nil)),
            ("/profile/Edit", nil), ("/profile/EDIT/", nil), ("/profile/%45dit", nil), ("/profile/%65dit", nil),
            ("/profile/edit/followers", nil),
            ("/profile/%E0%A4%A", nil), ("/profile/%E0%A4%A/\(number)/r1", nil), ("/profile/%E0%A4%A/\(number)/r1/edit", nil),
            ("/space/%E0%A4%A/\(ns).personal/self/did:plc:me/\(number)/r2", nil),
            ("/space/did:plc:me/\(ns).personal/self/did:plc:me/\(number)/r2/%E0%A4%A", nil),
            ("/profile/did:plc:me/\(number)/r%E0%A4%A",
             .record(actor: "did:plc:me", nsid: number, rkey: "r%E0%A4%A", space: nil, suffix: nil)),
        ]
        for (path, want) in rows { #expect(Permalinks.parseRecordRoute(path) == want, "\(path ?? "nil")") }
    }

    // MARK: 5.18, composer and isFlowPath

    @Test func composerForACollection() {
        let want: [(String, ComposerKind?)] = [
            ("\(ns).dataset", .formComposer), ("\(ns).time", .timeEntry), ("\(ns).game", .scorecard), ("\(ns).list", .logComposer),
            ("\(ns).number", nil), ("\(ns).project", nil), ("x", nil),
        ]
        for (nsid, kind) in want { #expect(Permalinks.composer(forCollection: nsid) == kind, "\(nsid)") }
        #expect(Permalinks.composer(forCollection: nil) == nil)
    }

    @Test func flowPaths() {
        let me = "did:plc:me", record = "/profile/did:plc:me/\(ns).number/run"
        for p in [
            "/check-in/evening", "/check-in/evening/", "/check-in/evening/done", "/check-ins/morning", "/check-ins/new",
            "/trackers/new", "/trackers/new/", "/trackers/new/goal", "/trackers/new/2", "/profile/edit", "/friends/groups/new",
            "/friends/groups/new-group", "\(record)/edit", "\(record)/edit/goal",
            "/space/did:plc:auth/t/3kx/\(me)/\(ns).time/3ky/edit",
            "/profile/edit/", "//profile/edit", "/profile/Edit", "/profile/EDIT/", "/profile/%45dit", "/profile/%65DIT",
            "/profile/%65dit",
        ] { #expect(Permalinks.isFlowPath(p), "\(p)") }
        for p in [
            "/check-in/evening/other", "/check-in", "/check-ins", "/trackers", "/trackers/board", "/", "/friends", "/profile", record,
            "/profile/\(me)/\(ns).list/x/log", "/quick-log", "/compose", "/settings", nil,
            "/profile/edit/followers", "/profile/\(me)/edit", "/profile/%E0%A4%A", "/profile/%E0%A4%A/\(ns).number/r1/edit",
            "/friends/groups",
        ] { #expect(!Permalinks.isFlowPath(p), "\(p ?? "nil")") }
        #expect(Permalinks.isFlowPath("/", firstRun: true))
        #expect(Permalinks.isFlowPath("/friends", firstRun: true))
        #expect(Permalinks.isFlowPath("/friends/groups", busy: true))
        #expect(Permalinks.isFlowPath("/", busy: true))
    }
}
