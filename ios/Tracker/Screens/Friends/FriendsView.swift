// Friends (docs/ios/port/13-screens-social-you.md §2; `src/screens/friends/
// Friends.jsx`; D11 phone, DD5 iPad): friends' check-ins, your groups and
// challenges, and people to find. One column on a phone; on iPad the feed
// beside a rail.
//
// What each part reads is held here, so Discover's search and choices, and the
// groups' figures, outlive a switch between Following, All and Discover.

import SwiftUI
import TrackerKit

struct FriendsView: View {
    @Environment(\.social) private var social
    @Environment(\.services) private var services

    var body: some View {
        if let social { FriendsScreen(cx: social, kv: services?.kv) }
    }
}

private struct FriendsScreen: View {
    private let cx: SocialContext
    private let kv: (any KeyValueStore)?
    @State private var scope: FriendsScope
    /// One for each scope: a switch starts from its own first read.
    @State private var feed: FriendsFeedModel
    @State private var discover: DiscoverModel
    @State private var groups: FriendsGroupsModel
    @State private var bluesky: BlueskySuggestionsModel
    @State private var people: ActorSearchModel
    @State private var finder: ActorSearchModel
    @State private var moderation = ModerationController()
    @State private var typed = ""
    /// The phone's search row, under the title.
    @State private var isSearchOpen = false
    @FocusState private var isSearching: Bool
    @AccessibilityFocusState private var isOnFind: Bool
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(CheckinDeviceStore.self) private var device

