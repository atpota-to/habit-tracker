import Foundation
import Testing
import TrackerKit

/// check-shell's `gate` groups and 11 §2.1 and §2.15's vectors, then every
/// row of `js-shell-gate.json` and the gate's readings of
/// `js-shell-paths.json`'s addresses.
@Suite struct GatePhaseTests {
    private typealias Auth = GateAuth
    private typealias Store = GateStore
    private static let ns = trackerNS
    private static let signedIn = Auth(isReady: true, isAuthenticated: true)
    private static let online = GateSync(online: true)
    private static let offline = GateSync(online: false)

    /// A store as check-shell writes one. An `empty` one has no trackers,
    /// no folders and no `onboardedAt`: it looks like first run, and the
    /// gate says whether first run opens.
    private static func store(_ status: GateLoadStatus = .ready, loaded: Bool = true, settled: Bool = false, empty: Bool = false) -> Store {
        Store(status: status, loaded: loaded, settled: settled, looksFirstRun: empty)
    }

    // MARK: check-shell

    @Test func gatePhase() {
        let ready = Self.store()
        let empty = Self.store(empty: true)
        func phase(auth: Auth = Self.signedIn, store: Store = ready, sync: GateSync = Self.online, open: Bool = false) -> GatePhase {
            GatePhase.of(auth: auth, store: store, sync: sync, onboardingOpen: open)
        }
        // The session resolving; signed out.
        #expect(phase(auth: Auth(isReady: false)) == .booting)
        #expect(phase(auth: Auth(isReady: true, isAuthenticated: false)) == .signedOut)
        // Signed in: the store not started, the first load in flight, with data.
        #expect(phase(store: Store(status: .idle)) == .booting)
        #expect(phase(store: Store(status: .loading)) == .booting)
        #expect(phase() == .ready)
        // A failed first load still opens the app (LoadErrorPrompt says so, with Try again).
        #expect(phase(store: Self.store(.error)) == .ready)
        // A confirmed empty account.
        #expect(phase(store: empty) == .onboarding)
        // An empty snapshot waits for the first load (no Home flash before first run).
        #expect(phase(store: Self.store(loaded: false, empty: true)) == .booting)
        // Empty from a snapshot after a partial load: not first run.
        #expect(phase(store: Self.store(loaded: false, settled: true, empty: true)) == .ready)
        // An empty snapshot offline, or with the backend unreachable, opens (no hold).
        #expect(phase(store: Self.store(loaded: false, empty: true), sync: Self.offline) == .ready)
        #expect(phase(auth: Auth(isReady: true, isAuthenticated: true, offline: true), store: Self.store(loaded: false, empty: true)) == .ready)
        // A snapshot with trackers, and an onboarded empty one, open at once.
        #expect(phase(store: Self.store(loaded: false)) == .ready)
        // Empty while offline: not first run. Onboarded already: not first run.
        #expect(phase(store: Self.store(empty: true), sync: Self.offline) == .ready)
        #expect(phase(store: Self.store()) == .ready)
        // A replay.
        #expect(phase(open: true) == .onboarding)
        #expect(GatePhase.allCases.map(\.rawValue) == ["booting", "signed-out", "onboarding", "ready"])
        // Signed out, the store never started, offline or with a replay asked for: still signed out.
        let out = Auth(isReady: true, isAuthenticated: false)
        #expect(phase(auth: out, store: Store(status: .idle)) == .signedOut)
        #expect(phase(auth: out, store: Store(status: .idle), sync: Self.offline, open: true) == .signedOut)
    }

