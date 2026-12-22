// The feed of Following and of All (docs/ios/port/13-screens-social-you.md
// §2.5; `Feed` in `src/screens/friends/Friends.jsx`): a card for each check-in,
// and in its place the shape of one while the first read is out, or what an
// empty feed says. What it says is `FriendsPage`'s and `FeedEmpty`'s.

import SwiftUI
import TrackerKit

struct FriendsFeedSection: View {
    let model: FriendsFeedModel
    /// The search under "You don't follow anyone yet".
    let finder: ActorSearchModel
    let now: Date
    let moderation: ModerationController
    /// Goes to the header's Find people.
    let find: () -> Void
    @Environment(\.layoutMode) private var layout
    @Environment(AppRouter.self) private var router
    @AccessibilityFocusState private var focused: String?
    /// Try again was pressed in the empty state's place.
    @State private var isTryingAgain = false

    var body: some View {
        let cards = model.cards
        let section = FriendsPage.section(
            cards: cards.count, isSettled: model.isSettled, ownOnly: model.isOwnOnly, hasFailed: model.hasFailed,
            configured: model.isConfigured, hasMore: model.hasMore)
        VStack(alignment: .leading, spacing: 0) {
            HiddenHeading("Check-ins")
            VStack(alignment: .leading, spacing: gap) {
                if let note = section.note {
                    Text(verbatim: note).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)
                }
                if section.showsStale {
                    ReadFailed(FriendsPage.staleNote, offline: FriendsPage.staleOffline, busy: model.isRefreshing, onRetry: refresh)
                        .padding(.horizontal, 6)
                }
                switch section.body {
                case .loading: FeedSkeleton()
                case .cards: list(cards)
                case .empty: empty
                }
                OlderPager(
                    shown: cards.count, hasMore: section.showsOlder, isLoading: model.isLoadingMore,
                    older: FriendsPage.older(online: model.isOnline, hasFailed: model.hasOlderFailed, needsNet: model.moreNeedsNet),
                    load: model.loadMore, onLast: { focused = cards.indices.contains($0) ? cards[$0].id : nil })
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Check-ins"))
        .onAppear { model.start() }
        .onDisappear { model.stop() }
        // The cards are back, and Try again went with the words over it.
        .onChange(of: model.isRefreshing) { _, isReading in
            guard !isReading, isTryingAgain else { return }
            isTryingAgain = false
            if !model.hasFailed { router.focus.focusTitle() }
        }
    }

    private var gap: CGFloat { layout == .phone ? 10 : 14 }

    private func list(_ cards: [GatedCard]) -> some View {
        LazyVStack(alignment: .leading, spacing: gap) {
            ForEach(cards) { card in
                FriendCardView(card, now: now, moderation: moderation).accessibilityFocused($focused, equals: card.id)
            }
        }
    }

    private var empty: some View {
        let none = FeedEmpty.of(
            model.scope, online: model.isOnline, failed: model.hasFailed, configured: model.isConfigured, live: model.isLive,
            followingCount: model.followingCount)
        let icon: ConceptIcon = switch none.icon {
        case .offline: .offline
        case .alert: .alert
        case .people: .people
        }
        return VStack(alignment: .leading, spacing: gap) {
            EmptyState(title: none.title, message: none.message, icon: icon, live: none.announced) {
                switch none.action {
                case .tryAgain: TryAgainButton(size: .sm, onRetry: retry, busy: model.isRefreshing, busyLabel: "Loading again")
                case .findPeople:
                    Button(PeopleSearch.label, action: find).buttonStyle(.concept(.secondary, size: .sm, icon: .search))
                case nil: EmptyView()
                }
            }
            .id(none.title)
            if none.findsPeople { FindPeopleSection(search: finder) }
        }
    }

    private func refresh() { Task { await model.refresh() } }

    private func retry() {
        isTryingAgain = true
        refresh()
    }
}
