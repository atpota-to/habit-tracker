// The iPad's shell (docs/ios/port/11-screens-home-checkin.md §2.3): the app's
// own sidebar beside the place you are in. `.sidebarAdaptable` tabs can't hold
// New tracker, the next check-in or the account, so it is a split view.
//
// The four stacks are all alive, as a tab bar's are, so a place is found as it
// was left. Another place crossfades in 160 ms (10 §5.5), and the sidebar and
// the running clock hold still.

import SwiftUI
import TrackerKit

struct PadShell: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The places opened so far: each is made when it is first shown.
    @State private var opened: Set<Place> = []

    var body: some View {
        PadColumns {
            AppSidebar()
        } detail: {
            TabView(selection: Binding(get: { router.selectedTab }, set: { router.select($0) })) {
                ForEach(Place.allCases, id: \.self) { place in
                    Tab(place.label, systemImage: place.symbol, value: place) {
                        PlaceStack(place: place).toolbar(.hidden, for: .tabBar)
                    }
                }
            }
            .tabViewStyle(.tabBarOnly)
        }
        .onChange(of: router.selectedTab, initial: true) { _, place in opened.insert(place) }
    }
}

struct BootingPadShell: View {
    let shape: BootShape

    var body: some View {
        PadColumns { AppSidebar(booting: true) } detail: { NavigationStack { BootView(shape: shape) } }
    }
}

/// The sidebar and the page. Too narrow for both, the sidebar slides over.
private struct PadColumns<Sidebar: View, Detail: View>: View {
    @ViewBuilder let sidebar: Sidebar
    @ViewBuilder let detail: Detail
    @State private var visibility = NavigationSplitViewVisibility.all
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // The largest text needs a wider column to say its four words in.
        let extra: CGFloat = typeSize.isAccessibilitySize ? 100 : 0
        HStack(spacing: 0) {
            sidebar.frame(width: Size.sidebarW + extra).ignoresSafeArea(.keyboard).accessibilityElement(children: .contain)
            detail.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { Palette.canvas.ignoresSafeArea() }
    }
}
