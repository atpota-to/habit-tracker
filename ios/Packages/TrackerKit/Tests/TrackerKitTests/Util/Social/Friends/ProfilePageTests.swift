// Someone's profile in words: `src/screens/profile/Profile.jsx`,
// `FollowButton.jsx`, `PublicTiles.jsx`
// (docs/ios/port/13-screens-social-you.md §5, §20.1).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ProfilePageTests {
    typealias P = ProfilePage

    static let gb = Locale(identifier: "en_GB")
    static let mira = PersonRef(did: "did:plc:mira", handle: "mira.test", name: "Mira Okafor")
    static let open = P.Blocks(stored: false, own: .known, by: BlockSet.BlockedBy())
    static let held = P.Blocks(stored: false, own: .known, by: BlockSet.BlockedBy(known: false))
    static let failed = P.Blocks(stored: false, own: .known, by: BlockSet.BlockedBy(known: false, failed: true, busy: true))

    /// An empty answer means nobody only once the AppView is known to be up.
    @Test func trust() {
        #expect(P.trust(configured: false, live: true, found: true, online: true) == .dark)
        #expect(P.trust(configured: true, live: true, found: false, online: false) == .live)
        #expect(P.trust(configured: true, live: false, found: true, online: false) == .live)
        #expect(P.trust(configured: true, live: false, found: false, online: false) == .offline)
        #expect(P.trust(configured: true, live: false, found: false, online: true) == .unknown)
        #expect(!P.found(followers: 0, following: 0, feed: 0, trackers: 0, xp: nil) && !P.found(followers: 0, following: 0, feed: 0, trackers: 0, xp: 0))
        #expect(P.found(followers: 0, following: 0, feed: 0, trackers: 0, xp: 12) && P.found(followers: 0, following: 1, feed: 0, trackers: 0, xp: nil))
    }

    @Test func blocks() {
        #expect(Self.open.open && !Self.open.hidden && !Self.open.held && !Self.open.failed)
        #expect(Self.held.held && !Self.held.open && !Self.held.hidden)
        #expect(Self.failed.failed && Self.failed.busy && !Self.failed.held && !Self.failed.open)
        let mine = P.Blocks(stored: true, own: .known, by: BlockSet.BlockedBy(blocked: true))
        #expect(mine.iBlocked && !mine.theyBlocked && mine.hidden && !mine.open, "yours is said, not theirs")
        // The AppView's row of your block counts only until your own have loaded.
        #expect(P.Blocks(stored: false, own: .wait, by: BlockSet.BlockedBy(iBlocked: true)).iBlocked)
        #expect(!P.Blocks(stored: false, own: .known, by: BlockSet.BlockedBy(iBlocked: true)).hidden)
        let you = P.blocked(mine, Self.mira)
        #expect(you.words == P.Words("You blocked Mira Okafor", "You won’t see each other’s check-ins, likes or replies here.") && you.unblock)
        let them = P.blocked(P.Blocks(stored: false, own: .known, by: BlockSet.BlockedBy(blocked: true)), Self.mira)
        #expect(them.words == P.Words("This profile isn’t available", "You and this account can’t see each other’s trackers, check-ins or replies here.") && !them.unblock)
        #expect(P.unblockedToast(Self.mira) == "Unblocked Mira Okafor." && P.unblockedToast(PersonRef(did: "did:plc:x")) == "Unblocked this account.")
    }

    @Test func theHead() {
        #expect(P.title(displayName: "Mira Okafor", handle: "mira.test") == "Mira Okafor" && P.title(displayName: "", handle: "mira.test") == "@mira.test")
        #expect(P.title(displayName: "", handle: "") == "An account")
        #expect(P.handleLine(did: "did:plc:x", handle: "", loading: true) == nil && P.handleLine(did: "did:plc:x", handle: "", loading: false) == "did:plc:x")
        #expect(P.who(displayName: "Mira Okafor", handle: "mira.test") == "Mira" && P.who(displayName: "", handle: "mira.test") == "@mira.test")
        #expect(P.who(displayName: "", handle: "").isEmpty)
        #expect(P.shareTitle(displayName: "", handle: "") == "A profile" && P.shareTitle(displayName: "", handle: "mira.test") == "@mira.test")
        #expect(P.blueskyURL(did: "did:plc:x", handle: "") == "https://bsky.app/profile/did%3Aplc%3Ax")
        #expect(P.blueskyURL(did: "did:plc:x", handle: "mira.test") == "https://bsky.app/profile/mira.test")
    }

    /// A count leaves out anyone in a block, as the list it opens does, and is
    /// a dash until it can be known.
    @Test func counts() {
        func followers(_ n: Int, _ listed: [String] = [], blocked: Set<String> = [], trust: P.Trust = .live, known: Bool = true, youFollow: Bool = false) -> CountWords {
            P.followers(n, listed: listed, blocked: blocked, trust: trust, known: known, youFollow: youFollow, locale: Self.gb)
        }
        #expect(followers(1240) == CountWords(figure: "1,240", noun: "followers") && followers(1) == CountWords(figure: "1", noun: "follower"))
        #expect(followers(3, ["a", "b", "c"], blocked: ["b", "z"]).figure == "2" && followers(0, ["a"], blocked: ["a"]).figure == "0")
        #expect(followers(5, trust: .unknown).figure.isEmpty && followers(5, known: false).figure.isEmpty)
        #expect(followers(0, youFollow: true).figure.isEmpty, "you follow them, so nobody isn't true")
        #expect(followers(2, youFollow: true).figure == "2")
        #expect(P.following(4, listed: ["a"], blocked: ["a"], trust: .live, known: true, locale: Self.gb) == CountWords(figure: "3", noun: "following"))
        #expect(P.following(4, listed: [], blocked: [], trust: .dark, known: true, locale: Self.gb).figure.isEmpty)
    }

    /// More names every choice behind it.
    @Test func more() {
        #expect(P.menuLabel(Self.mira, signedOut: false, report: true, blocks: Self.open) == "More for Mira Okafor: report, block, invite to a challenge or open on Bluesky")
        #expect(P.menuLabel(Self.mira, signedOut: false, report: false, blocks: Self.open) == "More for Mira Okafor: block, invite to a challenge or open on Bluesky")
        let mine = P.Blocks(stored: true, own: .known, by: BlockSet.BlockedBy())
        #expect(P.menuLabel(Self.mira, signedOut: false, report: false, blocks: mine) == "More for Mira Okafor: unblock or open on Bluesky")
        #expect(P.menuLabel(Self.mira, signedOut: true, report: true, blocks: Self.open) == "More for Mira Okafor: open on Bluesky")
    }

    /// Never offers Follow to someone you may follow already.
    @Test func followButton() {
        #expect(P.follow(blocked: false, following: false, own: .known, signedOut: false) == .follow)
        #expect(P.follow(blocked: false, following: true, own: .failed, signedOut: false) == .following, "a follow it holds is one")
        #expect(P.follow(blocked: true, following: true, own: .wait, signedOut: false) == .blocked)
        #expect(P.follow(blocked: false, following: false, own: .known, signedOut: true) == nil)
        #expect(P.follow(blocked: false, following: false, own: .wait, signedOut: false) == .waits(why: nil), "busy, with no toast")
        for own in [OwnRecordsState.failed, .offline] {
            guard case .waits(let why?) = P.follow(blocked: false, following: false, own: own, signedOut: false) else { Issue.record("\(own)"); continue }
            #expect(why == Engagement.followWaits[own] && !why.isEmpty)
        }
        #expect(P.Follow.follow.label("Mira") == "Follow Mira" && P.Follow.follow.label(nil) == "Follow this account" && P.Follow.waits(why: nil).label("") == "Follow this account")
        #expect(P.Follow.following.label("Mira") == "Following Mira. Unfollow" && P.Follow.following.text == "Following")
        #expect(P.Follow.blocked.label("Mira") == "You blocked Mira" && P.Follow.blocked.text == "Blocked" && P.Follow.waits(why: "x").text == "Follow")
    }

    @Test func emptyTrackers() {
        func words(_ trust: P.Trust, failed: Bool = false, online: Bool = true, who: String = "Mira", signedOut: Bool = false) -> P.Empty {
            P.noTrackers(failed: failed, trust: trust, online: online, who: who, signedOut: signedOut)
        }
        #expect(words(.dark).words == P.Words("Their trackers are coming online", "Public trackers show here once the social feed is switched on, each one ready to track too."))
        #expect(words(.dark, signedOut: true).words.text == "Public trackers show here once the social feed is switched on.")
        #expect(words(.unknown) == P.Empty(words: P.Words("No public trackers to show", "The social feed may still be coming online.")) && !words(.unknown).live)
        #expect(words(.live).words == P.Words("No public trackers yet", "When Mira makes a tracker public, it shows here."))
        #expect(words(.live, who: "").words.text == "When they make a tracker public, it shows here.")
        let offline = P.Empty(words: P.Words("You’re offline", "Their public trackers load when you’re back online."), offline: true)
        #expect(words(.offline, online: false) == offline && words(.live, failed: true, online: false) == offline && offline.live)
        let failed = words(.live, failed: true)
        #expect(failed == P.Empty(words: P.Words("Couldn’t load their trackers", "The social feed didn’t answer just now."), retry: true) && failed.live)
    }

    @Test func emptyCheckinsAndLevel() {
        #expect(P.noCheckins(failed: false, trust: .dark, online: true).words == P.Words("Their check-ins are coming online", "Public check-ins show here once the social feed is switched on."))
        #expect(P.noCheckins(failed: false, trust: .live, online: true).words == P.Words("No public check-ins yet", "What they share in public shows here."))
        #expect(P.noCheckins(failed: false, trust: .unknown, online: true).words.title == "No public check-ins to show")
        #expect(P.noCheckins(failed: true, trust: .unknown, online: true).words.title == "Couldn’t load their check-ins")
        #expect(P.noCheckins(failed: false, trust: .offline, online: false).words.text == "Their public check-ins load when you’re back online.")
        #expect(P.noLevel(failed: false, trust: .dark, online: true, who: "Mira").words
            == P.Words("Levels and badges are coming online", "A level and the badge someone wears show here once the social feed is switched on."))
        #expect(P.noLevel(failed: false, trust: .live, online: true, who: "Mira").words == P.Words("No level yet", "Mira hasn’t earned a level from public activity yet."))
        #expect(P.noLevel(failed: false, trust: .live, online: true, who: "").words.text == "They haven’t earned a level from public activity yet.")
        #expect(P.noLevel(failed: false, trust: .unknown, online: true, who: "").words == P.Words("No level to show yet", "Levels may still be coming online."))
        #expect(P.noLevel(failed: true, trust: .live, online: true, who: "").retry && P.noLevel(failed: false, trust: .offline, online: false, who: "").words.text == "Their level and badge load when you’re back online.")
        #expect(P.noBadge(who: "Mira") == "Mira hasn’t chosen a badge to wear." && P.noBadge(who: "") == "They haven’t chosen a badge to wear.")
    }

    @Test func whatATabDraws() {
        func trackers(_ count: Int, _ b: P.Blocks = Self.open, loading: Bool = false, failed: Bool = false, week: Bool = false) -> P.Tab {
            P.trackersTab(b, loading: loading, failed: failed, count: count, weekLoading: week)
        }
        #expect(trackers(3, Self.held) == .loading && trackers(3, Self.failed) == .empty, "nothing of theirs until the block read answers")
        #expect(trackers(0, loading: true) == .loading && trackers(0, loading: true, failed: true) == .empty && trackers(2, loading: true) == .items)
        #expect(trackers(2, week: true) == .loading && trackers(0, week: true) == .empty)
        #expect(P.checkinsTab(Self.open, loading: false, failed: false, count: 2, cards: 0) == .empty, "items that make no card")
        #expect(P.checkinsTab(Self.open, loading: false, failed: true, count: 2, cards: 1) == .items && P.checkinsTab(Self.held, loading: false, failed: false, count: 2, cards: 1) == .loading)
        #expect(P.badgesTab(Self.open, loading: false, failed: false, trust: .live, level: true) == .items)
        #expect(P.badgesTab(Self.open, loading: false, failed: false, trust: .unknown, level: true) == .empty && P.badgesTab(Self.open, loading: true, failed: false, trust: .live, level: true) == .loading)
        #expect(P.badgesTab(Self.failed, loading: true, failed: false, trust: .live, level: true) == .empty)
    }

    @Test func older() {
        #expect(P.olderLine(failed: false, online: true).isEmpty && P.olderLine(failed: true, online: true) == "Couldn’t load older check-ins.")
        #expect(P.olderLine(failed: true, online: false) == "Older check-ins need a connection.")
        #expect(P.olderButton(failed: true, online: true) == "Try again" && P.olderButton(failed: true, online: false) == "Show older")
    }

    /// Only something that names someone stands in for their profile.
    @Test func whatPaintsTheHeadAtOnce() {
        func hint(_ actor: String, _ person: PersonRef? = nil) -> ActorSummary? { ProfilePage.hint(did: "did:plc:mira", actor: actor, person: person) }
        #expect(hint("did:plc:mira") == nil && hint("did:plc:mira", PersonRef(did: "did:plc:mira", handle: "", name: "", avatar: "")) == nil)
        #expect(hint("mira.test")?.handle == "mira.test" && hint("@mira.test")?.handle == "mira.test" && hint("@@mira.test")?.handle == "@mira.test")
        let mira = PersonRef(did: "did:plc:mira", handle: "mira.test", name: "Mira", avatar: "https://cdn/m.jpg")
        #expect(hint("did:plc:mira", mira) == ActorSummary(did: "did:plc:mira", handle: "mira.test", displayName: "Mira", avatar: "https://cdn/m.jpg"))
        #expect(hint("old.test", mira)?.handle == "mira.test" && hint("old.test", PersonRef(name: "Mira"))?.handle == "old.test")
        #expect(hint("did:plc:mira", PersonRef(avatar: "https://cdn/m.jpg"))?.avatar == "https://cdn/m.jpg")
    }

    @Test func anActorNobodyHas() {
        #expect(P.missingTitle("mira.test", resolving: true) == "@mira.test" && P.missingTitle("@mira.test", resolving: true) == "@mira.test")
        #expect(P.missingTitle("", resolving: true) == "This account" && P.missingTitle("mira.test", resolving: false) == "Can’t find this account")
        #expect(P.missing("mira.test", online: true) == P.Words("@mira.test can’t be found", "The handle may have changed, or the account may be gone."))
        #expect(P.missing("", online: false) == P.Words("This account can’t be found", "Finding someone needs a connection. Try again once you’re back online."))
        #expect(P.noSuchPage == P.Words("This page doesn’t exist", "Go back to the profile to see their trackers, check-ins and badges."))
    }

    // MARK: Followers and following

    static func people(_ list: P.People, _ blocks: P.Blocks = open, count: Int = 0, loading: Bool = false, failed: Bool = false,
                       trust: P.Trust = .live, online: Bool = true, name: String = "Mira Okafor") -> P.PeopleState {
        P.people(list, blocks: blocks, count: count, loading: loading, failed: failed, trust: trust, online: online, sayName: name)
    }

    @Test func aList() {
        let theirs = P.People(following: false, mine: false), whom = P.People(following: true, mine: false)
        #expect(theirs.title == "Followers" && whom.title == "Following" && theirs.loadingLabel == "Loading followers")
        #expect(Self.people(theirs, count: 2) == .people && Self.people(theirs, loading: true) == .loading)
        #expect(Self.people(theirs) == .nobody(P.Words("No followers yet", "When people follow Mira Okafor, they show here.")))
        #expect(Self.people(whom, name: "") == .nobody(P.Words("Not following anyone yet", "People this account follows show here.")))
        #expect(Self.people(theirs, trust: .dark) == .empty(P.Empty(words: P.Words("Followers are coming online", "Who follows whom shows here once the social feed is switched on."))))
        #expect(Self.people(whom, trust: .dark) == .empty(P.Empty(words: P.Words("Who they follow is coming online", "Who follows whom shows here once the social feed is switched on."))))
        #expect(Self.people(theirs, trust: .unknown) == .empty(P.Empty(words: P.Words("No one to show yet", "The social feed may still be coming online."))))
        #expect(Self.people(theirs, failed: true) == .empty(P.Empty(words: P.Words("Couldn’t load their followers", "The social feed didn’t answer just now."), retry: true)))
        #expect(Self.people(theirs, count: 2, failed: true) == .people, "what it has stays")
        #expect(Self.people(theirs, trust: .offline, online: false) == .empty(P.Empty(words: P.Words("You’re offline", "This list loads when you’re back online."), offline: true)))
        #expect(Self.people(theirs, Self.held, count: 2) == .loading)
        #expect(Self.people(whom, Self.failed, count: 2) == .empty(P.Empty(words: P.Words("Couldn’t load who they follow", "The social feed didn’t answer just now."), retry: true)))
    }

    /// Your own following is your follow records: read offline, before any
    /// AppView, and an unfollow keeps the row.
    @Test func yourOwnLists() {
        let mine = P.People(following: true, mine: true), followers = P.People(following: false, mine: true)
        #expect(mine.fromStore && !followers.fromStore)
        #expect(Self.people(mine, trust: .dark) == .nobody(P.Words("Not following anyone yet", "People you follow show here.")))
        #expect(Self.people(mine, count: 1, failed: true, trust: .offline, online: false) == .people)
        #expect(Self.people(followers) == .nobody(P.Words("No followers yet", "When people follow you, they show here.")))
        #expect(Self.people(followers, trust: .dark) == .empty(P.Empty(words: P.Words("Your followers are coming online", "Who follows whom shows here once the social feed is switched on."))))
        #expect(Self.people(followers, failed: true) == .empty(P.Empty(words: P.Words("Couldn’t load your followers", "The social feed didn’t answer just now."), retry: true)))
        #expect(P.keeping([], ["a", "b"]) == ["a", "b"] && P.keeping(["a", "b"], ["b", "c"]) == ["a", "b", "c"] && P.keeping(["a"], []) == ["a"])
    }

    @Test func someoneOnAList() {
        #expect(P.personRow(did: "did:plc:x", displayName: "Mira", handle: "mira.test") == ("Mira", "@mira.test", "Mira"))
        #expect(P.personRow(did: "did:plc:x", displayName: "", handle: "mira.test") == ("@mira.test", "", "@mira.test"))
        #expect(P.personRow(did: "did:plc:x", displayName: "Mira", handle: "") == ("Mira", "did:plc:x", "Mira"))
        #expect(P.personRow(did: "did:plc:x", displayName: "", handle: "") == ("An account", "did:plc:x", ""))
    }

    // MARK: Track this too

    @Test func aTilesAction() throws {
        #expect(P.tileAction(copied: false, own: .known, signedOut: true) == nil)
        #expect(P.tileAction(copied: true, own: .wait, signedOut: false) == .open, "a copy it holds is one")
        #expect(P.tileAction(copied: false, own: .known, signedOut: false) == .track)
        let wait = try #require(P.tileAction(copied: false, own: .wait, signedOut: false)), failed = try #require(P.tileAction(copied: false, own: .failed, signedOut: false))
        #expect(wait.label("Run") == "Track this too: Run (your trackers are still loading)" && wait.text == "Track this too")
        #expect(failed.label("Run") == "Track this too: Run (your trackers couldn’t be loaded)")
        guard case .waits(_, busy: true) = wait, case .waits(_, busy: false) = failed else { Issue.record("busy only while they load"); return }
        #expect(P.TrackAction.open.label("Run") == "Tracking it. Open your copy of Run" && P.TrackAction.open.text == "Tracking it")
        #expect(P.TrackAction.track.label("Run") == "Track this too: Run")
    }
}
