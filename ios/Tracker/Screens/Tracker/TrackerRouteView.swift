// A tracker's page and its history (docs/ios/port/12-screens-trackers.md §7.1). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct TrackerRouteView: View {
    let record: RecordUriState
    /// `.log` opens the log sheet once, then gives its place to the page
    /// (`AppRouter.replaceTop`).
    let suffix: TrackerSuffix?

    var body: some View {
        ScreenPlaceholder(title: suffix == .history ? "History" : "Tracker", detail: record.uri ?? record.status.rawValue)
    }
}
