// A workout's Best (docs/ios/port/12-screens-trackers.md §8.7;
// `src/screens/tracker/WorkoutParts.jsx`): the longest and the fastest, each
// with its day, less what a metric tile over it prints. It has no Last session:
// History's first rows say it.

import SwiftUI
import TrackerKit

struct WorkoutPartsView: View {
    let tracker: TrackerRef
    let now: Date
    /// The metric tiles over it, whose figures it leaves out.
    let tiles: [MetricTile]
    var headingLevel = 2
    @TrackerPageModel private var page

    var body: some View {
        let rows = page.workoutBests(tracker, tiles: tiles, now: now)
        if !rows.isEmpty {
            SectionBlock(title: "Best", headingLevel: headingLevel) {
                ConceptList(label: "Best so far") {
                    ForEach(rows) {
                        ListRow(title: $0.label, subtitle: $0.meta.isEmpty ? nil : $0.meta, value: ListRowValue($0.value), size: .md)
                    }
                }
            }
        }
    }
}
