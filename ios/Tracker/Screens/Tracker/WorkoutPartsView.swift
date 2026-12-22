// A workout's Best (docs/ios/port/12-screens-trackers.md §8.7;
// `src/screens/tracker/WorkoutParts.jsx`). Not built yet: the tracker's page
// places it, and its builder fills this file.

import SwiftUI
import TrackerKit

struct WorkoutPartsView: View {
    let tracker: TrackerRef
    let entries: [EntryRef]
    let now: Date
    let context: ProjectContext
    /// The metric tiles over it, whose figures it leaves out.
    let tiles: [MetricTile]
    var headingLevel = 2

    var body: some View { EmptyView() }
}
