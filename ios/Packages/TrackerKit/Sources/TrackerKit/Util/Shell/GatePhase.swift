// app/gate.js and app/BootScreen.jsx#shapeOf (11 §2.1, §2.15): what the
// root of the app draws.
//
//   booting      the session is resolving; or signed in with the first load
//                still out; or signed in, online, with a snapshot that looks
//                like first run and no load back yet this session
//   signed out   nobody is signed in
//   onboarding   first run, or a replay of it
//   ready        the app
//
// Holding an empty snapshot on the boot screen is what stops Home painting
// and then being pulled into first run when the load lands. The hold ends
// when any load comes back, or at once offline or with the backend
// unreachable, where first run never opens.
//
// The web also holds the boot screen while a new build installs
// (utils/updateGate.js). The App Store updates a native app, so that hold is
// not ported.

/// The gate's decision.
public enum GatePhase: String, Sendable, Equatable, CaseIterable {
    case booting
    case signedOut = "signed-out"
    case onboarding
    case ready
}

/// What a signed-out address draws. The phase is `.signedOut` for all four.
public enum SignedOutView: Sendable, Equatable {
    /// `/`.
    case landing
    /// `/create-account`.
    case createAccount
    /// A public page, read only (`RouteParser.publicPageOf`).
    case publicPage
    /// Any other address: the sign-in, which returns there.
    case signIn
}

/// Whether a booting address is drawn inside the app's chrome (the tab bar,
/// the sidebar) or alone.
public enum BootChrome: Sendable, Equatable { case shell, bare }

/// How a flow's address boots: as the flow, or as a plain page while nobody
/// is known to be signed in.
public enum FlowBootShape: Sendable, Equatable { case flow, neutral }

/// The loading shape of an address: the page that draws there, as blocks.
public enum BootShape: Sendable, Equatable {
    case home, trackers, board, friends, you      // the four places' own pages, and the board
    case checkin, summary, form                    // RouteParser.flowOf
    case profile, record, sub                      // someone's profile and its views; a tracker or a challenge; any other page
    case firstRun, neutral                         // only when passed
}

/// What the gate reads of the session (the web's `useAuth()`).
public struct GateAuth: Sendable, Hashable {
    /// The session has resolved, to an account or to none.
    public var isReady: Bool
    public var isAuthenticated: Bool
    /// The backend did not answer at launch: the app runs on the saved
    /// session.
    public var offline: Bool

    public init(isReady: Bool, isAuthenticated: Bool = false, offline: Bool = false) {
        self.isReady = isReady
        self.isAuthenticated = isAuthenticated
        self.offline = offline
    }
}

/// The tracker store's load status, as the gate reads it.
public enum GateLoadStatus: String, Sendable, Hashable, CaseIterable { case idle, loading, ready, error }

/// What the gate reads of the tracker store: three facts of its load, and
/// 05's `Onboarding.looksFirstRun` of the same store as it answered.
/// Whether first run opens is not handed in: the gate works it out of
/// these (`GatePhase.needsOnboarding`), as gate.js asks it, so no store
/// can say one thing by its facts and another by a flag.
public struct GateStore: Sendable, Hashable {
    public var status: GateLoadStatus
    /// A load whose every read came back has landed this session
    /// (`loadedAt` is set).
    public var loaded: Bool
    /// Any load has come back this session, partial and failed ones
    /// included (`settledAt` is set).
    public var settled: Bool
    /// What the store holds looks like first run (no trackers, no folders,
    /// no `onboardedAt`), whether or not a load has confirmed it.
    public var looksFirstRun: Bool

    public init(status: GateLoadStatus, loaded: Bool = false, settled: Bool = false, looksFirstRun: Bool = false) {
        self.status = status
        self.loaded = loaded
        self.settled = settled
        self.looksFirstRun = looksFirstRun
    }
}

/// What the gate reads of the sync status.
public struct GateSync: Sendable, Hashable {
    public var online: Bool

    public init(online: Bool) {
        self.online = online
    }
}

extension GatePhase {
    /// gatePhase.
    public static func of(auth: GateAuth, store: GateStore, sync: GateSync, onboardingOpen: Bool) -> GatePhase {
        if !auth.isReady { return .booting }
        if !auth.isAuthenticated { return .signedOut }
        if store.status == .idle || store.status == .loading { return .booting }
        if onboardingOpen || needsOnboarding(store: store, sync: sync) { return .onboarding }
        if awaitingFirstLoad(auth: auth, store: store, sync: sync) { return .booting }
        return .ready
    }

