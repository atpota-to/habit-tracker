// A workout's newest route, under its head (docs/ios/port/
// 12-screens-trackers.md §7.12; `src/screens/tracker/TrackerBody.jsx#RouteHead`).
// Not built yet: the tracker's page places it, and its builder fills this file.

import SwiftUI
import TrackerKit

struct RouteHeadView: View {
    let tracker: TrackerRef
    let entries: [EntryRef]
    let now: Date

    var body: some View { EmptyView() }
}
