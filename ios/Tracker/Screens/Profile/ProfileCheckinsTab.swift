// Someone's public check-ins on their profile (docs/ios/port/
// 13-screens-social-you.md §5.5; `CheckinsTab` in
// `src/screens/profile/Profile.jsx`): Friends' own cards, each heading naming
// the check-in and its time, since the name on every one is the same.

import SwiftUI
import TrackerKit

struct ProfileCheckinsTab: View {
    let page: ProfileModel
    let moderation: ModerationController
    @Environment(SyncStatus.self) private var sync
    @Environment(\.isSignedOut) private var isSignedOut
    @Environment(\.layoutMode) private var layout
    @AccessibilityFocusState private var focused: String?

    private var gap: CGFloat { layout == .phone ? 10 : 14 }

    var body: some View {
        let blocks = page.blocks, cards = page.cards
        switch ProfilePage.checkinsTab(blocks, loading: page.isLoading, failed: page.failed.feed, count: page.feed.count, cards: cards.count) {
        case .loading: FeedSkeleton(label: "Loading their check-ins")
        case .empty:
            ProfileEmptyState(
                ProfilePage.noCheckins(failed: blocks.failed || page.failed.feed && page.feed.isEmpty, trust: page.trust, online: sync.online),
                icon: .people, busy: page.isLoading || blocks.busy, retry: page.retry)
        case .items:
            VStack(alignment: .leading, spacing: 0) {
                HiddenHeading("Check-ins")
                MinuteClock { now in
                    VStack(spacing: gap) {
                        ForEach(cards) { gated in
                            FriendCardView(gated, now: now, metaInHeading: true, moderation: isSignedOut ? nil : moderation)
                                .accessibilityFocused($focused, equals: gated.id)
                        }
                    }
                }
                OlderPager(
                    shown: cards.count, hasMore: page.hasOlder, isLoading: page.isLoadingOlder,
                    older: FriendsPage.older(online: sync.online, hasFailed: page.hasOlderFailed, needsNet: true), load: page.loadOlder
                ) { first in focused = cards.indices.contains(first) ? cards[first].id : nil }
                    .padding(.top, page.hasOlder ? gap : 0)
            }
            .accessibilityElement(children: .contain)
        }
    }
}
