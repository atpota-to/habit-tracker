// What Home shows of the people you follow (docs/ios/port/
// 11-screens-home-checkin.md §3.6; `src/screens/home/HomeFriends.jsx`; D1, DD1):
// today's, the line said where there is nobody, or the read on its way.

import Foundation

public enum HomeFriendsShown: Sendable, Hashable {
    case loading
    /// The read didn't come back (`HomeModel.friendsFailed`).
    case failed
    /// Nobody to list, and why.
    case quiet(String)
    case people([FriendToday])

    /// - Parameters:
    ///   - following: how many people you follow.
    ///   - retrying: a read that failed runs again: its line stays, so focus
    ///     stays on its Try again.
    public init(_ people: [FriendToday], configured: Bool, following: Int, loading: Bool, online: Bool, live: Bool, failed: Bool,
                retrying: Bool = false) {
        self = switch HomeModel.friendsQuiet(configured: configured, following: following, loading: loading, people: people.count,
                                             online: online, live: live, failed: failed) {
        case nil: retrying ? .failed : .loading
        case ""?: .people(people)
        case HomeModel.friendsFailed?: .failed
        case let words?: .quiet(words)
        }
    }
}
