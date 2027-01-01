// How the list and the board group (docs/ios/port/12-screens-trackers.md §2.2,
// §4.2; `Trackers.jsx#GroupSelect`): by area, which is what you get without
// asking (web D-53, C-320), or by the check-in that asks. The choices, their
// order and their words are TrackerKit's (`TrackersViewState.Grouping`).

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
                options: TrackersViewState.Grouping.choices.map { SelectItem(value: $0, title: $0.phrase) },
                selection: $router.trackersView.grouping)
        } else {
            SelectMenu(
                label: "Group by", lead: "Group by", look: .outline,
                options: TrackersViewState.Grouping.choices.map { SelectItem(value: $0, title: $0.label) },
                selection: $router.trackersView.grouping)
        }
    }
}
