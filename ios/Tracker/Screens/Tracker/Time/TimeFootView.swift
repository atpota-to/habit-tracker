// A timer's foot: the category, Start or Stop, Add past (docs/ios/port/
// 12-screens-trackers.md §8.1; `src/screens/tracker/time/TimeFoot.jsx`). Not
// built yet: `TrackerFootView` places it, and its builder fills this file.

import SwiftUI
import TrackerKit

struct TimeFootView: View {
    let tracker: TrackerRef
    var size: ButtonSize = .lg

    var body: some View { EmptyView() }
}
