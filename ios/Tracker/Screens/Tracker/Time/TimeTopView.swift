// What a timer is doing now (docs/ios/port/12-screens-trackers.md §8.1;
// `src/screens/tracker/time/TimeParts.jsx#TimeTop`): double stops, the clock
// running here, or the line about one running elsewhere. Not built yet: the
// tracker's page places it, and its builder fills this file.

import SwiftUI
import TrackerKit

struct TimeTopView: View {
    let tracker: TrackerRef
    var headingLevel = 2
    /// In the board's inspector.
    var compact = false
    /// False where the page draws `TimeConflicts` itself, over its foot.
    var conflicts = true

    var body: some View { EmptyView() }
}
