// The gate (docs/ios/port/11-screens-home-checkin.md §2.1, §2.15;
// `src/app/gate.js`, `src/app/BootScreen.jsx#shapeOf`): what the whole window
// draws, what a signed-out address draws, and the loading shape of a page
// before it lands. Pure: `AppRootView` draws it.
//
// The web's launch update gate, and the boot screen it holds for a reveal
// (`drawnPhase`), are not ported: the App Store updates a native app.

import Foundation

public enum GatePhase: String, Sendable, Equatable, CaseIterable {
    /// The session is resolving; or signed in with the first load still out;
    /// or signed in, online, over an empty snapshot with no load back yet.
    case booting
    /// An account's data was deleted here, and Done hasn't been pressed.
    case deleted
    /// The account you're in is being deleted, or this device couldn't let go
    /// of one that was.
    case deleting
    /// Nobody is signed in.
    case signedOut
    /// The account is asked to accept the terms, once for each version of them
    /// (D-40).
    case terms
    /// First run, or its replay.
    case onboarding
    /// The app.
    case ready

    /// The session, as the gate reads it.
    public struct Auth: Sendable, Hashable {
        /// The session check has answered.
        public var isReady: Bool
        public var isAuthenticated: Bool
        /// Signed in without having reached the backend.
        public var offline: Bool
        /// The newest version of the terms the account had accepted when it was
        /// opened; nil while that isn't known, which never asks.
        public var termsAccepted: Int?

        public init(isReady: Bool, isAuthenticated: Bool, offline: Bool = false, termsAccepted: Int? = nil) {
            self.isReady = isReady
            self.isAuthenticated = isAuthenticated
            self.offline = offline
            self.termsAccepted = termsAccepted
        }
    }

    /// The connection, as the gate reads it.
    public struct Sync: Sendable, Hashable {
        public var online: Bool

        public init(online: Bool) { self.online = online }
    }

    /// The deletions this device knows of, as the gate reads them
    /// (docs/design/account-deletion.md §4.2).
    public struct Deletion: Sendable, Hashable {
        /// One is done, and not yet acknowledged, whoever is signed in.
        public var isDone: Bool
        /// This device still holds something of one the server let go of.
        public var isStuck: Bool
        /// The account the app is in has begun, or its flag can't be read.
        public var isUnderWay: Bool

        public init(isDone: Bool = false, isStuck: Bool = false, isUnderWay: Bool = false) {
            self.isDone = isDone
            self.isStuck = isStuck
            self.isUnderWay = isUnderWay
        }
    }

    /// `gatePhase`.
    public static func of(
        auth: Auth, store: OnboardingFacts, sync: Sync, onboardingOpen: Bool, deletion: Deletion = Deletion()
    ) -> GatePhase {
        if !auth.isReady { return .booting }
        if deletion.isDone { return .deleted }
        if deletion.isStuck { return .deleting }
        if !auth.isAuthenticated { return .signedOut }
        if deletion.isUnderWay { return .deleting }
        // Before the account's own records are waited for: nothing of them is
        // asked about, and it holds nobody whose answer isn't known.
        if Terms.isDue(auth.termsAccepted) { return .terms }
        if store.load.status == .idle || store.load.status == .loading { return .booting }
        if onboardingOpen || Onboarding.needsOnboarding(store, online: sync.online) { return .onboarding }
        if awaitingFirstLoad(auth: auth, store: store, sync: sync) { return .booting }
        return .ready
    }

    /// `awaitingFirstLoad`: an empty snapshot painted, online, with no load
    /// back yet this session. It waits, so Home never paints and is then
    /// pulled into first run under a tap. Any load that comes back ends it, as
    /// does being offline or the backend out of reach, where first run never
    /// opens.
    public static func awaitingFirstLoad(auth: Auth, store: OnboardingFacts, sync: Sync) -> Bool {
        guard store.load.status == .ready, store.load.loadedAt == nil, store.load.settledAt == nil else { return false }
        guard sync.online, !auth.offline else { return false }
        return Onboarding.looksFirstRun(store)
    }
}

/// What a signed-out address draws (the phase stays `.signedOut`).
public enum SignedOutView: Sendable, Equatable { case landing, createAccount, publicPage, signIn }

/// The app's chrome round the boot screen at an address that is no flow's.
public enum BootChrome: Sendable, Equatable {
    /// All of it: the tab bar on a phone, the sidebar where there is one.
    case shell
    /// The sidebar where there is one, and no tab bar: someone is signed in
    /// and first run may be what comes next. The tabs wait, so none show
    /// before first run replaces them; the sidebar is drawn all the same,
    /// since the page's shapes are the app's already and would move aside
    /// when it landed.
    case side
    /// None: nobody is known to be signed in, or the device is offline with
    /// nothing to show (the boot screen says why).
    case bare
}

/// How a flow's address boots.
public enum FlowBootShape: Sendable, Equatable { case flow, neutral }

/// What the whole window is while the app boots.
public enum BootScreen: Sendable, Equatable {
    /// Nobody is known to be signed in: the app's mark (`SplashMotion`).
    case splash
    /// The page that is coming, in its chrome; a flow as the flow.
    case shell, side, flow
    /// The session resolved, and no connection to load with: it says so.
    case offline
}

