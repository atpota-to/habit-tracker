// Friends on Home (docs/ios/port/11-screens-home-checkin.md §3.6;
// `src/screens/home/HomeFriends.jsx`): the phone's strip under the day ("3
// people checked in today", D1) and the iPad's card ("Friends today", DD1).
// Where there is nobody it says why, and never takes a silent AppView for
// friends who logged nothing.

import SwiftUI
import TrackerKit

struct HomeFriendsStrip: View {
    let now: Date
    let model: HomeViewModel
    @Environment(AppRouter.self) private var router

    var body: some View {
        switch model.friendsShown(now: now) {
        // It is under the day, where nothing waits for it.
        case .loading: EmptyView()
        case .failed:
            row(HomeModel.friendsFailed) { ConceptIconView(.alert, size: 16, relativeTo: .callout).padding(.trailing, 6 - Space.s3) }
        case .quiet(let words): row(words) { EmptyView() }
        case .people(let people): row(HomeModel.friendsCountText(people.count)) { AvatarStack(names: people.map(\.name)) }
        }
    }

    private func row(_ title: String, @ViewBuilder leading: () -> some View) -> some View {
        ListRow(title: title, target: .perform { router.openFriends() }, variant: .card, leading: leading)
    }
}

/// The five latest, and what each logged.
struct HomeFriendsCard: View {
    let now: Date
    let model: HomeViewModel
    @Environment(AppRouter.self) private var router
    /// The read a Try again asked for.
    @State private var isRetrying = false
    @AccessibilityFocusState private var focused: String?

    private static let seeAll = "all"

    var body: some View {
        let shown = model.friendsShown(now: now, retrying: isRetrying)
        ConceptCard(title: "Friends today", action: SectionAction(label: "See all", target: .perform { router.openFriends() }), pad: .list) {
            switch shown {
            case .loading:
                LoadingRegion(label: "Loading friends") {
                    SkeletonRow()
                    SkeletonRow()
                }
            case .failed:
                HomeReadError(words: HomeModel.friendsFailed, isBusy: isRetrying, retry: retry)
                    .padding(.horizontal, Space.s1)
                    .padding(.bottom, 10)
            case .quiet(let words):
                Text(verbatim: words).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.s1)
                    .padding(.top, Space.s1)
                    .padding(.bottom, 14)
                    .accessibilityFocused($focused, equals: Self.seeAll)
            case .people(let people):
                ConceptList {
                    ForEach(people.prefix(5)) { friend in
                        HomeFriendRow(friend: friend).accessibilityFocused($focused, equals: friend.did)
                    }
                }
            }
        }
    }

    /// The line and its button stay while the read runs, and are there again if
    /// it fails. One that comes back takes them away: on to what it brought.
    private func retry() {
        guard !isRetrying else { return }
        isRetrying = true
        Task {
            await model.friends.retry()
            isRetrying = false
            switch model.friendsShown(now: now) {
            case .people(let people): focused = people.first?.did
            case .quiet: focused = Self.seeAll
            case .loading, .failed: break
            }
        }
    }
}

private struct HomeFriendRow: View {
    let friend: FriendToday
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let hint = PersonRef(did: friend.did, handle: friend.handle, name: friend.name, avatar: friend.avatar)
        ListRow(
            title: friend.name, a11yValue: [friend.what, friend.time].filter { !$0.isEmpty }.joined(separator: ", "), chevron: false,
            target: .perform { router.openProfile(friend.did, hint: hint) }
        ) {
            Avatar(name: friend.name, size: .s36, imageURL: URL(string: friend.avatar))
        } subtitle: {
            // On its one line, cut short: the row reads it whole.
            if !friend.what.isEmpty { Text(verbatim: friend.what).lineLimit(textSize.isAccessibilitySize ? nil : 1) }
        } value: {
            // Automatic figures alone have no time.
            if !friend.time.isEmpty { Text(verbatim: friend.time).type(.caption, weight: .semibold) }
        }
        .opens(.profile(actor: friend.did, tab: nil))
    }
}

/// A read beside the day that didn't come back: ink with the alert icon, and
/// Try again under its words.
struct HomeReadError: View {
    let words: String
    var isBusy = false
    let retry: () -> Void

    var body: some View {
        FlowLayout(spacing: Space.s2, lineSpacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                ConceptIconView(.alert, size: 16, relativeTo: .callout).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
                Text(verbatim: words).type(.caption, weight: .bold).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Palette.ink)
            .accessibilityElement(children: .combine)
            Button("Try again", action: retry)
                .buttonStyle(.concept(.text, size: .sm, busy: isBusy, busyLabel: "Loading"))
                // Its 44 points reach into the room around it.
                .padding(.top, -6)
                .padding(.bottom, -Space.s2)
                .padding(.leading, -Space.s2)
        }
    }
}