    /// utils/onboarding.js#needsOnboarding, over what the gate holds:
    /// whether first run opens on its own. Only for an account a whole
    /// load has just confirmed is empty, online: never from the snapshot,
    /// after a failed or partial load, or offline.
    public static func needsOnboarding(store: GateStore, sync: GateSync) -> Bool {
        if store.status != .ready { return false }
        if !store.loaded { return false }
        if !sync.online { return false }
        return store.looksFirstRun
    }

    /// awaitingFirstLoad: an empty snapshot painted, online, with no load
    /// back yet this session.
    public static func awaitingFirstLoad(auth: GateAuth, store: GateStore, sync: GateSync) -> Bool {
        if store.status != .ready { return false }
        if store.loaded || store.settled { return false }
        if !sync.online || auth.offline { return false }
        return store.looksFirstRun
    }

    /// signedOutView: what a signed-out address draws. A trailing slash,
    /// the query and the hash do not change the answer; an empty segment
    /// inside the path or a segment that does not percent-decode is the
    /// sign-in.
    public static func signedOutView(_ path: String) -> SignedOutView {
        let pathname = PathText.beforeQuery(path)
        let p = PathText.rooted(pathname)
        if PathText.same(p, "/") { return .landing }
        if PathText.same(p, "/create-account") { return .createAccount }
        // The address as it is: publicPageOf refuses `//profile/x`, which
        // the web's router does not match either.
        if RouteParser.publicPageOf(pathname) != nil { return .publicPage }
        return .signIn
    }

    /// flowBootShape: how a flow's address (`RouteParser.flowOf`) boots.
    /// nil for any other address, and offline, where the boot screen says
    /// why. `.flow` once someone may be signed in (the session resolved, or
    /// this device had one); `.neutral` while nobody is known, since the
    /// sign-in may well be next.
    public static func flowBootShape(authReady: Bool, isFlow: Bool, offline: Bool, hadSession: Bool) -> FlowBootShape? {
        if !isFlow || offline { return nil }
        return authReady || hadSession ? .flow : .neutral
    }

    /// bootChrome: whether any other address boots inside the app's chrome,
    /// or bare when first run may be what comes next, so no tabs show
    /// before it replaces them.
    ///
    /// While the session resolves: `.shell` for a device that had one, else
    /// `.bare`. Signed in: `.bare` offline; else `.shell` once the store
    /// holds a preferences record with `onboardedAt` (the load publishes it
    /// the moment its read lands), since first run then never opens. An
    /// empty `onboardedAt` is none, as the web reads it.
    public static func bootChrome(authReady: Bool, onboardedAt: String?, offline: Bool, hadSession: Bool) -> BootChrome {
        if !authReady { return hadSession ? .shell : .bare }
        if offline { return .bare }
        return (onboardedAt ?? "").isEmpty ? .bare : .shell
    }

    /// BootScreen.jsx#shapeOf: the shape of the page that draws at an
    /// address. `.firstRun` and `.neutral` are never answered here: a
    /// caller passes them.
    ///
    /// The four places and the board are their own shapes; a flow is its
    /// own. Someone's profile and its views are `.profile`, its lists of
    /// people `.sub`. A challenge, and a tracker's permalink that does not
    /// end in `/history`, are `.record`. Anything else is `.sub`.
    ///
    /// `path` is a URL's path (`location.pathname`), which holds no `?` and
    /// no `#`. With one left in the path the web's function can throw: it
    /// finds the page from the path cut at the mark and the tab from the
    /// path uncut, and a tab that does not percent-decode throws
    /// (`/profile/x/badges?x=%E0%A4%A`, `/profile/x/#%`). This answers
    /// `.profile` there.
    public static func bootShape(path: String) -> BootShape {
        let p = PathText.rooted(path)
        let places: [(String, BootShape)] = [
            (Paths.homePath, .home), (Paths.trackersPath, .trackers), (Paths.boardPath, .board), (Paths.friendsPath, .friends), (Paths.youPath, .you),
        ]
        if let place = places.first(where: { PathText.same($0.0, p) }) { return place.1 }
        switch RouteParser.flowOf(p) {
        case .checkin?: return .checkin
        case .summary?: return .summary
        case .form?: return .form
        case nil: break
        }
        let page = RouteParser.publicPageOf(p)
        if page == .profile {
            let parts = PathText.pieces(p)
            if parts.count > 3, !parts[3].isEmpty, let tab = URIComponent.decode(parts[3]), ProfileTabName.isPeople(ProfileTabName.resolve(tab)) {
                return .sub
            }
            return .profile
        }
        if page == .challenge || (page == .tracker && !PathText.ends(p, with: "/history")) { return .record }
        return .sub
    }
}
