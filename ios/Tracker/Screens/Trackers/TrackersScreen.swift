// Trackers, as a list or a board (docs/ios/port/12-screens-trackers.md §2 to §4). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct TrackersScreen: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        // One screen: List and Board change its own parts (`AppRouter.trackersView`).
        if router.trackersView.mode == .board { BoardView() } else { ScreenPlaceholder(title: "Trackers", isRoot: true) }
    }
}
