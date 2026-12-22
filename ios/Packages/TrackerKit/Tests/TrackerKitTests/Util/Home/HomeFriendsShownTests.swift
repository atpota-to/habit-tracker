// `HomeFriendsShown` (docs/ios/port/11-screens-home-checkin.md §3.6): the web's
// `friendsQuiet` vectors, and the line that stays while a failed read runs
// again (`HomeFriends.jsx#FriendsCard`).

import Testing
@testable import TrackerKit

@Suite struct HomeFriendsShownTests {
    private let mira = FriendToday(did: "did:plc:mira", name: "Mira Okafor", what: "Run 8.4 km", time: "20:12", count: 1, latest: 1)

    private func shown(_ people: [FriendToday] = [], configured: Bool = true, following: Int = 2, loading: Bool = false,
                       online: Bool = true, live: Bool = false, failed: Bool = false, retrying: Bool = false) -> HomeFriendsShown {
        HomeFriendsShown(people, configured: configured, following: following, loading: loading, online: online, live: live,
                         failed: failed, retrying: retrying)
    }

    @Test func saysWhyThereIsNobody() {
        #expect(shown(configured: false) == .quiet("Friends’ check-ins are coming online."))
        #expect(shown(following: 0) == .quiet("Follow people to see their check-ins here."))
        #expect(shown(online: false) == .quiet("Friends’ check-ins load when you’re online."))
        #expect(shown(live: true) == .quiet("No one you follow has checked in today."))
        #expect(shown() == .quiet("Friends’ check-ins are coming online."))
    }

    @Test func keepsThePeopleAlreadyRead() {
        #expect(shown([mira], online: false) == .people([mira]))
        #expect(shown([mira], failed: true) == .people([mira]))
        #expect(shown([mira], loading: true) == .people([mira]))
    }

    @Test func aFailedReadKeepsItsLineWhileItRunsAgain() {
        #expect(shown(failed: true) == .failed)
        #expect(shown(live: true, failed: true) == .failed)
        #expect(shown(loading: true) == .loading)
        #expect(shown(loading: true, retrying: true) == .failed)
        #expect(shown([mira], retrying: true) == .people([mira]))
        #expect(shown(live: true, retrying: true) == .quiet("No one you follow has checked in today."))
    }
}
