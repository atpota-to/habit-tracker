// A check-in's summary (docs/ios/port/11-screens-home-checkin.md §5). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct CheckinSummaryView: View {
    let id: String
    /// The occurrence; nil is the last one answered.
    let rkey: String?

    var body: some View {
        FlowPlaceholder(title: "Check-in summary", exit: "Done", detail: rkey ?? id)
    }
}
