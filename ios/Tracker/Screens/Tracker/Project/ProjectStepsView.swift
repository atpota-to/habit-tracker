// A project's steps (docs/ios/port/12-screens-trackers.md §8.3;
// `src/screens/tracker/project/ProjectSteps.jsx`). Not built yet: the tracker's
// page places it, and its builder fills this file.

import SwiftUI
import TrackerKit

struct ProjectStepsView: View {
    let tracker: TrackerRef
    let context: ProjectContext
    let now: Date
    var headingLevel = 2
    /// False on someone else's.
    var editable = true
    /// In the board's inspector.
    var compact = false

    var body: some View { EmptyView() }
}
