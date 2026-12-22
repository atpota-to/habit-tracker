// How the list and the board group (docs/ios/port/12-screens-trackers.md §2.2,
// §4.2; `Trackers.jsx#GroupSelect`): by the check-in that asks, or by area.

import SwiftUI
import TrackerKit

struct GroupSelect: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.layoutMode) private var layout

    var body: some View {
        @Bindable var router = router
        if layout == .phone {
            SelectMenu(
                label: "Group trackers", look: .bare, size: .sm,
                options: [
                    SelectItem(value: TrackersViewState.Grouping.checkin, title: "Grouped by check-in"),
                    SelectItem(value: .folder, title: "Grouped by area"),
                ], selection: $router.trackersView.grouping)
        } else {
            SelectMenu(
                label: "Group by", lead: "Group by", look: .outline, size: .sm,
                options: [
                    SelectItem(value: TrackersViewState.Grouping.checkin, title: "Check-in"), SelectItem(value: .folder, title: "Area"),
                ], selection: $router.trackersView.grouping)
        }
    }
}
