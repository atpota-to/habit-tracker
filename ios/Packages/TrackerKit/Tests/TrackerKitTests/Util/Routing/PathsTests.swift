// Paths, LegalPage and RouteParser
// (docs/ios/port/11-screens-home-checkin.md §2.2, §2.15, §10.3;
// scripts/check-shell.mjs `nav · …`). `openArea`'s cases are the app mover's
// (`AppRouter`), over 08's `areaPath`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct PathsTests {
    private static let me = "did:plc:me"
    private static let ns = "app.ethogram"
    private static let mira = "did:plc:mira"
    private let run = "at://did:plc:me/app.ethogram.number/run1"
    private let spaceRun = "at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/r2"
    private let challenge = "at://did:plc:jonas/app.ethogram.challenge/c1"
    private let entry = "at://did:plc:mira/app.ethogram.entry/e1"

    // MARK: nav · recordKind

    @Test func recordKinds() {
        for s in ["number", "time", "list", "dataset", "game", "project"] {
            #expect(RouteParser.recordKind("\(Self.ns).\(s)") == .tracker, "\(s)")
        }
        #expect(RouteParser.recordKind("\(Self.ns).challenge") == .challenge)
        #expect(RouteParser.recordKind("\(Self.ns).entry") == .entry)
        #expect(RouteParser.recordKind("\(Self.ns).folder") == .folder)
        #expect(RouteParser.recordKind("\(Self.ns).checkins") == nil)
        #expect(RouteParser.recordKind("app.bsky.feed.post") == nil)
        #expect(RouteParser.recordKind(nil) == nil)
    }

    // MARK: nav · paths

    @Test func buildsPaths() {
        let me = Self.me, ns = Self.ns
        #expect(Paths.trackerPath(run) == "/profile/\(me)/\(ns).number/run1")
        #expect(Paths.trackerPath(spaceRun) == "/space/\(me)/\(ns).personal/self/\(me)/\(ns).number/r2")
        #expect(Paths.trackerPath("nonsense") == Paths.trackersPath, "a bad uri falls back to Trackers")
        #expect(Paths.trackerPath(nil) == Paths.trackersPath)
        #expect(Paths.trackerPath(run, suffix: "log") == "/profile/\(me)/\(ns).number/run1/log")
        #expect(Paths.trackerHistoryPath(run) == "/profile/\(me)/\(ns).number/run1/history")
        #expect(Paths.trackerSettingsPath(run) == "/profile/\(me)/\(ns).number/run1/edit")
        #expect(Paths.trackerSettingsPath(run, section: .goal) == "/profile/\(me)/\(ns).number/run1/edit/goal")
        #expect(Paths.checkinPath("evening") == "/check-in/evening")
        #expect(Paths.checkinDonePath("evening") == "/check-in/evening/done")
        #expect(Paths.checkinSetupPath("new") == "/check-ins/new")
        #expect(Paths.profilePath("did:plc:mira") == "/profile/did%3Aplc%3Amira")
        #expect(Paths.profilePath("mira.bsky.social", tab: "people") == "/profile/mira.bsky.social/people")
        #expect(Paths.profilePath(nil) == "/profile")
        #expect(Paths.profilePath("") == "/profile")
        #expect(Paths.activityPath(did: "did:plc:mira", rkey: "e1") == "/activity/did%3Aplc%3Amira/e1")
        #expect(Paths.activityPath(entry) == "/activity/did%3Aplc%3Amira/e1")
        #expect(Paths.activityPath(nil) == "/friends")
        #expect(Paths.challengePath(challenge) == "/challenge/did%3Aplc%3Ajonas/c1")
        #expect(Paths.challengePath("x") == "/friends/groups")
        #expect(Paths.areasPath == "/trackers?group=folder")
    }

    /// 11 §2.2 "Encoding" and "Exact behaviours".
    @Test func encodesAndFallsBackAsTheWeb() {
        #expect(Paths.activityPath(did: "did:plc:a", rkey: "r1") == "/activity/did%3Aplc%3Aa/r1")
        #expect(Paths.checkinPath("a b") == "/check-in/a%20b")
        #expect(URIComponent.encode("é@:/?") == "%C3%A9%40%3A%2F%3F")
        #expect(URIComponent.encode("-_.!~*'()") == "-_.!~*'()")
        #expect(Paths.groupPagePath("at://did:plc:a/x") == "/friends/groups?group=at%3A%2F%2Fdid%3Aplc%3Aa%2Fx")
        #expect(Paths.groupPagePath(nil) == "/friends/groups")
        #expect(Paths.groupPagePath("") == "/friends/groups")
        let space = "at:space/did:plc:a/\(Self.ns).group/x/did:plc:b/\(Self.ns)"
        #expect(Paths.activityPath("\(space).entry/e1") == "/space/did:plc:a/\(Self.ns).group/x/did:plc:b/\(Self.ns).entry/e1")
        #expect(Paths.challengePath("\(space).challenge/c1")
            == "/space/did:plc:a/\(Self.ns).group/x/did:plc:b/\(Self.ns).challenge/c1")
        #expect(Paths.activityPath("at://did:plc:a") == "/friends")
        #expect(Paths.activityPath("at:space/did:plc:a/\(Self.ns).group/x") == "/friends")
        #expect(Paths.activityPath(did: "did:plc:a", rkey: nil) == "/friends")
        #expect(Paths.challengePath(nil) == "/friends/groups")
    }

    @Test func constantsAreTheWebs() {
        let want = ["/", "/trackers", "/trackers/board", "/trackers/new", "/friends", "/friends/groups", "/friends/groups/new",
                    "/friends/groups/new-group", "/profile", "/profile/edit", "/check-ins", "/settings", "/settings/blocked",
                    "/settings/spaces", "/settings/invites", "/settings/delete-account", "/notifications", "/achievements", "/leaderboard", "/sign-in",
                    "/create-account", "/privacy", "/terms", "/contact"]
        let got = [Paths.homePath, Paths.listPath, Paths.boardPath, Paths.newTrackerPath, Paths.friendsPath, Paths.groupsPath,
                   Paths.newChallengePath, Paths.newGroupPath, Paths.youPath, Paths.editProfilePath, Paths.checkinsPath,
                   Paths.settingsPath, Paths.blockedPath, Paths.spacesPath, Paths.invitesPath, Paths.deleteAccountPath, Paths.notificationsPath,
                   Paths.achievementsPath, Paths.leaderboardPath, Paths.signInPath, Paths.createAccountPath, Paths.privacyPath,
                   Paths.termsPath, Paths.contactPath]
        #expect(got == want)
        // Trackers opens on its board (web D-39): both views keep their addresses.
        #expect(Paths.trackersPath == "/trackers/board" && Paths.boardPath == Paths.trackersPath)
        #expect(Paths.areasPath.hasPrefix("\(Paths.listPath)?"), "the list: only it makes areas and links their pages")
        #expect(TrackerSettingsSection.allCases.map(\.rawValue)
            == ["details", "input", "goal", "metrics", "checkins", "sharing", "connection", "health", "more"])
        #expect(NewTrackerStep.allCases.map(\.formStep) == [.kind, .details, .goal, .who, nil])
    }

    // MARK: nav · recordTarget (the kept permalinks)

    @Test func recordTargets() {
        let me = Self.me, ns = Self.ns
        let p = "/profile/\(me)/\(ns).number/run1"
        let rows: [(String?, RecordTarget)] = [
            (p, .tracker(suffix: nil)), ("\(p)/history", .tracker(suffix: .history)), ("\(p)/log", .tracker(suffix: .log)),
            ("\(p)/edit", .settings(section: nil)), ("\(p)/edit/goal", .settings(section: "goal")),
            ("\(p)/bogus", .notFound), ("\(p)/zzz", .notFound),
            ("/profile/alice.bsky.social/\(ns).time/t1", .tracker(suffix: nil)),
            ("/space/\(me)/\(ns).personal/self/\(me)/\(ns).list/l1", .tracker(suffix: nil)),
            ("/profile/did:plc:jonas/\(ns).challenge/c1", .challenge),
            ("/profile/did:plc:jonas/\(ns).challenge/c1/edit", .notFound),
            ("/profile/did:plc:jonas/\(ns).challenge/abc/x", .notFound),
            ("/profile/did:plc:mira/\(ns).entry/e1", .activity),
            ("/profile/\(me)/\(ns).folder/f1", .area),
            ("/profile/alice.bsky.social/\(ns).folder/f1", .area),
            ("/profile/\(me)/\(ns).folder/f1/edit", .notFound), ("/profile/\(me)/\(ns).folder/f1/edit/details", .notFound),
            ("/profile/\(me)/\(ns).folder/f1/history", .notFound), ("/profile/\(me)/\(ns).folder/f1/log", .notFound),
            ("/profile/\(me)/\(ns).folder/f1/bogus", .notFound),
            ("/space/\(me)/\(ns).group/g1/\(me)/\(ns).folder/f2", .notFound),
            ("/space/\(me)/\(ns).personal/self/\(me)/\(ns).folder/f3", .notFound),
            ("/profile/\(me)/app.bsky.feed.post/x", .notFound), ("/profile/\(me)", .notFound),
            ("/profile/%E0%A4%A/x/y", .notFound), (nil, .notFound),
            ("\(p)/edit/goal?from=x#y", .settings(section: "goal")),
        ]
        for (path, want) in rows { #expect(RouteParser.recordTarget(path) == want, "\(path ?? "nil")") }
    }

    // MARK: nav · publicPageOf (P6.19)

    @Test func publicPages() {
        let ns = Self.ns, mira = Self.mira, me = Self.me
        let run9 = Paths.trackerPath("at://\(mira)/\(ns).number/run9")
        let encoded = URIComponent.encode(mira)
        var rows: [(String?, PublicPage?)] = [
            ("/profile/\(mira)", .profile), (Paths.profilePath(mira), .profile), ("/profile/miraokafor.bsky.social", .profile),
            ("/profile/@miraokafor.bsky.social", .profile), ("/profile/miraokafor.bsky.social/", .profile),
            ("/profile/miraokafor.bsky.social?ref=alexrivera.bsky.social", .profile),
            ("/profile/miraokafor.bsky.social#top", .profile),
            ("/profile/miraokafor.bsky.social/People", .profile), ("/profile/miraokafor.bsky.social/followers/", .profile),
            ("/profile/miraokafor.bsky.social/bogus", nil),
            ("/profile", nil), ("/profile/", nil), ("/profile/edit", nil), ("/profile/edit/", nil),
            ("/profile/edit/followers", .profile),
            (run9, .tracker), ("\(run9)/", .tracker), ("\(run9)/history", .tracker),
            ("\(run9)?ref=miraokafor.bsky.social", .tracker), ("/profile/\(encoded)/\(ns).number/run9", .tracker),
            ("/profile/miraokafor.bsky.social/\(ns).time/t1", .tracker),
            ("\(run9)/log", nil), ("\(run9)/edit", nil), ("\(run9)/edit/goal", nil), ("\(run9)/bogus", nil),
            (Paths.challengePath(challenge), .challenge), ("/challenge/did:plc:jonas/c1", .challenge),
            ("/challenge/did:plc:jonas/c1/", .challenge), ("/challenge/did:plc:jonas/c1?ref=jonasberg.bsky.social", .challenge),
            ("/profile/did:plc:jonas/\(ns).challenge/c1", .challenge),
            ("/profile/jonasberg.bsky.social/\(ns).challenge/c1", .challenge),
            ("/profile/did:plc:jonas/\(ns).challenge/c1/edit", nil), ("/challenge/did:plc:jonas", nil),
            ("/challenge/did:plc:jonas/c1/extra", nil),
            (Paths.activityPath(entry), .activity), ("/activity/did:plc:mira/e1/", .activity),
            ("/profile/\(mira)/\(ns).entry/e1", .activity), ("/profile/\(mira)/\(ns).entry/e1/history", nil),
            ("/activity/did:plc:mira", nil),
            ("/profile/\(me)/\(ns).folder/f1", nil), (Paths.trackerPath(spaceRun), nil),
            ("/space/\(me)/\(ns).group/g1/did:plc:jonas/\(ns).challenge/c2", nil),
            ("/space/\(me)/\(ns).group/g1/\(mira)/\(ns).entry/e2", nil),
            ("/profile/\(me)/app.bsky.feed.post/x", nil), ("/profile/\(me)/\(ns).checkins/self", nil),
            ("/profile/edit/\(ns).number/r1", nil), ("/profile/%E0%A4%A/\(ns).number/r1", nil),
            // Crafted: the router's own refusals.
            ("/profile/Edit", nil), ("/profile/EDIT", nil), ("/profile/%45dit", nil), ("/profile/%65dit", nil), ("/profile/eDiT/", nil),
            ("/profile//\(mira)", nil), ("//profile/\(mira)", nil), ("/profile/\(mira)//followers", nil),
            ("/profile/\(mira)//\(ns).number/run9", nil), ("/activity//\(mira)/e1", nil), ("/challenge//did:plc:jonas/c1", nil),
            ("/challenge/did:plc:jonas//c1", nil), ("/profile/\(mira)//", .profile), ("\(run9)//", .tracker),
            ("/profile/%E0%A4%A", nil), ("/profile/%E0%A4%A/followers", nil), ("/profile/\(mira)/%E0%A4%A", nil),
            ("/challenge/did:plc:jonas/%E0%A4%A", nil), ("/activity/%E0%A4%A/e1", nil),
            // The legal pages.
            ("/privacy", .legal), ("/terms", .legal), ("/contact", .legal), ("/privacy/", .legal),
            ("/terms?ref=miraokafor.bsky.social", .legal), ("/Privacy", .legal), ("/%70rivacy", .legal), ("/privacy/x", nil),
            ("//privacy", nil), ("/privacy-policy", nil),
            (nil, nil), ("", nil),
        ]
        rows += ["trackers", "check-ins", "badges", "followers", "following", "activity", "checkins", "people"]
            .map { (Paths.profilePath(mira, tab: $0), .profile) }
        rows += ["number", "time", "list", "dataset", "game", "project"].map { ("/profile/\(mira)/\(ns).\($0)/r1", .tracker) }
        rows += ["/", "/friends", "/friends/groups", "/friends/groups/new", "/trackers", "/trackers/board", "/trackers/new",
                 "/check-ins", "/check-in/evening", "/settings", "/notifications", "/achievements", "/leaderboard", "/sign-in",
                 "/create-account", "/feed", "/nowhere"].map { ($0, nil) }
        for (path, want) in rows { #expect(RouteParser.publicPageOf(path) == want, "\(path ?? "nil")") }
    }

    // MARK: nav · tabForPath

    @Test func tabs() {
        let me = Self.me, ns = Self.ns
        let byDid = RouteParser.Me(did: me)
        let rows: [(String, Place?)] = [
            ("/", .home), ("/trackers", .trackers), ("/trackers/board", .trackers), ("/trackers/new", nil),
            ("/check-in/evening", nil), ("/check-in/evening/done", nil), ("/check-ins", .you), ("/check-ins/evening", .you),
            ("/friends", .friends), ("/friends/groups", .friends), ("/challenge/did:plc:jonas/c1", .friends),
            ("/activity/did:plc:mira/e1", .friends), ("/profile", .you), ("/profile/edit", .you), ("/profile/\(me)", .you),
            ("/profile/did:plc:mira", .friends), ("/profile/did:plc:mira/people", .friends),
            ("/profile/\(me)/\(ns).number/run1", .trackers), ("/profile/did:plc:mira/\(ns).number/run9", .friends),
            ("/profile/did:plc:jonas/\(ns).challenge/c1", .friends), ("/profile/did:plc:mira/\(ns).entry/e1", .friends),
            ("/space/\(me)/\(ns).personal/self/\(me)/\(ns).number/r2", .trackers), ("/settings", .you),
            ("/settings/blocked", .you), ("/settings/spaces", .you), ("/settings/invites", .you), ("/settings/delete-account", .you),
            ("/friends/groups/new-group", .friends), ("/notifications", .you), ("/achievements", .you), ("/leaderboard", .you),
            ("/nowhere", nil), ("/trackers/", .trackers),
            ("/profile/%E0%A4%A", .friends), ("/profile/Edit", .you),
        ]
        for (path, want) in rows { #expect(RouteParser.tabForPath(path, me: byDid) == want, "\(path)") }
    }

    @Test func tabsByHandle() {
        let me = Self.me, ns = Self.ns
        let alex = RouteParser.Me(did: me, handle: "alexrivera.bsky.social")
        let rows: [(String, Place?)] = [
            ("/profile/alexrivera.bsky.social", .you), ("/profile/@AlexRivera.bsky.social", .you),
            ("/profile/alexrivera.bsky.social/\(ns).number/run1", .trackers),
            ("/profile/mira.bsky.social/\(ns).number/run9", .friends), ("/profile/\(me)", .you),
        ]
        for (path, want) in rows { #expect(RouteParser.tabForPath(path, me: alex) == want, "\(path)") }
        #expect(RouteParser.isMe("alexrivera.bsky.social", alex))
        #expect(!RouteParser.isMe("mira.bsky.social", alex))
        #expect(!RouteParser.isMe("x", nil))
        #expect(!RouteParser.isMe("", alex))
        #expect(!RouteParser.isMe("x", RouteParser.Me(did: nil)))
    }

    /// 11 §2.2's own vectors, me = `did:plc:me` / `me.test`.
    @Test func tabsInTheSpec() {
        let ns = Self.ns
        let me = RouteParser.Me(did: Self.me, handle: "me.test")
        let rows: [(String?, Place?)] = [
            ("/", .home), ("/trackers/new/x", nil), ("/check-in/ev", nil), ("/check-ins/x", .you), ("/profile/@ME.test", .you),
            ("/profile/other.test", .friends), ("/profile/me.test/\(ns).number/abc", .trackers),
            ("/profile/other.test/\(ns).number/abc", .friends), ("/zzz", nil), ("/profile/%E0%A4%A", .friends),
            ("/profile/Edit", .you), ("/profile/%45dit", .you), ("/privacy", nil), ("/terms", nil), ("/contact", nil),
            ("/profile/me.test/\(ns).folder/abc", .trackers), ("/profile/other.test/\(ns).folder/abc", .friends),
            ("/space/did:plc:a/\(ns).group/x/did:plc:a/\(ns).folder/abc", .friends),
            // A query and a hash change nothing; nowhere is Home.
            (Paths.areasPath, .trackers), ("/friends/groups?group=x#y", .friends), (nil, .home),
        ]
        for (path, want) in rows { #expect(RouteParser.tabForPath(path, me: me) == want, "\(path ?? "nil")") }
        // Nobody known yet: a tracker is read as yours.
        #expect(RouteParser.tabForPath("/profile/other.test/\(ns).number/abc", me: nil) == .trackers)
        #expect(RouteParser.tabForPath("/profile/other.test", me: nil) == .friends)
    }

    // MARK: nav · flowOf

    @Test func flows() {
        let rows: [(String?, FlowKind?)] = [
            ("/check-in/evening", .checkin), ("/check-in/evening/", .checkin), ("/check-in/evening/done", .summary),
            ("/trackers/new", .form), ("/trackers/new/details", .form), ("/friends/groups/new", .form),
            ("/friends/groups/new-group", .form), ("/", nil), ("/check-ins/evening", nil), ("/check-in", nil), ("/trackers", nil),
            ("/trackers/newer", nil), ("/friends/groups", nil), ("/profile/edit", nil),
            ("/check-in/ev/done/x", nil), ("/trackers/newx", nil), ("/check-ins/ev", nil), (nil, nil),
        ]
        for (path, want) in rows { #expect(RouteParser.flowOf(path) == want, "\(path ?? "nil")") }
    }

    // MARK: routes.jsx's redirects

    @Test func oldAddressesLeadOn() {
        let rows: [(String?, String?)] = [
            ("/feed", "/friends"), ("/feed/anything", "/friends"), ("/Feed/", "/friends"),
            ("/challenges", "/friends/groups"), ("/challenges/new", "/friends/groups/new"), ("/challenges/abc", "/friends/groups"),
            ("/insights", "/trackers/board"), ("/folder/abc", "/trackers"), ("/log", "/"), ("/quick-log", "/"), ("/record", "/"),
            ("/sign-in", "/"), ("/create-account", "/"),
            ("/", nil), ("/trackers", nil), ("/feeder", nil), ("/record/x", nil), ("/sign-in/x", nil), ("feed", nil), (nil, nil),
        ]
        for (path, want) in rows { #expect(RouteParser.redirect(path) == want, "\(path ?? "nil")") }
    }

    /// Computed (react-router's `matchRoutes` over `routes.jsx`): an address is
    /// decoded whole or, with a malformed escape anywhere in it, not at all;
    /// and a letter outside ASCII is never one of A to Z.
    @Test func oldAddressesInEscapes() {
        let rows: [(String, String?)] = [
            ("/%66eed/x", "/friends"), ("/fee%64", "/friends"), ("/Challenges/%4eew", "/friends/groups/new"), ("/%72ecord", "/"),
            ("/feed/%E0%A4%A", "/friends"), ("/%66eed/%E0%A4%A", nil), ("/challenges/%6eew", "/friends/groups/new"),
            ("/challenges/%6eew/%zz", "/friends/groups"), ("/%63hallenges/%zz/new", nil),
            ("/feed%2Fx", nil), ("/challenges%2Fnew", nil), ("/challenges/new%2Fx", "/friends/groups"),
            ("/quic\u{212A}-log", nil), ("/QUICK-LOG", "/"), ("/log//", "/"), ("//feed", nil),
        ]
        for (path, want) in rows { #expect(RouteParser.redirect(path) == want, "\(path)") }
    }

    // MARK: §10.3, the legal pages

    @Test func legalPages() throws {
        for (path, want) in [("/privacy", LegalPage.privacy), ("/terms", .terms), ("/contact", .contact), ("/Privacy", .privacy),
                             ("/TERMS", .terms), ("/%70rivacy", .privacy), ("/privacy/", .privacy), ("/contact/", .contact),
                             ("/privacy?ref=x#y", .privacy), ("/terms?ref=a", .terms)] {
            #expect(LegalPage.of(path: path) == want, "\(path)")
        }
        for path in ["/privacy/x", "/legal", "//privacy", "/privacy-policy", "/", "", "/%E0%A4%A"] {
            #expect(LegalPage.of(path: path) == nil, "\(path)")
        }
        #expect(LegalPage.allCases.map(\.title) == ["Privacy policy", "Terms of use", "Contact"])
        #expect(LegalPage.allCases.map(\.path) == ["/privacy", "/terms", "/contact"])

        let callback = try #require(URL(string: "app.ethogram://oauth/callback"))
        var config = AppConfig(backendURL: nil, supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil, oauthCallbackURL: callback)
        #expect(LegalPage.privacy.url(config) == nil)
        #expect(LegalPage.terms.url(config)?.absoluteString == "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
        #expect(LegalPage.contact.url(config) == nil)
        config.webAppURL = URL(string: "https://app.example/")
        config.privacyPolicyURL = URL(string: "https://app.example/privacy")
        #expect(LegalPage.contact.url(config)?.absoluteString == "https://app.example/contact")
        #expect(LegalPage.privacy.url(config)?.absoluteString == "https://app.example/privacy")
    }
}
