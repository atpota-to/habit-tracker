// The four places (docs/ios/port/11-screens-home-checkin.md §2.3), each with a
// stack of its own: under the system's tab bar on a phone, the running clock over
// it; on iPad the bar is put away, and the sidebar does its work (`AppShell`).
// Each keeps the pages open in it, and a page is told when its place is left (a
// read stops, what was new is no longer).
//
// In the middle of the bar, between Trackers and Friends, is the plus (web
// D-73): a tab to the system, and no place. A press on it opens the sheet to log
// or start something (`AddSheetView`) over the page you are on, and the bar
// stays where it was: `TabPressGuard` says no to it before it moves.

import SwiftUI
import TrackerKit
import UIKit

/// What the tab bar holds, from its leading end.
nonisolated enum BarItem: Hashable {
    case place(Place), add

    /// The places either side of the plus.
    static let before = Array(Place.allCases.prefix(2)), after = Array(Place.allCases.dropFirst(2))
    static let all = before.map(BarItem.place) + [.add] + after.map(BarItem.place)
}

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
        TabView(selection: Binding(get: { BarItem.place(router.selectedTab) }, set: { press($0) })) {
            tabs(BarItem.before)
            Tab(value: BarItem.add) { Color.clear } label: { AddLabel() }.accessibilityLabel(AddLabel.words)
            tabs(BarItem.after)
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

    private func tabs(_ places: [Place]) -> some TabContent<BarItem> {
        ForEach(places, id: \.self) { place in
            Tab(value: BarItem.place(place)) {
                PlaceStack(place: place).guardsTabBar(bar, isAway: !hasBar).tabBarAway(!hasBar)
            } label: {
                PlaceLabel(place: place, isCurrent: isUp && place == router.selectedTab)
            }
            .badge(place == .you ? unread : nil)
        }
    }

    /// The plus comes this way only where the bar's guard isn't asked first.
    private func press(_ item: BarItem) {
        switch item {
        case .place(let place): router.select(place)
        case .add: router.openAddSheet()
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

/// The plus: a disc with no word under it, as large as the bar has room for. The
/// system draws a symbol at the size of the places' own whatever size it is asked
/// for, so this one goes in as a picture, a template the bar colours as it does
/// theirs.
private struct AddLabel: View {
    static let words = LocalizedStringResource(stringLiteral: AddSheet.Words.open)

    private static let disc: UIImage = {
        let size = UIImage.SymbolConfiguration(pointSize: 36, weight: .semibold)
        guard let symbol = UIImage(systemName: "plus.circle.fill", withConfiguration: size) else { return UIImage() }
        return UIGraphicsImageRenderer(size: symbol.size).image { _ in symbol.draw(at: .zero) }.withRenderingMode(.alwaysTemplate)
    }()

    var body: some View { Image(uiImage: Self.disc) }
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
        return TabView(selection: .constant(BarItem.place(place))) {
            tabs(BarItem.before, at: place)
            // There from the start, so nothing moves when the app lands, and
            // with nothing behind it yet.
            Tab(value: BarItem.add) { NavigationStack { BootView(shape: shape) } } label: { AddLabel() }.accessibilityLabel(AddLabel.words)
            tabs(BarItem.after, at: place)
        }
        .tabViewStyle(.tabBarOnly)
        .tint(Palette.ink)
        .task { isUp = true }
    }

    private func tabs(_ places: [Place], at current: Place) -> some TabContent<BarItem> {
        ForEach(places, id: \.self) { each in
            Tab(value: BarItem.place(each)) {
                NavigationStack { BootView(shape: shape) }
            } label: {
                PlaceLabel(place: each, isCurrent: isUp && each == current)
            }
        }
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
        Task {
            for _ in 0..<3 {
                try? await Task.sleep(for: .milliseconds(20))
                guard visibility == .hidden, layout == .phone, bar?.isShown == true else { continue }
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