    /// gate.js asks utils/onboarding.js#needsOnboarding itself, so the store's
    /// facts decide first run and nothing else is handed in. Node, for
    /// `{ status: 'ready', loadedAt: 1, trackers: [], folders: [], preferences: null }`
    /// online: `onboarding`; the same store with status `error`, on or
    /// offline: `ready`.
    @Test func theGateAsksFirstRunItself() {
        func phase(_ store: Store, sync: GateSync = Self.online) -> GatePhase {
            GatePhase.of(auth: Self.signedIn, store: store, sync: sync, onboardingOpen: false)
        }
        #expect(phase(Store(status: .ready, loaded: true, looksFirstRun: true)) == .onboarding)
        #expect(phase(Store(status: .ready, loaded: true, settled: true, looksFirstRun: true)) == .onboarding)
        #expect(phase(Store(status: .error, loaded: true, looksFirstRun: true)) == .ready)
        #expect(phase(Store(status: .error, loaded: true, looksFirstRun: true), sync: Self.offline) == .ready)
        #expect(phase(Store(status: .ready, loaded: true, looksFirstRun: true), sync: Self.offline) == .ready)
        #expect(phase(Store(status: .ready, loaded: true)) == .ready)

        func needs(_ status: GateLoadStatus = .ready, loaded: Bool = true, looks: Bool = true, online: Bool = true) -> Bool {
            GatePhase.needsOnboarding(store: Store(status: status, loaded: loaded, looksFirstRun: looks), sync: GateSync(online: online))
        }
        // 05 §5.13: needsOnboarding({ status: 'ready', loadedAt: 1, trackers: [], folders: [] }, { online: true }) is true; with a tracker, false.
        #expect(needs())
        // Each of its four conditions alone.
        #expect(!needs(.error))
        #expect(!needs(.loading))
        #expect(!needs(.idle))
        #expect(!needs(loaded: false))
        #expect(!needs(looks: false))
        #expect(!needs(online: false))
        // A partial load that came back is not a whole one.
        #expect(!GatePhase.needsOnboarding(store: Store(status: .ready, settled: true, looksFirstRun: true), sync: Self.online))
    }

    @Test func awaitingFirstLoad() {
        func awaiting(auth: Auth = Self.signedIn, _ store: Store, sync: GateSync = Self.online) -> Bool {
            GatePhase.awaitingFirstLoad(auth: auth, store: store, sync: sync)
        }
        #expect(awaiting(Self.store(loaded: false, empty: true)))
        #expect(!awaiting(Self.store(loaded: false)))
        #expect(!awaiting(Self.store(loaded: true, empty: true)))
        #expect(!awaiting(Self.store(loaded: false, settled: true, empty: true)))
        #expect(!awaiting(Self.store(.loading, loaded: false, empty: true)))
        #expect(!awaiting(Self.store(.error, loaded: false, empty: true)))
        #expect(!awaiting(Self.store(loaded: false, empty: true), sync: Self.offline))
        #expect(!awaiting(auth: Auth(isReady: true, isAuthenticated: true, offline: true), Self.store(loaded: false, empty: true)))
    }

