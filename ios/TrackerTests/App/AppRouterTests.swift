// Moving about the app (docs/ios/port/00-conventions.md §3.14;
// 11-screens-home-checkin.md §1.2, §2.1, §2.8, §2.18; `src/app/nav.js`,
// `src/app/AppRoot.jsx`): the movers, what an address does at each phase of the
// gate, the question an unsaved page asks, and an account change.

import SwiftUI
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@MainActor struct AppRouterTests {
    private static let run = "at://did:plc:me/app.ethogram.number/3krun"
    private static let read = "at://did:plc:me/app.ethogram.time/3kread"
    private static let theirs = "at://did:plc:mira/app.ethogram.number/3kswim"
    private static let entry = "at://did:plc:mira/app.ethogram.entry/3kone"
    private static let challenge = "at://did:plc:mira/app.ethogram.challenge/3krides"
    private static let area = "at://did:plc:me/app.ethogram.folder/3kbody"
    private static let group = "at:space/did:plc:me/app.ethogram.group/3kcrew"
    private static let personal = "at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/3kpulse"

    private func router(_ phase: GatePhase? = .ready) -> AppRouter {
        let router = AppRouter(overlays: OverlayCenter())
        router.me = { RouteParser.Me(did: "did:plc:me", handle: "alex.test") }
        if let phase { router.gate(phase) }
        return router
    }

    // MARK: Before the app is up

    @Test func nothingMovesBeforeTheFirstFrame() {
        let router = router(nil)
        #expect(!router.openHome())
        #expect(!router.openTracker(Self.run))
        #expect(!router.openSettings())
        #expect(!router.openCreate())
        #expect(!router.openCheckin("evening", start: CheckinStart(card: "x")))
        #expect(!router.openLogSheet())
        #expect(!router.goBack())
        #expect(!router.openEditProfile())
        #expect(!router.openReconcile(Self.run))
        #expect(router.currentPath == "/")
        // Nor is a seed left for a page that never opened.
        #expect(router.hints.takeCheckinStart("evening") == nil)
        #expect(!router.hints.takeReconcile(Self.run))
    }

    /// The system ended the app: it opens with every place as it was, and draws
    /// that page's shape while it waits.
    @Test func itOpensWhereItWas() throws {
        let kept = try kept { $0.openSettings(); $0.select(.trackers); $0.openTracker(Self.run) }
        let next = router(nil)
        next.putBack(kept)
        next.gate(.booting)
        #expect(next.gatePath == Paths.trackerPath(Self.run) && next.currentPath == "/")
        next.gate(.ready)
        #expect(next.selectedTab == .trackers && next.trackersPath == [.tracker(uri: Self.run, suffix: nil)])
        #expect(next.youPath == [.settings])
        #expect(next.placesNow == kept)
        // The gate may be open by the time the scene is read.
        let late = router()
        late.putBack(kept)
        #expect(late.placesNow == kept)
    }

    /// The Trackers tab opens at the list or the board it was left at, unless
    /// the app was opened for the other one: the gate may be open, and the link
    /// followed, before the scene is read.
    @Test func whatTrackersIsOpenedAtGoesOverWhatWasKept() {
        let board = TrackersViewState(mode: .board, grouping: .folder, boardKey: "3kweek")
        let plain = router(nil)
        plain.putBack(board)
        plain.gate(.ready)
        #expect(plain.trackersView == board)
        for isRead in [true, false] {
            let linked = router(nil)
            if isRead { linked.putBack(board) }
            // The link's grouping too: the board kept was by area, which a
            // plain address also is (web D-53), so this one says the other.
            linked.open(address: "/trackers?group=checkin")
            linked.trackersView.query = "run"
            linked.gate(.ready)
            if !isRead { linked.putBack(board) }
            #expect(linked.trackersView.mode == .list && linked.trackersView.grouping == .checkin && linked.trackersView.query == "run")
            #expect(linked.trackersView.boardKey == "3kweek")
        }
        let late = router()
        late.open(address: "/trackers/board")
        late.putBack(TrackersViewState(mode: .list))
        #expect(late.trackersView.mode == .board)
        // Nothing kept and nothing asked for: the board (web D-39).
        let fresh = router()
        fresh.select(.trackers)
        #expect(fresh.trackersView.mode == .board && fresh.currentPath == "/trackers/board")
    }

    /// A link, a notification, a page opened meanwhile, first run, a sign-in and
    /// another account all go before where the app was.
    @Test func whatItIsOpenedAtGoesFirst() throws {
        let kept = try kept { $0.openSettings() }
        let linked = router(nil)
        linked.putBack(kept)
        linked.open(address: "/notifications")
        #expect(linked.gatePath == "/notifications")
        linked.gate(.ready)
        #expect(linked.currentPath == "/notifications" && !linked.youPath.contains(.settings))
        let opened = router()
        opened.openTracker(Self.run)
        opened.putBack(kept)
        #expect(opened.selectedTab == .trackers && opened.youPath.isEmpty)
        for phase in [GatePhase.signedOut, .onboarding] {
            let next = router(nil)
            next.putBack(kept)
            next.gate(phase)
            #expect(next.placesNow == nil)
            next.gate(.ready)
            #expect(next.selectedTab == .home && next.youPath.isEmpty)
        }
        let another = router(nil)
        another.me = { RouteParser.Me(did: "did:plc:mira", handle: "mira.test") }
        another.putBack(kept)
        another.gate(.ready)
        #expect(another.selectedTab == .home && another.youPath.isEmpty)
    }

    /// What the scene has of a router these moves were made in.
    private func kept(_ moves: (AppRouter) -> Void) throws -> KeptPlaces {
        let router = router()
        moves(router)
        return try JSONDecoder().decode(KeptPlaces.self, from: JSONEncoder().encode(#require(router.placesNow)))
    }

    /// First run leaves to a page, with its first check-in over it.
    @Test func firstRunLeavesToAPageAndACheckin() {
        let router = router(.onboarding)
        router.leaveFirstRun(to: "/", checkin: "evening")
        #expect(router.flow == nil)
        router.gate(.ready)
        #expect(router.flow == .checkin(id: "evening") && router.selectedTab == .home && router.homePath.isEmpty)
        // Once: the next time the gate opens it is only the app.
        router.goBack()
        router.gate(.onboarding)
        router.leaveFirstRun(to: "/profile/did:plc:mira/app.ethogram.number/3kswim")
        router.gate(.ready)
        #expect(router.flow == nil)
        #expect(router.path(of: router.selectedTab).last == .tracker(uri: Self.theirs, suffix: nil))
        // The check-in is over the shared page the app was opened at.
        router.gate(.onboarding)
        router.leaveFirstRun(to: "/profile/did:plc:mira/app.ethogram.number/3kswim", checkin: "morning")
        router.gate(.ready)
        #expect(router.flow == .checkin(id: "morning"))
        #expect(router.path(of: router.selectedTab).last == .tracker(uri: Self.theirs, suffix: nil))
    }

    @Test func anAddressSinceTakesTheFirstCheckinsPlace() {
        let router = router(.onboarding)
        router.leaveFirstRun(to: "/", checkin: "evening")
        router.open(address: "/notifications")
        router.gate(.ready)
        #expect(router.flow == nil && router.currentPath == "/notifications")
        router.gate(.onboarding)
        router.leaveFirstRun(to: "/", checkin: "evening")
        router.startOver()
        router.gate(.ready)
        #expect(router.flow == nil)
    }

    @Test func anAddressWaitsForTheGate() {
        let router = router(nil)
        router.open(address: "/trackers/new/goal")
        #expect(router.gatePath == "/trackers/new/goal")
        router.gate(.booting)
        #expect(router.flow == nil)
        router.gate(.onboarding)
        #expect(router.flow == nil)
        router.gate(.ready)
        #expect(router.flow == .newTracker(step: .goal, kind: nil, startIn: nil))
        #expect(router.selectedTab == .trackers)
        #expect(router.address == nil)
    }

    /// The terms come before first run and before the app: an address and the
    /// places it was left at wait through the step, and a legal page opens over
    /// it (D-40).
    @Test func whatWaitsForTheTerms() throws {
        let asked = router(.booting)
        asked.open(address: "/friends")
        asked.gate(.terms)
        #expect(asked.currentPath == "/" && asked.gatePath == "/friends")
        asked.open(address: LegalPage.terms.path)
        #expect(asked.legalPage == .terms && asked.gatePath == "/friends")
        asked.legalPage = nil
        asked.gate(.ready)
        #expect(asked.selectedTab == .friends)

        let kept = try kept { $0.openSettings() }
        for early in [true, false] {
            let next = router(.booting)
            if early { next.putBack(kept) }
            next.gate(.terms)
            if !early { next.putBack(kept) }
            #expect(next.youPath.isEmpty)
            next.gate(.ready)
            #expect(next.youPath == [.settings])
        }
    }

    /// The later of two addresses is the one opened.
    @Test func theLastAddressWins() {
        let router = router(.booting)
        router.open(address: "/friends")
        router.open(address: "/settings/invites")
        router.gate(.ready)
        #expect(router.selectedTab == .you)
        #expect(router.youPath == [.settings, .invites])
        #expect(router.friendsPath.isEmpty)
    }

    /// `FlowBoot`'s way out: a check-in is left to Home, a form to the page its
    /// own Cancel goes to.
    @Test func aBootingFlowIsLeft() {
        for (address, out, path) in [("/check-in/evening", "/", "/"), ("/trackers/new", nil, "/trackers/board"),
                                     ("/friends/groups/new", nil, "/friends/groups"), ("/check-in/evening/done", "/", "/")] as [(String, String?, String)] {
            let router = router(.booting)
            router.open(address: address)
            router.leaveBoot(to: out)
            router.gate(.ready)
            #expect(router.flow == nil)
            #expect(router.currentPath == path)
        }
    }

    // MARK: The movers

    /// Every mover, where it lands, and that its page's address is the web's.
    @Test func eachMoverLandsOnItsPlace() {
        let rows: [(String, Place, [AppRoute], (AppRouter) -> Bool)] = [
            ("/", .home, [], { $0.openHome() }),
            ("/trackers/board", .trackers, [], { $0.openTrackers() }),
            ("/trackers", .trackers, [], { $0.openList() }),
            ("/trackers/board", .trackers, [], { $0.openBoard() }),
            ("/friends", .friends, [], { $0.openFriends() }),
            ("/profile", .you, [], { $0.openYou() }),
            ("/friends/groups", .friends, [.groups], { $0.openGroups() }),
            ("/check-ins", .you, [.checkins], { $0.openCheckins() }),
            ("/check-ins/evening", .you, [.checkinSetup(id: "evening")], { $0.openCheckinSetup("evening") }),
            ("/check-ins/new", .you, [.checkinSetup(id: "new")], { $0.openCheckinSetup() }),
            ("/notifications", .you, [.notifications], { $0.openNotifications() }),
            ("/achievements", .you, [.achievements], { $0.openAchievements() }),
            ("/leaderboard", .you, [.leaderboard], { $0.openLeaderboard() }),
            ("/settings", .you, [.settings], { $0.openSettings() }),
            ("/settings/spaces", .you, [.spaces], { $0.openSpaces() }),
            ("/settings/invites", .you, [.invites], { $0.openInvites() }),
            ("/settings/blocked", .you, [.blockedAccounts], { $0.openBlockedAccounts() }),
            ("/settings/moderation", .you, [.moderation], { $0.openModeration() }),
            ("/settings/delete-account", .you, [.deleteAccount], { $0.openDeleteAccount() }),
            ("/profile/did:plc:me/app.ethogram.number/3krun", .trackers, [.tracker(uri: Self.run, suffix: nil)], { $0.openTracker(Self.run) }),
            ("/profile/did:plc:me/app.ethogram.number/3krun/history", .trackers, [.tracker(uri: Self.run, suffix: .history)],
             { $0.openTrackerHistory(Self.run) }),
            ("/profile/did:plc:me/app.ethogram.number/3krun/edit/goal", .trackers, [.trackerSettings(uri: Self.run, section: .goal)],
             { $0.openTrackerSettings(Self.run, section: .goal) }),
            ("/profile/did:plc:mira/app.ethogram.number/3kswim", .friends, [.tracker(uri: Self.theirs, suffix: nil)],
             { $0.openTracker(Self.theirs) }),
            ("/space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/3kpulse", .trackers,
             [.tracker(uri: Self.personal, suffix: nil)], { $0.openTracker(Self.personal) }),
            ("/profile/did:plc:me/app.ethogram.folder/3kbody", .trackers, [.area(uri: Self.area)], { $0.openArea(uri: Self.area) }),
            ("/activity/did%3Aplc%3Amira/3kone", .friends, [.activity(uri: Self.entry)], { $0.openActivity(Self.entry) }),
            ("/challenge/did%3Aplc%3Amira/3krides", .friends, [.challenge(uri: Self.challenge)], { $0.openChallenge(Self.challenge) }),
            ("/friends/groups?group=at%3Aspace%2Fdid%3Aplc%3Ame%2Fapp.ethogram.group%2F3kcrew", .friends,
             [.group(uri: Self.group)], { $0.openGroup(Self.group) }),
            ("/profile/mira.test", .friends, [.profile(actor: "mira.test", tab: nil)], { $0.openProfile("mira.test") }),
            ("/profile/mira.test/followers", .friends, [.profile(actor: "mira.test", tab: .followers)],
             { $0.openProfile("mira.test", tab: .followers) }),
        ]
        for (path, place, stack, move) in rows {
            let router = router()
            #expect(move(router), "\(path)")
            #expect(router.selectedTab == place, "\(path)")
            #expect(router.path(of: place) == stack, "\(path)")
            #expect(router.currentPath == path)
        }
    }

    /// What can't be opened opens the page nearest to it (`nav.js`).
    @Test func aRecordWithoutAnAddressFallsBack() {
        let router = router()
        router.openTracker("nonsense")
        #expect(router.currentPath == "/trackers/board")
        router.openActivity("nonsense")
        #expect(router.currentPath == "/friends")
        router.openChallenge("nonsense")
        #expect(router.currentPath == "/friends/groups")
        router.openGroup(nil)
        #expect(router.currentPath == "/friends/groups")
        // Not a folder of the public repo: Trackers, by area.
        for uri in [nil, Self.run, "at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.folder/3kbody"] {
            router.trackersView.openList()
            router.openArea(uri: uri)
            #expect(router.currentPath == "/trackers")
            #expect(router.trackersView.grouping == .folder)
        }
        router.openProfile(nil)
        #expect(router.currentPath == "/profile")
    }

    /// Your own profile is You, by DID or by handle; its people have pages.
    @Test func yourOwnProfileIsYou() {
        for actor in ["did:plc:me", "alex.test", "@Alex.Test"] {
            let router = router()
            router.openProfile(actor)
            #expect(router.selectedTab == .you && router.youPath.isEmpty)
            router.openProfile(actor, tab: .badges)
            #expect(router.youPath.isEmpty)
            router.openProfile(actor, tab: .following)
            #expect(router.youPath == [.profile(actor: actor, tab: .following)])
        }
    }

    /// A page already under the one showing is popped to, never put twice.
    @Test func goingUpPops() {
        let router = router()
        router.openSettings()
        router.openInvites()
        #expect(router.youPath == [.settings, .invites])
        router.openSettings()
        #expect(router.youPath == [.settings])
        router.openSettings()
        #expect(router.youPath == [.settings])
        router.openYou()
        #expect(router.youPath.isEmpty)
    }

    /// Trackers, Check-ins and Badges are one page; the people lists aren't.
    @Test func aProfilesViewsAreOnePage() {
        let router = router()
        router.openProfile("mira.test")
        router.openProfile("mira.test", tab: .badges)
        #expect(router.friendsPath == [.profile(actor: "mira.test", tab: .badges)])
        router.openProfile("mira.test", tab: .trackers)
        #expect(router.friendsPath == [.profile(actor: "mira.test", tab: nil)])
        router.openProfile("mira.test", tab: .followers)
        #expect(router.friendsPath.count == 2)
    }

    @Test func replacingSwapsThePageShowing() {
        let router = router()
        router.openTracker(Self.run)
        router.openTracker(Self.read, replace: true)
        #expect(router.trackersPath == [.tracker(uri: Self.read, suffix: nil)])
        // From another place, whose page goes too.
        router.openFriends()
        router.openGroups()
        router.openTracker(Self.run, replace: true)
        #expect(router.friendsPath.isEmpty)
        #expect(router.trackersPath == [.tracker(uri: Self.read, suffix: nil), .tracker(uri: Self.run, suffix: nil)])
    }

    /// A challenge or a group that is deleted goes back as its Back would: to
    /// the page it was opened from, or Groups under a link's.
    @Test func aDeletedPageGoesBackToWhereItWasOpenedFrom() {
        func deleted(_ open: (AppRouter) -> Void) -> [AppRoute] {
            let router = router()
            open(router)
            #expect(router.friendsPath.last == .challenge(uri: Self.challenge))
            router.goBack(fallback: Paths.groupsPath)
            return router.friendsPath
        }
        #expect(deleted { $0.openGroups(); $0.openChallenge(Self.challenge) } == [.groups])
        #expect(deleted { $0.openFriends(); $0.openChallenge(Self.challenge) } == [])
        #expect(deleted { $0.open(address: "/challenge/did:plc:mira/3krides") } == [.groups])
    }

    /// Only the way on from a challenge that isn't there puts Groups in its place.
    @Test(.enabled(if: SourceFiles.isHere)) func aDeletedPageIsNotReplaced() throws {
        let replacing = try ["Challenge", "Groups"].flatMap { try SourceFiles.lines(under: "Tracker/Screens/\($0)") }
            .filter { $0.code.contains("openGroups(replace: true)") }
        #expect(replacing.map { $0.code.contains("Button(\"Groups and challenges\")") } == [true], "\(replacing.map(\.path))")
    }

    /// In place of a page over the one asked for, it is there once.
    @Test func replacingWithThePageUnderneathGoesBackToIt() {
        let router = router(), group = "at:space/did:plc:me/app.ethogram.group/3kcrew"
        router.openGroups()
        router.openGroup(group)
        #expect(router.friendsPath == [.groups, .group(uri: group)])
        router.openGroups(replace: true)
        #expect(router.friendsPath == [.groups])
        router.openGroup(group, replace: true)
        router.openGroups(replace: true)
        #expect(router.friendsPath == [.groups])
    }

    /// An Atmosphere Group is one page, by its handle, its DID or its space.
    @Test func aGroupIsOnePageByAnyOfItsNames() {
        let router = router(), did = "did:plc:crew", handle = "crew.groups.test", space = "at:space/did:plc:crew/app.ethogram.group/tracker"
        router.openGroups()
        router.openGroup(handle)
        // Before anyone has said whose handle it is, they are two.
        router.openGroup(did)
        #expect(router.friendsPath == [.groups, .group(uri: handle), .group(uri: did)])
        router.goBack()
        router.groupNamed = { [handle, did, space].contains($0) ? did : nil }
        for name in [did, handle, space] {
            router.openGroup(name)
            #expect(router.friendsPath == [.groups, .group(uri: handle)], "\(name)")
        }
        // Another group's is its own.
        router.openGroup(Self.group)
        #expect(router.friendsPath == [.groups, .group(uri: handle), .group(uri: Self.group)])
        router.openGroup(did)
        #expect(router.friendsPath == [.groups, .group(uri: handle)])
    }

    /// `…/log` opens its sheet, then becomes the tracker's page.
    @Test func theLogAddressBecomesThePage() {
        let router = router()
        router.open(address: "/profile/did:plc:me/app.ethogram.number/3krun/log")
        #expect(router.trackersPath == [.tracker(uri: Self.run, suffix: .log)])
        router.replaceTop(.tracker(uri: Self.run, suffix: .log), with: .tracker(uri: Self.run, suffix: nil))
        #expect(router.trackersPath == [.tracker(uri: Self.run, suffix: nil)])
        // Only where it is on top.
        router.openTrackerHistory(Self.run)
        router.replaceTop(.tracker(uri: Self.run, suffix: nil), with: .tracker(uri: Self.read, suffix: nil))
        #expect(router.trackersPath.first == .tracker(uri: Self.run, suffix: nil))
    }

    // MARK: Back, and the tabs

    @Test func backLeavesTheFlowThenTheSheetThenThePage() {
        let router = router()
        router.openSettings()
        router.openEditProfile()
        #expect(router.isEditingProfile && router.youPath == [.settings])
        router.openCreate(kind: .books)
        #expect(router.currentPath == "/trackers/new")
        router.goBack()
        #expect(router.flow == nil && router.isEditingProfile)
        router.goBack()
        #expect(!router.isEditingProfile && router.youPath == [.settings])
        router.goBack()
        #expect(router.youPath.isEmpty)
        // A place's own page has nothing behind it: the fallback takes its place.
        router.goBack(fallback: "/trackers")
        #expect(router.selectedTab == .trackers)
        router.goBack()
        #expect(router.selectedTab == .home)
    }

    /// The place you're in pops to its own page; another is found as it was left.
    @Test func selectingAPlace() {
        let router = router()
        router.openTracker(Self.run)
        router.select(.you)
        #expect(router.selectedTab == .you && router.trackersPath.count == 1)
        router.select(.trackers)
        #expect(router.trackersPath.count == 1)
        router.select(.trackers)
        #expect(router.trackersPath.isEmpty)
    }

    /// Leaving for a page closes the flow, and one flow becomes another in place.
    @Test func flows() {
        let router = router()
        router.openCheckin("evening")
        #expect(router.currentPath == "/check-in/evening")
        router.openCheckinDone("evening", rkey: "evening-2026-10-18-1", card: Self.run)
        #expect(router.flow == .checkinDone(id: "evening", rkey: "evening-2026-10-18-1"))
        #expect(router.currentPath == "/check-in/evening/done")
        #expect(router.hints.takeSummaryCard("evening") == Self.run)
        router.openTracker(Self.run)
        #expect(router.flow == nil && router.selectedTab == .trackers)
        router.openNewChallenge(group: Self.group)
        #expect(router.flow == .newChallenge)
        #expect(router.hints.takeNewChallenge() == NewChallengeHint(group: Self.group))
        router.endFlow()
        #expect(router.flow == nil && router.trackersPath.count == 1)
    }

    /// New group opens on the kind it was asked for, and only that once.
    @Test func newGroupsKind() {
        let router = router()
        router.openNewGroup(kind: .own)
        #expect(router.flow == .newGroup)
        #expect(router.hints.takeNewGroupKind() == .own && router.hints.takeNewGroupKind() == nil)
        router.open(address: "/friends/groups/new-group?kind=own")
        #expect(router.flow == .newGroup && router.hints.takeNewGroupKind() == .own)
        // One nobody took isn't the next one's.
        router.openNewGroup(kind: .own)
        router.openNewGroup()
        #expect(router.hints.takeNewGroupKind() == nil)
        router.openNewGroup(kind: .own)
        router.open(address: "/friends/groups/new-group")
        #expect(router.hints.takeNewGroupKind() == nil)
        // Nor is one left where nothing can open yet.
        let early = self.router(nil)
        #expect(!early.openNewGroup(kind: .own) && early.hints.takeNewGroupKind() == nil)
    }

    /// What a press waited for moves on only from the page it was made on.
    @Test func aPageLeftWhileItWaited() {
        let router = router()
        router.openGroups()
        router.openNewGroup()
        let here = router.pageHere()
        #expect(here())
        router.endFlow()
        #expect(!here())
        // The flow started again is another.
        router.openNewGroup()
        #expect(!here() && router.pageHere()())
        router.openGroup(Self.group, replace: true)
        let onGroup = router.pageHere()
        router.openTrackers()
        #expect(!onGroup())
    }

    /// A page opened from a card has the check-in behind it: Back is back in it,
    /// however far on the page went.
    @Test func backFromACardsPageIsTheCheckin() {
        let router = router()
        router.openCheckin("evening")
        router.openTracker(Self.run)
        #expect(router.flow == nil && router.currentPath != "/check-in/evening")
        router.openTrackerSettings(Self.run)
        router.goBack()
        #expect(router.flow == nil && router.trackersPath == [.tracker(uri: Self.run, suffix: nil)])
        router.goBack()
        #expect(router.flow == .checkin(id: "evening") && router.trackersPath.isEmpty)
        // Once: leaving it again is Home, or whatever it stands over.
        router.goBack()
        #expect(router.flow == nil)

        // The summary's rows as well.
        router.openCheckinDone("evening", rkey: "evening-2026-10-18-1")
        router.openTracker(Self.run)
        router.trackersPath = []
        #expect(router.flow == .checkinDone(id: "evening", rkey: "evening-2026-10-18-1"))
    }

    /// Going anywhere else lets go of it.
    @Test(arguments: [
        { $0.select(.home); $0.select(.trackers); $0.goBack() },
        { $0.select(.trackers) },
        { $0.openTrackers() },
        { $0.drop(.tracker(uri: Self.run, suffix: nil)) },
        { $0.openNewChallenge(); $0.endFlow(); $0.goBack() },
        { $0.openTrackerSettings(Self.run); $0.trackersPath = [] },
        { $0.startOver() },
    ] as [@MainActor @Sendable (AppRouter) -> Void])
    func leavingACardsPageAnotherWay(_ leave: @MainActor @Sendable (AppRouter) -> Void) {
        let router = router()
        router.openCheckin("evening")
        router.openTracker(Self.run)
        leave(router)
        #expect(router.flow == nil && router.trackersPath.isEmpty)
    }

    /// The board and the grouping a link names (12 §1.3).
    @Test func trackersAsTheAddressSays() {
        let router = router()
        router.open(address: "/trackers/board?board=3kweek")
        #expect(router.trackersView.mode == .board && router.trackersView.boardKey == "3kweek")
        #expect(router.currentPath == "/trackers/board")
        router.open(address: "/trackers?group=folder")
        #expect(router.trackersView.mode == .list && router.trackersView.grouping == .folder)
        router.open(address: Paths.trackerSettingsPath(Self.run, section: .goal) + "?add=checkpoint")
        #expect(router.hints.addCheckpoint == [Self.run])
    }

    // MARK: Every page and flow

    /// Each case of `AppRoute`, and the address that opens it again.
    @Test func everyPageHasItsAddress() {
        let routes: [AppRoute] = [
            .checkins, .checkinSetup(id: "evening"), .checkinSetup(id: "caf\u{e9} 1"), .tracker(uri: Self.run, suffix: nil),
            .tracker(uri: Self.run, suffix: .history), .tracker(uri: Self.run, suffix: .log), .tracker(uri: Self.personal, suffix: .history),
            .trackerSettings(uri: Self.run, section: nil), .trackerSettings(uri: Self.personal, section: .metrics),
            .profile(actor: "mira.test", tab: nil), .profile(actor: "mira.test", tab: .checkIns), .profile(actor: "mira.test", tab: .badges),
            .profile(actor: "mira.test", tab: .followers), .profile(actor: "did:plc:me", tab: .following), .activity(uri: Self.entry),
            .challenge(uri: Self.challenge), .group(uri: Self.group), .groups, .area(uri: Self.area), .notifications, .achievements,
            .leaderboard, .settings, .blockedAccounts, .moderation, .spaces, .invites, .deleteAccount, .notFound(path: "/nope"),
        ]
        for route in routes {
            let router = router()
            guard let path = route.path else { Issue.record("no address: \(route)"); continue }
            router.open(address: path)
            #expect(router.path(of: router.selectedTab).last == route, "\(path)")
            #expect(router.currentPath == path)
        }
        for section in TrackerSettingsSection.allCases {
            let route = AppRoute.trackerSettings(uri: Self.run, section: section)
            #expect(DeepLink.resolve(route.path ?? "", me: nil).stack.last == route)
        }
        // The two the web has no page for, and the sheet.
        #expect(AppRoute.acknowledgements.path == nil && AppRoute.appleHealth.path == nil)
        let router = router()
        router.openSettings()
        router.openAppleHealth()
        #expect(router.youPath == [.settings, .appleHealth])
        #expect(router.currentPath == "/settings")
        router.open(address: AppRoute.editProfile.path ?? "")
        #expect(router.isEditingProfile && router.selectedTab == .you)
    }

    @Test func everyFlowHasItsAddress() {
        var flows: [FlowRoute] = [.checkin(id: "evening"), .checkinDone(id: "evening", rkey: nil), .newChallenge, .newGroup]
        flows += NewTrackerStep.allCases.map { .newTracker(step: $0, kind: nil, startIn: nil) }
        for flow in flows {
            let router = router()
            router.open(address: flow.path)
            #expect(router.flow == flow)
            #expect(router.currentPath == flow.path)
            #expect(router.path(of: router.selectedTab) == flow.parent)
            #expect(router.selectedTab == flow.place)
        }
    }

    /// A stack is saved with the scene and read back.
    @Test func aStackIsSaved() throws {
        let stack: [AppRoute] = [.settings, .tracker(uri: Self.run, suffix: .history), .notFound(path: "/x"), .profile(actor: "mira.test", tab: .badges)]
        #expect(try JSONDecoder().decode([AppRoute].self, from: JSONEncoder().encode(stack)) == stack)
        let flow = FlowRoute.newTracker(step: .who, kind: .workout, startIn: .personal)
        #expect(try JSONDecoder().decode(FlowRoute.self, from: JSONEncoder().encode(flow)) == flow)
    }

    // MARK: Unsaved changes

    /// A page's question, answered by the test.
    private final class Question {
        var dirty = true
        var asked = 0
        var answer = false
        var waiting: CheckedContinuation<Void, Never>?
        var holds = false

        func leaveGuard(onTabChange: Bool = false) -> LeaveGuard {
            LeaveGuard(isDirty: { self.dirty }, onTabChange: onTabChange) {
                self.asked += 1
                if self.holds { await withCheckedContinuation { self.waiting = $0 } }
                return self.answer
            }
        }
    }

    private func settle(_ isDone: () -> Bool) async {
        for _ in 0..<200 where !isDone() { await Task.yield() }
    }

    @Test func aDirtyPageIsAskedFirst() async {
        let router = router(), question = Question()
        let page = AppRoute.trackerSettings(uri: Self.run, section: .goal)
        router.openTracker(Self.run)
        router.openTrackerSettings(Self.run, section: .goal)
        router.guards[.page(page)] = question.leaveGuard()

        // Kept.
        router.openHome()
        await settle { question.asked == 1 }
        #expect(question.asked == 1 && router.selectedTab == .trackers)

        // Let go.
        question.answer = true
        router.goBack()
        await settle { router.trackersPath.count == 1 }
        #expect(question.asked == 2 && router.trackersPath == [.tracker(uri: Self.run, suffix: nil)])
        // The page went, and its question with it.
        #expect(router.guards.isEmpty)
    }

    /// Clean, on another of its sections, or a change of tab that leaves the
    /// page alive: nothing is asked.
    @Test func whatIsNeverAsked() async {
        let router = router(), question = Question()
        router.openTrackerSettings(Self.run)
        router.guards[.page(.trackerSettings(uri: Self.run, section: nil))] = question.leaveGuard()
        router.openTrackerSettings(Self.run, section: .goal)
        #expect(router.trackersPath.last == .trackerSettings(uri: Self.run, section: .goal))
        router.goBack()
        #expect(router.trackersPath == [.trackerSettings(uri: Self.run, section: nil)])
        #expect(Place.allCases.filter(router.asks(beforeSelecting:)) == [.trackers], "only its own place would take it away")
        router.select(.friends)
        #expect(router.selectedTab == .friends)
        router.select(.trackers)
        question.dirty = false
        router.select(.trackers)
        #expect(router.trackersPath.isEmpty)
        #expect(question.asked == 0)
    }

    /// A check-in's setup is left by a change of tab on the web, so it is asked then.
    @Test func aSetupIsAskedOnAChangeOfTab() async {
        let router = router(), question = Question()
        router.openCheckinSetup("evening")
        router.guards[.page(.checkinSetup(id: "evening"))] = question.leaveGuard(onTabChange: true)
        // The tab bar waits for the answer to any press, its own place's too.
        #expect(Place.allCases.allSatisfy(router.asks(beforeSelecting:)))
        router.select(.home)
        await settle { question.asked == 1 }
        #expect(question.asked == 1 && router.selectedTab == .you)
        question.answer = true
        router.select(.home)
        await settle { router.selectedTab == .home }
        #expect(router.selectedTab == .home)
    }

    /// A page behind in another place asks before a move takes it off its
    /// stack, in front to put its question on; one the move leaves there doesn't.
    @Test func aMoveAsksThePageItTakesAwayElsewhere() async {
        let settings = AppRoute.trackerSettings(uri: Self.run, section: nil)
        let moves: [(String, @MainActor (AppRouter) -> Void)] = [
            ("All trackers", { $0.openTrackers() }), ("an area's list", { $0.openAreas() }), ("the board", { $0.openBoard() }),
            ("a link", { $0.open(address: "/trackers") }), ("a tracker's link", { $0.open(address: Paths.trackerPath(Self.personal)) }),
            ("the page under it", { $0.openTracker(Self.run) }),
        ]
        for (name, move) in moves {
            let router = router(), question = Question()
            router.openTracker(Self.run)
            router.openTrackerSettings(Self.run)
            router.guards[.page(settings)] = question.leaveGuard()
            router.select(.home)
            move(router)
            await settle { question.asked == 1 }
            #expect(question.asked == 1 && router.selectedTab == .trackers, "\(name)")
            #expect(router.trackersPath == [.tracker(uri: Self.run, suffix: nil), settings], "\(name): it stays")
            router.select(.home)
            question.answer = true
            move(router)
            await settle { !router.trackersPath.contains(settings) }
            #expect(question.asked == 2 && !router.trackersPath.contains(settings) && router.guards.isEmpty, "\(name)")
        }
        // Nothing of Trackers' goes: a link into You, a page put over it, a flow.
        let router = router(), question = Question()
        router.openTrackerSettings(Self.run)
        router.guards[.page(settings)] = question.leaveGuard()
        router.select(.home)
        router.open(address: "/settings")
        #expect(router.youPath == [.settings])
        router.openTracker(Self.personal)
        #expect(router.trackersPath == [settings, .tracker(uri: Self.personal, suffix: nil)])
        #expect(question.asked == 0)
        // Its own place, pressed with a page over it.
        #expect(router.asks(beforeSelecting: .trackers))
        router.select(.trackers)
        await settle { question.asked == 1 }
        #expect(question.asked == 1 && router.trackersPath == [settings])
    }

    /// Edit profile is a sheet over You, which a link or another account closes.
    @Test func editProfileIsAskedToo() async {
        let router = router(), question = Question()
        router.openEditProfile()
        router.guards[.editProfile] = question.leaveGuard()
        router.open(address: "/friends")
        await settle { question.asked == 1 }
        #expect(question.asked == 1 && router.isEditingProfile && router.selectedTab == .you)
        #expect(await !router.canLeave())
        // The link to itself, and a legal page over it, ask nothing.
        router.open(address: "/profile/edit")
        router.open(address: "/terms")
        #expect(question.asked == 2 && router.legalPage == .terms && router.isEditingProfile)
        question.answer = true
        router.open(address: "/friends")
        await settle { router.selectedTab == .friends }
        #expect(router.selectedTab == .friends && !router.isEditingProfile)
    }

    /// What a page is editing outlives its view while it is on a stack: an
    /// iPad's window made narrow draws every page again.
    @Test func aPagesModelStaysWithIt() async {
        final class Model {}
        let router = router(), page = AppRoute.checkinSetup(id: "evening")
        #expect(router.keep(page, Model.init) !== router.keep(page, Model.init), "not on a stack")
        router.openCheckinSetup("evening")
        let model = router.keep(page, Model.init)
        router.select(.home)
        #expect(router.keep(page, Model.init) === model)
        router.select(.you)
        router.goBack()
        router.openCheckinSetup("evening")
        #expect(router.keep(page, Model.init) !== model)
    }

    /// Only the page drawn now can put a question: one drawn again is waited for.
    @Test func thePageDrawnAgainIsAsked() async {
        let router = router(), question = Question(), page = AppRoute.trackerSettings(uri: Self.run, section: nil)
        router.openTrackerSettings(Self.run)
        var old = question.leaveGuard()
        old.isShown = { false }
        old.ask = {
            Issue.record("Nothing is there to answer")
            return true
        }
        router.guards[.page(page)] = old
        router.goBack()
        try? await Task.sleep(for: .milliseconds(20))
        router.guards[.page(page)] = question.leaveGuard()
        for _ in 0..<100 where question.asked == 0 { try? await Task.sleep(for: .milliseconds(20)) }
        #expect(question.asked == 1 && router.trackersPath == [page])
    }

    /// A page left by a change of tab is still on its stack; one that is done
    /// with takes itself off.
    @Test func aPageThatIsDoneWithGoes() {
        let router = router()
        router.openCheckins()
        router.openCheckinSetup()
        router.select(.home)
        #expect(router.youPath == [.checkins, .checkinSetup(id: "new")])
        router.drop(.checkinSetup(id: "new"))
        #expect(router.youPath == [.checkins] && router.selectedTab == .home)
        // Not one with another over it.
        router.openCheckinSetup("evening")
        let pages = router.youPath
        router.drop(.checkins)
        #expect(router.youPath == pages && pages.last == .checkinSetup(id: "evening"))
    }

    /// A page's sheet answers the question the router waits on.
    @Test func thePagesQuestion() async {
        let question = LeaveQuestion<Void>()
        async let first = question.ask()
        await settle { question.isUp }
        question.settle(true)
        #expect(await first && !question.isUp)
        // Dragged down after an answer: nothing is waiting any more.
        question.settle(false)
        async let second = question.ask()
        await settle { question.isUp }
        question.settle(false)
        #expect(await !second && !question.isUp)
    }

    /// One question at a time, and a flow's is asked before the page's under it.
    @Test func oneQuestionAtATime() async {
        let router = router(), question = Question()
        router.openCreate()
        router.guards[.flow] = question.leaveGuard()
        question.holds = true
        router.goBack()
        router.openHome()
        router.openSettings()
        await settle { question.waiting != nil }
        #expect(question.asked == 1 && router.flow != nil)
        question.answer = true
        question.waiting?.resume()
        await settle { router.flow == nil }
        #expect(router.flow == nil && router.selectedTab == .home && router.guards.isEmpty)
        // Finished, it goes without being asked.
        router.openCreate()
        router.guards[.flow] = question.leaveGuard()
        router.endFlow()
        #expect(router.flow == nil && question.asked == 1)
    }

    /// New tracker's steps are one screen: moving between them asks nothing and
    /// keeps what asks on the way out.
    @Test func newTrackersStepsAskNothing() async {
        let router = router(), question = Question()
        router.openCreate()
        router.guards[.flow] = question.leaveGuard()
        question.holds = true
        for step in NewTrackerStep.allCases {
            router.openCreate(step: step)
            #expect(router.flow == .newTracker(step: step, kind: nil, startIn: nil))
        }
        #expect(question.asked == 0 && router.guards[.flow] != nil)
        // Another flow, or the way out, asks.
        router.openCheckin("evening")
        await settle { question.waiting != nil }
        #expect(question.asked == 1 && router.flow == .newTracker(step: .all, kind: nil, startIn: nil))
        question.answer = true
        question.waiting?.resume()
        await settle { router.flow == .checkin(id: "evening") }
        #expect(router.flow == .checkin(id: "evening") && router.guards[.flow] == nil)
    }

    /// Edit profile is a sheet over You, so its question comes before a page's:
    /// a tapped notification, a link and an account change would take it away.
    @Test func editProfileIsAskedFirst() async {
        let router = router(), profile = Question(), setup = Question()
        router.openCheckinSetup("evening")
        router.guards[.page(.checkinSetup(id: "evening"))] = setup.leaveGuard(onTabChange: true)
        router.isEditingProfile = true
        router.guards[.editProfile] = profile.leaveGuard()
        // Where it is already.
        router.openEditProfile()
        #expect(profile.asked == 0 && router.isEditingProfile)

        router.open(address: "/trackers")
        await settle { profile.asked == 1 }
        #expect(profile.asked == 1 && router.isEditingProfile && router.selectedTab == .you)
        #expect(await !router.canLeave())
        #expect(profile.asked == 2 && setup.asked == 0 && router.isEditingProfile)

        // Let go, the sheet is out of the way of the page's own.
        profile.answer = true
        #expect(await !router.canLeave())
        #expect(profile.asked == 3 && setup.asked == 1 && !router.isEditingProfile)
    }

    @Test func aLinkTakesEditProfileAwayOnceItLetsGo() async {
        let router = router(), profile = Question()
        router.openEditProfile()
        router.guards[.editProfile] = profile.leaveGuard()
        profile.answer = true
        router.open(address: "/trackers")
        await settle { !router.isEditingProfile }
        #expect(!router.isEditingProfile && router.selectedTab == .trackers && profile.asked == 1)
    }

    /// A link to the page it is over still takes the sheet away, and leaving
    /// the sheet leaves that page's own changes alone.
    @Test func editProfileIsAskedOverThePageALinkIsFor() async {
        let router = router(), profile = Question(), setup = Question()
        router.openCheckinSetup("evening")
        router.guards[.page(.checkinSetup(id: "evening"))] = setup.leaveGuard(onTabChange: true)
        router.openEditProfile()
        router.guards[.editProfile] = profile.leaveGuard()
        router.open(address: "/check-ins/evening")
        await settle { profile.asked == 1 }
        #expect(profile.asked == 1 && router.isEditingProfile)
        profile.answer = true
        router.goBack()
        await settle { !router.isEditingProfile }
        #expect(!router.isEditingProfile && profile.asked == 2 && setup.asked == 0)
        #expect(router.youPath == [.checkins, .checkinSetup(id: "evening")] || router.youPath == [.checkinSetup(id: "evening")])
    }

    /// Opened at a flow, the page under it isn't drawn until the cover is up;
    /// a flow opened from a page comes up over that page.
    @Test func openedAtAFlow() {
        let router = AppRouter(overlays: OverlayCenter())
        router.gate(.booting)
        router.open(address: "/check-in/evening")
        #expect(router.isOpeningAtFlow, "the gate draws a pass before the router follows it")
        router.gate(.ready)
        #expect(router.flow == .checkin(id: "evening") && router.isOpeningAtFlow)
        router.flowIsUp()
        #expect(!router.isOpeningAtFlow)
        router.endFlow()
        router.openCheckin("evening")
        #expect(router.flow != nil && !router.isOpeningAtFlow)

        // Left before it was up; and a page is only a page.
        let left = AppRouter(overlays: OverlayCenter())
        left.open(address: "/trackers/new")
        left.gate(.ready)
        left.endFlow()
        #expect(!left.isOpeningAtFlow)
        let page = AppRouter(overlays: OverlayCenter())
        page.open(address: "/friends")
        #expect(!page.isOpeningAtFlow)
        page.gate(.ready)
        #expect(!page.isOpeningAtFlow && page.selectedTab == .friends)
    }

    /// A view asks for the screen it is drawn in.
    @Test func aViewAsksForItsOwnScreen() async throws {
        let router = router(), asks = Color.clear.asksBeforeLeaving(when: { true }) { false }
        router.isEditingProfile = true
        let windows = try [
            hosted(asks.environment(\.isInEditProfile, true).environment(router)), hosted(asks.environment(\.isInFlow, true).environment(router)),
            hosted(asks.environment(\.appRoute, .achievements).environment(router)), hosted(asks.environment(router)),
        ]
        defer { for window in windows { window.isHidden = true } }
        for _ in 0..<100 where router.guards.count < 3 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(Set(router.guards.keys) == [.editProfile, .flow, .page(.achievements)])
    }

    private func hosted(_ view: some View) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        window.layoutIfNeeded()
        return window
    }

    /// Before an account change every place's unsaved page is shown and asks,
    /// the one showing first.
    @Test func everyPlaceIsAskedBeforeAnAccountChange() async {
        let router = router(), settings = Question(), setup = Question()
        router.openTrackerSettings(Self.run)
        router.guards[.page(.trackerSettings(uri: Self.run, section: nil))] = settings.leaveGuard()
        // The tab bar leaves it alive in its own.
        router.select(.you)
        router.openCheckinSetup("evening")
        router.guards[.page(.checkinSetup(id: "evening"))] = setup.leaveGuard(onTabChange: true)
        router.select(.home)
        await settle { setup.asked == 1 }
        settings.answer = true
        #expect(await !router.canLeave())
        #expect(settings.asked == 0 && setup.asked == 2)
        #expect(router.selectedTab == .you)
        setup.answer = true
        #expect(await router.canLeave())
        #expect(settings.asked == 1 && setup.asked == 3)
    }

    // MARK: Another account

    @Test func anAccountChangeStartsOver() {
        let router = router()
        router.openTracker(Self.run)
        router.openSettings()
        router.trackersView.openBoard(key: "3kweek")
        router.hints.addCheckpoint = [Self.run]
        router.hints.showArea(Self.area)
        router.openLogSheet(trackerUri: Self.run)
        router.openCreate()
        router.openLegal(.terms)
        router.startOver()
        #expect(router.flow == nil && router.selectedTab == .home && router.legalPage == nil)
        #expect(Place.allCases.allSatisfy { router.path(of: $0).isEmpty })
        #expect(router.trackersView == TrackersViewState())
        #expect(router.overlays.open.isEmpty)
        #expect(router.hints.addCheckpoint.isEmpty && router.hints.takeArea() == nil)
    }

    // MARK: Signed out

    /// The page a visitor opens at each address, and what is under it.
    @Test func aVisitorsPages() {
        let mira = VisitorRoute.page(.profile(actor: "did:plc:mira", tab: nil))
        let rows: [(String, [VisitorRoute])] = [
            ("/", [.landing(from: "/")]),
            ("/create-account", [.createAccount(from: "/")]),
            ("/sign-in", [.signIn(from: "/")]),
            ("/settings", [.signIn(from: "/settings")]),
            ("/trackers/new?kind=books", [.signIn(from: "/trackers/new?kind=books")]),
            ("/profile/mira.test", [.page(.profile(actor: "mira.test", tab: nil))]),
            ("/profile/mira.test/following", [.page(.profile(actor: "mira.test", tab: nil)), .page(.profile(actor: "mira.test", tab: .following))]),
            ("/profile/did:plc:mira/app.ethogram.number/3kswim", [mira, .page(.tracker(uri: Self.theirs, suffix: nil))]),
            ("/profile/did:plc:mira/app.ethogram.number/3kswim/history",
             [mira, .page(.tracker(uri: Self.theirs, suffix: .history))]),
            ("/activity/did:plc:mira/3kone", [mira, .page(.activity(uri: Self.entry))]),
            ("/challenge/did:plc:mira/3krides", [.page(.challenge(uri: Self.challenge))]),
            // An area and anything in a space need an account.
            ("/profile/did:plc:mira/app.ethogram.folder/3kx", [.signIn(from: "/profile/did:plc:mira/app.ethogram.folder/3kx")]),
            ("/profile/did:plc:mira/app.ethogram.number/3kswim/edit",
             [.signIn(from: "/profile/did:plc:mira/app.ethogram.number/3kswim/edit")]),
        ]
        for (address, stack) in rows {
            let router = router(.booting)
            router.open(address: address)
            router.gate(.signedOut)
            #expect(router.visitor == stack, "\(address)")
            // The same from a link while signed out.
            router.open(address: "/")
            router.open(address: address)
            #expect(router.visitor == stack, "\(address)")
        }
    }

    /// A page a visitor may read opens; anything else is the sign-in, which
    /// returns to it, whichever way the sign-in was done.
    @Test func aSignInReturnsToThePageItWasStartedFrom() {
        let router = router(.signedOut)
        #expect(router.openTracker(Self.theirs))
        #expect(router.visitor.last == .page(.tracker(uri: Self.theirs, suffix: nil)))
        #expect(router.currentPath == "/profile/did:plc:mira/app.ethogram.number/3kswim")
        #expect(router.openSettings())
        #expect(router.visitor.last == .signIn(from: "/settings"))
        router.gate(.booting)
        #expect(router.gatePath == "/settings")
        router.gate(.ready)
        #expect(router.youPath == [.settings])
    }

    /// A profile's tab swaps the address in place: the page isn't another one,
    /// and the sign-in returns to the tab.
    @Test func aVisitorsTabIsWhereTheSignInReturns() {
        let mira = AppRoute.profile(actor: "mira.test", tab: nil), badges = AppRoute.profile(actor: "mira.test", tab: .badges)
        let router = router(.booting)
        router.open(address: "/profile/mira.test")
        router.gate(.signedOut)
        router.replaceTop(mira, with: .profile(actor: "mira.test", tab: .checkIns))
        // A page that isn't the one showing changes nothing.
        router.replaceTop(mira, with: .profile(actor: "mira.test", tab: .followers))
        router.replaceTop(.profile(actor: "mira.test", tab: .checkIns), with: badges)
        #expect(router.visitor == [.page(mira)])
        #expect(router.currentPath == "/profile/mira.test/badges" && router.visitorReturnPath == "/profile/mira.test/badges")

        // It is still there under another page, and so is what that one returns to.
        router.openTracker(Self.theirs)
        #expect(router.visitorReturnPath == "/profile/did:plc:mira/app.ethogram.number/3kswim")
        router.goBack()
        #expect(router.focus.returning == .tracker(uri: Self.theirs, suffix: nil), "VoiceOver goes back to the row that opened it")
        router.openLanding()
        #expect(router.visitor == [.page(mira), .landing(from: "/profile/mira.test/badges")])
        router.goBack()
        router.gate(.booting)
        #expect(router.gatePath == "/profile/mira.test/badges")
        router.gate(.ready)
        #expect(router.currentPath == "/profile/mira.test/badges")
    }

    /// Another link's page is not the one a tab was changed on.
    @Test func aVisitorsTabIsItsOwnPages() {
        let router = router(.signedOut)
        router.open(address: "/profile/mira.test")
        router.replaceTop(.profile(actor: "mira.test", tab: nil), with: .profile(actor: "mira.test", tab: .badges))
        router.open(address: "/profile/sam.test")
        #expect(router.currentPath == "/profile/sam.test")
        router.open(address: "/profile/mira.test")
        #expect(router.currentPath == "/profile/mira.test")
    }

    @Test func theLandingKeepsWhereTheSignInReturns() {
        let router = router(.booting)
        router.open(address: "/challenge/did:plc:mira/3krides")
        router.gate(.signedOut)
        router.openLanding()
        #expect(router.visitor.last == .landing(from: "/challenge/did%3Aplc%3Amira/3krides"))
        router.openCreateAccount()
        router.goBack()
        router.openSignIn()
        #expect(router.visitor.last == .signIn(from: "/challenge/did%3Aplc%3Amira/3krides"))
        router.goBack()
        router.goBack()
        router.goBack()
        #expect(router.visitor == [.page(.challenge(uri: Self.challenge))])
        #expect(!router.openLogSheet() || router.overlays.open.isEmpty)
    }

    /// A legal page is a sheet over whatever shows, signed in or not.
    @Test func theLegalPages() {
        for phase in [GatePhase.ready, .signedOut] {
            for page in LegalPage.allCases {
                let router = router(phase)
                router.open(address: page.path)
                #expect(router.legalPage == page)
                #expect(router.selectedTab == .home && router.visitor == [.landing(from: "/")])
            }
        }
        let router = router(.booting)
        router.open(address: "/Terms/")
        router.gate(.signedOut)
        #expect(router.legalPage == .terms && router.visitor == [.landing(from: "/")])
    }

    // MARK: The sheets

    /// The composer waits for the check-in's cards and for what is open, and
    /// comes out by itself (§2.8).
    @Test func theComposerWaits() {
        let router = router(), payload = SharePayload(kind: .log, message: "Ran 5 km", link: "", ogImageUrl: "")
        router.openCheckin("evening")
        router.overlays.openCompose(payload)
        #expect(router.overlays.presented == nil && router.overlays.held.count == 1)
        router.openCheckinDone("evening")
        #expect(router.overlays.presented?.kind == .compose && router.overlays.held.isEmpty)

        let first = router.overlays.presented?.id ?? ""
        router.overlays.openCompose(payload)
        #expect(router.overlays.held.count == 1)
        router.overlays.close(first)
        #expect(router.overlays.presented?.kind == .compose && router.overlays.held.isEmpty)
        router.startOver()
        #expect(router.overlays.open.isEmpty && router.overlays.held.isEmpty)
    }

    /// While the app loads the plus is there, and has nothing to open yet.
    @Test func thePlusWaitsForTheApp() {
        for phase in [GatePhase.booting, .signedOut, .terms] {
            let router = router(phase)
            #expect(!router.openAddSheet() && router.overlays.open.isEmpty, "\(phase)")
        }
    }

    /// Each sheet's kind, and that nothing opens for nobody.
    @Test func eachSheet() {
        let router = router(), overlays = router.overlays
        router.openLogSheet(trackerUri: Self.run, date: "2026-10-17", rkey: "3kone", edit: true)
        #expect(overlays.presented?.kind == .log)
        #expect(router.openAddSheet() && overlays.presented?.kind == .add)
        #expect(router.openAddSheet() && overlays.open.count == 2, "the plus has one sheet, however often it is pressed")
        overlays.openReport(ReportTarget(type: "account", did: "did:plc:mira"))
        #expect(overlays.presented?.kind == .report)
        overlays.openImportSheet(Self.run)
        #expect(overlays.presented?.kind == .import)
        overlays.openAccounts(intent: .add)
        #expect(overlays.presented?.kind == .accounts)
        overlays.openLibrarySheet(Self.run)
        #expect(overlays.presented?.kind == .library)
        #expect(overlays.open.count == 6)
        overlays.close(overlays.presented?.id ?? "")
        #expect(overlays.presented?.kind == .accounts)
        router.gate(.signedOut)
        #expect(overlays.open.isEmpty)
        overlays.openReport(ReportTarget(type: "account", did: "did:plc:mira"))
        #expect(overlays.presented == nil)
    }

    // MARK: Where VoiceOver lands

    @Test func backFindsTheRowThatOpenedIt() {
        let router = router()
        router.openTracker(Self.run)
        router.openTrackerHistory(Self.run)
        router.goBack()
        #expect(router.focus.returning == .tracker(uri: Self.run, suffix: .history))
        #expect(RouteFocus.opener(.tracker(uri: Self.run, suffix: .history), for: .tracker(uri: Self.run, suffix: .history)))
        // A settings page belongs to the same record's row.
        #expect(RouteFocus.opener(.tracker(uri: Self.run, suffix: nil), for: .trackerSettings(uri: Self.run, section: nil)))
        #expect(!RouteFocus.opener(.tracker(uri: Self.read, suffix: nil), for: .tracker(uri: Self.run, suffix: nil)))
        #expect(!RouteFocus.opener(.groups, for: .settings))
        router.focus.settled()
        #expect(router.focus.returning == nil)
        // A push isn't a return.
        router.openTracker(Self.read)
        #expect(router.focus.returning == nil)
    }

    /// A page under a flow, and an iPad's place behind another, stay in the
    /// window: neither names the scene, nor takes focus.
    @Test func onlyThePageShowingIsInFront() {
        let router = router()
        router.openTracker(Self.run)
        #expect(router.isShowing(.trackers) && !router.isShowing(.home) && router.isShowing(nil))
        #expect(router.isInFront(place: .trackers, isInFlow: false) && !router.isInFront(place: .home, isInFlow: false))
        router.openCheckin("evening")
        #expect(router.isInFront(place: nil, isInFlow: true) && !router.isInFront(place: .trackers, isInFlow: false))
        router.endFlow()
        #expect(router.isInFront(place: .trackers, isInFlow: false) && !router.isInFront(place: nil, isInFlow: true))
    }
}
