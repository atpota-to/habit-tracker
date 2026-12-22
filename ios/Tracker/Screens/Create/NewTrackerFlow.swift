// New tracker (docs/ios/port/12-screens-trackers.md §11). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct NewTrackerFlow: View {
    /// The step showing: a change is `AppRouter.openCreate(step:)`, and the
    /// view stays the same one.
    let step: NewTrackerStep
    let kind: KindID?
    let startIn: TrackerDestination?

    var body: some View {
        FlowPlaceholder(title: "New tracker", detail: [step.rawValue, kind?.rawValue].compactMap(\.self).joined(separator: " · "))
    }
}