    @Test func signedOutView() {
        let ns = Self.ns
        let spaceRun = Paths.trackerPath("at://did:plc:me/space/\(ns).personal/self/did:plc:me/\(ns).number/r2")
        let cases: [(String, SignedOutView)] = [
            ("/", .landing),
            ("/create-account", .createAccount),
            ("/create-account/", .createAccount),
            ("/sign-in", .signIn),
            ("/sign-in/", .signIn),
            ("/profile/did:plc:mira", .publicPage),
            (Paths.profilePath("did:plc:mira", tab: "followers"), .publicPage),
            ("/profile/did:plc:mira/\(ns).number/run9", .publicPage),
            ("/profile/did:plc:mira/\(ns).number/run9/history", .publicPage),
            (Paths.challengePath("at://did:plc:jonas/\(ns).challenge/c1"), .publicPage),
            ("/profile/did:plc:jonas/\(ns).challenge/c1", .publicPage),
            (Paths.activityPath("at://did:plc:mira/\(ns).entry/e1"), .publicPage),
            ("/profile/did:plc:mira/\(ns).entry/e1", .publicPage),
            ("/profile/did:plc:mira/\(ns).number/run9/log", .signIn),
            ("/profile/did:plc:mira/\(ns).number/run9/edit", .signIn),
            ("/profile/did:plc:me/\(ns).folder/f1", .signIn),
            (spaceRun, .signIn),
            ("/profile", .signIn),
            ("/profile/edit", .signIn),
            ("/profile/Edit", .signIn),
            ("/profile/%45dit", .signIn),
            ("//profile/did:plc:mira", .signIn),
            ("/profile//did:plc:mira", .signIn),
            ("/profile/%E0%A4%A", .signIn),
            ("/friends", .signIn),
            ("/friends/groups", .signIn),
            ("/trackers/board", .signIn),
            ("/check-in/evening", .signIn),
            // 11 §2.15's table.
            ("/profile/mira.test", .publicPage), ("/profile/@mira.test/", .publicPage), ("/profile/did%3Aplc%3Amira", .publicPage), ("/profile/mira.test?ref=x#y", .publicPage),
            ("/profile/mira.test/badges", .publicPage), ("/profile/mira.test/activity", .publicPage), ("/profile/mira.test/followers", .publicPage),
            ("/profile/mira.test/zzz", .signIn), ("/profile//mira", .signIn), ("//profile/mira", .signIn),
            ("/profile/mira.test/\(ns).number/abc", .publicPage), ("/profile/mira.test/\(ns).number/abc/history", .publicPage),
            ("/profile/mira.test/\(ns).number/abc/log", .signIn), ("/profile/mira.test/\(ns).number/abc/edit", .signIn),
            ("/profile/mira.test/\(ns).folder/abc", .signIn), ("/profile/mira.test/app.bsky.feed.post/abc", .signIn),
            ("/profile/mira.test/\(ns).challenge/abc", .publicPage), ("/challenge/did:plc:a/r1", .publicPage),
            ("/profile/mira.test/\(ns).entry/abc", .publicPage), ("/activity/did:plc:a/r1", .publicPage),
            ("/challenge/did:plc:a", .signIn), ("/check-in/ev", .signIn), ("/check-ins", .signIn), ("/trackers", .signIn), ("/friends/groups?group=x", .signIn),
            ("/space/did:plc:a/\(ns).group/x/did:plc:a/\(ns).number/abc", .signIn),
            // The query and the hash do not change the answer.
            ("/?ref=x", .landing), ("/#y", .landing), ("", .landing), ("/create-account?x=1", .createAccount),
        ]
        for (path, want) in cases {
            #expect(GatePhase.signedOutView(path) == want, "\(path) → \(want)")
        }
    }

    @Test func flowBootShape() {
        func shape(authReady: Bool = false, isFlow: Bool = true, offline: Bool = false, hadSession: Bool = false) -> FlowBootShape? {
            GatePhase.flowBootShape(authReady: authReady, isFlow: isFlow, offline: offline, hadSession: hadSession)
        }
        // A flow, nobody known yet: a plain page (the sign-in may be next).
        #expect(shape() == .neutral)
        // A flow, a session on this device, or signed in: as the flow.
        #expect(shape(hadSession: true) == .flow)
        #expect(shape(authReady: true) == .flow)
        // Any other address: not a flow boot.
        #expect(shape(isFlow: false) == nil)
        #expect(shape(isFlow: false, hadSession: true) == nil)
        // Offline: the boot screen says why.
        #expect(shape(offline: true, hadSession: true) == nil)
    }

    @Test func bootChrome() {
        func chrome(authReady: Bool = true, onboardedAt: String? = nil, offline: Bool = false, hadSession: Bool = false) -> BootChrome {
            GatePhase.bootChrome(authReady: authReady, onboardedAt: onboardedAt, offline: offline, hadSession: hadSession)
        }
        let setUp = "2026-10-01T08:00:00Z"
        // The session resolving: bare with none on this device, the shell on a device that had one.
        #expect(chrome(authReady: false) == .bare)
        #expect(chrome(authReady: false, hadSession: true) == .shell)
        // Signed in, the first load out, nothing known, or preferences without onboardedAt: bare.
        #expect(chrome() == .bare)
        // Preferences say set up: the shell (first run never opens).
        #expect(chrome(onboardedAt: setUp) == .shell)
        // Offline: bare, the loading screen says why.
        #expect(chrome(onboardedAt: setUp, offline: true) == .bare)
        // 11 §2.1: ready, online, onboarded.
        #expect(chrome(onboardedAt: setUp, hadSession: true) == .shell)
        // An empty onboardedAt is none, as the web reads it.
        #expect(chrome(onboardedAt: "") == .bare)
        // The rule bootChrome stands on: onboardedAt means first run never opens.
        let ready = Store(status: .ready, loaded: true, settled: true, looksFirstRun: false)
        #expect(GatePhase.of(auth: Self.signedIn, store: ready, sync: Self.online, onboardingOpen: false) == .ready)
    }

