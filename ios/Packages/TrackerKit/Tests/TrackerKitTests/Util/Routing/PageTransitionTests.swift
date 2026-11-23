import Foundation
import Testing
import TrackerKit

/// check-shell's `pageTransition` group and 11 §2.18's vectors, then every
/// row of `js-shell-transitions.json`.
@Suite struct PageTransitionTests {
    private static let ns = trackerNS
    private static let me = RouteParser.Me(did: "did:plc:me")
    private static let run = Paths.trackerPath("at://did:plc:me/\(ns).number/run1")

    /// The web's name of a kind.
    private static func webName(_ kind: PageTransitionKind?) -> String? {
        switch kind {
        case .stepForward?: "step-forward"
        case .stepBack?: "step-back"
        case let kind?: kind.rawValue
        case nil: nil
        }
    }

    private static func action(_ name: String) -> NavAction? {
        switch name {
        case "PUSH": .push
        case "REPLACE": .replace
        case "POP": .pop
        default: nil
        }
    }

    @Test func whichWayARouteChangeMoves() {
        let run = Self.run
        let mira = "/profile/did:plc:mira/\(Self.ns).number/m1"
        let cases: [(String, String?, NavAction, PageTransitionKind?)] = [
            // Another place: from its own page or from deep in another.
            ("/", "/trackers", .push, .tab),
            ("/trackers", "/friends", .push, .tab),
            (run, "/profile", .push, .tab),
            ("/feed", "/friends", .replace, .tab),
            // Further in, and back out: by the history, or up to a page above.
            ("/trackers", run, .push, .forward),
            (run, "\(run)/history", .push, .forward),
            ("/profile", "/settings", .push, .forward),
            ("/settings", "/settings/blocked", .push, .forward),
            ("/friends", mira, .push, .forward),
            ("/profile/did:plc:mira", "/profile/did:plc:mira/followers", .push, .forward),
            ("\(run)/history", run, .push, .back),
            ("/settings", "/profile", .pop, .back),
            (run, "/trackers", .pop, .back),
            // A place's own page from deeper in it: back up (a tab tapped twice).
            (run, "/trackers", .push, .back),
            ("/friends/groups", "/friends", .push, .back),
            // Flows rise and fall; one flow to another is further in.
            ("/", "/check-in/evening", .push, .present),
            ("/trackers", "/trackers/new", .push, .present),
            ("/friends/groups", "/friends/groups/new", .push, .present),
            ("/check-in/evening", "/check-in/evening/done", .replace, .forward),
            ("/check-in/evening/done", "/", .push, .dismiss),
            ("/trackers/new/who", run, .replace, .dismiss),
            ("/trackers/new", "/trackers", .pop, .dismiss),
            // New tracker's steps, by their order; one page counts as after them.
            ("/trackers/new", "/trackers/new/details", .replace, .stepForward),
            ("/trackers/new/goal", "/trackers/new/details", .replace, .stepBack),
            ("/trackers/new/who", "/trackers/new/all", .replace, .stepForward),
            ("/trackers/new/all", "/trackers/new", .replace, .stepBack),
            // One screen: nothing moves.
            ("/trackers", "/trackers", .push, nil),
            ("/trackers?group=folder", "/trackers", .replace, nil),
            ("/trackers", "/trackers/board", .push, nil),
            ("/trackers/board", "/trackers", .pop, nil),
            ("/profile/did:plc:mira", "/profile/did:plc:mira/badges", .push, nil),
            ("/profile/did:plc:mira/check-ins", "/profile/did:plc:mira", .pop, nil),
            ("\(run)/edit", "\(run)/edit/goal", .replace, nil),
            // Nothing to go on.
            ("/trackers", nil, .push, nil),
        ]
        for (from, to, action, want) in cases {
            #expect(PageTransition.kind(from: from, to: to, action: action, me: Self.me) == want,
                    "\(from) → \(to ?? "nil") (\(action)): \(Self.webName(want) ?? "nil")")
        }
        #expect(PageTransition.kind(from: nil, to: "/trackers", action: .push, me: Self.me) == nil)
        // Your own profile is You: Trackers is another place.
        #expect(PageTransition.kind(from: "/profile/did:plc:me", to: "/trackers", action: .push, me: Self.me) == .tab)
        // Someone else's profile is in Friends: Friends is up.
        #expect(PageTransition.kind(from: "/profile/did:plc:mira", to: "/friends", action: .push, me: Self.me) == .back)
        // One tracker's settings sections are one screen; another tracker's are not.
        let other = Paths.trackerPath("at://did:plc:me/\(Self.ns).number/run2")
        #expect(PageTransition.sameScreen("\(run)/edit", "\(run)/edit/details"))
        #expect(!PageTransition.sameScreen("\(run)/edit", "\(other)/edit"))
    }

    /// 11 §2.18's vectors, for me = did:plc:me / me.test.
    @Test func vectorsOfTheSpec() {
        let me = RouteParser.Me(did: "did:plc:me", handle: "me.test")
        let run = Self.run
        let rows: [(String, String, NavAction, PageTransitionKind?)] = [
            ("/trackers", run, .push, .forward),
            (run, "/trackers", .pop, .back),
            ("/", "/trackers", .push, .tab),
            ("\(run)/history", "/trackers", .push, .back),
            ("/", "/check-in/ev", .push, .present),
            ("/check-in/ev", "/check-in/ev/done", .replace, .forward),
            ("/check-in/ev/done", "/", .push, .dismiss),
            ("/trackers/new", "/trackers/new/details", .push, .stepForward),
            ("/trackers/new/goal", "/trackers/new/details", .pop, .stepBack),
            ("/trackers", "/trackers/board", .push, nil),
            ("/profile/mira.test", "/profile/mira.test/badges", .replace, nil),
            ("/profile/mira.test", "/profile/mira.test/followers", .push, .forward),
            ("\(run)/history", run, .push, .back),
            ("\(run)/edit", "\(run)/edit/goal", .push, nil),
            ("/settings", "/profile", .push, .back),
        ]
        for (from, to, action, want) in rows {
            #expect(PageTransition.kind(from: from, to: to, action: action, me: me) == want, "\(from) → \(to) (\(action)): \(Self.webName(want) ?? "nil")")
        }
    }

    @Test func theKindsAndTheLists() {
        #expect([PageTransitionKind.forward, .back, .tab, .present, .dismiss, .stepForward, .stepBack].map(\.rawValue)
            == ["forward", "back", "tab", "present", "dismiss", "stepForward", "stepBack"])
        #expect(PageTransition.placePaths == ["/", "/trackers", "/friends", "/profile"])
        #expect(PageTransition.newTrackerSteps == ["", "details", "goal", "who", "all"])
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var places: [String]
        var steps: [String]
        var kinds: [Kind]
        var same: [Same]

        struct Kind: Decodable { var from: String?; var to: String?; var action: String; var me: JSShellFixture.Me?; var r: String? }
        struct Same: Decodable { var from: String; var to: String; var r: Bool }
    }

    private static func fixture() throws -> Fixture {
        try JSShellFixture.load("js-shell-transitions")
    }

    @Test func listsAreTheWebs() throws {
        let fixture = try Self.fixture()
        #expect(PageTransition.placePaths == fixture.places)
        #expect(PageTransition.newTrackerSteps == fixture.steps)
    }

    @Test func kindMatchesJS() throws {
        var rows = Mismatches()
        var counts: [String: Int] = [:]
        for row in try Self.fixture().kinds {
            let action = try #require(Self.action(row.action), "\(row.action) is no history action")
            let got = PageTransition.kind(from: row.from, to: row.to, action: action, me: row.me?.value)
            counts[row.r ?? "none", default: 0] += 1
            rows.check(Self.webName(got), row.r, "transitionFor(\(JSShellFixture.show(row.from)), \(JSShellFixture.show(row.to)), \(row.action), \(row.me?.name ?? "no me"))")
        }
        rows.report("PageTransition.kind")
        // The pairs reach every kind.
        for kind in ["forward", "back", "tab", "present", "dismiss", "step-forward", "step-back", "none"] {
            #expect(counts[kind, default: 0] >= 5, "\(kind) rows")
        }
    }

    @Test func sameScreenMatchesJS() throws {
        var rows = Mismatches()
        var same = 0
        for row in try Self.fixture().same {
            if row.r { same += 1 }
            rows.check(PageTransition.sameScreen(row.from, row.to), row.r, "sameScreen(\(JSShellFixture.show(row.from)), \(JSShellFixture.show(row.to)))")
        }
        rows.report("PageTransition.sameScreen")
        #expect(same >= 15, "the rows that are one screen")
    }
}
