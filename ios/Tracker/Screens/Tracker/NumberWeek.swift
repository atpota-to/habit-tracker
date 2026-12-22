// A number's week in figures (docs/ios/port/12-screens-trackers.md §8.6;
// `src/screens/tracker/TrackerBody.jsx#NumberWeek`): its total, its average and
// the days logged, less what a metric tile prints.

import SwiftUI
import TrackerKit

struct NumberWeek: View {
    let tracker: TrackerRef
    let now: Date
    var headingLevel = 2
    /// The rows a tile prints.
    var without: [WeekRowLabel] = []
    @TrackerPageModel private var page

    var body: some View {
        let rows = page.week(tracker, now: now, without: without)
        if !rows.isEmpty {
            SectionBlock(title: "This week", headingLevel: headingLevel) {
                ConceptList(label: "This week in figures") {
                    ForEach(rows, id: \.label) { ListRow(title: $0.label, value: ListRowValue($0.value), size: .sm) }
                }
            }
        }
    }
}
