// A journal's entries by day (docs/ios/port/12-screens-trackers.md §8.2;
// `src/screens/tracker/journal/Journal.jsx`): a list tracker's History, on its
// page and in full. Not built yet: `HistorySection` and `FullHistoryView`
// place it, and its builder fills this file.

import SwiftUI
import TrackerKit

struct JournalView: View {
    let tracker: TrackerRef
    let entries: [EntryRef]
    let now: Date
    var headingLevel = 2
    /// All of it, at …/history.
    var full = false
    /// False on someone else's.
    var editable = true

    var body: some View { EmptyView() }
}
