// GatePhase (docs/ios/port/11-screens-home-checkin.md §2.1, §2.15;
// scripts/check-shell.mjs `gate · …`). `drawnPhase` and `retrying` have no
// counterpart: the first belongs to the web's update gate, and the gate never
// reads the second.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GatePhaseTests {
    private let signedIn = GatePhase.Auth(isReady: true, isAuthenticated: true)
    private let at = Date(timeIntervalSince1970: 1)

    private func store(_ status: LoadStatus?, loaded: Bool = false, settled: Bool = false, onboardedAt: String? = nil,
                       trackers: Bool = false, folders: Bool = false) -> OnboardingFacts {
        OnboardingFacts(load: LoadFacts(status: status, loadedAt: loaded ? at : nil, settledAt: settled ? at : nil),
                        onboardedAt: onboardedAt, hasTrackers: trackers, hasFolders: folders)
    }

    private func phase(_ facts: OnboardingFacts, auth: GatePhase.Auth? = nil, online: Bool = true, replay: Bool = false) -> GatePhase {
        GatePhase.of(auth: auth ?? signedIn, store: facts, sync: .init(online: online), onboardingOpen: replay)
    }

    // MARK: gate · gatePhase

    @Test func phases() {
        let ready = store(.ready, loaded: true, onboardedAt: "x", trackers: true)
        let empty = store(.ready, loaded: true)
        #expect(phase(ready, auth: .init(isReady: false, isAuthenticated: false)) == .booting)
        #expect(phase(ready, auth: .init(isReady: true, isAuthenticated: false)) == .signedOut)
        #expect(phase(store(.idle)) == .booting)
        #expect(phase(store(.loading)) == .booting)
        #expect(phase(ready) == .ready)
        // A failed first load still opens the app: a toast says so, with Try again.
        #expect(phase(store(.error, loaded: true, onboardedAt: "x", trackers: true)) == .ready)
        #expect(phase(empty) == .onboarding)
        #expect(phase(store(.ready)) == .booting, "an empty snapshot waits for the first load")
        #expect(phase(store(.ready, settled: true)) == .ready, "empty after a partial load is not first run")
        #expect(phase(store(.ready), online: false) == .ready, "an empty snapshot offline opens")
        #expect(phase(store(.ready), auth: .init(isReady: true, isAuthenticated: true, offline: true)) == .ready)
        #expect(phase(store(.ready, onboardedAt: "x", trackers: true)) == .ready, "a snapshot with trackers opens at once")
        #expect(phase(store(.ready, onboardedAt: "x")) == .ready, "an onboarded empty snapshot opens at once")
        #expect(phase(empty, online: false) == .ready, "empty while offline is not first run")
        #expect(phase(store(.ready, loaded: true, onboardedAt: "x")) == .ready)
        #expect(phase(ready, replay: true) == .onboarding)
        #expect(phase(store(.ready, loaded: true, folders: true)) == .ready, "a folder is something made")
        #expect(GatePhase.allCases.count == 6)
    }

    /// A deletion comes before everything but the session check: its done page
    /// and a device that couldn't let go whoever is signed in, and the one
    /// under way while the app is in its account.
    @Test func whileAnAccountIsDeleted() {
        let ready = store(.ready, loaded: true, onboardedAt: "x", trackers: true)
        let nobody = GatePhase.Auth(isReady: true, isAuthenticated: false), booting = GatePhase.Auth(isReady: false, isAuthenticated: false)
        func phase(_ deletion: GatePhase.Deletion, _ auth: GatePhase.Auth, _ facts: OnboardingFacts, replay: Bool = false) -> GatePhase {
            GatePhase.of(auth: auth, store: facts, sync: .init(online: true), onboardingOpen: replay, deletion: deletion)
        }
        for facts in [ready, store(.idle), store(.loading), store(.ready, loaded: true)] {
            #expect(phase(.init(isUnderWay: true), signedIn, facts) == .deleting, "nothing of the account is read")
            #expect(phase(.init(isUnderWay: true), signedIn, facts, replay: true) == .deleting)
            #expect(phase(.init(isUnderWay: true), nobody, facts) == .signedOut, "nobody to ask")
            for auth in [signedIn, nobody] {
                #expect(phase(.init(isStuck: true, isUnderWay: true), auth, facts) == .deleting)
                #expect(phase(.init(isDone: true, isStuck: true, isUnderWay: true), auth, facts) == .deleted)
            }
            #expect(phase(.init(isDone: true, isStuck: true, isUnderWay: true), booting, facts) == .booting)
        }
        #expect(phase(.init(), signedIn, ready) == .ready)
    }

    @Test func awaitingTheFirstLoad() {
        func waits(_ facts: OnboardingFacts, online: Bool = true, unreachable: Bool = false) -> Bool {
            GatePhase.awaitingFirstLoad(auth: .init(isReady: true, isAuthenticated: true, offline: unreachable), store: facts,
                                        sync: .init(online: online))
        }
        #expect(waits(store(.ready)))
        #expect(!waits(store(.ready), online: false))
        #expect(!waits(store(.ready), unreachable: true))
        #expect(!waits(store(.ready, loaded: true)))
        #expect(!waits(store(.ready, settled: true)))
        #expect(!waits(store(.ready, trackers: true)))
        #expect(!waits(store(.error)))
    }

    // MARK: gate · signedOutView

    @Test func signedOutViews() {
        let ns = "to.atpota.tracker"
        let rows: [(String, SignedOutView)] = [
            ("/", .landing), ("", .landing), ("/create-account", .createAccount), ("/create-account/", .createAccount),
            ("/sign-in", .signIn), ("/sign-in/", .signIn), ("/profile/did:plc:mira", .publicPage),
            (Paths.profilePath("did:plc:mira", tab: "followers"), .publicPage),
            ("/profile/did:plc:mira/\(ns).number/run9", .publicPage), ("/profile/did:plc:mira/\(ns).number/run9/history", .publicPage),
            (Paths.challengePath("at://did:plc:jonas/\(ns).challenge/c1"), .publicPage),
            ("/profile/did:plc:jonas/\(ns).challenge/c1", .publicPage),
            (Paths.activityPath("at://did:plc:mira/\(ns).entry/e1"), .publicPage),
            ("/profile/did:plc:mira/\(ns).entry/e1", .publicPage),
            ("/profile/did:plc:mira/\(ns).number/run9/log", .signIn), ("/profile/did:plc:mira/\(ns).number/run9/edit", .signIn),
            ("/profile/did:plc:me/\(ns).folder/f1", .signIn),
            ("/space/did:plc:me/\(ns).personal/self/did:plc:me/\(ns).number/r2", .signIn),
            ("/profile", .signIn), ("/profile/edit", .signIn), ("/profile/Edit", .signIn), ("/profile/%45dit", .signIn),
            ("//profile/did:plc:mira", .signIn), ("/profile//did:plc:mira", .signIn), ("/profile/%E0%A4%A", .signIn),
            ("/friends", .signIn), ("/friends/groups", .signIn), ("/trackers/board", .signIn), ("/check-in/evening", .signIn),
        ]
        for (path, want) in rows { #expect(GatePhase.signedOutView(path) == want, "\(path)") }
        // The phase is the same at every one of them.
        let out = GatePhase.Auth(isReady: true, isAuthenticated: false)
        #expect(phase(store(.idle), auth: out) == .signedOut)
        #expect(phase(store(.idle), auth: out, online: false, replay: true) == .signedOut)
    }

    /// 11 §2.15's table: each address's public page, and what it draws.
    @Test func signedOutTable() {
        let ns = "to.atpota.tracker", abc = "/profile/mira.test/to.atpota.tracker.number/abc"
        let rows: [([String], PublicPage?, SignedOutView)] = [
            (["/"], nil, .landing), (["/create-account/"], nil, .createAccount),
            (["/sign-in", "/profile", "/profile/edit", "/profile/Edit", "/profile/%45dit"], nil, .signIn),
            (["/profile/mira.test", "/profile/@mira.test/", "/profile/did%3Aplc%3Amira", "/profile/mira.test?ref=x#y"], .profile, .publicPage),
            (["/profile/mira.test/badges", "/profile/mira.test/activity", "/profile/mira.test/followers"], .profile, .publicPage),
            (["/profile/mira.test/zzz", "/profile//mira", "//profile/mira", "/profile/%E0%A4%A"], nil, .signIn),
            ([abc, "\(abc)/history"], .tracker, .publicPage),
            (["\(abc)/log", "\(abc)/edit", "/profile/mira.test/\(ns).folder/abc", "/profile/mira.test/app.bsky.feed.post/abc"], nil, .signIn),
            (["/profile/mira.test/\(ns).challenge/abc", "/challenge/did:plc:a/r1"], .challenge, .publicPage),
            (["/profile/mira.test/\(ns).entry/abc", "/activity/did:plc:a/r1"], .activity, .publicPage),
            (["/challenge/did:plc:a", "/check-in/ev", "/check-ins", "/trackers", "/friends/groups?group=x",
              "/space/did:plc:a/\(ns).group/x/did:plc:a/\(ns).number/abc"], nil, .signIn),
            (["/privacy", "/terms", "/contact", "/Privacy", "/TERMS", "/%70rivacy", "/privacy/", "/contact/", "/privacy?ref=x#y",
              "/terms?ref=a"], .legal, .publicPage),
            (["/privacy/x", "/legal", "//privacy", "/privacy-policy"], nil, .signIn),
            (["/profile/me.test/\(ns).folder/abc"], nil, .signIn),
        ]
        for (paths, page, view) in rows {
            for path in paths {
                #expect(RouteParser.publicPageOf(path) == page, "\(path)")
                #expect(GatePhase.signedOutView(path) == view, "\(path)")
            }
        }
    }

    // MARK: gate · flowBootShape, bootChrome

    @Test func aFlowsBoot() {
        func shape(ready: Bool = false, flow: Bool = true, offline: Bool = false, had: Bool = false) -> FlowBootShape? {
            GatePhase.flowBootShape(authReady: ready, isFlow: flow, offline: offline, hadSession: had)
        }
        #expect(shape() == .neutral)
        #expect(shape(had: true) == .flow)
        #expect(shape(ready: true) == .flow)
        #expect(shape(flow: false) == nil)
        #expect(shape(flow: false, had: true) == nil)
        #expect(shape(offline: true, had: true) == nil)
    }

    @Test func whichChromeBoots() {
        func chrome(ready: Bool = true, onboardedAt: String? = nil, offline: Bool = false, had: Bool = false) -> BootChrome {
            GatePhase.bootChrome(authReady: ready, onboardedAt: onboardedAt, offline: offline, hadSession: had)
        }
        let setUp = "2026-10-01T08:00:00Z"
        #expect(chrome(ready: false) == .bare)
        #expect(chrome(ready: false, had: true) == .shell)
        #expect(chrome() == .bare, "nothing known: first run may be next")
        #expect(chrome(onboardedAt: "") == .bare)
        #expect(chrome(onboardedAt: setUp) == .shell)
        #expect(chrome(onboardedAt: setUp, offline: true) == .bare)
        // What it stands on: once set up, first run never opens.
        #expect(phase(store(.ready, loaded: true, settled: true, onboardedAt: setUp)) == .ready)
    }

    // MARK: 11 §2.1, BootScreen.jsx#shapeOf

    @Test func bootShapes() {
        let tracker = "/profile/did:plc:me/to.atpota.tracker.number/run1"
        let rows: [(String, BootShape)] = [
            ("/", .home), ("/trackers/", .trackers), ("/trackers/board", .board), ("/friends", .friends), ("/profile", .you),
            ("/check-in/ev", .checkin), ("/check-in/ev/done", .summary), ("/trackers/new/goal", .form),
            ("/profile/mira.test", .profile), ("/profile/mira.test/badges", .profile), ("/profile/mira.test/followers", .sub),
            ("/profile/mira.test/people", .sub), ("/profile/mira.test/Following", .sub),
            (tracker, .record), ("\(tracker)/history", .sub), ("\(tracker)/", .record), ("/challenge/did:plc:a/r1", .record),
            ("/activity/did:plc:a/r1", .sub), ("/settings", .sub), ("/check-ins", .sub), ("/notifications", .sub),
            ("/profile/did:plc:me/to.atpota.tracker.folder/f1", .area), ("/privacy", .sub), ("/trackers?group=folder", .trackers),
            ("\(tracker)/edit", .sub), ("/profile/edit", .sub), ("/nowhere", .sub),
        ]
        for (path, want) in rows { #expect(GatePhase.bootShape(path: path) == want, "\(path)") }
    }
}
