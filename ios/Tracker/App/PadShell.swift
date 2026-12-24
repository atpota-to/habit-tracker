// The iPad's shell (docs/ios/port/11-screens-home-checkin.md §2.3): the app's
// own sidebar beside the place you are in. `.sidebarAdaptable` tabs can't hold
// New tracker, the next check-in or the account.
//
// The four stacks are all alive, as a tab bar's are, so a place is found as it
// was left. Another place crossfades in 160 ms (10 §5.5), and the sidebar and
// the running clock hold still.

import SwiftUI
import TrackerKit

struct PadShell: View {
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The places opened so far: each is made when it is first shown.
    @State private var opened: Set<Place> = []

    var body: some View {
        PadColumns {
            AppSidebar()
        } detail: {
            VStack(spacing: 0) {
                if let running = RunningClockStrip.shown(store.runningTimer, at: router.path(showing: router.selectedTab)) {
                    // Over the page, which would draw across its rule.
                    RunningClockBand(running: running).zIndex(1)
                }
                ZStack {
                    ForEach(Place.allCases.filter { opened.contains($0) || $0 == router.selectedTab }, id: \.self) { place in
                        let isShown = place == router.selectedTab
                        PlaceStack(place: place)
                            .opacity(isShown ? 1 : 0)
                            .allowsHitTesting(isShown)
                            .accessibilityHidden(!isShown)
                            .disabled(!isShown)
                            .zIndex(isShown ? 1 : 0)
                    }
                }
                .animation(reduceMotion ? nil : Motion.tab, value: router.selectedTab)
            }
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
