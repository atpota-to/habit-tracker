// The gallery's "Shell" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/24-Shell.jsx`: examples of the primitives in
// `DesignSystem/Shell/` and `DesignSystem/Layout/`. The tab bar is the
// system's, so it isn't here. DEBUG only.

#if DEBUG
import SwiftUI
import TrackerKit

struct GalleryShell: View {
    var body: some View {
        GalleryLayout()
        GallerySidebars()
        GalleryFocusBars()
    }
}

private struct GallerySidebars: View {
    @State private var place = Place.trackers
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        GalleryGroup("Sidebar", note: "iPad only. On every page but Home it offers the next check-in; how the sync stands is under the account.", padding: 0) {
            SidebarColumn(
                selection: $place, badges: [.friends: 3], newTracker: (DesignStrings.newTracker, "N", {}),
                checkin: place == .home ? nil : SidebarCheckin(name: "Evening check-in", text: "6 to go") {},
                account: SidebarAccount(name: "Alex Rivera", handle: "@alexrivera.bsky.social") {}
            ) {
                Text(verbatim: "Offline · 3 changes to sync").type(.micro, weight: .semibold)
                    .foregroundStyle(Palette.dim)
                    .padding(.horizontal, Space.s2)
            }
            // As the app gives it room (`PadShell`).
            .frame(width: Size.sidebarW + (textSize.isAccessibilitySize ? 100 : 0))
            .frame(minHeight: 560)
            .background(Palette.surface)
        }
    }
}

private struct GalleryFocusBars: View {
    private let leave = FocusExit("Leave", accessibilityLabel: "Leave the check-in. Answers so far are saved") {}
    private let cancel = FocusExit("Cancel", accessibilityLabel: "Cancel the new tracker") {}

    var body: some View {
        GalleryGroup("FocusBar", note: "Flows have no sidebar or tabs: the way out, progress or the title, and the step count.", padding: 0) {
            VStack(spacing: Space.s4) {
                checkin(.phone)
                creating
                // The iPad's need its width; narrower, they scroll.
                ViewThatFits(in: .horizontal) {
                    wide
                    ScrollView(.horizontal) { wide }
                }
            }
            // As `App/FocusScreen.swift` holds them.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        GalleryGroup("StepList", note: "Down the side of an iPad’s flow.", on: .canvas) {
            StepList(steps: [
                FlowStep(id: "kind", title: "What kind", value: "An amount", state: .done) {},
                FlowStep(id: "details", title: "Details", state: .current),
                FlowStep(id: "goal", title: "Goal", value: "Optional"),
                FlowStep(id: "when", title: "When and who", value: "Check-in and sharing"),
            ])
            .frame(maxWidth: 260)
            .environment(\.layoutMode, .desktop)
        }
    }

    private var wide: some View {
        VStack(spacing: Space.s4) {
            checkin(.desktop)
            creatingWide
        }
        .frame(minWidth: 640)
    }

    private func checkin(_ layout: LayoutMode) -> some View {
        FocusBar(
            surface: .checkin, layout: layout, exit: leave, title: "Evening check-in", step: "3 of 6",
            context: "Evening check-in"
        ) {
            SegmentedProgress(total: 6, current: 3, color: .plum, layout: layout)
        }
        .padding(.bottom, Space.s4)
        .background(Palette.checkinPage, in: .rounded(Radius.card))
    }

    /// The phone's bar has the steps, the iPad's the title: its steps go down
    /// the side.
    private var creating: some View {
        FocusBar(layout: .phone, exit: cancel, title: DesignStrings.newTracker, step: "2 of 4") {
            SegmentedProgress(
                total: 4, current: 2, surface: .light, layout: .phone, label: DesignStrings.newTracker,
                valueText: "Step 2 of 4")
        }
        .padding(.bottom, 10)
        .background(Palette.page, in: .rounded(Radius.card))
    }

    private var creatingWide: some View {
        FocusBar(layout: .desktop, exit: cancel, title: DesignStrings.newTracker, step: "2 of 4")
            .background(Palette.page, in: .rounded(Radius.card))
    }
}
#endif
