// The app's frame (docs/ios/port/11-screens-home-checkin.md §2.3): the four
// places under the system's tab bar on a phone, and beside the app's own sidebar
// on iPad. `.sidebarAdaptable` tabs can't hold New tracker, the next check-in or
// the account.
//
// It is one view for both. An iPad's window goes from one to the other as its
// corner is dragged, and what is open, how far down it is and what was being
// written in it stay: only the sidebar comes and goes, and the bar.

import SwiftUI
import TrackerKit

struct AppShell: View {
    @Environment(\.layoutMode) private var layout

    var body: some View {
        ShellColumns(hasSidebar: layout == .desktop) { AppSidebar() } detail: { PlaceTabs(hasBar: layout == .phone) }
    }

    /// The largest text needs a wider column to say its four words in.
    static func sidebarWidth(largeText: Bool) -> CGFloat { Size.sidebarW + (largeText ? 100 : 0) }
}

/// The shell round a page that isn't here yet (`Shell.jsx`'s `booting`): the
/// places wait, there is no clock and no count.
struct BootingShell: View {
    let shape: BootShape
    /// `false` while first run may be what comes next (`BootChrome.side`): the
    /// sidebar where there is one, and no tab bar, so none shows before first
    /// run replaces it. A phone then has the page alone, as it had.
    var hasTabs = true
    @Environment(\.layoutMode) private var layout

    var body: some View {
        if layout == .phone, !hasTabs {
            BootView(shape: shape)
        } else {
            ShellColumns(hasSidebar: layout == .desktop) {
                AppSidebar(booting: true)
            } detail: {
                BootingPlaceTabs(shape: shape, hasBar: layout == .phone)
            }
        }
    }
}

/// The sidebar and the page, side by side, or the page alone. Not a
/// `NavigationSplitView`: its detail column takes the pushes of every stack in
/// it onto one of its own, so a page open under Friends stayed up when You was
/// pressed, and a place lost its pages to the next one's.
private struct ShellColumns<Sidebar: View, Detail: View>: View {
    let hasSidebar: Bool
    @ViewBuilder let sidebar: Sidebar
    @ViewBuilder let detail: Detail
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 0) {
            if hasSidebar {
                sidebar
                    .startsUnderWindowControls(Space.s7)
                    .frame(width: AppShell.sidebarWidth(largeText: typeSize.isAccessibilitySize))
                    // The keyboard is the page's: the account stays where it was.
                    .ignoresSafeArea(.keyboard)
                    .accessibilityElement(children: .contain)
            }
            detail.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { if hasSidebar { Palette.canvas.ignoresSafeArea() } }
    }
}
