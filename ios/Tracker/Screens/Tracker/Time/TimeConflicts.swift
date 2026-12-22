// A timer stopped on two devices (docs/ios/port/12-screens-trackers.md §8.1;
// `src/screens/tracker/time/TimeParts.jsx#TimeConflicts`): a card for each
// double stop. Not built yet: the tracker's page places it, and its builder
// fills this file.
//
// The page is told of an arrival from "A timer was stopped on two devices":
// `RouteHints.takeReconcile(uri)`, which is for the first card's heading.

import SwiftUI
import TrackerKit

struct TimeConflicts: View {
    let tracker: TrackerRef
    var headingLevel = 2

    var body: some View { EmptyView() }
}
