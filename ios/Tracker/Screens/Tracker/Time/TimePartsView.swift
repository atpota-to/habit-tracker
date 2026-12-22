// A timer's week by category and today's sessions (docs/ios/port/
// 12-screens-trackers.md §8.1; `src/screens/tracker/time/TimeParts.jsx`). Not
// built yet: the tracker's page places it, and its builder fills this file.

import SwiftUI
import TrackerKit

struct TimePartsView: View {
    let tracker: TrackerRef
    let entries: [EntryRef]
    let now: Date
    var headingLevel = 2
    /// In the board's inspector.
    var compact = false

    var body: some View { EmptyView() }
}
