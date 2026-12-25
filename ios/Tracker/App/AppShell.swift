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
}

/// The shell round a page that isn't here yet (`Shell.jsx`'s `booting`): the
/// places wait, there is no clock and no count.
struct BootingShell: View {
    let shape: BootShape
    @Environment(\.layoutMode) private var layout

    var body: some View {
        ShellColumns(hasSidebar: layout == .desktop) {
            AppSidebar(booting: true)
        } detail: {
            BootingPlaceTabs(shape: shape, hasBar: layout == .phone)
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
        switch Lab.shell {
        case 1: detail
        case 2: detail.frame(maxWidth: .infinity, maxHeight: .infinity)
        case 3: HStack(spacing: 0) { detail }
        case 4: detail.padding(.leading, hasSidebar ? 200 : 0).overlay(alignment: .leading) { if hasSidebar { sidebar } }
        case 5: HStack(spacing: 0) { detail }.background { if hasSidebar { Palette.canvas.ignoresSafeArea() } }
        default: now
        }
    }

    @ViewBuilder private var now: some View {
        HStack(spacing: 0) {
            if hasSidebar {
                sidebar
                    // The largest text needs a wider column to say its four words in.
                    .frame(width: Size.sidebarW + (typeSize.isAccessibilitySize ? 100 : 0))
                    // The keyboard is the page's: the account stays where it was.
                    .ignoresSafeArea(.keyboard)
                    .accessibilityElement(children: .contain)
            }
            detail.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { if hasSidebar { Palette.canvas.ignoresSafeArea() } }
    }
}
