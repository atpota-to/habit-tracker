// The phone's shell (docs/ios/port/11-screens-home-checkin.md §2.3): the four
// places under the system's tab bar, each with a stack of its own, and the
// running clock over the bar.

import SwiftUI
import TrackerKit

struct PhoneShell: View {
    @Environment(AppRouter.self) private var router
    @Environment(NotificationStore.self) private var notifications
    @Environment(TrackerStore.self) private var store

    var body: some View {
        // A page with a bar of its own has the clock at its top. The system hides
        // the tab bar there and leaves what stood on it.
        let running = router.hasOwnFoot(router.selectedTab)
            ? nil : RunningClockStrip.shown(store.runningTimer, at: router.path(showing: router.selectedTab))
        TabView(selection: Binding(get: { router.selectedTab }, set: { router.select($0) })) {
            ForEach(Place.allCases, id: \.self) { place in
                Tab(value: place) { PlaceStack(place: place).asksOnTabPress() } label: {
                    PlaceLabel(place: place, isCurrent: place == router.selectedTab)
                }
                .badge(place == .you ? unread : nil)
            }
        }
        .tint(Palette.ink)
        .tabViewBottomAccessory(isEnabled: running != nil) {
            // The system fixes the accessory's height, as it does the bar's.
            if let running { RunningClockStrip(running: running).dynamicTypeSize(...DynamicTypeSize.xLarge) }
        }
    }

    /// "99+" and what VoiceOver says of it ("2 new notifications").
    private var unread: Text? {
        let count = NotificationStore.unreadCount(notifications.items, lastSeen: notifications.lastSeen)
        guard count > 0 else { return nil }
        return Text(verbatim: A11yText.badgeText(count)).accessibilityLabel(Text(verbatim: UnreadWords.badge(count)))
    }
}

/// A place in the tab bar: its glyph in outline, filled for the one you are in.
/// Left to itself the system fills all four.
private struct PlaceLabel: View {
    let place: Place
    let isCurrent: Bool

    var body: some View {
        Label {
            Text(verbatim: place.label)
        } icon: {
            Image(systemName: isCurrent ? place.currentSymbol : place.symbol).environment(\.symbolVariants, .none)
        }
    }
}

/// What VoiceOver says of You's count, in the tab bar and the sidebar.
enum UnreadWords {
    static func badge(_ count: Int) -> String { "\(count) new \(count == 1 ? "notification" : "notifications")" }
}

/// The shell round a page that isn't here yet (`Shell.jsx`'s `booting`): the
/// places wait, there is no clock and no count.
struct BootingPhoneShell: View {
    let shape: BootShape
    @Environment(AppRouter.self) private var router

    var body: some View {
        let place = RouteParser.tabForPath(router.gatePath, me: router.me()) ?? .home
        TabView(selection: .constant(place)) {
            ForEach(Place.allCases, id: \.self) { each in
                Tab(value: each) {
                    NavigationStack { BootView(shape: shape) }
                } label: {
                    PlaceLabel(place: each, isCurrent: each == place)
                }
            }
        }
        .tint(Palette.ink)
    }
}

/// A place's stack: its own page, and what is open over it.
struct PlaceStack: View {
    let place: Place
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: path($router)) {
            PlaceRoot(place: place).pageEnd().modifier(ClockOnTop(path: router.rootPath(of: place)))
                // The root says it too, and isn't heard through the clock's band
                // when it is first drawn by going back to it.
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: AppRoute.self) { RouteDestination(route: $0).modifier(ClockOnTop(path: $0.path ?? "")) }
        }
        .environment(\.place, place)
    }

    private func path(_ router: Bindable<AppRouter>) -> Binding<[AppRoute]> {
        switch place {
        case .home: router.homePath
        case .trackers: router.trackersPath
        case .friends: router.friendsPath
        case .you: router.youPath
        }
    }
}

/// An iPad's running clock, at the top of every page. Each page has its own,
/// under its bar and over what scrolls.
private struct ClockOnTop: ViewModifier {
    let path: String
    @Environment(\.layoutMode) private var layout
    @Environment(TrackerStore.self) private var store

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .top, spacing: 0) {
            if layout == .desktop, let running = RunningClockStrip.shown(store.runningTimer, at: path) {
                RunningClockBand(running: running)
            }
        }
    }
}

/// A place's own page.
private struct PlaceRoot: View {
    let place: Place

    var body: some View {
        switch place {
        case .home: HomeView()
        case .trackers: TrackersScreen()
        case .friends: FriendsView()
        case .you: YouView()
        }
    }
}

extension EnvironmentValues {
    /// The place whose stack a page is on; nil in a flow and signed out.
    @Entry var place: Place?
    /// The running clock is at the top of this page: what is behind its bar is
    /// the clock's tint, not the page's own colour.
    @Entry var isUnderClock = false
}

extension View {
    /// A page with a bar of its own at its foot, in place of the tab bar
    /// (`data-tabbar="off"`). The running clock, which sits on that bar, goes to
    /// the top of the page.
    func hidesTabBar(_ hides: Bool = true) -> some View { modifier(HidesTabBar(hides: hides)) }
}

private struct HidesTabBar: ViewModifier {
    let hides: Bool
    @Environment(\.layoutMode) private var layout
    @Environment(\.place) private var place
    @Environment(\.appRoute) private var route
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store

    func body(content: Content) -> some View {
        page(content).onChange(of: hides && layout == .phone, initial: true) { _, hasFoot in
            if let place { router.setOwnFoot(hasFoot, at: route, in: place) }
        }
    }

    @ViewBuilder private func page(_ content: Content) -> some View {
        if hides, layout == .phone, let place {
            let running = RunningClockStrip.shown(store.runningTimer, at: router.path(showing: place))
            content
                .environment(\.isUnderClock, running != nil)
                // Hidden under a page that is open over this one, it would be
                // hidden there too.
                .toolbarVisibility(route == nil || router.path(of: place).last == route ? .hidden : .automatic, for: .tabBar)
                .safeAreaInset(edge: .top, spacing: 0) {
                    if let running { RunningClockBand(running: running) }
                }
        } else {
            content
        }
    }
}
