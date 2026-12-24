// The iPad's shell (docs/ios/port/11-screens-home-checkin.md §2.3): the app's
// own sidebar beside the place you are in. `.sidebarAdaptable` tabs can't hold
// New tracker, the next check-in or the account.
//
// The places are a tab view with its bar put away, as the phone's are one with
// its bar: each keeps the pages open in it, and a page is told when its place
// is left (a read stops, what was new is no longer).

import SwiftUI
import TrackerKit

struct PadShell: View {
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store

    var body: some View {
        PadColumns {
            AppSidebar()
        } detail: {
            VStack(spacing: 0) {
                if let running = RunningClockStrip.shown(store.runningTimer, at: router.path(showing: router.selectedTab)) {
                    // Over the page, which would draw across its rule.
                    RunningClockBand(running: running).zIndex(1)
                }
                TabView(selection: Binding(get: { router.selectedTab }, set: { router.select($0) })) {
                    ForEach(Place.allCases, id: \.self) { place in
                        Tab(place.label, systemImage: place.symbol, value: place) {
                            PlaceStack(place: place).toolbar(.hidden, for: .tabBar)
                        }
                    }
                }
                .tabViewStyle(.tabBarOnly)
            }
        }
    }
}

struct BootingPadShell: View {
    let shape: BootShape

    var body: some View {
        PadColumns { AppSidebar(booting: true) } detail: { NavigationStack { BootView(shape: shape) } }
    }
}

/// The sidebar and the page, side by side. Not a `NavigationSplitView`: its
/// detail column takes the pushes of every stack in it onto one of its own, so
/// a page open under Friends stayed up when You was pressed, and a place lost
/// its pages to the next one's.
private struct PadColumns<Sidebar: View, Detail: View>: View {
    @ViewBuilder let sidebar: Sidebar
    @ViewBuilder let detail: Detail
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                // The largest text needs a wider column to say its four words in.
                .frame(width: Size.sidebarW + (typeSize.isAccessibilitySize ? 100 : 0))
                // The keyboard is the page's: the account stays where it was.
                .ignoresSafeArea(.keyboard)
                .accessibilityElement(children: .contain)
            detail.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { Palette.canvas.ignoresSafeArea() }
    }
}
