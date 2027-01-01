// Which page an address opens (docs/ios/port/11-screens-home-checkin.md §1.3,
// §2.2; `src/app/routes.jsx`). The rows are the web's own answers: its route
// table read by react-router, then `nav.js` and `permalinks.js` for a record's
// page, for the account below.

import Testing
import TrackerKit

@testable import Tracker

struct DeepLinkTests {
    private static let me = RouteParser.Me(did: "did:plc:me", handle: "alex.test")

    /// 1,707 more, generated, agreed when this was written.
    @Test func eachAddressOpensItsPage() {
        for (address, page) in Self.rows { #expect(Self.page(address) == page, "\(address)") }
    }

    /// The page a link's Back goes to is under it, and its place is chosen.
    @Test func aLinkOpensOverThePageAboveIt() {
        let run = "at://did:plc:me/app.ethogram.number/3krun", crew = "at:space/did:plc:rowan/app.ethogram.group/3kcrew"
        let rows: [(String, Place?, [AppRoute])] = [
            ("/check-ins/evening", .you, [.checkins, .checkinSetup(id: "evening")]),
            ("/settings/invites", .you, [.settings, .invites]),
            ("/settings/delete-account", .you, [.settings, .deleteAccount]),
            ("/settings/moderation", .you, [.settings, .moderation]),
            ("/leaderboard", .you, [.achievements, .leaderboard]),
            ("/friends/groups?group=x", .friends, [.groups, .group(uri: "x")]),
            // What a sign-in as the group left on the web's address says nothing here.
            ("/friends/groups?group=did%3Aplc%3Acrew&group-signin=done&error=x", .friends, [.groups, .group(uri: "did:plc:crew")]),
            ("/challenge/did:plc:mira/3k", .friends, [.groups, .challenge(uri: "at://did:plc:mira/app.ethogram.challenge/3k")]),
            ("/profile/mira.test/followers", .friends, [.profile(actor: "mira.test", tab: nil), .profile(actor: "mira.test", tab: .followers)]),
            ("/profile/alex.test/followers", .you, [.profile(actor: "alex.test", tab: .followers)]),
            ("/profile/did:plc:me/app.ethogram.number/3krun/history", .trackers,
             [.tracker(uri: run, suffix: nil), .tracker(uri: run, suffix: .history)]),
            ("/profile/did:plc:me/app.ethogram.number/3krun/edit/goal", .trackers,
             [.tracker(uri: run, suffix: nil), .trackerSettings(uri: run, section: nil), .trackerSettings(uri: run, section: .goal)]),
            ("/profile/did:plc:me/app.ethogram.number/3krun/edit", .trackers,
             [.tracker(uri: run, suffix: nil), .trackerSettings(uri: run, section: nil)]),
            ("/profile/did:plc:mira/app.ethogram.number/3k", .friends,
             [.profile(actor: "did:plc:mira", tab: nil), .tracker(uri: "at://did:plc:mira/app.ethogram.number/3k", suffix: nil)]),
            ("/profile/mira.test/app.ethogram.number/3k/history", .friends,
             [.profile(actor: "mira.test", tab: nil), .tracker(uri: "at://mira.test/app.ethogram.number/3k", suffix: .history)]),
            // A member's tracker is on their group's page, and on no profile.
            ("/space/did:plc:rowan/app.ethogram.group/3kcrew/did:plc:mira/app.ethogram.number/km", .friends,
             [.groups, .group(uri: crew), .tracker(uri: "\(crew)/did:plc:mira/app.ethogram.number/km", suffix: nil)]),
            // The same in an Atmosphere Group, whose page its space opens.
            ("/space/did:plc:crew/app.ethogram.group/tracker/did:plc:mira/app.ethogram.number/km", .friends,
             [.groups, .group(uri: "at:space/did:plc:crew/app.ethogram.group/tracker"),
              .tracker(uri: "at:space/did:plc:crew/app.ethogram.group/tracker/did:plc:mira/app.ethogram.number/km", suffix: nil)]),
            ("/space/did:plc:rowan/app.ethogram.group/3kcrew/did:plc:me/app.ethogram.number/km", .trackers,
             [.tracker(uri: "\(crew)/did:plc:me/app.ethogram.number/km", suffix: nil)]),
            ("/friends/groups/new-group", .friends, [.groups]),
            ("/check-in/evening", .home, []),
            ("/trackers/new/goal", .trackers, []),
            // A page of no place opens on the one you are in.
            ("/nope", nil, [.notFound(path: "/nope")]),
            ("/settings/nope", .you, [.notFound(path: "/settings/nope")]),
        ]
        for (address, place, stack) in rows {
            let link = DeepLink.resolve(address, me: Self.me)
            #expect(link.place == place, "\(address)")
            #expect(link.stack == stack, "\(address)")
        }
        #expect(DeepLink.resolve("/profile/did:plc:me/app.ethogram.folder/3kbody", me: Self.me).trackers == .list(.folder))
        #expect(DeepLink.resolve("/profile/did:plc:me/app.ethogram.number/3krun/edit/goal?add=checkpoint", me: Self.me).addCheckpoint == run)
        #expect(DeepLink.resolve("/profile/did:plc:me/app.ethogram.number/3krun/edit?add=checkpoint", me: Self.me).addCheckpoint == nil)
        #expect(DeepLink.resolve("/trackers/new?kind=books", me: Self.me).flow == .newTracker(step: .kind, kind: .books, startIn: nil))
        #expect(DeepLink.resolve("/trackers/new?in=personal", me: Self.me).flow == .newTracker(step: .kind, kind: nil, startIn: .personal))
        #expect(DeepLink.resolve("/trackers/new/all?kind=auto&in=group", me: Self.me).flow == .newTracker(step: .all, kind: .auto, startIn: nil))
        #expect(DeepLink.resolve("/friends/groups/new-group?kind=own", me: Self.me).newGroupKind == .own)
        for address in ["/friends/groups/new-group", "/friends/groups/new-group?kind=private", "/friends/groups/new-group?kind=x",
                        "/friends/groups?kind=own"] {
            #expect(DeepLink.resolve(address, me: Self.me).newGroupKind == nil, "\(address)")
        }
        // A kind a link can't start on is no kind.
        #expect(DeepLink.resolve("/trackers/new?kind=workout", me: Self.me).flow == .newTracker(step: .kind, kind: nil, startIn: nil))
    }

    /// An address that would read as another record's names none.
    @Test func aSlashInAPartIsNotFound() {
        for address in ["/challenge/did:plc:b%2Fx/3k", "/activity/did:plc:b/3k%2Fx", "/challenge/@/3k", "/profile/did:plc:b%2Fx/app.ethogram.number/3k",
                        "/activity/%zz/3k", "/check-ins/%e0", "/profile/%"] {
            #expect(Self.page(address) == "NotFound", "\(address)")
        }
    }

    /// Someone's profile is under a tab nobody has, and it says so in the
    /// profile's words; any other lost address is just not found.
    @Test func aTabNobodyHasIsAPageOfTheProfile() {
        let link = DeepLink.resolve("/profile/mira.test/nonsense", me: Self.me)
        #expect(link.stack == [.profile(actor: "mira.test", tab: nil), .notFound(path: "/profile/mira.test/nonsense")])
        for address in ["/profile/mira.test/nonsense", "/Profile/did:plc:mira/x/?ref=a"] {
            #expect(DeepLink.isUnknownProfileTab(address), "\(address)")
        }
        for address in ["/nope", "/settings/nope", "/profile/mira.test/badges", "/profile/mira.test", "/profile/@/x",
                        "/profile/mira.test/app.ethogram.number/3k", "/profile/%/x"] {
            #expect(!DeepLink.isUnknownProfileTab(address), "\(address)")
        }
    }

    @Test func theLegalPages() {
        #expect(Self.page("/privacy") == "Legal privacy")
        #expect(Self.page("/Terms/?x=1#top") == "Legal terms")
        #expect(Self.page("/contact") == "Legal contact")
        #expect(Self.page("/contact/us") == "NotFound")
    }

    private static let rows: [(String, String)] = [
        ("/", "Home"),
        ("/check-ins", "Checkins"),
        ("/Check-Ins/", "Checkins"),
        ("/check-ins/evening", "CheckinSetup evening"),
        ("/check-ins/caf%C3%A9%201", "CheckinSetup caf\u{e9} 1"),
        ("/check-ins/a/b", "NotFound"),
        ("/check-in", "NotFound"),
        ("/check-in/evening", "Checkin evening"),
        ("/check-in/evening/done", "CheckinDone evening"),
        ("/CHECK-IN/evening/Done/", "CheckinDone evening"),
        ("/check-in/evening/x", "NotFound"),
        // By area unless it says by check-in (web D-53, C-320).
        ("/trackers", "Trackers folder"),
        ("/trackers?group=folder", "Trackers folder"),
        ("/trackers?group=checkin", "Trackers checkin"),
        ("/trackers?group=x", "Trackers folder"),
        ("/trackers?group=", "Trackers folder"),
        ("/trackers/board", "Board "),
        ("/trackers/Board?board=3kweek", "Board 3kweek"),
        ("/trackers/x", "NotFound"),
        ("/trackers/new", "NewTracker kind"),
        ("/trackers/new/goal", "NewTracker goal"),
        ("/trackers/new/all/", "NewTracker all"),
        ("/trackers/new/zzz", "NewTracker kind"),
        ("/trackers/new/goal/x", "NewTracker kind"),
        ("/friends", "Friends"),
        ("/friends/groups", "Groups"),
        ("/friends/groups?group=at%3Aspace%2Fdid%3Aplc%3Ame%2Fapp.ethogram.group%2F3k", "Group at:space/did:plc:me/app.ethogram.group/3k"),
        ("/friends/groups/new", "NewChallenge"),
        ("/friends/groups/new-group", "NewGroup"),
        ("/friends/groups/x", "NotFound"),
        ("/settings", "Settings"),
        ("/Settings/Blocked/", "Blocked"),
        ("/settings/spaces", "Spaces"),
        ("/settings/invites", "Invites"),
        ("/settings/delete-account", "DeleteAccount"),
        ("/settings/x", "NotFound"),
        ("/notifications", "Notifications"),
        ("/achievements", "Achievements"),
        ("/leaderboard", "Leaderboard"),
        ("/sign-in", "Home"),
        ("/create-account", "Home"),
        ("/nope/a/b", "NotFound"),
        ("/feed/x/y", "Friends"),
        ("/challenges", "Groups"),
        ("/challenges/new", "NewChallenge"),
        ("/challenges/x", "Groups"),
        ("/insights/a", "Board "),
        ("/folder/x", "Trackers checkin"),
        ("/log/x", "Home"),
        ("/quick-log", "Home"),
        ("/record", "Home"),
        ("/record/x", "NotFound"),
        ("/profile", "You"),
        ("/profile/edit", "EditProfile"),
        ("/Profile/Edit/", "EditProfile"),
        ("/profile/did:plc:me", "You"),
        ("/profile/@alex.test/badges", "You"),
        ("/profile/alex.test/followers", "Profile alex.test followers"),
        ("/profile/@mira.test", "Profile mira.test trackers"),
        ("/profile/mira.test/activity", "Profile mira.test check-ins"),
        ("/profile/mira.test/Badges", "Profile mira.test badges"),
        ("/profile/mira.test/following", "Profile mira.test following"),
        ("/profile/mira.test/nope", "NotFound"),
        ("/challenge/did:plc:b/3kabc", "Challenge at://did:plc:b/app.ethogram.challenge/3kabc"),
        ("/challenge/@mira.test/3kabc/", "Challenge at://mira.test/app.ethogram.challenge/3kabc"),
        ("/challenge/did:plc:b/3kabc/x", "NotFound"),
        ("/activity/did:plc:b/3kabc", "Activity at://did:plc:b/app.ethogram.entry/3kabc"),
        ("/activity/mira.test/a%20b", "Activity at://mira.test/app.ethogram.entry/a b"),
        ("/profile/did:plc:me/app.ethogram.number/3kabc", "Tracker at://did:plc:me/app.ethogram.number/3kabc suffix=null"),
        ("/profile/did%3Aplc%3Ame/app.ethogram.time/3kabc/history", "Tracker at://did:plc:me/app.ethogram.time/3kabc suffix=history"),
        ("/profile/@mira.test/app.ethogram.game/3kabc/log", "Tracker at://mira.test/app.ethogram.game/3kabc suffix=log"),
        ("/profile/did:plc:me/app.ethogram.list/3kabc/History", "NotFound"),
        ("/profile/did:plc:me/app.ethogram.dataset/3kabc/edit", "TrackerSettings at://did:plc:me/app.ethogram.dataset/3kabc section=null"),
        ("/profile/did:plc:me/app.ethogram.project/3kabc/edit/goal", "TrackerSettings at://did:plc:me/app.ethogram.project/3kabc section=goal"),
        ("/profile/did:plc:me/app.ethogram.project/3kabc/edit/nope", "TrackerSettings at://did:plc:me/app.ethogram.project/3kabc section=null"),
        ("/profile/did:plc:me/app.ethogram.project/3kabc/edit/goal/x", "TrackerSettings at://did:plc:me/app.ethogram.project/3kabc section=goal"),
        ("/profile/did:plc:b/app.ethogram.challenge/3kabc", "Challenge at://did:plc:b/app.ethogram.challenge/3kabc"),
        ("/profile/did:plc:b/app.ethogram.challenge/3kabc/history", "NotFound"),
        ("/profile/did:plc:b/app.ethogram.entry/3kabc", "Activity at://did:plc:b/app.ethogram.entry/3kabc"),
        ("/profile/did:plc:me/app.ethogram.folder/3kabc", "Area at://did:plc:me/app.ethogram.folder/3kabc"),
        ("/profile/did:plc:me/app.ethogram.folder/3kabc/edit", "NotFound"),
        ("/profile/did:plc:me/app.ethogram.follow/3kabc", "NotFound"),
        ("/profile/did:plc:b/app.bsky.feed.post/3kabc", "NotFound"),
        ("/space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/3kabc", "Tracker at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/3kabc suffix=null"),
        ("/space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/3kabc/edit/more", "TrackerSettings at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/3kabc section=more"),
        ("/space/did:plc:b/app.ethogram.group/3kg/did:plc:b/app.ethogram.challenge/3kabc", "Challenge at:space/did:plc:b/app.ethogram.group/3kg/did:plc:b/app.ethogram.challenge/3kabc"),
        ("/space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.folder/3kabc", "NotFound"),
        ("/space/did:plc:me/app.ethogram.personal", "NotFound"),
        ("/profile/a//b", "NotFound"),
    ]

    /// The page a link ends on, in the words of the table.
    static func page(_ address: String) -> String {
        let link = DeepLink.resolve(address, me: me)
        if let legal = link.legal { return "Legal \(legal.rawValue)" }
        if link.editsProfile { return "EditProfile" }
        switch link.flow {
        case .checkin(let id)?: return "Checkin \(id)"
        case .checkinDone(let id, _)?: return "CheckinDone \(id)"
        case .newTracker(let step, _, _)?: return "NewTracker \(step.rawValue)"
        case .newChallenge?: return "NewChallenge"
        case .newGroup?: return "NewGroup"
        case nil: break
        }
        guard let top = link.stack.last else {
            switch link.place {
            case .trackers?:
                switch link.trackers {
                case .board(let key, _)?: return "Board \(key ?? "")"
                case .list(let grouping)?: return "Trackers \(grouping.rawValue)"
                case nil: return "Trackers"
                }
            case .home?: return "Home"
            case .friends?: return "Friends"
            case .you?: return "You"
            case nil: return "none"
            }
        }
        return switch top {
        case .checkins: "Checkins"
        case .checkinSetup(let id): "CheckinSetup \(id)"
        case .tracker(let uri, let suffix): "Tracker \(uri) suffix=\(suffix?.rawValue ?? "null")"
        case .trackerSettings(let uri, let section): "TrackerSettings \(uri) section=\(section?.rawValue ?? "null")"
        case .profile(let actor, let tab): "Profile \(actor) \(tab?.rawValue ?? "trackers")"
        case .activity(let uri): "Activity \(uri)"
        case .challenge(let uri): "Challenge \(uri)"
        case .group(let uri): "Group \(uri)"
        case .groups: "Groups"
        case .area(let uri): "Area \(uri)"
        case .notifications: "Notifications"
        case .achievements: "Achievements"
        case .leaderboard: "Leaderboard"
        case .settings: "Settings"
        case .blockedAccounts: "Blocked"
        case .moderation: "Moderation"
        case .spaces: "Spaces"
        case .invites: "Invites"
        case .deleteAccount: "DeleteAccount"
        case .editProfile: "EditProfile"
        case .acknowledgements: "Acknowledgements"
        case .appleHealth: "AppleHealth"
        case .notFound: "NotFound"
        }
    }
}
