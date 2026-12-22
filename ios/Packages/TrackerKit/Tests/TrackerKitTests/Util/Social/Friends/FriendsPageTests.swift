// 13-screens-social-you.md §2.1 and §2.5: the scope a device was left on, what
// stands round the cards, and what an empty feed says. The words were taken by
// running Friends.jsx on Node.

import Foundation
import Testing
@testable import TrackerKit

struct FriendsPageTests {
    @Test func theScopeThisDeviceWasLeftOn() {
        #expect([nil, "", "nobody", "following"].map(FriendsScope.init(stored:)) == Array(repeating: .following, count: 4))
        #expect(FriendsScope(stored: "all") == .all && FriendsScope(stored: "discover") == .discover && FriendsScope.key == "tracker-friends-scope")
        #expect(FriendsScope.allCases.map(\.label) == ["Following", "All", "Discover"])
        #expect(FriendsScope.allCases.map(\.feed) == [.following, .all, nil])
    }

    private func empty(_ scope: FriendsFeedModel.Scope = .following, online: Bool = true, failed: Bool = false, configured: Bool = true,
                       live: Bool = true, following: Int = 2) -> FeedEmpty {
        FeedEmpty.of(scope, online: online, failed: failed, configured: configured, live: live, followingCount: following)
    }

    @Test func anEmptyFeedSaysWhatIsSo() {
        let offline = empty(online: false, failed: true, configured: false)
        #expect(offline.title == "You’re offline" && offline.message == "Friends’ check-ins load when you’re back online." && offline.announced)
        #expect(offline.action == nil && offline.icon == .offline)
        let failed = empty(failed: true)
        #expect(failed.title == "Couldn’t load check-ins" && failed.message == "The social feed didn’t answer just now." && failed.action == .tryAgain)
        #expect(empty(following: 0).title == "You don’t follow anyone yet" && empty(following: 0).findsPeople)
        #expect(empty(following: 0).message == "Find people by name or handle, or see everyone’s check-ins in All.")
        #expect(empty().message == "The people you follow haven’t shared a check-in lately." && empty().title == "Nothing here yet")
        #expect(empty(.all, following: 0).message == "No one has shared a public check-in lately." && !empty(.all, following: 0).findsPeople)
        #expect(empty(live: false).message == "Check-ins show here once people share them. The social feed may still be coming online.")
    }

    /// With no AppView, nothing here is ever said to be nobody.
    @Test(arguments: [
        (FriendsFeedModel.Scope.following, 0, "Find people to follow now. Their", nil, true), (.following, 1, "You follow 1 person. Their", .findPeople, false),
        (.all, 3, "You follow 3 people. Their", .findPeople, false), (.all, 0, "Find people to follow now. Their", .findPeople, false),
    ] as [(FriendsFeedModel.Scope, Int, String, FeedEmpty.Action?, Bool)])
    func withNoAppViewItIsComingOnline(_ scope: FriendsFeedModel.Scope, _ n: Int, _ words: String, _ action: FeedEmpty.Action?, _ finds: Bool) {
        let dark = empty(scope, configured: false, live: false, following: n)
        #expect(dark.title == "Friends’ check-ins are coming online" && dark.action == action && dark.findsPeople == finds && !dark.announced)
        #expect(dark.message == "\(words) public check-ins will show here once the social feed is switched on.")
    }

    @Test func whatStandsRoundTheCards() {
        func section(_ cards: Int, settled: Bool = true, own: Bool = false, failed: Bool = false, configured: Bool = true, more: Bool = true) -> FriendsPage.Section {
            FriendsPage.section(cards: cards, isSettled: settled, ownOnly: own, hasFailed: failed, configured: configured, hasMore: more)
        }
        #expect(section(0, settled: false).body == .loading && section(0).body == .empty && section(2).body == .cards)
        #expect(section(2, own: true).note == "Only your own check-ins show here so far." && section(0, own: true).note == nil)
        #expect(section(2, own: true, configured: false).note == "Only your own public check-ins show here until the social feed comes online.")
        #expect(section(2, failed: true).showsStale && !section(0, failed: true).showsStale && section(2).showsOlder && !section(0).showsOlder)
    }

    @Test func showOlder() {
        func older(online: Bool = true, failed: Bool = false, needs: Bool = false) -> FriendsPage.Older {
            FriendsPage.older(online: online, hasFailed: failed, needsNet: needs)
        }
        #expect(older() == .init(note: nil, label: "Show older", waitsForNet: false) && older(online: false) == older())
        #expect(older(failed: true) == .init(note: "Couldn’t load older check-ins.", label: "Try again", waitsForNet: false))
        #expect(older(online: false, needs: true) == .init(note: "Older check-ins need a connection.", label: "Show older", waitsForNet: true))
        #expect(older(online: false, failed: true) == .init(note: "Older check-ins need a connection.", label: "Show older", waitsForNet: false))
        #expect([0, 1, 20].map(FriendsPage.olderWords) == [nil, "1 older check-in", "20 older check-ins"])
    }
}
