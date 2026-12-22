// A form's last session and its best (docs/ios/port/12-screens-trackers.md
// §8.5; `src/screens/tracker/TrackerBody.jsx#DatasetParts`). A workout has
// `WorkoutPartsView` instead.

import SwiftUI
import TrackerKit

struct DatasetParts: View {
    let tracker: TrackerRef
    /// The metric tiles over it, whose best figures it leaves out.
    let tiles: [MetricTile]
    var headingLevel = 2
    @TrackerPageModel private var page

    var body: some View {
        if let last = page.lastSession(tracker) {
            SectionBlock(title: "Last session", headingLevel: headingLevel, meta: last.day) {
                ConceptList(label: "The last session's rows") {
                    ForEach(last.rows, id: \.id) { ListRow(title: $0.words, size: .sm) }
                }
            }
            let bests = page.bests(tracker, tiles: tiles)
            if !bests.isEmpty {
                SectionBlock(title: "Best", headingLevel: headingLevel) {
                    ConceptList(label: "Best so far") {
                        ForEach(bests, id: \.self) { ListRow(title: $0, size: .sm) }
                    }
                }
            }
        }
    }
}
