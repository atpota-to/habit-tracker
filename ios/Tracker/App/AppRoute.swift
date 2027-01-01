// Where the app can be (docs/ios/port/00-conventions.md §3.14; the pages each
// belongs to: 11-screens-home-checkin.md §2.2, 12-screens-trackers.md §1.2,
// 13-screens-social-you.md §1.2): a page on a tab's stack, or a flow over the
// tabs. A route carries identifiers only, so a stack can be saved and compared;
// what else a page starts from rides `RouteHints`.

import TrackerKit

/// A page that sits on a place's stack.
nonisolated enum AppRoute: Hashable, Codable, Sendable {
    case checkins
    /// `"new"` makes one.
    case checkinSetup(id: String)
    case tracker(uri: String, suffix: TrackerSuffix?)
    case trackerSettings(uri: String, section: TrackerSettingsSection?)
    /// No tab is the profile itself, on Trackers.
    case profile(actor: String, tab: ProfileTab?)
    case activity(uri: String)
    case challenge(uri: String)
    case group(uri: String)
    case groups
    /// A public folder's page (P8.4): yours, or the way to its owner's profile.
    case area(uri: String)
    case notifications, achievements, leaderboard
    case settings, blockedAccounts, spaces, invites, deleteAccount, editProfile
    /// A moderator's page (web D-64): nothing on it for anyone else.
    case moderation
    /// Native only: no web address (C-79).
    case acknowledgements
    /// Native only: no web address (25 §6).
    case appleHealth
    case notFound(path: String)
}

/// A flow: it covers the tabs until it is left.
nonisolated enum FlowRoute: Hashable, Codable, Sendable, Identifiable {
    case checkin(id: String)
    /// Its summary. No `rkey` is the occurrence that was answered last.
    case checkinDone(id: String, rkey: String?)
    case newTracker(step: NewTrackerStep, kind: KindID?, startIn: TrackerDestination?)
    case newChallenge, newGroup

    var id: Self { self }

    /// A check-in's cards or its summary.
    var isCheckin: Bool {
        switch self {
        case .checkin, .checkinDone: true
        default: false
        }
    }
}

extension AppRoute {
    /// The page's address on the web; nil for the two the web has no page for.
    /// Which place it belongs to, how the app moves to it and whether a visitor
    /// may read it are all asked of this.
    nonisolated var path: String? {
        switch self {
        case .checkins: Paths.checkinsPath
        case .checkinSetup(let id): Paths.checkinSetupPath(id)
        case .tracker(let uri, let suffix): Paths.trackerPath(uri, suffix: suffix?.rawValue)
        case .trackerSettings(let uri, let section): Paths.trackerSettingsPath(uri, section: section)
        case .profile(let actor, let tab): Paths.profilePath(actor, tab: tab?.rawValue)
        case .activity(let uri): Paths.activityPath(uri)
        case .challenge(let uri): Paths.challengePath(uri)
        case .group(let uri): Paths.groupPagePath(uri)
        case .groups: Paths.groupsPath
        case .area(let uri): (SpaceURI.isSpace(uri) ? nil : Permalinks.recordPath(forUri: uri)) ?? Paths.areasPath
        case .notifications: Paths.notificationsPath
        case .achievements: Paths.achievementsPath
        case .leaderboard: Paths.leaderboardPath
        case .settings: Paths.settingsPath
        case .blockedAccounts: Paths.blockedPath
        case .moderation: Paths.moderationPath
        case .spaces: Paths.spacesPath
        case .invites: Paths.invitesPath
        case .deleteAccount: Paths.deleteAccountPath
        case .editProfile: Paths.editProfilePath
        case .acknowledgements, .appleHealth: nil
        case .notFound(let path): path
        }
    }

    /// Whether a visitor reads it (D-22): a profile and its tabs, a tracker and
    /// its history, a challenge and a check-in, none of them in a space.
    nonisolated var isPublic: Bool {
        guard let path else { return false }
        return RouteParser.publicPageOf(path) != nil
    }

    /// The place whose stack it goes on; nil for a page of no place, which
    /// opens on the one you are in.
    nonisolated func place(me: RouteParser.Me?) -> Place? {
        switch self {
        // The web has no address for these two; both open from Settings.
        case .acknowledgements, .appleHealth: .you
        case .notFound: nil
        default: RouteParser.tabForPath(path, me: me)
        }
    }

    /// The record the page is about, as VoiceOver's way back to the row that
    /// opened it is keyed (11 §2.17).
    nonisolated var recordURI: String? {
        switch self {
        case .tracker(let uri, _), .trackerSettings(let uri, _), .activity(let uri), .challenge(let uri),
             .group(let uri), .area(let uri): uri
        default: nil
        }
    }
}

extension FlowRoute {
    /// The flow's address on the web.
    nonisolated var path: String {
        switch self {
        case .checkin(let id): Paths.checkinPath(id)
        case .checkinDone(let id, _): Paths.checkinDonePath(id)
        case .newTracker(let step, _, _): step == .kind ? Paths.newTrackerPath : "\(Paths.newTrackerPath)/\(step.rawValue)"
        case .newChallenge: Paths.newChallengePath
        case .newGroup: Paths.newGroupPath
        }
    }

    /// The page a flow opened from a link is left to (`BootScreen.jsx#FlowBoot`,
    /// 13 §1.2): Groups for a new challenge or a new group; the others leave to
    /// the place under them.
    nonisolated var parent: [AppRoute] {
        switch self {
        case .newChallenge, .newGroup: [.groups]
        case .checkin, .checkinDone, .newTracker: []
        }
    }

    /// The place under it when it is opened from a link.
    nonisolated var place: Place {
        switch self {
        case .checkin, .checkinDone: .home
        case .newTracker: .trackers
        case .newChallenge, .newGroup: .friends
        }
    }
}
