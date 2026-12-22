// Someone's profile (docs/ios/port/06-utils-social.md §2.5, §3;
// `src/utils/friendsProfile.js`): its tabs, which the routes read. The head's
// words, the tiles and Discover's kinds join them with the friends models.

import Foundation

/// A profile's three views, then the two people lists its counts open.
public enum ProfileTab: String, CaseIterable, Sendable, Codable {
    case trackers
    case checkIns = "check-ins"
    case badges, followers, following
}

public enum FriendsProfile {
    /// `PROFILE_TABS`, in order; the first is the default.
    public static let profileTabs: [(value: ProfileTab, label: String)] = [
        (.trackers, "Trackers"), (.checkIns, "Check-ins"), (.badges, "Badges"),
    ]

    /// `PEOPLE_TABS`.
    public static let peopleTabs: [ProfileTab] = [.followers, .following]

    /// `profileTab`: an address's tab, in any case and by its older names;
    /// none is Trackers, and anything unknown nil (not found).
    public static func profileTab(_ param: String?) -> ProfileTab? {
        guard let param, !param.isEmpty else { return .trackers }
        let word = GoalText.jsLowerCase(param)
        switch word {
        case "activity", "checkins": return .checkIns
        case "people": return .followers
        default: return ProfileTab.allCases.first { PathText.same($0.rawValue, word) }
        }
    }

    /// Is a tab one of the people lists (a page of its own, not a view)?
    public static func isPeopleTab(_ tab: ProfileTab?) -> Bool {
        tab.map(peopleTabs.contains) ?? false
    }
}
