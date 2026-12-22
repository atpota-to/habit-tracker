// FriendsProfile's tabs (docs/ios/port/06-utils-social.md §5.5;
// scripts/check-friends.mjs).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FriendsProfileTests {
    @Test func tabs() {
        #expect(FriendsProfile.profileTab(nil) == .trackers)
        #expect(FriendsProfile.profileTab("") == .trackers)
        for tab in ProfileTab.allCases { #expect(FriendsProfile.profileTab(tab.rawValue) == tab) }
        #expect(FriendsProfile.profileTab("activity") == .checkIns)
        #expect(FriendsProfile.profileTab("checkins") == .checkIns)
        #expect(FriendsProfile.profileTab("People") == .followers)
        #expect(FriendsProfile.profileTab("CHECK-INS") == .checkIns)
        #expect(FriendsProfile.profileTab("nonsense") == nil)
        #expect(FriendsProfile.profileTabs.map(\.label) == ["Trackers", "Check-ins", "Badges"])
        #expect(FriendsProfile.profileTabs.map(\.value) == [.trackers, .checkIns, .badges])
        #expect(FriendsProfile.peopleTabs == [.followers, .following])
        #expect(FriendsProfile.isPeopleTab(.followers) && FriendsProfile.isPeopleTab(.following))
        #expect(!FriendsProfile.isPeopleTab(.badges) && !FriendsProfile.isPeopleTab(nil))
    }
}