    init(cx: SocialContext, kv: (any KeyValueStore)?) {
        self.cx = cx
        self.kv = kv
        let scope = FriendsScope(stored: kv?.string(forKey: FriendsScope.key))
        _scope = State(initialValue: scope)
        _feed = State(initialValue: FriendsFeedModel(cx, scope: scope.feed ?? .following))
        _discover = State(initialValue: DiscoverModel(cx))
        _groups = State(initialValue: FriendsGroupsModel(cx))
        _bluesky = State(initialValue: BlueskySuggestionsModel(cx))
        _people = State(initialValue: ActorSearchModel(cx, minLength: PeopleSearch.minLength))
        _finder = State(initialValue: ActorSearchModel(cx, minLength: PeopleSearch.minLength))
    }

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                MinuteClock { now in
                    page(now)
                }
            }
            .environment(\.pageScroller, scroller)
        }
        .background(layout == .phone ? Palette.page : Palette.canvas)
        .placePage("Friends")
        .pullsToRefresh { await refresh() }
        .modifier(ReadsAgainAfterAway(refresh: refresh))
        .moderation(moderation)
        .shortcutSearch($isSearching)
        // The field is there only once it is opened, so "/" opens it.
        .shortcuts([Shortcut("/", "Search") {
            guard layout == .phone else { return .ignored }
            find()
            return .handled
        }])
        .onAppear {
            groups.start()
            bluesky.start()
        }
        .onDisappear {
            groups.stop()
            bluesky.stop()
        }
    }

    // MARK: A phone's column (D11), iPad's two (DD5)

    /// One page for both, so a window made narrower keeps its place, and a reply
    /// or a name being typed.
    private func page(_ now: Date) -> some View {
        let isPhone = layout == .phone
        return VStack(alignment: .leading, spacing: 0) {
            if isPhone {
                TabRootHeader("Friends") {
                    IconButton(label: PeopleSearch.label, icon: .search) { if isSearchOpen { closeSearch() } else { find() } }
                        .accessibilityValue(ExpandedWords.of(isSearchOpen))
                        .accessibilityFocused($isOnFind)
                    InviteMenu()
                }
                if isSearchOpen { searchRow }
            }
            PageBody {
                PageColumns {
                    MainColumn {
                        VStack(alignment: .leading, spacing: 14) {
                            if !isPhone { padHead.zIndex(1) }
                            filter
                            if isPhone { GroupsCarousel(model: groups, cx: cx, now: now).padding(.top, Space.s4 - 14) }
                            content(now)
                        }
                    }
                    if !isPhone {
                        Rail(label: "Groups, challenges and people") {
                            GroupsRailCard(model: groups, cx: cx, now: now)
                            if let featured = groups.featured { FeaturedChallengeCard(entry: featured) }
                            BlueskySuggestionsCard(model: bluesky)
                        }
                    }
                }
            }
            .padding(.top, isPhone ? Space.s4 : Space.s8)
            .padding(.bottom, isPhone ? Space.s10 : Space.s12)
        }
    }

    /// Cancel is beside the field, and at the largest text under it.
    private var searchRow: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s1)) : AnyLayout(HStackLayout(alignment: .top, spacing: Space.s2))
        return layout {
            PeopleSearchField(search: people, text: $typed, focus: $isSearching, onLeave: closeSearch)
            Button("Cancel", action: closeSearch).buttonStyle(.concept(.text, size: .sm)).padding(.top, 4)
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.s3)
        .onAppear { isSearching = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: PeopleSearch.label))
    }

    private func closeSearch() {
        isSearching = false
        isSearchOpen = false
        typed = ""
        isOnFind = true
    }

    /// Where Find people goes: the field, opened first on a phone.
    private func find() {
        if layout == .phone, !isSearchOpen { isSearchOpen = true } else { isSearching = true }
    }

    /// The search's list drops over what is under it. At the largest text the
    /// search has a line of its own.
    private var padHead: some View {
        let isLarge = textSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s3)) : AnyLayout(HStackLayout(alignment: .center, spacing: Space.s3))
        return layout {
            Text(verbatim: "Friends").type(.titleXL).foregroundStyle(Palette.ink).heading(1).pageTitle()
                .layoutPriority(1)
            if !isLarge { Spacer(minLength: 0) }
            HStack(alignment: .top, spacing: Space.s2) {
                PeopleSearchField(search: people, floats: true, kbd: device.keyboardShortcuts ? "/" : nil, text: $typed, focus: $isSearching)
                InviteMenu(variant: .outline)
            }
            .frame(maxWidth: isLarge ? .infinity : 380)
        }
    }

    // MARK: What both show

    private var filter: some View {
        // Not "check-ins from": Discover shows trackers.
        Segmented(
            kind: .filter, items: FriendsScope.allCases.map { SegmentItem(value: $0, title: $0.label) }, selection: scope, onChange: choose,
            label: "Show", stretch: layout == .phone)
    }

    private func choose(_ next: FriendsScope) {
        guard next != scope else { return }
        scope = next
        kv?.setString(next.rawValue, forKey: FriendsScope.key)
        if let shows = next.feed { feed = FriendsFeedModel(cx, scope: shows) }
    }

    @ViewBuilder private func content(_ now: Date) -> some View {
        if scope == .discover {
            DiscoverSection(model: discover, now: now, gap: layout == .phone ? 10 : 14)
        } else {
            FriendsFeedSection(model: feed, finder: finder, now: now, moderation: moderation, find: find).id(scope)
        }
    }

    private func refresh() async {
        guard scope != .discover else { return discover.retry() }
        AccessibilityNotification.Announcement(FriendsPage.refreshing).post()
        await feed.refresh()
    }
}

/// Reads the feed again when the app is back after two minutes or more, so one
/// left open isn't stale, and reading it again never needs a gesture.
private struct ReadsAgainAfterAway: ViewModifier {
    let refresh: () async -> Void
    @Environment(\.scenePhase) private var phase
    @Environment(\.storeClock) private var clock
    @State private var left: Date?

    func body(content: Content) -> some View {
        content.onChange(of: phase) { _, phase in
            switch phase {
            case .background: left = clock.now()
            case .active:
                let away = left.map { clock.now().timeIntervalSince($0) } ?? 0
                left = nil
                if away >= FriendsPage.away { Task { await refresh() } }
            default: break
            }
        }
    }
}
