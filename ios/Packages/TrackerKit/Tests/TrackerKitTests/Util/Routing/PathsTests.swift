import Foundation
import Testing
@testable import TrackerKit

/// 11 §2.2 and §2.15, and check-shell's `nav` groups (recordKind, paths,
/// recordTarget, publicPageOf, tabForPath, flowOf), then every row of
/// `js-shell-paths.json`. `@testable` for `ProfileTabName`, the helper kept
/// here until 06's `FriendsProfile` exists.
@Suite struct PathsTests {
    private static let ns = trackerNS
    private static let me = "did:plc:me"
    private static let mira = "did:plc:mira"
    private static let run = "at://did:plc:me/\(ns).number/run1"
    private static let run9 = "at://did:plc:mira/\(ns).number/run9"
    private static let spaceRun = "at://did:plc:me/space/\(ns).personal/self/did:plc:me/\(ns).number/r2"
    private static let ch = "at://did:plc:jonas/\(ns).challenge/c1"
    private static let entry = "at://did:plc:mira/\(ns).entry/e1"
    private static let account = RouteParser.Me(did: "did:plc:me")

    // MARK: 00 §3.14

    @Test func routeNames() {
        #expect(Place.allCases.map(\.rawValue) == ["home", "trackers", "friends", "you"])
        #expect([TrackerSuffix.history, .log].map(\.rawValue) == ["history", "log"])
        // The web's SECTION_IDS, with the native Health section before More.
        #expect(TrackerSettingsSection.allCases.map(\.rawValue) == ["details", "input", "goal", "checkins", "sharing", "connection", "health", "more"])
        #expect(NewTrackerStep.allCases.map(\.rawValue) == ["kind", "details", "goal", "who", "all"])
        #expect(NewTrackerStep.allCases.map(\.pathSegment) == ["", "details", "goal", "who", "all"])
        #expect(NewTrackerStep.allCases.map(Paths.newTrackerPath(step:))
            == ["/trackers/new", "/trackers/new/details", "/trackers/new/goal", "/trackers/new/who", "/trackers/new/all"])
        for step in NewTrackerStep.allCases {
            #expect(NewTrackerStep(pathSegment: step.pathSegment) == step)
        }
        #expect(NewTrackerStep(pathSegment: "kind") == nil)
        #expect(NewTrackerStep(pathSegment: "Details") == nil)
        // The form's four steps, and none for the one page; each step's path
        // is the form's own (trackerForm.js#pathForStep).
        #expect(NewTrackerStep.allCases.map(\.formStep) == [.kind, .details, .goal, .who, nil])
        for step in NewTrackerStep.allCases {
            #expect(TrackerForm.path(for: step.rawValue) == step.pathSegment)
            #expect(TrackerForm.step(forPath: step.pathSegment) == step.rawValue)
        }
        #expect(FlowKind.allCases.map(\.rawValue) == ["checkin", "summary", "form"])
        #expect([PublicPage.profile, .tracker, .challenge, .activity].map(\.rawValue) == ["profile", "tracker", "challenge", "activity"])
        #expect(Place.allCases.map(Paths.placePath) == ["/", "/trackers", "/friends", "/profile"])
    }

    // MARK: check-shell

    @Test func recordKind() {
        for substrate in ["number", "time", "list", "dataset", "game", "project"] {
            #expect(RouteParser.recordKind("\(Self.ns).\(substrate)") == .tracker, "\(substrate) is a tracker")
        }
        #expect(RouteParser.recordKind("\(Self.ns).challenge") == .challenge)
        #expect(RouteParser.recordKind("\(Self.ns).entry") == .entry)
        #expect(RouteParser.recordKind("\(Self.ns).folder") == .folder)
        // The check-ins record has no screen, nor has another lexicon.
        #expect(RouteParser.recordKind("\(Self.ns).checkins") == nil)
        #expect(RouteParser.recordKind("app.bsky.feed.post") == nil)
        #expect(RouteParser.recordKind(nil) == nil)
    }

    @Test func paths() {
        #expect(Paths.trackerPath(Self.run) == "/profile/did:plc:me/\(Self.ns).number/run1")
        #expect(Paths.trackerPath(Self.spaceRun) == "/space/did:plc:me/\(Self.ns).personal/self/did:plc:me/\(Self.ns).number/r2")
        // A bad URI falls back to Trackers.
        #expect(Paths.trackerPath("nonsense") == "/trackers")
        #expect(Paths.trackerPath(nil) == "/trackers")
        #expect(Paths.trackerPath(Self.run, suffix: .log) == "/profile/did:plc:me/\(Self.ns).number/run1/log")
        #expect(Paths.trackerHistoryPath(Self.run) == "/profile/did:plc:me/\(Self.ns).number/run1/history")
        #expect(Paths.trackerSettingsPath(Self.run) == "/profile/did:plc:me/\(Self.ns).number/run1/edit")
        #expect(Paths.trackerSettingsPath(Self.run, sectionNamed: "goal") == "/profile/did:plc:me/\(Self.ns).number/run1/edit/goal")
        #expect(Paths.trackerSettingsPath(Self.run, section: .goal) == "/profile/did:plc:me/\(Self.ns).number/run1/edit/goal")
        #expect(Paths.trackerSettingsPath(Self.run, sectionNamed: "") == "/profile/did:plc:me/\(Self.ns).number/run1/edit")
        #expect(Paths.trackerSettingsPath(Self.run, sectionNamed: nil) == "/profile/did:plc:me/\(Self.ns).number/run1/edit")
        #expect(Paths.trackerSettingsPath("nonsense", section: .goal) == "/trackers")
        // The section as a route carries it (00 §3.14: `AppRoute.trackerSettings(uri:section:)`), one or none.
        let carried: [TrackerSettingsSection?] = [.goal, nil, .health]
        #expect(carried.map { Paths.trackerSettingsPath(Self.run, section: $0) } == [
            "/profile/did:plc:me/\(Self.ns).number/run1/edit/goal",
            "/profile/did:plc:me/\(Self.ns).number/run1/edit",
            "/profile/did:plc:me/\(Self.ns).number/run1/edit/health",
        ])
        #expect(Paths.trackerSettingsPath(Self.run, section: nil) == "/profile/did:plc:me/\(Self.ns).number/run1/edit")
        // What a parsed path says of its section goes back into a path as the word it was.
        if case .trackerSettings(let section) = RouteParser.recordTarget("/profile/did:plc:me/\(Self.ns).number/run1/edit/zzz") {
            #expect(Paths.trackerSettingsPath(Self.run, sectionNamed: section) == "/profile/did:plc:me/\(Self.ns).number/run1/edit/zzz")
        } else {
            Issue.record("…/edit/zzz is a tracker's settings")
        }
        #expect(Paths.checkinPath("evening") == "/check-in/evening")
        #expect(Paths.checkinDonePath("evening") == "/check-in/evening/done")
        #expect(Paths.checkinSetupPath("new") == "/check-ins/new")
        // A DID's colons are encoded.
        #expect(Paths.profilePath("did:plc:mira") == "/profile/did%3Aplc%3Amira")
        #expect(Paths.profilePath("mira.bsky.social", tab: "people") == "/profile/mira.bsky.social/people")
        // No actor is You.
        #expect(Paths.profilePath(nil) == "/profile")
        #expect(Paths.profilePath("") == "/profile")
        #expect(Paths.activityPath("did:plc:mira", "e1") == "/activity/did%3Aplc%3Amira/e1")
        #expect(Paths.activityPath(Self.entry) == "/activity/did%3Aplc%3Amira/e1")
        // No entry falls back to Friends.
        #expect(Paths.activityPath(nil) == "/friends")
        #expect(Paths.activityPath("did:plc:mira") == "/friends")
        #expect(Paths.challengePath(Self.ch) == "/challenge/did%3Aplc%3Ajonas/c1")
        // A bad challenge URI falls back to Groups and challenges.
        #expect(Paths.challengePath("x") == "/friends/groups")
        #expect(Paths.challengePath(nil) == "/friends/groups")
    }

    /// 11 §2.2's own vectors.
    @Test func pathsOfTheSpec() {
        #expect(Paths.activityPath("did:plc:a", "r1") == "/activity/did%3Aplc%3Aa/r1")
        #expect(Paths.checkinPath("a b") == "/check-in/a%20b")
        // The encoder's own vector: encodeURIComponent('é@:/?').
        #expect(URIComponent.encode("\u{E9}@:/?") == "%C3%A9%40%3A%2F%3F")
        #expect(Paths.checkinPath("\u{E9}@:/?") == "/check-in/%C3%A9%40%3A%2F%3F")
        #expect(Paths.profilePath("\u{E9}@:/?", tab: "\u{E9}@:/?") == "/profile/%C3%A9%40%3A%2F%3F/%C3%A9%40%3A%2F%3F")
        #expect(Paths.groupPagePath("at://did:plc:a/x") == "/friends/groups?group=at%3A%2F%2Fdid%3Aplc%3Aa%2Fx")
        #expect(Paths.groupPagePath(nil) == "/friends/groups")
        #expect(Paths.groupPagePath("") == "/friends/groups")
        // An entry or a challenge in a space keeps its permalink.
        let spaceEntry = "at://did:plc:me/space/\(Self.ns).group/g1/did:plc:mira/\(Self.ns).entry/e2"
        let spaceChallenge = "at://did:plc:me/space/\(Self.ns).group/g1/did:plc:jonas/\(Self.ns).challenge/c2"
        #expect(Paths.activityPath(spaceEntry) == "/space/did:plc:me/\(Self.ns).group/g1/did:plc:mira/\(Self.ns).entry/e2")
        #expect(Paths.challengePath(spaceChallenge) == "/space/did:plc:me/\(Self.ns).group/g1/did:plc:jonas/\(Self.ns).challenge/c2")
        // Anything that starts with at:// is read as a URI, and the key is not looked at.
        #expect(Paths.activityPath("at://unparseable", "e1") == "/friends")
        #expect(Paths.activityPath(Self.entry, "ignored") == "/activity/did%3Aplc%3Amira/e1")
        #expect(Paths.homePath == "/")
        #expect(Paths.trackersPath == "/trackers")
        #expect(Paths.boardPath == "/trackers/board")
        #expect(Paths.newTrackerPath == "/trackers/new")
        #expect(Paths.youPath == "/profile")
        #expect(Paths.checkinsPath == "/check-ins")
        #expect(Paths.newChallengePath == "/friends/groups/new")
        #expect(Paths.newGroupPath == "/friends/groups/new-group")
        #expect(Paths.spacesPath == "/settings/spaces")
        #expect(Paths.invitesPath == "/settings/invites")
    }

    @Test func recordTarget() {
        let p = "/profile/did:plc:me/\(Self.ns).number/run1"
        #expect(RouteParser.recordTarget(p) == .tracker(suffix: nil))
        #expect(RouteParser.recordTarget("\(p)/history") == .tracker(suffix: .history))
        // The old log suffix.
        #expect(RouteParser.recordTarget("\(p)/log") == .tracker(suffix: .log))
        #expect(RouteParser.recordTarget("\(p)/edit") == .trackerSettings(section: nil))
        #expect(RouteParser.recordTarget("\(p)/edit/goal") == .trackerSettings(section: "goal"))
        // The path's own word, whatever it is: the settings screen decides.
        #expect(RouteParser.recordTarget("\(p)/edit/zzz") == .trackerSettings(section: "zzz"))
        #expect(RouteParser.recordTarget("\(p)/bogus") == .notFound)
        #expect(RouteParser.recordTarget("\(p)/zzz") == .notFound)
        // A handle in the link, and the space form.
        #expect(RouteParser.recordTarget("/profile/alice.bsky.social/\(Self.ns).time/t1") == .tracker(suffix: nil))
        #expect(RouteParser.recordTarget("/space/did:plc:me/\(Self.ns).personal/self/did:plc:me/\(Self.ns).list/l1") == .tracker(suffix: nil))
        #expect(RouteParser.recordTarget("/profile/did:plc:jonas/\(Self.ns).challenge/c1") == .challenge)
        // A challenge has no settings page, and takes no suffix.
        #expect(RouteParser.recordTarget("/profile/did:plc:jonas/\(Self.ns).challenge/c1/edit") == .notFound)
        #expect(RouteParser.recordTarget("/profile/did:plc:jonas/\(Self.ns).challenge/c1/x") == .notFound)
        #expect(RouteParser.recordTarget("/profile/did:plc:mira/\(Self.ns).entry/e1") == .activity)
        // A folder goes to Trackers by folder.
        #expect(RouteParser.recordTarget("/profile/did:plc:me/\(Self.ns).folder/f1") == .redirect("/trackers?group=folder"))
        #expect(RouteParser.recordTarget("/profile/did:plc:me/app.bsky.feed.post/x") == .notFound)
        // A profile is not a record.
        #expect(RouteParser.recordTarget("/profile/did:plc:me") == .notFound)
        #expect(RouteParser.recordTarget("/profile/%E0%A4%A/x/y") == .notFound)
        #expect(RouteParser.recordTarget("") == .notFound)
    }

    @Test func publicPageOf() {
        let mira = Self.mira
        let ns = Self.ns
        let run9 = Paths.trackerPath(Self.run9)
        let me = Self.me
        var cases: [(String, PublicPage?)] = [
            // A profile: a DID (as written, and encoded as profilePath writes it), a handle, "@".
            ("/profile/\(mira)", .profile),
            (Paths.profilePath(mira), .profile),
            ("/profile/miraokafor.bsky.social", .profile),
            ("/profile/@miraokafor.bsky.social", .profile),
            ("/profile/miraokafor.bsky.social/", .profile),
            ("/profile/miraokafor.bsky.social?ref=alexrivera.bsky.social", .profile),
            ("/profile/miraokafor.bsky.social#top", .profile),
            ("/profile/miraokafor.bsky.social/People", .profile),
            ("/profile/miraokafor.bsky.social/followers/", .profile),
            ("/profile/miraokafor.bsky.social/bogus", nil),
            // You and your profile's editor are yours; an actor named "edit" with a tab is a profile.
            ("/profile", nil),
            ("/profile/", nil),
            ("/profile/edit", nil),
            ("/profile/edit/", nil),
            ("/profile/edit/followers", .profile),
            // A tracker: plain and its history; its log sheet and its settings need an account.
            (run9, .tracker),
            ("\(run9)/", .tracker),
            (Paths.trackerHistoryPath(Self.run9), .tracker),
            ("\(run9)?ref=miraokafor.bsky.social", .tracker),
            ("/profile/did%3Aplc%3Amira/\(ns).number/run9", .tracker),
            ("/profile/miraokafor.bsky.social/\(ns).time/t1", .tracker),
            (Paths.trackerPath(Self.run9, suffix: .log), nil),
            (Paths.trackerSettingsPath(Self.run9), nil),
            (Paths.trackerSettingsPath(Self.run9, section: .goal), nil),
            ("\(run9)/bogus", nil),
            // A challenge and a check-in, by their own routes and their record permalinks.
            (Paths.challengePath(Self.ch), .challenge),
            ("/challenge/did:plc:jonas/c1", .challenge),
            ("/challenge/did:plc:jonas/c1/", .challenge),
            ("/challenge/did:plc:jonas/c1?ref=jonasberg.bsky.social", .challenge),
            ("/profile/did:plc:jonas/\(ns).challenge/c1", .challenge),
            ("/profile/jonasberg.bsky.social/\(ns).challenge/c1", .challenge),
            ("/profile/did:plc:jonas/\(ns).challenge/c1/edit", nil),
            ("/challenge/did:plc:jonas", nil),
            ("/challenge/did:plc:jonas/c1/extra", nil),
            (Paths.activityPath(Self.entry), .activity),
            ("/activity/did:plc:mira/e1/", .activity),
            ("/profile/\(mira)/\(ns).entry/e1", .activity),
            ("/profile/\(mira)/\(ns).entry/e1/history", nil),
            ("/activity/did:plc:mira", nil),
            // Not public: a folder, the space form (a space read needs a session), another lexicon.
            ("/profile/\(me)/\(ns).folder/f1", nil),
            (Paths.trackerPath(Self.spaceRun), nil),
            ("/space/\(me)/\(ns).group/g1/did:plc:jonas/\(ns).challenge/c2", nil),
            ("/space/\(me)/\(ns).group/g1/\(mira)/\(ns).entry/e2", nil),
            ("/profile/\(me)/app.bsky.feed.post/x", nil),
            ("/profile/\(me)/\(ns).checkins/self", nil),
            ("/profile/edit/\(ns).number/r1", nil),
            ("/profile/%E0%A4%A/\(ns).number/r1", nil),
            // Crafted: the router matches profile/edit in any case and escaped, finds nothing
            // at an empty segment, and a malformed escape names nobody. Trailing slashes still do.
            ("/profile/Edit", nil),
            ("/profile/EDIT", nil),
            ("/profile/%45dit", nil),
            ("/profile/%65dit", nil),
            ("/profile/eDiT/", nil),
            ("/profile//\(mira)", nil),
            ("//profile/\(mira)", nil),
            ("/profile/\(mira)//followers", nil),
            ("/profile/\(mira)//\(ns).number/run9", nil),
            ("/activity//\(mira)/e1", nil),
            ("/challenge//did:plc:jonas/c1", nil),
            ("/challenge/did:plc:jonas//c1", nil),
            ("/profile/\(mira)//", .profile),
            ("\(run9)//", .tracker),
            ("/profile/%E0%A4%A", nil),
            ("/profile/%E0%A4%A/followers", nil),
            ("/profile/\(mira)/%E0%A4%A", nil),
            ("/challenge/did:plc:jonas/%E0%A4%A", nil),
            ("/activity/%E0%A4%A/e1", nil),
            // No address.
            ("", nil),
        ]
        // Its tabs, today's and the older names.
        for tab in ["trackers", "check-ins", "badges", "followers", "following", "activity", "checkins", "people"] {
            cases.append((Paths.profilePath(mira, tab: tab), .profile))
        }
        for kind in ["number", "time", "list", "dataset", "game", "project"] {
            cases.append(("/profile/\(mira)/\(ns).\(kind)/r1", .tracker))
        }
        // Every other route.
        for path in ["/", "/friends", "/friends/groups", "/friends/groups/new", "/trackers", "/trackers/board", "/trackers/new", "/check-ins", "/check-in/evening",
                     "/settings", "/notifications", "/achievements", "/leaderboard", "/sign-in", "/create-account", "/feed", "/nowhere"] {
            cases.append((path, nil))
        }
        for (path, want) in cases {
            #expect(RouteParser.publicPageOf(path) == want, "\(path) → \(want.map(\.rawValue) ?? "nil")")
        }
    }

    /// 11 §2.15's table (its `publicPageOf` column; `signedOutView` is in
    /// GatePhaseTests).
    @Test func publicPageOfTheSpec() {
        let ns = Self.ns
        let rows: [(String, PublicPage?)] = [
            ("/", nil), ("/create-account/", nil), ("/sign-in", nil), ("/profile", nil), ("/profile/edit", nil), ("/profile/Edit", nil), ("/profile/%45dit", nil),
            ("/profile/mira.test", .profile), ("/profile/@mira.test/", .profile), ("/profile/did%3Aplc%3Amira", .profile), ("/profile/mira.test?ref=x#y", .profile),
            ("/profile/mira.test/badges", .profile), ("/profile/mira.test/activity", .profile), ("/profile/mira.test/followers", .profile),
            ("/profile/mira.test/zzz", nil), ("/profile//mira", nil), ("//profile/mira", nil), ("/profile/%E0%A4%A", nil),
            ("/profile/mira.test/\(ns).number/abc", .tracker), ("/profile/mira.test/\(ns).number/abc/history", .tracker),
            ("/profile/mira.test/\(ns).number/abc/log", nil), ("/profile/mira.test/\(ns).number/abc/edit", nil), ("/profile/mira.test/\(ns).folder/abc", nil),
            ("/profile/mira.test/app.bsky.feed.post/abc", nil),
            ("/profile/mira.test/\(ns).challenge/abc", .challenge), ("/challenge/did:plc:a/r1", .challenge),
            ("/profile/mira.test/\(ns).entry/abc", .activity), ("/activity/did:plc:a/r1", .activity),
            ("/challenge/did:plc:a", nil), ("/check-in/ev", nil), ("/check-ins", nil), ("/trackers", nil), ("/friends/groups?group=x", nil),
            ("/space/did:plc:a/\(ns).group/x/did:plc:a/\(ns).number/abc", nil),
        ]
        for (path, want) in rows {
            #expect(RouteParser.publicPageOf(path) == want, "\(path) → \(want.map(\.rawValue) ?? "nil")")
        }
    }

    @Test func tabForPath() {
        let ns = Self.ns
        let me = Self.me
        let cases: [(String, Place?)] = [
            ("/", .home),
            ("/trackers", .trackers),
            ("/trackers/board", .trackers),
            ("/trackers/new", nil),
            ("/check-in/evening", nil),
            ("/check-in/evening/done", nil),
            ("/check-ins", .you),
            ("/check-ins/evening", .you),
            ("/friends", .friends),
            ("/friends/groups", .friends),
            ("/challenge/did:plc:jonas/c1", .friends),
            ("/activity/did:plc:mira/e1", .friends),
            ("/profile", .you),
            ("/profile/edit", .you),
            ("/profile/\(me)", .you),
            ("/profile/did:plc:mira", .friends),
            ("/profile/did:plc:mira/people", .friends),
            ("/profile/\(me)/\(ns).number/run1", .trackers),
            ("/profile/did:plc:mira/\(ns).number/run9", .friends),
            ("/profile/did:plc:jonas/\(ns).challenge/c1", .friends),
            ("/profile/did:plc:mira/\(ns).entry/e1", .friends),
            ("/space/\(me)/\(ns).personal/self/\(me)/\(ns).number/r2", .trackers),
            ("/settings", .you),
            ("/settings/blocked", .you),
            ("/settings/spaces", .you),
            ("/settings/invites", .you),
            ("/friends/groups/new-group", .friends),
            ("/notifications", .you),
            ("/achievements", .you),
            ("/leaderboard", .you),
            ("/nowhere", nil),
            // A trailing slash.
            ("/trackers/", .trackers),
        ]
        for (path, want) in cases {
            #expect(RouteParser.tabForPath(path, me: Self.account) == want, "\(path) → \(want.map(\.rawValue) ?? "nil")")
        }
        let named = RouteParser.Me(did: me, handle: "alexrivera.bsky.social")
        // Your own profile by handle is You, whatever its case and with or without "@".
        #expect(RouteParser.tabForPath("/profile/alexrivera.bsky.social", me: named) == .you)
        #expect(RouteParser.tabForPath("/profile/@AlexRivera.bsky.social", me: named) == .you)
        // Your own tracker by handle is Trackers; someone else's is Friends.
        #expect(RouteParser.tabForPath("/profile/alexrivera.bsky.social/\(ns).number/run1", me: named) == .trackers)
        #expect(RouteParser.tabForPath("/profile/mira.bsky.social/\(ns).number/run9", me: named) == .friends)
        #expect(RouteParser.tabForPath("/profile/\(me)", me: named) == .you)
        #expect(RouteParser.isMe("alexrivera.bsky.social", named))
        #expect(!RouteParser.isMe("mira.bsky.social", named))
        #expect(!RouteParser.isMe("x", nil))
        // A malformed actor is someone's profile that cannot be found; /profile/Edit is your editor.
        #expect(RouteParser.tabForPath("/profile/%E0%A4%A", me: Self.account) == .friends)
        #expect(RouteParser.tabForPath("/profile/Edit", me: Self.account) == .you)
        // A DID is compared as it is written (`actor === did`): only a handle is read in lower case.
        #expect(RouteParser.isMe("did:plc:me", Self.account))
        #expect(!RouteParser.isMe("DID:PLC:ME", Self.account))
        #expect(!RouteParser.isMe("Did:plc:me", named))
        #expect(!RouteParser.isMe("did:plc:ME", RouteParser.Me(did: me, handle: "me.test")))
        #expect(RouteParser.tabForPath("/profile/DID:PLC:ME", me: Self.account) == .friends)
        #expect(RouteParser.tabForPath("/profile/DID:PLC:ME", me: named) == .friends)
        #expect(RouteParser.tabForPath("/profile/DID:PLC:ME/\(ns).number/run1", me: Self.account) == .friends)
        // A handle that is the DID's letters in another case is the handle, read in lower case.
        #expect(RouteParser.isMe("DID:PLC:ME", RouteParser.Me(did: "did:plc:other", handle: "did:plc:me")))
    }

    /// 11 §2.2's vectors, for me = did:plc:me / me.test.
    @Test func tabForPathOfTheSpec() {
        let me = RouteParser.Me(did: "did:plc:me", handle: "me.test")
        let rows: [(String, Place?)] = [
            ("/", .home), ("/trackers/new/x", nil), ("/check-in/ev", nil), ("/check-ins/x", .you), ("/profile/@ME.test", .you), ("/profile/other.test", .friends),
            ("/profile/me.test/\(Self.ns).number/abc", .trackers), ("/profile/other.test/\(Self.ns).number/abc", .friends), ("/zzz", nil),
            ("/profile/%E0%A4%A", .friends), ("/profile/Edit", .you), ("/profile/%45dit", .you),
        ]
        for (path, want) in rows {
            #expect(RouteParser.tabForPath(path, me: me) == want, "\(path) → \(want.map(\.rawValue) ?? "nil")")
        }
        // With no DID known a tracker's permalink is Trackers, and so is one in a space.
        #expect(RouteParser.tabForPath("/profile/other.test/\(Self.ns).number/abc", me: nil) == .trackers)
        #expect(RouteParser.tabForPath("/profile/other.test/\(Self.ns).number/abc", me: RouteParser.Me(did: "", handle: "me.test")) == .trackers)
        #expect(RouteParser.tabForPath("/space/did:plc:a/\(Self.ns).group/x/did:plc:other/\(Self.ns).number/abc", me: nil) == .trackers)
        // Another member's tracker in a group is a friend's; a challenge or an entry there is Friends.
        #expect(RouteParser.tabForPath("/space/did:plc:a/\(Self.ns).group/x/did:plc:other/\(Self.ns).number/abc", me: me) == .friends)
        #expect(RouteParser.tabForPath("/space/did:plc:a/\(Self.ns).group/x/did:plc:me/\(Self.ns).challenge/abc", me: me) == .friends)
        // A space path that does not parse is Trackers.
        #expect(RouteParser.tabForPath("/space/did:plc:a", me: me) == .trackers)
        // Any other collection under a profile is nowhere.
        #expect(RouteParser.tabForPath("/profile/me.test/app.bsky.feed.post/abc", me: me) == nil)
    }

    @Test func flowOf() {
        let cases: [(String, FlowKind?)] = [
            ("/check-in/evening", .checkin),
            ("/check-in/evening/", .checkin),
            ("/check-in/evening/done", .summary),
            ("/trackers/new", .form),
            ("/trackers/new/details", .form),
            ("/friends/groups/new", .form),
            ("/friends/groups/new-group", .form),
            ("/", nil),
            ("/check-ins/evening", nil),
            ("/check-in", nil),
            ("/trackers", nil),
            ("/trackers/newer", nil),
            ("/friends/groups", nil),
            ("/profile/edit", nil),
            // 11 §2.2.
            ("/check-in/ev/done/x", nil),
            ("/trackers/newx", nil),
            ("/check-ins/ev", nil),
            ("", nil),
        ]
        for (path, want) in cases {
            #expect(RouteParser.flowOf(path) == want, "\(path) → \(want.map(\.rawValue) ?? "nil")")
        }
    }

    /// 11 §2.2's route table: the legacy paths, and the two ways in.
    @Test func redirects() {
        let rows: [(String, String?)] = [
            ("/feed", "/friends"), ("/feed/x", "/friends"), ("/feed/x/y", "/friends"),
            ("/challenges", "/friends/groups"), ("/challenges/x", "/friends/groups"), ("/challenges/new", "/friends/groups/new"),
            ("/insights", "/trackers/board"), ("/insights/x", "/trackers/board"),
            ("/folder/x", "/trackers"), ("/folder", "/trackers"),
            ("/log", "/"), ("/log/x", "/"), ("/quick-log", "/"), ("/quick-log/x", "/"), ("/record", "/"),
            ("/sign-in", "/"), ("/create-account", "/"),
            // Read as the router reads it: either case, a trailing slash, an escape.
            ("/Feed/", "/friends"), ("/%66eed", "/friends"), ("/challenges/NEW/", "/friends/groups/new"), ("/feed?x=1#y", "/friends"),
            // Not one of them.
            ("/record/x", nil), ("/feedx", nil), ("/logs", nil), ("//feed", nil), ("feed", nil), ("/", nil), ("", nil), ("/friends", nil), ("/sign-in/x", nil),
            // Under /challenges, only "new" itself is the flow.
            ("/challenges/new/x", "/friends/groups"), ("/challenges//new", "/friends/groups"),
            // A line break is not part of what follows: LF, CR, U+2028 and U+2029, alone or inside.
            ("/feed/%0A", nil), ("/feed/%0D", nil), ("/feed/%E2%80%A8", nil), ("/feed/%E2%80%A9", nil),
            ("/feed/x%0Ay", nil), ("/feed/x%0Dy", nil), ("/feed/x%E2%80%A9y", nil), ("/folder/%0D", nil), ("/log/a/%E2%80%A9", nil),
            // The breaks that are none: U+0085, a vertical tab, a form feed.
            ("/feed/%C2%85", "/friends"), ("/feed/%0B", "/friends"), ("/feed/%0C", "/friends"),
            // A segment that does not decode leaves the whole path as written.
            ("/feed/%E0%A4%A", "/friends"), ("/%66eed/%E0%A4%A", nil),
        ]
        for (path, want) in rows {
            #expect(RouteParser.redirect(path) == want, "\(path) → \(want ?? "nil")")
        }
        #expect(RouteParser.redirects.count == 15)
    }

    /// `actor.toLowerCase() === 'edit'`, told by the bytes.
    @Test func lowersToAWord() {
        for text in ["edit", "Edit", "EDIT", "eDiT"] {
            #expect(PathText.lowers(text, to: "edit"), "\(text)")
        }
        // A dotted capital I is two code points in lower case, a dotless i stays one: neither is "i".
        for text in ["", "edi", "edit ", " edit", "edits", "ed\u{130}t", "ed\u{131}t", "\u{FF25}dit", "edi\u{307}t", "%45dit", "e\u{0}it"] {
            #expect(!PathText.lowers(text, to: "edit"), "\(JSShellFixture.show(text))")
        }
        #expect(PathText.lowers(String(repeating: "E", count: 4), to: "eeee"))
        // A long actor is told from the word without being lowered whole.
        #expect(!PathText.lowers("edit" + String(repeating: "X", count: 100_000), to: "edit"))
        #expect(PathText.sameLetter(UInt8(ascii: "Z"), UInt8(ascii: "z")))
        #expect(!PathText.sameLetter(UInt8(ascii: "@"), UInt8(ascii: "`")))
        #expect(!PathText.sameLetter(UInt8(ascii: "["), UInt8(ascii: "{")))
    }

    /// What `lowers` stands on: of every code point, only an ASCII letter
    /// lowers to one of "e", "d", "i" and "t", so the fold of the bytes and
    /// `toLowerCase() === 'edit'` say the same of any text. ("k" is the
    /// letter it would not hold for: the Kelvin sign lowers to it.)
    @Test func onlyAsciiLettersLowerToTheLettersOfEdit() {
        let letters = ["e", "d", "i", "t"]
        var lowering: [String] = []
        for value in UInt32(0)...0x10FFFF {
            guard let scalar = Unicode.Scalar(value) else { continue }
            let text = String(Character(scalar))
            let lowered = JSText.lowercased(text)
            if letters.contains(where: { JSText.utf8Equal(lowered, $0) }) { lowering.append(text) }
            for letter in letters where PathText.lowers(text, to: letter) != JSText.utf8Equal(lowered, letter) {
                Issue.record("U+\(String(value, radix: 16, uppercase: true)) and \(letter): lowers says \(PathText.lowers(text, to: letter))")
            }
        }
        #expect(lowering == ["D", "E", "I", "T", "d", "e", "i", "t"])
        #expect(JSText.utf8Equal(JSText.lowercased("\u{212A}"), "k"))
        // A whole actor, each way: one answer for the spellings a link can carry.
        for actor in ["edit", "EDIT", "Edit", "ed\u{130}t", "\u{212A}dit", "edit\u{301}", "e\u{3A3}it", "edi\u{1E6D}", "\u{FF45}\u{FF44}\u{FF49}\u{FF54}", "edit/", "editt", ""] {
            #expect(PathText.lowers(actor, to: "edit") == JSText.utf8Equal(JSText.lowercased(actor), "edit"), "\(JSShellFixture.show(actor))")
        }
    }

    /// The helper that stands in for 06's `FriendsProfile.profileTab`.
    @Test func profileTabNames() {
        #expect(ProfileTabName.resolve(nil) == "trackers")
        #expect(ProfileTabName.resolve("") == "trackers")
        for tab in ["check-ins", "badges", "followers", "following"] {
            #expect(ProfileTabName.resolve(tab) == tab)
        }
        #expect(ProfileTabName.resolve("activity") == "check-ins")
        #expect(ProfileTabName.resolve("people") == "followers")
        #expect(ProfileTabName.resolve("checkins") == "check-ins")
        #expect(ProfileTabName.resolve("People") == "followers")
        #expect(ProfileTabName.resolve("nonsense") == nil)
        #expect(ProfileTabName.isPeople("followers"))
        #expect(ProfileTabName.isPeople("following"))
        #expect(!ProfileTabName.isPeople("badges"))
        #expect(!ProfileTabName.isPeople(nil))
        // Every tab the routes know is one the profile maps (06 §5.18).
        for tab in Permalinks.profileTabs {
            #expect(ProfileTabName.resolve(tab) != nil, "\(tab)")
        }
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var constants: [String: String]
        var movers: [String: String]
        var kinds: [Kind]
        var built: [Built]
        var mine: [Mine]
        var addresses: [Address]
        var tabs: [Tab]
        var profileTabs: [ProfileTab]
        var redirects: [[String]]

        struct Kind: Decodable { var nsid: String?; var r: String? }
        struct Built: Decodable {
            var fn: String; var uri: String?; var suffix: String?; var section: String?; var id: String?
            var actor: String?; var tab: String?; var rkey: String?; var r: String
        }
        struct Mine: Decodable { var actor: String?; var me: JSShellFixture.Me?; var r: Bool }
        struct Address: Decodable {
            var p: String; var pub: String?; var flow: String?; var target: String?; var suffix: String?; var section: String?
            var to: String?; var redirect: String?; var tab: String?
        }
        struct Tab: Decodable { var p: String; var me: JSShellFixture.Me?; var r: String? }
        struct ProfileTab: Decodable { var param: String?; var r: String?; var people: Bool }
    }

    private static func fixture() throws -> Fixture {
        try JSShellFixture.load("js-shell-paths")
    }

    @Test func constantsAreTheWebs() throws {
        let fixture = try Self.fixture()
        let constants = [
            "HOME_PATH": Paths.homePath, "TRACKERS_PATH": Paths.trackersPath, "BOARD_PATH": Paths.boardPath, "NEW_TRACKER_PATH": Paths.newTrackerPath,
            "FRIENDS_PATH": Paths.friendsPath, "GROUPS_PATH": Paths.groupsPath, "NEW_CHALLENGE_PATH": Paths.newChallengePath, "NEW_GROUP_PATH": Paths.newGroupPath,
            "YOU_PATH": Paths.youPath, "CHECKINS_PATH": Paths.checkinsPath, "SETTINGS_PATH": Paths.settingsPath, "SPACES_PATH": Paths.spacesPath,
            "INVITES_PATH": Paths.invitesPath,
        ]
        #expect(constants == fixture.constants)
        let movers = [
            "openNotifications": Paths.notificationsPath, "openAchievements": Paths.achievementsPath, "openLeaderboard": Paths.leaderboardPath,
            "openEditProfile": Paths.editProfilePath, "openBlockedAccounts": Paths.blockedAccountsPath,
        ]
        #expect(movers == fixture.movers)
        // routes.jsx's redirects, in its order, then the two ways in.
        #expect(RouteParser.redirects.map { [$0.pattern, $0.target] } == fixture.redirects)
    }

    @Test func recordKindMatchesJS() throws {
        var rows = Mismatches()
        for row in try Self.fixture().kinds {
            rows.check(RouteParser.recordKind(row.nsid)?.rawValue, row.r, "recordKind(\(JSShellFixture.show(row.nsid)))")
        }
        rows.report("RouteParser.recordKind")
    }

    @Test func buildersMatchJS() throws {
        var rows = Mismatches()
        var seen: Set<String> = []
        var typed = 0
        for row in try Self.fixture().built {
            seen.insert(row.fn)
            let got: String
            switch row.fn {
            case "trackerPath":
                let suffix = row.suffix.flatMap(TrackerSuffix.init(rawValue:))
                #expect((row.suffix == nil) == (suffix == nil), "trackerPath is typed: \(row.suffix ?? "-") is no TrackerSuffix")
                got = Paths.trackerPath(row.uri, suffix: suffix)
            case "trackerHistoryPath": got = Paths.trackerHistoryPath(row.uri)
            case "trackerSettingsPath":
                got = Paths.trackerSettingsPath(row.uri, sectionNamed: row.section)
                // The typed spelling, for a section the enum has and for none.
                let section = row.section.flatMap(TrackerSettingsSection.init(rawValue:))
                if section != nil || (row.section ?? "").isEmpty {
                    typed += 1
                    rows.checkText(Paths.trackerSettingsPath(row.uri, section: section), row.r,
                                   "trackerSettingsPath(\(JSShellFixture.show(row.uri)), \(section.map { ".\($0.rawValue)" } ?? "nil"))")
                }
            case "challengePath": got = Paths.challengePath(row.uri)
            case "groupPagePath": got = Paths.groupPagePath(row.uri)
            case "activityPath": got = Paths.activityPath(row.uri, row.rkey)
            case "checkinPath": got = Paths.checkinPath(try #require(row.id))
            case "checkinDonePath": got = Paths.checkinDonePath(try #require(row.id))
            case "checkinSetupPath": got = Paths.checkinSetupPath(try #require(row.id))
            case "profilePath": got = Paths.profilePath(row.actor, tab: row.tab)
            default:
                Issue.record("the fixture has a builder this suite does not know: \(row.fn)")
                continue
            }
            let args = [row.uri, row.suffix, row.section, row.id, row.actor, row.tab, row.rkey].map(JSShellFixture.show).joined(separator: ", ")
            rows.checkText(got, row.r, "\(row.fn)(\(args))")
        }
        rows.report("Paths")
        #expect(seen.count == 10, "the builders the fixture ran: \(seen.sorted())")
        #expect(typed >= 40, "the settings paths asked by a typed section")
    }

    @Test func isMeMatchesJS() throws {
        var rows = Mismatches()
        var yes = 0
        for row in try Self.fixture().mine {
            if row.r { yes += 1 }
            rows.check(RouteParser.isMe(row.actor, row.me?.value), row.r, "isMe(\(JSShellFixture.show(row.actor)), \(row.me?.name ?? "null"))")
        }
        rows.report("RouteParser.isMe")
        #expect(yes >= 20, "the rows that are the account")
    }

    @Test func addressesMatchJS() throws {
        var rows = Mismatches()
        var counts: [String: Int] = [:]
        let standard = RouteParser.Me(did: "did:plc:me", handle: "me.test")
        for row in try Self.fixture().addresses {
            let name = JSShellFixture.show(row.p)
            rows.check(RouteParser.publicPageOf(row.p)?.rawValue, row.pub, "publicPageOf(\(name))")
            rows.check(RouteParser.flowOf(row.p)?.rawValue, row.flow, "flowOf(\(name))")
            rows.checkText(RouteParser.redirect(row.p), row.redirect, "redirect(\(name))")
            rows.check(RouteParser.tabForPath(row.p, me: standard)?.rawValue, row.tab, "tabForPath(\(name))")

            let target = RouteParser.recordTarget(row.p)
            let spelled: String
            switch target {
            case .tracker(let suffix):
                spelled = "Tracker"
                rows.check(suffix?.rawValue, row.suffix, "recordTarget(\(name)) suffix")
            case .trackerSettings(let section):
                spelled = "TrackerSettings"
                rows.checkText(section, row.section, "recordTarget(\(name)) section")
            case .challenge: spelled = "Challenge"
            case .activity: spelled = "Activity"
            case .redirect(let to):
                spelled = "redirect"
                rows.checkText(to, row.to, "recordTarget(\(name)) redirect")
            case .notFound: spelled = "NotFound"
            }
            rows.check(spelled, row.target ?? "NotFound", "recordTarget(\(name))")

            for key in ["pub \(row.pub ?? "-")", "flow \(row.flow ?? "-")", "target \(row.target ?? "-")", "redirect \(row.redirect ?? "-")", "tab \(row.tab ?? "-")"] {
                counts[key, default: 0] += 1
            }
        }
        rows.report("RouteParser over the fixture's addresses")
        // The addresses reach every answer.
        for key in ["pub profile", "pub tracker", "pub challenge", "pub activity", "flow checkin", "flow summary", "flow form", "target Tracker", "target TrackerSettings",
                    "target Challenge", "target Activity", "target redirect", "redirect /friends", "redirect /friends/groups", "redirect /friends/groups/new",
                    "redirect /trackers/board", "redirect /trackers", "redirect /", "tab home", "tab trackers", "tab friends", "tab you", "tab -"] {
            #expect(counts[key, default: 0] >= 2, "\(key) rows")
        }
    }

    @Test func tabForPathMatchesJS() throws {
        var rows = Mismatches()
        for row in try Self.fixture().tabs {
            rows.check(RouteParser.tabForPath(row.p, me: row.me?.value)?.rawValue, row.r, "tabForPath(\(JSShellFixture.show(row.p)), \(row.me?.name ?? "null"))")
        }
        rows.report("RouteParser.tabForPath")
        #expect(rows.checked >= 200)
    }

    @Test func profileTabMatchesJS() throws {
        var rows = Mismatches()
        for row in try Self.fixture().profileTabs {
            let tab = ProfileTabName.resolve(row.param)
            rows.checkText(tab, row.r, "profileTab(\(JSShellFixture.show(row.param)))")
            rows.check(ProfileTabName.isPeople(tab), row.people, "isPeopleTab(profileTab(\(JSShellFixture.show(row.param))))")
        }
        rows.report("ProfileTabName")
    }
}