    /// 11 §2.1's vectors.
    @Test func bootShape() {
        let ns = Self.ns
        let tracker = "/profile/did:plc:mira/\(ns).number/run9"
        let rows: [(String, BootShape)] = [
            ("/", .home), ("/trackers/", .trackers), ("/trackers/board", .board), ("/profile", .you), ("/friends", .friends),
            ("/check-in/ev", .checkin), ("/check-in/ev/done", .summary), ("/trackers/new/goal", .form),
            ("/profile/mira.test", .profile), ("/profile/mira.test/badges", .profile), ("/profile/mira.test/followers", .sub),
            (tracker, .record), ("\(tracker)/history", .sub), ("/challenge/did:plc:a/r1", .record), ("/activity/did:plc:a/r1", .sub),
            ("/settings", .sub), ("/check-ins", .sub), ("/notifications", .sub),
            // The older name of a list of people, and a tab in another case.
            ("/profile/mira.test/people", .sub), ("/profile/mira.test/Following", .sub), ("/profile/mira.test/activity", .profile),
            // A new challenge or group is a form; a path that names no page is a page of rows.
            ("/friends/groups/new", .form), ("/friends/groups/new-group", .form), ("/nowhere", .sub), ("", .home),
            // Where the web's function throws (a ? or # left in the path, then a tab that does not decode), a profile.
            ("/profile/mira.test/badges?x=%E0%A4%A", .profile), ("/profile/x/#%", .profile), ("/profile/imani.tracker.test/Followers#%E0%A4%A", .profile),
            ("/profile/x?a/%", .profile),
        ]
        for (path, want) in rows {
            #expect(GatePhase.bootShape(path: path) == want, "\(path) → \(want)")
        }
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var phases: [String]
        var phase: [Phase]
        var flowBoot: [FlowBoot]
        var chrome: [Chrome]

        /// A flag is written only where it is true.
        struct Phase: Decodable {
            var ready: Bool?; var authed: Bool?; var unreachable: Bool?
            var status: String; var loaded: Bool?; var settled: Bool?; var holds: String
            var online: Bool?; var open: Bool?
            var needs: Bool?; var looks: Bool?; var awaiting: Bool?
            var r: String
        }
        struct FlowBoot: Decodable { var authReady: Bool; var isFlow: Bool; var offline: Bool; var hadSession: Bool; var r: String? }
        struct Chrome: Decodable { var authReady: Bool; var store: String; var onboardedAt: String?; var offline: Bool; var hadSession: Bool; var r: String }
    }

    private static func fixture() throws -> Fixture {
        try JSShellFixture.load("js-shell-gate")
    }

    @Test func phaseMatchesJS() throws {
        let fixture = try Self.fixture()
        #expect(GatePhase.allCases.map(\.rawValue) == fixture.phases)
        var rows = Mismatches()
        var counts: [String: Int] = [:]
        for row in fixture.phase {
            let auth = Auth(isReady: row.ready ?? false, isAuthenticated: row.authed ?? false, offline: row.unreachable ?? false)
            let status = try #require(GateLoadStatus(rawValue: row.status), "\(row.status) is no status")
            // What looksFirstRun answered goes in; what needsOnboarding answered is asked of the gate.
            let store = Store(status: status, loaded: row.loaded ?? false, settled: row.settled ?? false, looksFirstRun: row.looks ?? false)
            let sync = GateSync(online: row.online ?? false)
            let name = "\(auth), \(row.status), loaded \(store.loaded), settled \(store.settled), \(row.holds), online \(sync.online), open \(row.open ?? false)"
            rows.check(GatePhase.of(auth: auth, store: store, sync: sync, onboardingOpen: row.open ?? false).rawValue, row.r, "gatePhase(\(name))")
            rows.check(GatePhase.needsOnboarding(store: store, sync: sync), row.needs ?? false, "needsOnboarding(\(name))")
            rows.check(GatePhase.awaitingFirstLoad(auth: auth, store: store, sync: sync), row.awaiting ?? false, "awaitingFirstLoad(\(name))")
            counts[row.r, default: 0] += 1
            if row.awaiting == true { counts["awaiting", default: 0] += 1 }
            if row.needs == true { counts["needs", default: 0] += 1 }
            if row.looks == true, row.needs != true { counts["looks only", default: 0] += 1 }
        }
        rows.report("GatePhase.of")
        for key in ["booting", "signed-out", "onboarding", "ready", "awaiting", "needs", "looks only"] {
            #expect(counts[key, default: 0] >= 2, "\(key) rows")
        }
        #expect(rows.checked >= 1800)
    }

