// The four places (docs/ios/port/11-screens-home-checkin.md §2.3), each with a
// stack of its own: under the system's tab bar on a phone, the running clock over
// it; on iPad the bar is put away, and the sidebar does its work (`AppShell`).
// Each keeps the pages open in it, and a page is told when its place is left (a
// read stops, what was new is no longer).

import SwiftUI
import TrackerKit

struct PlaceTabs: View {
    /// Whether the system's bar is the way about.
    let hasBar: Bool
    @Environment(AppRouter.self) private var router
    @Environment(NotificationStore.self) private var notifications
    @Environment(TrackerStore.self) private var store
    @State private var isUp = false
    @State private var bar = PlacesBar()

    var body: some View {
        // A page with a bar of its own has the clock at its top. The system hides
        // the tab bar there and leaves what stood on it.
        let running = router.hasOwnFoot(router.selectedTab)
            ? nil : RunningClockStrip.shown(store.runningTimer, at: router.path(showing: router.selectedTab))
        TabView(selection: Binding(get: { router.selectedTab }, set: { router.select($0) })) {
            ForEach(Place.allCases, id: \.self) { place in
                Tab(value: place) {
                    PlaceStack(place: place).guardsTabBar(bar, isAway: !hasBar).tabBarAway(!hasBar)
                } label: {
                    PlaceLabel(place: place, isCurrent: isUp && place == router.selectedTab)
                }
                .badge(place == .you ? unread : nil)
            }
        }
        .tabViewStyle(.tabBarOnly)
        .tint(Palette.ink)
        .environment(\.placesBar, bar)
        .task { isUp = true }
        .tabViewBottomAccessory(isEnabled: hasBar && running != nil) {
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
/// Left to itself the system fills all four, and as it makes the bar it does so
/// whatever it is told. It reads them again when one changes: the one you are in
/// is said once the bar is up.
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

/// The places round a page that isn't here yet.
struct BootingPlaceTabs: View {
    let shape: BootShape
    let hasBar: Bool
    @Environment(AppRouter.self) private var router
    @State private var isUp = false

    var body: some View {
        // No tabs where there is no bar: the system draws its own over the first
        // frames, before it hears that it is to be away. Nothing is open yet
        // that a window made narrower would lose.
        if hasBar { tabs } else { NavigationStack { BootView(shape: shape) } }
    }

    private var tabs: some View {
        let place = RouteParser.tabForPath(router.gatePath, me: router.me()) ?? .home
        return TabView(selection: .constant(place)) {
            ForEach(Place.allCases, id: \.self) { each in
                Tab(value: each) {
                    NavigationStack { BootView(shape: shape) }
                } label: {
                    PlaceLabel(place: each, isCurrent: isUp && each == place)
                }
            }
        }
        .tabViewStyle(.tabBarOnly)
        .tint(Palette.ink)
        .task { isUp = true }
    }
}

private extension View {
    /// Puts the bar away for a whole place. Where it stays nothing is said of
    /// it, not even `.automatic`, which would bring it back over the page that
    /// has a foot of its own (`hidesTabBar`). One view either way, so what is
    /// open is kept.
    func tabBarAway(_ isAway: Bool) -> some View {
        toolbarVisibility(isAway ? .hidden : .automatic, for: isAway ? .tabBar : .bottomBar)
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
    /// The bar under the places, once it is up.
    @Entry var placesBar: PlacesBar?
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
    /// The page lets the bar be, for a frame.
    @State private var letsGo = false
    @Environment(\.placesBar) private var bar
    @Environment(\.layoutMode) private var layout
    @Environment(\.place) private var place
    @Environment(\.appRoute) private var route
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store

    func body(content: Content) -> some View {
        // One view whatever it hides: a window made narrower keeps the page.
        let running = hides && layout == .phone
            ? place.flatMap { RunningClockStrip.shown(store.runningTimer, at: router.path(showing: $0)) } : nil
        content
            .environment(\.isUnderClock, running != nil)
            .toolbarVisibility(letsGo ? .automatic : visibility, for: .tabBar)
            .onChange(of: bar?.isUp) { hideAgain() }
            .onChange(of: layout) { hideAgain() }
            .safeAreaInset(edge: .top, spacing: 0) {
                if let running { RunningClockBand(running: running) }
            }
            .onChange(of: hides && layout == .phone, initial: true) { _, hasFoot in
                if let place { router.setOwnFoot(hasFoot, at: route, in: place) }
            }
    }

    /// A page that was open before the bar was up, or as a window made narrower
    /// got one, isn't heard: the bar stays, under the page's own. What it says
    /// is heard when it changes, and a frame has gone by between.
    private func hideAgain() {
        guard BarX.mode == 1 else { return }
        Task {
            for _ in 0..<3 {
                try? await Task.sleep(for: .milliseconds(20))
                guard visibility == .hidden, layout == .phone, bar?.isShown == true else { continue }
                print("PROBE hideAgain")
                letsGo = true
                try? await Task.sleep(for: .milliseconds(20))
                letsGo = false
            }
        }
    }

    private var visibility: Visibility {
        guard layout == .phone else { return .hidden }
        guard hides, let place else { return .automatic }
        // Hidden under a page that is open over this one, it would be hidden
        // there too.
        return route == nil || router.path(of: place).last == route ? .hidden : .automatic
    }
}

enum BarX { static var mode = 0 }
