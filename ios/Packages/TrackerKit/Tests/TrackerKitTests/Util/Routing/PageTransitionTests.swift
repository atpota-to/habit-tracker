// PageTransition (docs/ios/port/11-screens-home-checkin.md §2.18;
// scripts/check-shell.mjs `pageTransition · which way a route change moves`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct PageTransitionTests {
    private let me = RouteParser.Me(did: "did:plc:me")
    private let run = "/profile/did:plc:me/app.ethogram.number/run1"
    private let area = "/profile/did:plc:me/app.ethogram.folder/f1"

    private func check(_ rows: [(String?, String?, NavAction, PageTransitionKind?)], me: RouteParser.Me) {
        for (from, to, action, want) in rows {
            #expect(PageTransition.kind(from: from, to: to, action: action, me: me) == want,
                    "\(from ?? "nil") → \(to ?? "nil") (\(action))")
        }
    }

    @Test func whichWayARouteChangeMoves() {
        let mira = "/profile/did:plc:mira/app.ethogram.number/m1"
        check([
            // Another place: a crossfade, from its own page or from deep in another.
            ("/", "/trackers", .push, .tab), ("/trackers", "/friends", .push, .tab), (run, "/profile", .push, .tab),
            ("/feed", "/friends", .replace, .tab),
            // Trackers' own page is its board (web D-39); its list is reached the same way.
            ("/", "/trackers/board", .push, .tab), ("/trackers/board", "/friends", .push, .tab),
            ("/trackers/board", run, .push, .forward), (run, "/trackers/board", .push, .back), (run, "/trackers/board", .pop, .back),
            ("/trackers/board", "/trackers/new", .push, .present), ("/trackers/new", "/trackers/board", .replace, .dismiss),
            ("/profile/did:plc:me", Paths.trackersPath, .push, .tab),
            // Further in, and back out.
            ("/trackers", run, .push, .forward), (run, "\(run)/history", .push, .forward), ("/profile", "/settings", .push, .forward),
            ("/settings", "/settings/blocked", .push, .forward), ("/friends", mira, .push, .forward),
            ("/profile/did:plc:mira", "/profile/did:plc:mira/followers", .push, .forward),
            ("\(run)/history", run, .push, .back), ("/settings", "/profile", .pop, .back), (run, "/trackers", .pop, .back),
            // A place's own page from deeper in it.
            (run, "/trackers", .push, .back), ("/friends/groups", "/friends", .push, .back),
            // Flows rise and fall; one flow to another is further in.
            ("/", "/check-in/evening", .push, .present), ("/trackers", "/trackers/new", .push, .present),
            ("/friends/groups", "/friends/groups/new", .push, .present),
            ("/check-in/evening", "/check-in/evening/done", .replace, .forward), ("/check-in/evening/done", "/", .push, .dismiss),
            ("/trackers/new/who", run, .replace, .dismiss), ("/trackers/new", "/trackers", .pop, .dismiss),
            // New tracker's steps; the one page counts as after them.
            ("/trackers/new", "/trackers/new/details", .replace, .stepForward),
            ("/trackers/new/goal", "/trackers/new/details", .replace, .stepBack),
            ("/trackers/new/who", "/trackers/new/all", .replace, .stepForward),
            ("/trackers/new/all", "/trackers/new", .replace, .stepBack),
            // One screen: nothing moves.
            ("/trackers", "/trackers", .push, nil), ("/trackers?group=folder", "/trackers", .replace, nil),
            ("/trackers", "/trackers/board", .push, nil), ("/trackers/board", "/trackers", .pop, nil),
            ("/profile/did:plc:mira", "/profile/did:plc:mira/badges", .push, nil),
            ("/profile/did:plc:mira/check-ins", "/profile/did:plc:mira", .pop, nil),
            ("\(run)/edit", "\(run)/edit/goal", .replace, nil),
            // An area's page.
            ("/trackers?group=folder", area, .push, .forward), (area, "/trackers?group=folder", .pop, .back), (area, run, .push, .forward),
            // Nothing to go on.
            ("/trackers", nil, .push, nil), (nil, "/trackers", .push, nil),
            // Your own profile is You; someone else's is in Friends.
            ("/profile/did:plc:me", "/trackers", .push, .tab), ("/profile/did:plc:mira", "/friends", .push, .back),
        ], me: me)
    }

    /// 11 §2.18's own vectors, me = `did:plc:me` / `me.test`.
    @Test func inTheSpec() {
        let mine = "/profile/me.test/app.ethogram.number/abc"
        check([
            ("/trackers", mine, .push, .forward), (mine, "/trackers", .pop, .back), ("/", "/trackers", .push, .tab),
            ("\(mine)/history", "/trackers", .push, .back), ("/", "/check-in/ev", .push, .present),
            ("/check-in/ev", "/check-in/ev/done", .replace, .forward), ("/check-in/ev/done", "/", .push, .dismiss),
            ("/trackers/new", "/trackers/new/details", .push, .stepForward),
            ("/trackers/new/goal", "/trackers/new/details", .pop, .stepBack), ("/trackers", "/trackers/board", .push, nil),
            ("/profile/mira.test", "/profile/mira.test/badges", .replace, nil),
            ("/profile/mira.test", "/profile/mira.test/followers", .push, .forward), ("\(mine)/history", mine, .push, .back),
            ("\(mine)/edit", "\(mine)/edit/goal", .push, nil), ("/settings", "/profile", .push, .back),
            ("/trackers?group=folder", area, .push, .forward), (area, "/trackers?group=folder", .pop, .back),
            (area, "/trackers?group=folder", .push, .back), (area, "/trackers", .replace, .back), (area, mine, .push, .forward),
            ("/settings", "/privacy", .push, .forward), ("/privacy", "/terms", .push, .forward),
            ("/privacy", "/settings", .pop, .back), ("/", "/privacy", .push, .forward),
        ], me: RouteParser.Me(did: "did:plc:me", handle: "me.test"))
    }

    @Test func oneScreen() {
        let other = "/profile/did:plc:me/app.ethogram.number/run2"
        #expect(PageTransition.sameScreen("\(run)/edit", "\(run)/edit/details"))
        #expect(!PageTransition.sameScreen("\(run)/edit", "\(other)/edit"))
        #expect(!PageTransition.sameScreen(run, "\(run)/edit"))
        #expect(PageTransition.sameScreen("/profile/a.test/checkins", "/profile/a.test/activity"))
        #expect(!PageTransition.sameScreen("/profile/a.test", "/profile/b.test"))
        #expect(!PageTransition.sameScreen("/profile/a.test/followers", "/profile/a.test/following"))
    }

    /// The steps agree with the form's (`utils/trackerForm.js#STEPS`, then `ONE_PAGE`).
    @Test func newTrackersSteps() {
        #expect(PageTransition.newTrackerSteps == ["", "details", "goal", "who", "all"])
        #expect(PageTransition.newTrackerSteps == FormStep.allCases.map { $0 == .kind ? "" : $0.rawValue } + ["all"])
        #expect(PageTransition.placePaths == ["/", "/trackers/board", "/friends", "/profile"])
    }
}