    @Test func flowBootShapeMatchesJS() throws {
        var rows = Mismatches()
        for row in try Self.fixture().flowBoot {
            let got = GatePhase.flowBootShape(authReady: row.authReady, isFlow: row.isFlow, offline: row.offline, hadSession: row.hadSession)
            rows.check(got.map { $0 == .flow ? "flow" : "neutral" }, row.r,
                       "flowBootShape(authReady \(row.authReady), isFlow \(row.isFlow), offline \(row.offline), hadSession \(row.hadSession))")
        }
        rows.report("GatePhase.flowBootShape")
        #expect(rows.checked == 16)
    }

    @Test func bootChromeMatchesJS() throws {
        var rows = Mismatches()
        for row in try Self.fixture().chrome {
            let got = GatePhase.bootChrome(authReady: row.authReady, onboardedAt: row.onboardedAt, offline: row.offline, hadSession: row.hadSession)
            rows.check(got == .shell ? "shell" : "bare", row.r,
                       "bootChrome(authReady \(row.authReady), \(row.store), offline \(row.offline), hadSession \(row.hadSession))")
        }
        rows.report("GatePhase.bootChrome")
        #expect(rows.checked == 40)
    }

    // MARK: Against JS, over the addresses

    private struct Addresses: Decodable {
        var addresses: [Address]
        var bootPlaces: [String: String]

        /// `shape` is left out where the web's function throws.
        struct Address: Decodable { var p: String; var view: String; var shape: String? }
    }

    private static func name(_ view: SignedOutView) -> String {
        switch view {
        case .landing: "landing"
        case .createAccount: "create-account"
        case .publicPage: "public"
        case .signIn: "sign-in"
        }
    }

    /// A shape as BootScreen.jsx#shapeOf answers it: a place is its own
    /// path, the rest are their names.
    private static func name(_ shape: BootShape) -> String {
        switch shape {
        case .home: "/"
        case .trackers: "/trackers"
        case .board: "/trackers/board"
        case .friends: "/friends"
        case .you: "/profile"
        case .checkin: "checkin"
        case .summary: "summary"
        case .form: "form"
        case .profile: "profile"
        case .record: "record"
        case .sub: "sub"
        case .firstRun: "first-run"
        case .neutral: "neutral"
        }
    }

    @Test func addressesMatchJS() throws {
        let fixture: Addresses = try JSShellFixture.load("js-shell-paths")
        // The boot each place draws is the shape of that place.
        #expect(fixture.bootPlaces == ["/": "HomeBoot", "/trackers": "TrackersBoot", "/trackers/board": "BoardBoot", "/friends": "FriendsBoot", "/profile": "YouBoot"])
        var rows = Mismatches()
        var counts: [String: Int] = [:]
        var thrown = 0
        for row in fixture.addresses {
            let name = JSShellFixture.show(row.p)
            rows.check(Self.name(GatePhase.signedOutView(row.p)), row.view, "signedOutView(\(name))")
            counts["view \(row.view)", default: 0] += 1
            let shape = GatePhase.bootShape(path: row.p)
            guard let want = row.shape else {
                // The web throws here; the port answers a profile.
                thrown += 1
                #expect(shape == .profile, "bootShape(\(name)) where shapeOf throws")
                continue
            }
            rows.check(Self.name(shape), want, "bootShape(\(name))")
            counts["shape \(want)", default: 0] += 1
        }
        rows.report("GatePhase over the fixture's addresses")
        for key in ["view landing", "view create-account", "view public", "view sign-in", "shape /", "shape /trackers", "shape /trackers/board", "shape /friends",
                    "shape /profile", "shape checkin", "shape summary", "shape form", "shape profile", "shape record", "shape sub"] {
            #expect(counts[key, default: 0] >= 2, "\(key) rows")
        }
        #expect(thrown >= 1, "no row where shapeOf throws")
    }
}
