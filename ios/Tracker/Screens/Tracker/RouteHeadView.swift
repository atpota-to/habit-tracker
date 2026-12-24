// A workout's newest route, first under its head (docs/ios/port/
// 12-screens-trackers.md §7.12; `src/screens/tracker/TrackerBody.jsx#RouteHead`):
// a line in the tracker's colour, with no map under it (C-198). A private one
// waits for its part, behind a block of its size.

import SwiftUI
import TrackerKit

struct RouteHeadView: View {
    let tracker: TrackerRef
    let now: Date
    @TrackerPageModel private var page

    var body: some View {
        switch page.route(tracker, now: now) {
        case .loading:
            LoadingRegion(label: "Loading the route") {
                SkeletonBlock(height: RouteLineLayout.height(.lg), radius: Radius.card)
            }
        case .route(let route):
            RouteFigureView(polyline: route.polyline, tracker: tracker, label: route.label, size: .lg)
        case nil: EmptyView()
        }
    }
}