/// Whose skeleton the boot screen draws.
public enum BootShape: Sendable, Equatable {
    /// The four places' own pages, and the board.
    case home, trackers, board, friends, you
    /// `RouteParser.flowOf`.
    case checkin, summary, form
    /// Someone's profile and its views; a tracker or a challenge; an area; any
    /// other page.
    case profile, record, area, sub
    /// Only when a caller passes them.
    case firstRun, neutral
}

extension GatePhase {
    /// `signedOutView`: the landing, Create an account, a public page read
    /// only, else the sign-in, which returns to the address. A trailing slash,
    /// the query and the hash don't change the answer.
    public static func signedOutView(_ path: String) -> SignedOutView {
        let address = PathText.beforeQuery(path)
        let p = PathText.rooted(address)
        if p == Paths.homePath { return .landing }
        if p == Paths.createAccountPath { return .createAccount }
        // The address as it is: `publicPageOf` refuses `//profile/x`, which
        // the router doesn't match either.
        return RouteParser.publicPageOf(address) == nil ? .signIn : .publicPage
    }

    /// `bootChrome`, by what is known. The session resolving: `.shell` on a
    /// device that had one, `.side` when a sign-in has just come back
    /// (`signingIn`), else `.bare`. Signed in with the store not started yet
    /// (`storeIdle`, one frame): what the session's wait drew. Then `.bare`
    /// offline, `.shell` once the preferences say first run is done, and
    /// `.side` until then.
    ///
    /// - Parameters:
    ///   - offline: The session resolved and the device is offline.
    ///   - hadSession: What this device knew as the app launched
    ///     (`AuthSession.hadSessionAtLaunch`).
    ///   - signingIn: The web's sign-in comes back as a page load; the app's
    ///     comes back inside it with the session known, so it passes none.
    public static func bootChrome(authReady: Bool, storeIdle: Bool = false, onboardedAt: String?, offline: Bool, hadSession: Bool,
                                  signingIn: Bool = false) -> BootChrome {
        if !authReady { return hadSession ? .shell : signingIn ? .side : .bare }
        if storeIdle { return hadSession ? .shell : .side }
        if offline { return .bare }
        return (onboardedAt ?? "").isEmpty ? .side : .shell
    }

    /// `flowBootShape`: a flow's own page once someone may be signed in, a
    /// plain one while nobody is known (the sign-in may be next); nil for any
    /// other address, or offline (the boot screen says why).
    public static func flowBootShape(authReady: Bool, isFlow: Bool, offline: Bool, hadSession: Bool) -> FlowBootShape? {
        guard isFlow, !offline else { return nil }
        return authReady || hadSession ? .flow : .neutral
    }

    /// `bootChrome` and `flowBootShape` as one answer: the splash stands in
    /// both their places with nobody known, whatever the address.
    ///
    /// - Parameters:
    ///   - hadSession: This device has held a session.
    ///   - hadSessionAtLaunch: As `bootChrome` takes it.
    public static func bootScreen(authReady: Bool, storeIdle: Bool = false, onboardedAt: String?, isFlow: Bool, online: Bool,
                                  hadSession: Bool, hadSessionAtLaunch: Bool) -> BootScreen {
        let offline = authReady && !online
        switch flowBootShape(authReady: authReady, isFlow: isFlow, offline: offline, hadSession: hadSession) {
        case .neutral?: return .splash
        case .flow?: return .flow
        case nil: break
        }
        switch bootChrome(authReady: authReady, storeIdle: storeIdle, onboardedAt: onboardedAt, offline: offline,
                          hadSession: hadSessionAtLaunch) {
        case .shell: return .shell
        case .side: return .side
        case .bare: return offline ? .offline : .splash
        }
    }

    /// `shapeOf`: the boot screen's shape from the address.
    public static func bootShape(path: String) -> BootShape {
        let p = PathText.rooted(PathText.beforeQuery(path))
        switch p {
        case Paths.homePath: return .home
        case Paths.listPath: return .trackers
        case Paths.boardPath: return .board
        case Paths.friendsPath: return .friends
        case Paths.youPath: return .you
        default: break
        }
        switch RouteParser.flowOf(p) {
        case .checkin?: return .checkin
        case .summary?: return .summary
        case .form?: return .form
        case nil: break
        }
        switch RouteParser.publicPageOf(p) {
        case .profile?:
            // A people list is a page of its own.
            let segs = PathText.segments(p)
            guard segs.count > 3, let tab = URIComponent.decode(segs[3]) else { return .profile }
            return FriendsProfile.isPeopleTab(FriendsProfile.profileTab(tab)) ? .sub : .profile
        case .challenge?: return .record
        case .tracker?: return PathText.segments(p).last == TrackerSuffix.history.rawValue ? .sub : .record
        case .activity?, .legal?: return .sub
        case nil:
            let segs = PathText.segments(p)
            return segs.count > 3 && RouteParser.recordKind(segs[3]) == .folder ? .area : .sub
        }
    }
}
